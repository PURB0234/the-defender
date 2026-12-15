extends CharacterBody3D

# 7 tipe musuh ala The Last Defender:
# 0. INFANTRY  : Tentara berkamuflase berlari mendekat dan menembak
# 1. JEEP      : Humvee lapis baja ringan dengan 4 roda berputar
# 2. TANK      : Heavy MBT berlapis baja miring
# 3. HELICOPTER: Helikopter tempur Apache/Hind terbang mengitari pangkalan
# 4. SCOUT     : Pasukan pengintai cepat
# 5. BOSS      : Tank Komandan raksasa berlaras ganda (Wave 5, 15, ...)
# 6. BOSS_JET  : Jet Tempur Serbu berkecepatan tinggi dengan bom & strafing run (Wave 10, 20, ...)

const VFX = preload("res://scripts/vfx.gd")
const AssetLoader = preload("res://scripts/asset_loader.gd")
const EnemyMeshes = preload("res://scripts/enemy_meshes.gd")
const SFXScript = preload("res://scripts/sfx_generator.gd")
const HelicopterCombatScript = preload("res://scripts/helicopter_combat.gd")

static var _variant_marker_small_mesh: SphereMesh
static var _variant_marker_large_mesh: SphereMesh
static var _variant_marker_materials: Dictionary = {}
static var _active_enemy_refs: Array[WeakRef] = []
static var _active_helis: Array[WeakRef] = []
static var _hp_bar_mesh_normal: BoxMesh
static var _hp_bar_mesh_boss: BoxMesh
static var _hp_bar_material: StandardMaterial3D
static var _charred_material: StandardMaterial3D

static func get_active_helicopter_count() -> int:
	var count := 0
	for enemy_ref in _active_enemy_refs:
		var enemy_obj: Object = enemy_ref.get_ref()
		if is_instance_valid(enemy_obj) and enemy_obj is Node and (enemy_obj as Node).get("enemy_type") == EnemyType.HELICOPTER:
			count += 1
	return count

static func get_active_enemies() -> Array[Node3D]:
	var result: Array[Node3D] = []
	for i in range(_active_enemy_refs.size() - 1, -1, -1):
		var enemy_obj: Object = _active_enemy_refs[i].get_ref()
		if not is_instance_valid(enemy_obj) or not (enemy_obj is Node3D):
			_active_enemy_refs.remove_at(i)
		else:
			result.append(enemy_obj as Node3D)
	return result

static func unregister_active_enemy(enemy: Node) -> void:
	for i in range(_active_enemy_refs.size() - 1, -1, -1):
		var enemy_obj: Object = _active_enemy_refs[i].get_ref()
		if enemy_obj == null or enemy_obj == enemy:
			_active_enemy_refs.remove_at(i)
	unregister_active_helicopter(enemy)

static func unregister_active_helicopter(enemy: Node) -> void:
	for i in range(_active_helis.size() - 1, -1, -1):
		var heli_obj: Object = _active_helis[i].get_ref()
		if heli_obj == null or heli_obj == enemy:
			_active_helis.remove_at(i)

static func clear_active_enemy_registry() -> void:
	_active_enemy_refs.clear()
	_active_helis.clear()

static func _register_active_helicopter(heli: Node3D) -> void:
	unregister_active_helicopter(heli)
	_active_helis.append(weakref(heli))

static func _choose_helicopter_airspace(heli: Node3D) -> Dictionary:
	const ALTITUDE_MIN: Array[float] = [26.0, 36.0, 48.0]
	const ALTITUDE_MAX: Array[float] = [34.0, 46.0, 62.0]
	const RADIUS_MIN: Array[float] = [34.0, 44.0, 54.0]
	const RADIUS_MAX: Array[float] = [48.0, 60.0, 74.0]
	var lane_counts: Array[int] = [0, 0, 0]
	var live_helis: Array[Node3D] = []
	for i in range(_active_helis.size() - 1, -1, -1):
		var candidate_obj: Object = _active_helis[i].get_ref()
		if not is_instance_valid(candidate_obj) or not (candidate_obj is Node3D):
			_active_helis.remove_at(i)
			continue
		var candidate := candidate_obj as Node3D
		if candidate == heli or bool(candidate.get("_heli_crashing")):
			continue
		live_helis.append(candidate)
		var candidate_altitude := float(candidate.get("_heli_altitude"))
		var lane_index := 0 if candidate_altitude < 35.0 else (1 if candidate_altitude < 47.0 else 2)
		lane_counts[lane_index] += 1
	var selected_lane := 0
	for lane_index in range(1, ALTITUDE_MIN.size()):
		if lane_counts[lane_index] < lane_counts[selected_lane]:
			selected_lane = lane_index
	var slot_index := live_helis.size()
	var angle_offset := TAU * float(slot_index) / float(maxi(1, live_helis.size() + 1))
	return {
		"tier": selected_lane,
		"altitude": randf_range(ALTITUDE_MIN[selected_lane], ALTITUDE_MAX[selected_lane]),
		"radius": randf_range(RADIUS_MIN[selected_lane], RADIUS_MAX[selected_lane]),
		"angle_offset": angle_offset
	}

enum EnemyType { INFANTRY, JEEP, TANK, HELICOPTER, SCOUT, BOSS, BOSS_JET, LANDING_CRAFT }
enum HelicopterFlightPhase { APPROACH, ORBIT_CRUISE, ATTACK_HOLD, BREAKAWAY }

signal died(enemy: Node3D, reward_coins: int, score_value: int)
signal attacked_bunker(damage: float, source_pos: Vector3)
signal landing_deploy_requested(beach_position: Vector3, infantry_count: int, scout_count: int, landing_craft: PhysicsBody3D)

var sfx: Node = null
var terrain: Node3D = null
var enemy_type: int = EnemyType.INFANTRY
var max_hp: float = 60.0
var hp: float = 60.0
var armor: float = 0.0
var armor_tier: String = "unarmored"
var _variant_name: String = "standard"
var _variant_color: Color = Color(0.55, 0.82, 0.42)
var move_speed: float = 7.0
var stop_distance: float = 16.0
var attack_damage: float = 5.0
var attack_interval: float = 1.6
var reward_coins: int = 50
var score_value: int = 100

var _attack_timer: float = 1.5
var _anim_time: float = 0.0
var _has_attack_token: bool = false
var _tactic_style: int = 0
var _tactic_side: float = 1.0
var _tactic_timer: float = 0.0
var _reposition_timer: float = 0.0
var _shots_before_reposition: int = 2
var _shots_since_reposition: int = 0
var _heli_orbit_dir: float = 1.0
var _heli_orbit_radius: float = 40.0
var _heli_altitude: float = 36.0
var _heli_target_altitude: float = 36.0
var _heli_altitude_tier: int = 1
var _heli_attack_pattern: int = 0
var _heli_combat: Node = null
var _heli_cruise_speed: float = 20.0
var _heli_base_pitch: float = 1.0
var _heli_orbit_angle: float = 0.0
var _heli_entry_angle: float = 0.0
var _heli_flight_phase: int = HelicopterFlightPhase.APPROACH
var _heli_phase_timer: float = 0.0
var _heli_attack_brake_timer: float = 0.0
var _heli_attack_burst_timer: float = 0.0
var _heli_attack_anchor: Vector3 = Vector3.ZERO
var _heli_main_rotor_axis_z: bool = false
var _heli_separation_velocity: Vector3 = Vector3.ZERO
var _landing_curve_phase: float = 0.0
var _landing_curve_side: float = 1.0
var _jet_orbit_angle: float = 0.0
var _jet_pass_radius: float = 52.0
var _jet_altitude: float = 28.0

var _visual_root: Node3D
var _rotor_node: Node3D
var _tail_rotor_node: Node3D
var _turret_node: Node3D
var _wheels: Array[Node3D] = []
var _afterburners: Array[MeshInstance3D] = []
var _nav_lights: Array[MeshInstance3D] = []
var _damage_fx_timer: float = 0.0
var _leg_l: Node3D
var _leg_r: Node3D
var _arm_l: Node3D
var _arm_r: Node3D
var _hp_bar_fill: MeshInstance3D
var _hit_overlay_material: StandardMaterial3D
var _hit_flash_tween: Tween
var _is_dead: bool = false
var _landing_ramp: Node3D
var _landing_gun: Node3D
var _landing_state: int = 0 # 0 approach, 1 ramp/deploy, 2 support
var _landing_state_timer: float = 0.0
var _landing_water_height: float = 0.0
var _landing_deployed: bool = false
var _variant_marker: MeshInstance3D = null
var _ai_timer: float = 0.0
var _ground_move_intent: Vector3 = Vector3.ZERO
var _ground_move_speed: float = 0.0
var _terrain_align_timer: float = 0.0
var _terrain_sample_timer: float = 0.0
var _cached_ground_height: float = 0.0
var _target_ground_pitch: float = 0.0
var _target_ground_roll: float = 0.0
var _heli_vertical_velocity: float = 0.0
var _heli_previous_velocity: Vector3 = Vector3.ZERO
var _heli_smooth_accel: Vector3 = Vector3.ZERO
var _heli_rotor_audio: AudioStreamPlayer3D = null
var _heli_crashing: bool = false
var _heli_crash_timer: float = 0.0
var _heli_crash_spin: Vector3 = Vector3.ZERO
var _heli_crash_velocity: Vector3 = Vector3.ZERO
var _heli_crash_fx_timer: float = 0.0

func set_terrain(surface: Node3D) -> void:
	terrain = surface

func is_vehicle() -> bool:
	return (
		enemy_type == EnemyType.JEEP
		or enemy_type == EnemyType.TANK
		or enemy_type == EnemyType.HELICOPTER
		or enemy_type == EnemyType.BOSS
		or enemy_type == EnemyType.BOSS_JET
		or enemy_type == EnemyType.LANDING_CRAFT
	)

func is_boss() -> bool:
	return enemy_type == EnemyType.BOSS or enemy_type == EnemyType.BOSS_JET

func get_display_name() -> String:
	match enemy_type:
		EnemyType.INFANTRY: return "INFANTRY"
		EnemyType.SCOUT: return "RECON SCOUT"
		EnemyType.JEEP: return "ARMORED JEEP"
		EnemyType.TANK: return "HEAVY TANK"
		EnemyType.HELICOPTER: return "GUNSHIP HELI"
		EnemyType.BOSS: return "ARMORED COMMANDER TANK"
		EnemyType.BOSS_JET: return "STRIKE JET OVERLORD"
		EnemyType.LANDING_CRAFT: return "ARMORED LANDING CRAFT"
	return "HOSTILE"

func _terrain_height_at(x: float, z: float) -> float:
	if is_instance_valid(terrain) and terrain.has_method("get_terrain_height"):
		return float(terrain.call("get_terrain_height", x, z))
	return 0.0

func _terrain_normal_at(x: float, z: float) -> Vector3:
	if is_instance_valid(terrain) and terrain.has_method("get_terrain_normal"):
		var normal: Vector3 = terrain.call("get_terrain_normal", x, z)
		return normal
	return Vector3.UP


func setup(e_type: int, spawn_pos: Vector3) -> void:
	enemy_type = e_type
	collision_layer = 2
	collision_mask = 0
	add_to_group("enemies")
	_active_enemy_refs.append(weakref(self))
	velocity = Vector3.ZERO
	_ai_timer = randf_range(0.0, 0.25)
	_ground_move_intent = Vector3.ZERO
	_ground_move_speed = 0.0
	_terrain_align_timer = randf_range(0.0, 0.08)
	_terrain_sample_timer = randf_range(0.0, 0.045)
	_cached_ground_height = spawn_pos.y
	_heli_vertical_velocity = 0.0
	_heli_previous_velocity = Vector3.ZERO
	_heli_smooth_accel = Vector3.ZERO

	match enemy_type:
		EnemyType.INFANTRY:
			max_hp = 52.0
			armor = 0.0
			armor_tier = "unarmored"
			_variant_name = "infantry"
			_variant_color = Color(0.48, 0.78, 0.38)
			_tactic_style = randi_range(0, 2)
			_tactic_side = -1.0 if randf() < 0.5 else 1.0
			move_speed = randf_range(6.2, 8.2)
			stop_distance = randf_range(13.0, 22.0)
			attack_damage = 3.0
			attack_interval = randf_range(1.4, 2.1)
			reward_coins = 45
			score_value = 100
		EnemyType.JEEP:
			max_hp = 220.0
			armor = 0.35
			armor_tier = "light_armor"
			_variant_name = "armored_jeep"
			_variant_color = Color(0.88, 0.70, 0.30)
			_tactic_side = -1.0 if randf() < 0.5 else 1.0
			move_speed = randf_range(11.5, 14.0)
			stop_distance = randf_range(22.0, 30.0)
			attack_damage = 6.0
			attack_interval = 1.5
			reward_coins = 110
			score_value = 250
		EnemyType.TANK:
			var siege_variant := randf() < 0.34
			_variant_name = "heavy_siege" if siege_variant else "standard_tank"
			_variant_color = Color(0.82, 0.43, 0.22) if siege_variant else Color(0.78, 0.72, 0.36)
			max_hp = 620.0 if siege_variant else 460.0
			armor = 0.84 if siege_variant else 0.76
			armor_tier = "heavy_armor"
			move_speed = 3.2 if siege_variant else 4.8
			stop_distance = randf_range(30.0, 40.0)
			attack_damage = 14.0 if siege_variant else 12.0
			attack_interval = 3.2 if siege_variant else 3.0
			reward_coins = 260 if siege_variant else 220
			score_value = 620 if siege_variant else 500
			_tactic_side = -1.0 if randf() < 0.5 else 1.0
		EnemyType.SCOUT:
			max_hp = 38.0
			armor = 0.0
			armor_tier = "unarmored"
			_variant_name = "scout_infantry"
			_variant_color = Color(0.88, 0.44, 0.38)
			_tactic_style = randi_range(0, 2)
			_tactic_side = -1.0 if randf() < 0.5 else 1.0
			move_speed = randf_range(10.5, 13.0)
			stop_distance = randf_range(10.0, 16.0)
			attack_damage = 2.2
			attack_interval = randf_range(0.95, 1.35)
			reward_coins = 55
			score_value = 130
		EnemyType.BOSS:
			max_hp = 1180.0
			armor = 0.88
			armor_tier = "heavy_armor"
			_variant_name = "command_siege"
			_variant_color = Color(0.92, 0.28, 0.18)
			move_speed = 3.5
			stop_distance = 32.0
			attack_damage = 16.0
			attack_interval = 2.6
			reward_coins = 620
			score_value = 1500
		EnemyType.HELICOPTER:
			var gunship_variant := randf() < 0.55
			_variant_name = "gunship" if gunship_variant else "scout_heli"
			_variant_color = Color(0.92, 0.34, 0.22) if gunship_variant else Color(0.30, 0.82, 0.92)
			max_hp = 340.0 if gunship_variant else 235.0
			armor = 0.56 if gunship_variant else 0.42
			armor_tier = "light_armor"
			move_speed = 13.2 if gunship_variant else 18.5
			stop_distance = randf_range(34.0, 44.0) if gunship_variant else randf_range(38.0, 48.0)
			attack_damage = 9.0 if gunship_variant else 7.0
			attack_interval = 2.1 if gunship_variant else 2.35
			reward_coins = 300 if gunship_variant else 260
			score_value = 680 if gunship_variant else 600
			_heli_orbit_dir = -1.0 if randf() < 0.5 else 1.0
			_heli_base_pitch = 0.93 if gunship_variant else 1.03
			_heli_cruise_speed = randf_range(18.0, 22.0)
			var airspace := _choose_helicopter_airspace(self)
			_heli_altitude = float(airspace.get("altitude", 40.0))
			_heli_target_altitude = _heli_altitude
			_heli_altitude_tier = int(airspace.get("tier", 1))
			_heli_orbit_radius = float(airspace.get("radius", 50.0))
			_heli_orbit_angle = atan2(spawn_pos.z, spawn_pos.x) + float(airspace.get("angle_offset", 0.0))
			var spawn_radius := Vector2(spawn_pos.x, spawn_pos.z).length()
			if spawn_radius > _heli_orbit_radius + 1.0:
				var tangent_offset := acos(clampf(_heli_orbit_radius / spawn_radius, 0.0, 1.0))
				_heli_entry_angle = _heli_orbit_angle + _heli_orbit_dir * tangent_offset
				_heli_flight_phase = HelicopterFlightPhase.APPROACH
			else:
				_heli_entry_angle = _heli_orbit_angle
				_heli_flight_phase = HelicopterFlightPhase.ORBIT_CRUISE
			_heli_phase_timer = 0.0
			_heli_attack_brake_timer = 0.0
			_heli_attack_burst_timer = 0.0
		EnemyType.LANDING_CRAFT:
			var armored_transport := randf() < 0.5
			_variant_name = "armored_transport" if armored_transport else "fast_landing_craft"
			_variant_color = Color(0.82, 0.42, 0.24) if armored_transport else Color(0.34, 0.78, 0.88)
			max_hp = 900.0 if armored_transport else 620.0
			armor = 0.82 if armored_transport else 0.56
			armor_tier = "heavy_armor" if armored_transport else "light_armor"
			move_speed = 7.2 if armored_transport else 11.0
			stop_distance = 42.0
			attack_damage = 12.0 if armored_transport else 8.0
			attack_interval = 2.35
			reward_coins = 480 if armored_transport else 420
			score_value = 1080 if armored_transport else 950
			_landing_state = 0
			_landing_state_timer = 0.0
			_landing_deployed = false
			_landing_curve_phase = randf_range(0.0, TAU)
			_landing_curve_side = -1.0 if randf() < 0.5 else 1.0
		EnemyType.BOSS_JET:
			max_hp = 920.0
			armor = 0.62
			armor_tier = "light_armor"
			_variant_name = "strike_jet"
			_variant_color = Color(0.86, 0.28, 0.88)
			move_speed = 32.0
			stop_distance = 48.0
			attack_damage = 11.0
			attack_interval = 1.65
			reward_coins = 750
			score_value = 1800
			_heli_orbit_dir = -1.0 if randf() < 0.5 else 1.0
			_jet_altitude = 27.0
			_jet_orbit_angle = atan2(spawn_pos.z, spawn_pos.x)
			_jet_pass_radius = 48.0

	# Semua kendaraan tempur memiliki 5x HP dasar; infanteri/scout tetap normal.
	if enemy_type in [EnemyType.JEEP, EnemyType.TANK, EnemyType.HELICOPTER, EnemyType.BOSS, EnemyType.LANDING_CRAFT, EnemyType.BOSS_JET]:
		max_hp *= 5.0
	hp = max_hp
	_attack_timer = randf_range(1.2, attack_interval)
	_tactic_timer = randf_range(1.2, 3.2)
	_shots_before_reposition = randi_range(1, 2)
	_shots_since_reposition = 0
	global_position = spawn_pos
	if enemy_type == EnemyType.HELICOPTER:
		rotation = Vector3.ZERO
		_register_active_helicopter(self)
		global_position.y = _terrain_height_at(global_position.x, global_position.z) + _heli_altitude
	elif enemy_type == EnemyType.BOSS_JET:
		global_position.y = _terrain_height_at(global_position.x, global_position.z) + _jet_altitude
	elif enemy_type == EnemyType.LANDING_CRAFT:
		_landing_water_height = spawn_pos.y
		global_position.y = _landing_water_height
	else:
		var ground_offset := 0.05 if enemy_type == EnemyType.INFANTRY or enemy_type == EnemyType.SCOUT else 0.0
		global_position.y = _terrain_height_at(global_position.x, global_position.z) + ground_offset
	_cached_ground_height = global_position.y - (0.05 if enemy_type == EnemyType.INFANTRY or enemy_type == EnemyType.SCOUT else 0.0)

	_build_mesh_and_collider()
	_add_variant_marker()
	_build_hp_bar()
	_hit_overlay_material = StandardMaterial3D.new()
	_hit_overlay_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_hit_overlay_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_hit_overlay_material.albedo_color = Color(1.0, 1.0, 1.0, 0.0)
	_apply_overlay_recursive(_visual_root, _hit_overlay_material)
	if enemy_type == EnemyType.HELICOPTER:
		VFX.prepare_helicopter_damage_pool(get_parent())
		_setup_helicopter_combat()
		_start_helicopter_rotor_audio()

func _setup_helicopter_combat() -> void:
	if is_instance_valid(_heli_combat):
		_heli_combat.queue_free()
	_heli_combat = HelicopterCombatScript.new()
	_heli_combat.name = "ApacheCombatSystem"
	add_child(_heli_combat)
	var model := _visual_root.find_child("ExternalModel_helicopter", true, false) as Node3D
	VFX.prepare_impact_pool(get_parent())
	_heli_combat.call("setup", self, _visual_root, model, sfx)


func _start_helicopter_rotor_audio() -> void:
	if is_instance_valid(_heli_rotor_audio):
		_heli_rotor_audio.stop()
		_heli_rotor_audio.queue_free()
	_heli_rotor_audio = AudioStreamPlayer3D.new()
	_heli_rotor_audio.name = "HelicopterRotorAudio"
	_heli_rotor_audio.process_mode = Node.PROCESS_MODE_PAUSABLE
	_heli_rotor_audio.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	_heli_rotor_audio.unit_size = 26.0
	_heli_rotor_audio.max_distance = 185.0
	_heli_rotor_audio.max_db = -1.0
	_heli_rotor_audio.volume_db = -2.0
	_heli_rotor_audio.bus = "CombatSFX"
	_heli_rotor_audio.stream = SFXScript.get_helicopter_loop_stream()
	add_child(_heli_rotor_audio)
	_heli_rotor_audio.play(randf() * maxf(0.0, _heli_rotor_audio.stream.get_length()))

func _stop_helicopter_rotor_audio() -> void:
	if is_instance_valid(_heli_rotor_audio):
		_heli_rotor_audio.stop()

func stop_audio() -> void:
	_stop_helicopter_rotor_audio()

func _exit_tree() -> void:
	_stop_helicopter_rotor_audio()
	unregister_active_enemy(self)

func _build_mesh_and_collider() -> void:
	_visual_root = Node3D.new()
	_visual_root.name = "TiltPivot" if enemy_type == EnemyType.HELICOPTER else "VisualRoot"
	_visual_root.rotation = Vector3.ZERO
	add_child(_visual_root)

	var col := CollisionShape3D.new()
	add_child(col)

	match enemy_type:
		EnemyType.INFANTRY, EnemyType.SCOUT:
			var box := BoxShape3D.new()
			box.size = Vector3(1.2, 2.2, 1.2)
			col.shape = box
			col.position = Vector3(0.0, 1.1, 0.0)
			var infantry_asset := "paratrooper" if enemy_type == EnemyType.SCOUT else "infantry"
			if not AssetLoader.try_add_model(_visual_root, "enemies", infantry_asset, 2.2):
				var parts := EnemyMeshes.build_infantry(_visual_root, enemy_type == EnemyType.SCOUT)
				_leg_l = parts.get("leg_l") as Node3D
				_leg_r = parts.get("leg_r") as Node3D
				_arm_l = parts.get("arm_l") as Node3D
				_arm_r = parts.get("arm_r") as Node3D
			if enemy_type == EnemyType.SCOUT:
				_visual_root.scale = Vector3.ONE * 0.90
		EnemyType.JEEP:
			var box := BoxShape3D.new()
			box.size = Vector3(2.9, 2.3, 4.8)
			col.shape = box
			col.position = Vector3(0.0, 1.15, 0.0)
			if not AssetLoader.try_add_model(_visual_root, "enemies", "jeep", 2.6):
				var parts := EnemyMeshes.build_jeep(_visual_root)
				var raw_wheels: Array = parts.get("wheels", [])
				for w in raw_wheels:
					if w is Node3D:
						_wheels.append(w as Node3D)
		EnemyType.TANK, EnemyType.BOSS:
			var box := BoxShape3D.new()
			box.size = Vector3(4.4, 3.0, 6.4) if enemy_type == EnemyType.TANK else Vector3(6.2, 4.2, 8.6)
			col.shape = box
			col.position = Vector3(0.0, 1.5, 0.0)
			var tank_asset := "boss_tank" if enemy_type == EnemyType.BOSS else "tank"
			if not AssetLoader.try_add_model(_visual_root, "enemies", tank_asset, 3.2):
				var parts := EnemyMeshes.build_tank(_visual_root, enemy_type == EnemyType.BOSS)
				_turret_node = parts.get("turret") as Node3D
			else:
				for turret_name in ["TurretPivot", "Turret", "turret", "MainTurret"]:
					_turret_node = _visual_root.find_child(turret_name, true, false) as Node3D
					if is_instance_valid(_turret_node):
						break
			if enemy_type == EnemyType.BOSS:
				_visual_root.scale = Vector3.ONE * 1.42
		EnemyType.HELICOPTER:
			var box := BoxShape3D.new()
			box.size = Vector3(5.6, 3.4, 9.0)
			col.shape = box
			col.position = Vector3(0.0, 0.6, 0.0)
			if AssetLoader.try_add_model(_visual_root, "enemies", "helicopter", 3.0):
				_rotor_node = _visual_root.find_child("MainRotor_Pivot", true, false) as Node3D
				_tail_rotor_node = _visual_root.find_child("TailRotor_Pivot", true, false) as Node3D
				_heli_main_rotor_axis_z = is_instance_valid(_rotor_node)
			else:
				var parts := EnemyMeshes.build_helicopter(_visual_root)
				_rotor_node = parts.get("rotor") as Node3D
				_tail_rotor_node = parts.get("tail_rotor") as Node3D
				for n in parts.get("nav_lights", []):
					if n is MeshInstance3D:
						_nav_lights.append(n as MeshInstance3D)
		EnemyType.LANDING_CRAFT:
			var box := BoxShape3D.new()
			box.size = Vector3(9.8, 4.8, 18.5)
			col.shape = box
			col.position = Vector3(0.0, 1.75, 0.0)
			var parts := EnemyMeshes.build_landing_craft(_visual_root)
			_landing_ramp = parts.get("ramp") as Node3D
			_landing_gun = parts.get("gun") as Node3D
		EnemyType.BOSS_JET:
			var box := BoxShape3D.new()
			box.size = Vector3(11.5, 3.6, 11.5)
			col.shape = box
			col.position = Vector3(0.0, 0.2, 0.0)
			if not AssetLoader.try_add_model(_visual_root, "enemies", "boss_jet", 4.0):
				var parts := EnemyMeshes.build_boss_jet(_visual_root)
				for ab in parts.get("afterburners", []):
					if ab is MeshInstance3D:
						_afterburners.append(ab as MeshInstance3D)
				for n in parts.get("nav_lights", []):
					if n is MeshInstance3D:
						_nav_lights.append(n as MeshInstance3D)


func _add_variant_marker() -> void:
	if enemy_type in [EnemyType.INFANTRY, EnemyType.SCOUT, EnemyType.BOSS_JET]:
		return
	_variant_marker = MeshInstance3D.new()
	if _variant_marker_small_mesh == null:
		_variant_marker_small_mesh = SphereMesh.new()
		_variant_marker_small_mesh.radius = 0.16
		_variant_marker_small_mesh.height = 0.32
	if _variant_marker_large_mesh == null:
		_variant_marker_large_mesh = SphereMesh.new()
		_variant_marker_large_mesh.radius = 0.22
		_variant_marker_large_mesh.height = 0.44
	if not _variant_marker_materials.has(_variant_name):
		var marker_material := StandardMaterial3D.new()
		marker_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		marker_material.albedo_color = _variant_color
		marker_material.emission_enabled = true
		marker_material.emission = _variant_color
		marker_material.emission_energy_multiplier = 0.75
		_variant_marker_materials[_variant_name] = marker_material
	_variant_marker.mesh = _variant_marker_large_mesh if enemy_type == EnemyType.LANDING_CRAFT else _variant_marker_small_mesh
	_variant_marker.material_override = _variant_marker_materials[_variant_name] as StandardMaterial3D
	_variant_marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	match enemy_type:
		EnemyType.JEEP:
			_variant_marker.position = Vector3(0.0, 1.55, 0.0)
		EnemyType.TANK, EnemyType.BOSS:
			_variant_marker.position = Vector3(0.0, 2.55, 0.0)
		EnemyType.HELICOPTER:
			_variant_marker.position = Vector3(0.0, 1.45, 0.0)
		EnemyType.LANDING_CRAFT:
			_variant_marker.position = Vector3(0.0, 2.25, 0.0)
	_visual_root.add_child(_variant_marker)


func set_attack_token(allowed: bool) -> void:
	if _is_dead:
		return
	_has_attack_token = allowed
	if enemy_type == EnemyType.HELICOPTER and not allowed and _heli_flight_phase == HelicopterFlightPhase.ATTACK_HOLD:
		_begin_helicopter_breakaway()


func _build_hp_bar() -> void:
	var bar_y := 2.75
	if enemy_type == EnemyType.BOSS:
		bar_y = 5.4
	elif enemy_type == EnemyType.BOSS_JET:
		bar_y = 3.6
	elif enemy_type == EnemyType.TANK:
		bar_y = 3.6
	elif enemy_type == EnemyType.HELICOPTER:
		bar_y = 3.1
	elif enemy_type == EnemyType.LANDING_CRAFT:
		bar_y = 5.0

	_hp_bar_fill = MeshInstance3D.new()
	if is_boss():
		if _hp_bar_mesh_boss == null:
			_hp_bar_mesh_boss = BoxMesh.new()
			_hp_bar_mesh_boss.size = Vector3(3.4, 0.28, 0.08)
		_hp_bar_fill.mesh = _hp_bar_mesh_boss
	else:
		if _hp_bar_mesh_normal == null:
			_hp_bar_mesh_normal = BoxMesh.new()
			_hp_bar_mesh_normal.size = Vector3(2.2, 0.22, 0.08)
		_hp_bar_fill.mesh = _hp_bar_mesh_normal
	if _hp_bar_material == null:
		_hp_bar_material = StandardMaterial3D.new()
		_hp_bar_material.albedo_color = Color(0.95, 0.22, 0.18)
		_hp_bar_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_hp_bar_fill.material_override = _hp_bar_material
	_hp_bar_fill.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_hp_bar_fill.position = Vector3(0.0, bar_y, 0.0)
	_hp_bar_fill.visible = false
	add_child(_hp_bar_fill)

func _physics_process(delta: float) -> void:
	if _heli_crashing:
		_update_helicopter_crash(delta)
		return
	if _is_dead:
		return
	_anim_time += delta
	var far_visual_lod := Vector2(global_position.x, global_position.z).length_squared() > 3600.0 and enemy_type != EnemyType.HELICOPTER
	var visual_lod_tick := not far_visual_lod or Engine.get_physics_frames() % 3 == 0
	if enemy_type == EnemyType.HELICOPTER:
		_update_helicopter_rotors(delta, 1.0)
	elif _visual_root != null and visual_lod_tick:
		AssetLoader.rotate_model_components(_visual_root, delta * (3.0 if far_visual_lod else 1.0))
	if not _nav_lights.is_empty():
		var blink := fmod(_anim_time, 1.1) < 0.55
		for nav in _nav_lights:
			if is_instance_valid(nav):
				nav.visible = blink
	if not _afterburners.is_empty() and visual_lod_tick:
		var pulse_z := 0.85 + sin(_anim_time * 38.0) * 0.25
		for ab in _afterburners:
			if is_instance_valid(ab):
				ab.scale = Vector3(1.0, pulse_z, 1.0)

	# Kerusakan helikopter bertahap memakai rasio HP, bukan nilai HP absolut.
	if enemy_type == EnemyType.HELICOPTER:
		var hp_ratio := hp / maxf(max_hp, 1.0)
		if hp_ratio < 0.70:
			_damage_fx_timer -= delta
			if _damage_fx_timer <= 0.0:
				_damage_fx_timer = 0.085 if hp_ratio < 0.40 else 0.105
				var damage_origin := global_position + Vector3(0.0, 0.55, 2.15)
				if is_instance_valid(_heli_combat):
					damage_origin = _heli_combat.call("get_damage_origin", hp_ratio < 0.40)
				VFX.spawn_helicopter_damage_puff(get_parent(), damage_origin, hp_ratio < 0.40)

	else:
		# Asap kendaraan darat dipertahankan pada ambang lama.
		if enemy_type != EnemyType.INFANTRY and enemy_type != EnemyType.SCOUT and hp < max_hp * 0.45:
			_damage_fx_timer -= delta
			if _damage_fx_timer <= 0.0:
				_damage_fx_timer = 0.28
				VFX.spawn_smoke_puff(get_parent(), global_position + Vector3(0.0, 1.8, 0.0))

	var to_bunker := Vector3(-global_position.x, 0.0, -global_position.z)
	var flat_dist := to_bunker.length()
	var dir_to_bunker := to_bunker.normalized() if flat_dist > 0.01 else Vector3.FORWARD

	if enemy_type == EnemyType.LANDING_CRAFT:
		_update_landing_craft(delta)
	elif enemy_type == EnemyType.HELICOPTER:
		_update_helicopter(delta, flat_dist, dir_to_bunker)
	elif enemy_type == EnemyType.BOSS_JET:
		_update_boss_jet(delta)
	else:
		_update_ground_unit(delta, flat_dist, dir_to_bunker)

	if _hp_bar_fill.visible and flat_dist > 0.5 and (flat_dist <= 60.0 or Engine.get_physics_frames() % 3 == 0):
		_hp_bar_fill.look_at(Vector3(0.0, _hp_bar_fill.global_position.y, 0.0), Vector3.UP)

	if enemy_type == EnemyType.HELICOPTER:
		_update_helicopter_audio(delta, dir_to_bunker)

	var attack_range := stop_distance + (38.0 if enemy_type == EnemyType.BOSS_JET else 18.0)
	var attack_phase_ready := _has_attack_token
	if enemy_type == EnemyType.HELICOPTER:
		attack_range = 46.0
		attack_phase_ready = _has_attack_token and _heli_flight_phase == HelicopterFlightPhase.ATTACK_HOLD and _heli_attack_brake_timer <= 0.0
	elif enemy_type == EnemyType.LANDING_CRAFT:
		attack_phase_ready = attack_phase_ready and _landing_state >= 2
	if attack_phase_ready and flat_dist <= attack_range:
		_attack_timer -= delta
		if _attack_timer <= 0.0:
			_attack_timer = attack_interval
			if enemy_type != EnemyType.HELICOPTER:
				_fire_at_bunker()

func _update_ground_unit(delta: float, flat_dist: float, dir_to_bunker: Vector3) -> void:
	# Re-evaluate tactics at a staggered 0.20-0.30 s cadence; integrate motion every physics tick.
	_ai_timer -= delta
	if _ai_timer <= 0.0:
		var decision_step := randf_range(0.20, 0.30)
		_ai_timer = decision_step
		_tactic_timer -= decision_step
		if _tactic_timer <= 0.0:
			_tactic_timer = randf_range(1.8, 3.8)
			_tactic_side = -1.0 if randf() < 0.5 else 1.0
		_reposition_timer = maxf(0.0, _reposition_timer - decision_step)

		var lateral := Vector3(-dir_to_bunker.z, 0.0, dir_to_bunker.x) * _tactic_side
		var is_infantry := enemy_type == EnemyType.INFANTRY or enemy_type == EnemyType.SCOUT
		var should_move := flat_dist > stop_distance or not _has_attack_token or _reposition_timer > 0.0
		_ground_move_intent = Vector3.ZERO
		_ground_move_speed = 0.0
		if should_move:
			var movement := Vector3.ZERO
			if _reposition_timer > 0.0:
				movement = lateral
			elif is_infantry:
				match _tactic_style:
					0:
						movement = (dir_to_bunker * 0.76 + lateral * (0.58 * sin(_anim_time * 1.8))).normalized()
					1:
						movement = (dir_to_bunker * 0.82 + lateral * (0.30 + 0.22 * absf(sin(_anim_time * 1.15)))).normalized()
						if not _has_attack_token and flat_dist <= stop_distance + 7.0:
							movement = lateral
					_:
						movement = (dir_to_bunker * 0.94 + lateral * 0.16).normalized()
			elif _has_attack_token:
				movement = dir_to_bunker
			else:
				movement = (dir_to_bunker * 0.56 + lateral * 0.83).normalized()
			_ground_move_intent = movement
			_ground_move_speed = move_speed * (0.42 if _reposition_timer > 0.0 and not is_infantry else (0.78 if _reposition_timer > 0.0 else 1.0))

	var is_infantry_unit := enemy_type == EnemyType.INFANTRY or enemy_type == EnemyType.SCOUT
	var min_standoff := 7.5 if is_infantry_unit else (19.0 if enemy_type == EnemyType.JEEP else (25.0 if enemy_type == EnemyType.BOSS else 23.0))
	var movement_intent := _ground_move_intent
	if movement_intent.length_squared() > 0.001:
		# Never command an inward velocity through the stand-off perimeter.
		if flat_dist <= min_standoff + 2.0:
			var inward_component := movement_intent.dot(dir_to_bunker)
			if inward_component > 0.0:
				movement_intent -= dir_to_bunker * inward_component
			if flat_dist < min_standoff:
				movement_intent += (-dir_to_bunker) * clampf((min_standoff - flat_dist) * 0.8, 0.0, 1.0)
		if movement_intent.length_squared() > 0.001:
			movement_intent = movement_intent.normalized()
	var desired_velocity := movement_intent * _ground_move_speed
	var acceleration := 5.5 if is_infantry_unit else (2.1 if enemy_type == EnemyType.JEEP else 1.25)
	velocity = velocity.lerp(desired_velocity, 1.0 - exp(-acceleration * delta))
	global_position += velocity * delta
	# Resolve only the tiny residual inertia at the perimeter; remove inward momentum.
	var post_move_radius := Vector2(global_position.x, global_position.z).length()
	if post_move_radius < min_standoff:
		var outward := Vector3(global_position.x, 0.0, global_position.z).normalized()
		if outward.length_squared() < 0.001:
			outward = -dir_to_bunker
		global_position.x = outward.x * min_standoff
		global_position.z = outward.z * min_standoff
		var inward_speed := velocity.dot(-outward)
		if inward_speed > 0.0:
			velocity += outward * inward_speed
	_terrain_sample_timer -= delta
	if _terrain_sample_timer <= 0.0:
		_terrain_sample_timer = 0.045
		_cached_ground_height = _terrain_height_at(global_position.x, global_position.z)
	global_position.y = _cached_ground_height + (0.05 if is_infantry_unit else 0.0)

	var horizontal_speed := Vector2(velocity.x, velocity.z).length()
	if horizontal_speed > 0.65:
		var travel_dir := Vector3(velocity.x, 0.0, velocity.z).normalized()
		var travel_yaw := atan2(-travel_dir.x, -travel_dir.z)
		var turn_rate := 6.0 if is_infantry_unit else (1.8 if enemy_type == EnemyType.JEEP else 0.85)
		rotation.y = rotate_toward(rotation.y, travel_yaw, turn_rate * delta)
	elif _has_attack_token and flat_dist > 0.5:
		var aim_yaw := atan2(-dir_to_bunker.x, -dir_to_bunker.z)
		rotation.y = rotate_toward(rotation.y, aim_yaw, (6.0 if is_infantry_unit else 1.1) * delta)

	var far_visual_lod := flat_dist > 60.0
	var update_visuals := not far_visual_lod or Engine.get_physics_frames() % 3 == 0
	var visual_delta := delta * (3.0 if far_visual_lod else 1.0)
	if is_infantry_unit:
		if update_visuals:
			var stride := clampf(horizontal_speed / maxf(move_speed, 0.1), 0.0, 1.0)
			if is_instance_valid(_leg_l) and is_instance_valid(_leg_r):
				var swing := sin(_anim_time * 11.5) * 0.65 * stride
				_leg_l.rotation.x = swing
				_leg_r.rotation.x = -swing
			if is_instance_valid(_visual_root):
				_visual_root.rotation.z = lerpf(_visual_root.rotation.z, clampf(-velocity.x * 0.018, -0.10, 0.10), 1.0 - exp(-5.0 * visual_delta))
	else:
		if update_visuals:
			for wheel in _wheels:
				if is_instance_valid(wheel):
					wheel.rotation.x -= horizontal_speed * visual_delta * 1.9
			if enemy_type in [EnemyType.JEEP, EnemyType.TANK, EnemyType.BOSS]:
				_terrain_align_timer -= visual_delta
				if _terrain_align_timer <= 0.0:
					_terrain_align_timer = 0.09
					var terrain_normal := _terrain_normal_at(global_position.x, global_position.z)
					_target_ground_pitch = atan2(terrain_normal.z, terrain_normal.y)
					_target_ground_roll = -atan2(terrain_normal.x, terrain_normal.y)
				rotation.x = lerp_angle(rotation.x, _target_ground_pitch, 1.0 - exp(-3.2 * visual_delta))
				rotation.z = lerp_angle(rotation.z, _target_ground_roll, 1.0 - exp(-3.2 * visual_delta))
				if is_instance_valid(_turret_node) and update_visuals:
					var local_aim := global_transform.basis.inverse() * dir_to_bunker
					var turret_yaw := atan2(-local_aim.x, -local_aim.z)
					_turret_node.rotation.y = rotate_toward(_turret_node.rotation.y, turret_yaw, 1.15 * visual_delta)

func _update_landing_craft(delta: float) -> void:
	# Curved sea approach: each landing craft follows a different lateral arc and speed.
	if _landing_state == 0:
		var curve_target_x := sin(_anim_time * 0.62 + _landing_curve_phase) * 5.5 * _landing_curve_side
		var approach_speed := move_speed * (0.78 + 0.16 * sin(_anim_time * 0.9 + _landing_curve_phase))
		global_position.z = move_toward(global_position.z, 43.0, approach_speed * delta)
		global_position.x = move_toward(global_position.x, curve_target_x, move_speed * 0.34 * delta)
		if global_position.z <= 43.2:
			_landing_state = 1
			_landing_state_timer = 2.0
			if is_instance_valid(_landing_ramp):
				var ramp_tween := create_tween()
				ramp_tween.tween_property(_landing_ramp, "rotation:x", 0.0, 1.8).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	elif _landing_state == 1:
		_landing_state_timer -= delta
		if _landing_state_timer <= 0.0 and not _landing_deployed:
			_landing_deployed = true
			# Deploy safely beyond the 9.25 m hull half-length, toward the beach/bunker (-Z).
			var beach_pos := global_position + Vector3(0.0, 0.0, -12.5)
			landing_deploy_requested.emit(beach_pos, 5, 1, self)
			_landing_state = 2
			_landing_state_timer = 2.5
	elif _landing_state == 2:
		_landing_state_timer = maxf(0.0, _landing_state_timer - delta)

	global_position.y = _landing_water_height + sin(_anim_time * 2.4) * 0.22
	rotation.y = lerp_angle(rotation.y, 0.0, clampf(delta * 2.0, 0.0, 1.0))
	if is_instance_valid(_landing_gun):
		var desired_yaw := atan2(global_position.x, maxf(1.0, global_position.z))
		_landing_gun.rotation.y = lerp_angle(_landing_gun.rotation.y, desired_yaw, clampf(delta * 1.8, 0.0, 1.0))

func _update_helicopter_audio(delta: float, dir_to_bunker: Vector3) -> void:
	if not is_instance_valid(_heli_rotor_audio) or not _heli_rotor_audio.playing:
		return
	var radial_speed := velocity.dot(dir_to_bunker)
	var doppler := clampf(radial_speed / 25.0, -1.0, 1.0) * 0.06
	var maneuver_pitch := clampf(_heli_smooth_accel.length() / 24.0, 0.0, 1.0) * 0.025
	var target_pitch := clampf(_heli_base_pitch + doppler + maneuver_pitch, 0.88, 1.09)
	_heli_rotor_audio.pitch_scale = lerpf(_heli_rotor_audio.pitch_scale, target_pitch, 1.0 - exp(-2.8 * delta))
	var active_count := maxi(1, get_active_helicopter_count())
	var target_db := linear_to_db(1.0 / sqrt(float(active_count))) - 1.0
	_heli_rotor_audio.volume_db = lerpf(_heli_rotor_audio.volume_db, target_db, 1.0 - exp(-2.0 * delta))

func _update_helicopter(delta: float, _flat_dist: float, _dir_to_bunker: Vector3) -> void:
	# A four-phase controller: tangent approach, constant-radius orbit, attack hold, breakaway.
	if _has_attack_token and _heli_flight_phase == HelicopterFlightPhase.ORBIT_CRUISE:
		_begin_helicopter_attack_hold()
	elif not _has_attack_token and _heli_flight_phase == HelicopterFlightPhase.ATTACK_HOLD:
		_begin_helicopter_breakaway()

	var horizontal_pos := Vector3(global_position.x, 0.0, global_position.z)
	var radial := horizontal_pos
	var radius := radial.length()
	var radial_out := radial.normalized() if radius > 0.01 else Vector3.RIGHT
	var desired_horizontal := Vector3.ZERO
	var target_horizontal := horizontal_pos
	var orbit_speed := _heli_cruise_speed

	match _heli_flight_phase:
		HelicopterFlightPhase.APPROACH:
			var entry_point := Vector3(cos(_heli_entry_angle), 0.0, sin(_heli_entry_angle)) * _heli_orbit_radius
			target_horizontal = entry_point
			var approach_vector := entry_point - horizontal_pos
			desired_horizontal = approach_vector.normalized() * orbit_speed if approach_vector.length() > 0.01 else Vector3.ZERO
			if approach_vector.length() <= 1.8:
				_heli_flight_phase = HelicopterFlightPhase.ORBIT_CRUISE
				_heli_orbit_angle = atan2(global_position.z, global_position.x)
				var entry_tangent := Vector3(-sin(_heli_orbit_angle), 0.0, cos(_heli_orbit_angle)) * _heli_orbit_dir
				desired_horizontal = entry_tangent * orbit_speed
		HelicopterFlightPhase.ORBIT_CRUISE, HelicopterFlightPhase.BREAKAWAY:
			_heli_orbit_angle += _heli_orbit_dir * (orbit_speed / maxf(_heli_orbit_radius, 1.0)) * delta
			var look_ahead_angle := _heli_orbit_angle + _heli_orbit_dir * 0.085
			target_horizontal = Vector3(cos(look_ahead_angle), 0.0, sin(look_ahead_angle)) * _heli_orbit_radius
			var orbit_vector := target_horizontal - horizontal_pos
			var radial_error := _heli_orbit_radius - radius
			desired_horizontal = orbit_vector.normalized() * orbit_speed + radial_out * clampf(radial_error * 0.9, -4.0, 4.0)
			if _heli_flight_phase == HelicopterFlightPhase.BREAKAWAY:
				_heli_phase_timer -= delta
				if _heli_phase_timer <= 0.0:
					_heli_flight_phase = HelicopterFlightPhase.ORBIT_CRUISE
		HelicopterFlightPhase.ATTACK_HOLD:
			if _heli_attack_brake_timer > 0.0:
				_heli_attack_brake_timer = maxf(0.0, _heli_attack_brake_timer - delta)
				desired_horizontal = Vector3.ZERO
				if _heli_attack_brake_timer <= 0.0:
					_heli_attack_anchor = Vector3(global_position.x, 0.0, global_position.z)
			else:
				_heli_attack_burst_timer -= delta
				if _heli_attack_burst_timer <= 0.0:
					_begin_helicopter_breakaway()
				var hold_point := Vector3(_heli_attack_anchor.x, 0.0, _heli_attack_anchor.z)
				var hold_vector := hold_point - horizontal_pos
				desired_horizontal = hold_vector * 1.65
				if desired_horizontal.length() > 3.0:
					desired_horizontal = desired_horizontal.normalized() * 3.0
				if hold_vector.length() < 0.65:
					desired_horizontal = Vector3.ZERO

	# Lightweight 3D separation: only the small helicopter registry is visited.
	var separation_horizontal := Vector3.ZERO
	var separation_vertical := 0.0
	for heli_ref in _active_helis:
		var other_obj: Object = heli_ref.get_ref()
		if not is_instance_valid(other_obj) or other_obj == self or not (other_obj is Node3D):
			continue
		var other := other_obj as Node3D
		if bool(other.get("_heli_crashing")) or bool(other.get("_is_dead")):
			continue
		var diff := global_position - other.global_position
		var horizontal_diff := Vector2(diff.x, diff.z)
		var horiz_dist := horizontal_diff.length()
		var vert_dist := absf(diff.y)
		if horiz_dist < 18.0 and vert_dist < 7.0:
			var horiz_dir := Vector3(diff.x, 0.0, diff.z).normalized()
			if horiz_dir.length_squared() < 0.001:
				horiz_dir = Vector3.RIGHT if get_instance_id() > other.get_instance_id() else Vector3.LEFT
			var urgency := 1.0 - clampf(horiz_dist / 18.0, 0.0, 1.0)
			separation_horizontal += horiz_dir * (7.5 * urgency)
			separation_vertical += 1.8 if get_instance_id() > other.get_instance_id() else -1.2
		if horiz_dist < 13.0 and vert_dist < 4.5:
			var push_dir := Vector3(diff.x, 0.0, diff.z).normalized()
			if push_dir.length_squared() < 0.001:
				push_dir = Vector3.RIGHT if get_instance_id() > other.get_instance_id() else Vector3.LEFT
			var required_push := 13.5 - horiz_dist
			separation_horizontal += push_dir * minf(required_push * 2.4, 9.0)
			separation_vertical += 1.8 if get_instance_id() > other.get_instance_id() else -1.2
	var previous_velocity := velocity
	var desired_velocity := Vector3(desired_horizontal.x, 0.0, desired_horizontal.z)
	desired_velocity += separation_horizontal
	_heli_separation_velocity = _heli_separation_velocity.lerp(separation_horizontal, 1.0 - exp(-5.0 * delta))
	velocity = velocity.lerp(desired_velocity, 1.0 - exp(-2.8 * delta))
	global_position.x += velocity.x * delta
	global_position.z += velocity.z * delta
	var actual_accel := (velocity - previous_velocity) / maxf(delta, 0.0001)
	_heli_smooth_accel = _heli_smooth_accel.lerp(actual_accel, 1.0 - exp(-5.0 * delta))

	# Hard exclusion radius: never let inertia carry the aircraft inside 24 metres.
	var post_radius := Vector2(global_position.x, global_position.z).length()
	if post_radius < 24.0:
		var safe_outward := Vector3(global_position.x, 0.0, global_position.z).normalized()
		if safe_outward.length_squared() < 0.001:
			safe_outward = radial_out
		global_position.x = safe_outward.x * 24.0
		global_position.z = safe_outward.z * 24.0
		var inward_speed := velocity.dot(-safe_outward)
		if inward_speed > 0.0:
			velocity += safe_outward * inward_speed

	# Dynamic three-tier flight envelope. Orbit sectors undulate; gunruns dive; breakaways climb.
	var ground_y := _terrain_height_at(global_position.x, global_position.z)
	var orbit_wave := sin(_heli_orbit_angle * 2.0) * 3.5
	_heli_target_altitude = _heli_altitude + orbit_wave
	if _heli_flight_phase == HelicopterFlightPhase.ATTACK_HOLD:
		if _heli_attack_pattern == 0:
			_heli_target_altitude = maxf(24.0, _heli_altitude - 7.5)
		else:
			_heli_target_altitude = _heli_altitude + 1.5
	elif _heli_flight_phase == HelicopterFlightPhase.BREAKAWAY:
		_heli_target_altitude = minf(62.0, _heli_altitude + 10.0)
	elif _heli_flight_phase == HelicopterFlightPhase.APPROACH:
		_heli_target_altitude = _heli_altitude
	_heli_target_altitude = clampf(_heli_target_altitude, 24.0, 62.0)
	var separation_target_y := clampf(global_position.y + separation_vertical * delta, ground_y + 24.0, ground_y + 66.0)
	var target_y := ground_y + _heli_target_altitude
	target_y = lerpf(target_y, separation_target_y, 0.25)
	var vertical_accel := (target_y - global_position.y) * 2.4 - _heli_vertical_velocity * 2.0
	_heli_vertical_velocity = clampf(_heli_vertical_velocity + vertical_accel * delta, -5.0, 5.0)
	global_position.y += _heli_vertical_velocity * delta
	if global_position.y < ground_y + 24.0:
		global_position.y = ground_y + 24.0
		_heli_vertical_velocity = maxf(0.0, _heli_vertical_velocity)

	# Last-resort geometric correction for a sudden close crossing.
	for heli_ref in _active_helis:
		var other_obj: Object = heli_ref.get_ref()
		if not is_instance_valid(other_obj) or other_obj == self or not (other_obj is Node3D):
			continue
		var other := other_obj as Node3D
		if bool(other.get("_heli_crashing")) or bool(other.get("_is_dead")):
			continue
		var diff := global_position - other.global_position
		var horiz_delta := Vector2(diff.x, diff.z)
		var horiz_dist := horiz_delta.length()
		var vert_dist := absf(diff.y)
		if horiz_dist < 13.0 and vert_dist < 4.5:
			var push_dir := Vector3(diff.x, 0.0, diff.z).normalized()
			if push_dir.length_squared() < 0.001:
				push_dir = Vector3.RIGHT if get_instance_id() > other.get_instance_id() else Vector3.LEFT
			var correction := (13.5 - horiz_dist) * 0.55
			global_position.x += push_dir.x * correction
			global_position.z += push_dir.z * correction
			var vertical_sign := 1.0 if get_instance_id() > other.get_instance_id() else -1.0
			global_position.y = maxf(ground_y + 24.0, other.global_position.y + vertical_sign * 5.0)
	velocity.y = _heli_vertical_velocity

	var speed := Vector2(velocity.x, velocity.z).length()
	var desired_yaw := rotation.y
	if _heli_flight_phase == HelicopterFlightPhase.ATTACK_HOLD:
		var to_bunker := Vector3(-global_position.x, 0.0, -global_position.z).normalized()
		desired_yaw = atan2(-to_bunker.x, -to_bunker.z)
	elif speed > 0.5:
		desired_yaw = atan2(-velocity.x, -velocity.z)

	var previous_yaw := rotation.y
	rotation.x = 0.0
	rotation.z = 0.0
	rotation.y = rotate_toward(rotation.y, desired_yaw, deg_to_rad(55.0) * delta)
	var yaw_rate := wrapf(rotation.y - previous_yaw, -PI, PI) / maxf(delta, 0.0001)

	if is_instance_valid(_visual_root):
		var pitch_target := deg_to_rad(-10.0)
		var bank_target := -_heli_orbit_dir * deg_to_rad(20.0)
		match _heli_flight_phase:
			HelicopterFlightPhase.APPROACH:
				pitch_target = deg_to_rad(-12.0)
				bank_target = clampf(-yaw_rate * 0.22, deg_to_rad(-10.0), deg_to_rad(10.0))
			HelicopterFlightPhase.ORBIT_CRUISE:
				pitch_target = deg_to_rad(-10.0)
				bank_target = -_heli_orbit_dir * deg_to_rad(20.0)
			HelicopterFlightPhase.ATTACK_HOLD:
				pitch_target = deg_to_rad(7.0) if _heli_attack_brake_timer > 0.0 else (deg_to_rad(-8.0) if _heli_attack_pattern == 0 else deg_to_rad(1.0))
				bank_target = 0.0
			HelicopterFlightPhase.BREAKAWAY:
				pitch_target = deg_to_rad(10.0)
				bank_target = -_heli_orbit_dir * deg_to_rad(28.0)
		_visual_root.rotation.x = lerp_angle(_visual_root.rotation.x, pitch_target, 1.0 - exp(-3.8 * delta))
		_visual_root.rotation.y = 0.0
		if _heli_flight_phase == HelicopterFlightPhase.BREAKAWAY:
				bank_target = -_heli_orbit_dir * deg_to_rad(28.0)
		_visual_root.rotation.z = lerp_angle(_visual_root.rotation.z, bank_target, 1.0 - exp(-4.2 * delta))

	_heli_previous_velocity = velocity
	if is_instance_valid(_heli_combat):
		_heli_combat.call("update_combat", delta, _heli_flight_phase == HelicopterFlightPhase.ATTACK_HOLD and _heli_attack_brake_timer <= 0.0, Vector3(0.0, 1.2, 0.0))


func _begin_helicopter_attack_hold() -> void:
	_heli_attack_anchor = Vector3(global_position.x, 0.0, global_position.z)
	_heli_attack_brake_timer = 0.9
	var standoff_chance := 0.68 if _variant_name == "gunship" else 0.30
	_heli_attack_pattern = 1 if _heli_altitude_tier >= 1 and randf() < standoff_chance else 0
	_heli_attack_burst_timer = randf_range(5.2, 6.8)
	_heli_flight_phase = HelicopterFlightPhase.ATTACK_HOLD
	if is_instance_valid(_heli_combat):
		_heli_combat.call("begin_attack", _heli_attack_pattern)


func _begin_helicopter_breakaway() -> void:
	if _heli_flight_phase == HelicopterFlightPhase.BREAKAWAY:
		return
	_heli_flight_phase = HelicopterFlightPhase.BREAKAWAY
	_heli_phase_timer = randf_range(5.0, 8.0)
	if is_instance_valid(_heli_combat):
		_heli_combat.call("end_attack")


func _update_helicopter_rotors(delta: float, speed_ratio: float) -> void:
	var spin_ratio := clampf(speed_ratio, 0.0, 1.0)
	if is_instance_valid(_rotor_node):
		if _heli_main_rotor_axis_z:
			_rotor_node.rotate_z(26.0 * delta * spin_ratio)
		else:
			_rotor_node.rotate_y(26.0 * delta * spin_ratio)
	if is_instance_valid(_tail_rotor_node):
		_tail_rotor_node.rotate_x(54.0 * delta * spin_ratio)

func _update_boss_jet(delta: float) -> void:
	# Orbit serang elips berkecepatan tinggi dengan banking miring sinematik!
	var angular_speed := (move_speed / maxf(_jet_pass_radius, 24.0)) * _heli_orbit_dir
	_jet_orbit_angle += angular_speed * delta
	var dyn_radius := _jet_pass_radius + sin(_anim_time * 0.65) * 18.0
	var next_x := cos(_jet_orbit_angle) * dyn_radius
	var next_z := sin(_jet_orbit_angle) * dyn_radius
	var next_y := _terrain_height_at(next_x, next_z) + _jet_altitude + sin(_anim_time * 1.4) * 5.5
	var next_pos := Vector3(next_x, next_y, next_z)
	var vel := next_pos - global_position
	global_position = next_pos
	if vel.length_squared() > 0.001:
		look_at(global_position + vel.normalized() * 10.0, Vector3.UP)
		# Miringkan sayap ke arah dalam belokan (banking!)
		if is_instance_valid(_visual_root):
			_visual_root.rotation.z = lerpf(_visual_root.rotation.z, 0.48 * _heli_orbit_dir, delta * 3.5)

func _fire_at_bunker() -> void:
	var muzzle := global_position + Vector3(0.0, 1.5, 0.0)
	if enemy_type == EnemyType.HELICOPTER:
		var nose_forward := -global_transform.basis.z
		nose_forward.y = 0.0
		muzzle = global_position + nose_forward.normalized() * 3.6 + Vector3(0.0, -0.45, 0.0)
	if enemy_type == EnemyType.LANDING_CRAFT:
		muzzle = global_position + Vector3(0.0, 3.6, -1.2)
	var bunker_pos := Vector3(randf_range(-1.8, 1.8), randf_range(0.8, 1.6), randf_range(-1.8, 1.8))
	if (enemy_type == EnemyType.INFANTRY or enemy_type == EnemyType.SCOUT) and _arm_l and _arm_r:
		var arm_tween := create_tween()
		arm_tween.tween_property(_arm_l, "rotation:x", -0.14, 0.06)
		arm_tween.parallel().tween_property(_arm_r, "rotation:x", -0.14, 0.06)
		arm_tween.tween_property(_arm_l, "rotation:x", 0.0, 0.12)
		arm_tween.parallel().tween_property(_arm_r, "rotation:x", 0.0, 0.12)
	VFX.spawn_enemy_muzzle(get_parent(), muzzle, Color(1.0, 0.30, 0.12))
	if is_instance_valid(sfx):
		sfx.play("jet_flyby" if enemy_type == EnemyType.BOSS_JET else "enemy_fire", -14.0, 0.16)
	var tracer_col := Color(1.0, 0.55, 0.12) if is_boss() else Color(1.0, 0.32, 0.18)
	VFX.spawn_tracer(get_parent(), muzzle, bunker_pos, tracer_col)
	attacked_bunker.emit(attack_damage, global_position)
	if enemy_type in [EnemyType.INFANTRY, EnemyType.SCOUT, EnemyType.JEEP, EnemyType.TANK, EnemyType.BOSS]:
		_shots_since_reposition += 1
		if _shots_since_reposition >= _shots_before_reposition:
			_shots_since_reposition = 0
			_shots_before_reposition = randi_range(1, 2)
			_reposition_timer = randf_range(1.0, 2.0)

func take_damage(raw_damage: float, armor_pen: float = 0.5, hit_position: Vector3 = Vector3.ZERO) -> bool:
	if _is_dead:
		return false
	var penetration := clampf(armor_pen, 0.0, 1.0)
	var damage_factor := 1.0
	match armor_tier:
		"light_armor":
			# Rifle/LMG-class penetration deals 38%; AP/ordnance deals 82-95%.
			damage_factor = 0.38 if penetration < 0.8 else lerpf(0.82, 0.95, clampf((penetration - 0.8) / 0.2, 0.0, 1.0))
		"heavy_armor":
			# Small arms deal 20%; heavy AP weapons deal 82-100%.
			damage_factor = 0.20 if penetration < 0.8 else lerpf(0.82, 1.0, clampf((penetration - 0.8) / 0.2, 0.0, 1.0))

	# Siege tanks and armored transports have a tougher frontal plate; side/rear hits remain full-value.
	if armor_tier == "heavy_armor" and _variant_name in ["standard_tank", "heavy_siege", "command_siege", "armored_transport"] and hit_position != Vector3.ZERO:
		var incoming_direction := hit_position - global_position
		incoming_direction.y = 0.0
		incoming_direction = incoming_direction.normalized()
		var vehicle_forward := -global_transform.basis.z
		vehicle_forward.y = 0.0
		vehicle_forward = vehicle_forward.normalized()
		if vehicle_forward.dot(incoming_direction) > 0.45:
			damage_factor *= 0.82 if _variant_name in ["heavy_siege", "command_siege", "armored_transport"] else 0.88

	var final_dmg := raw_damage * damage_factor
	var previous_hp := hp
	hp -= maxf(final_dmg, raw_damage * 0.05)
	if enemy_type == EnemyType.HELICOPTER and hp > 0.0 and _heli_flight_phase != HelicopterFlightPhase.BREAKAWAY:
		if raw_damage >= 32.0 or (previous_hp >= max_hp * 0.60 and hp < max_hp * 0.60):
			_begin_helicopter_breakaway()

	_hp_bar_fill.visible = true
	var ratio := clampf(hp / max_hp, 0.02, 1.0)
	_hp_bar_fill.scale.x = ratio

	_flash_hit_overlay()
	if hp <= 0.0:
		_die()
		return true
	return false

func _flash_hit_overlay() -> void:
	if _hit_overlay_material == null:
		return
	if _hit_flash_tween != null and _hit_flash_tween.is_running():
		_hit_flash_tween.kill()
	_hit_overlay_material.albedo_color.a = 0.72
	_hit_flash_tween = create_tween()
	_hit_flash_tween.tween_property(_hit_overlay_material, "albedo_color:a", 0.0, 0.075)

func _apply_overlay_recursive(node: Node, overlay: Material) -> void:
	if node is MeshInstance3D:
		(node as MeshInstance3D).material_overlay = overlay
	for child in node.get_children():
		_apply_overlay_recursive(child, overlay)

func _die() -> void:
	if enemy_type == EnemyType.HELICOPTER:
		_begin_helicopter_crash()
		return
	_is_dead = true
	unregister_active_enemy(self)
	if _hit_flash_tween != null and _hit_flash_tween.is_running():
		_hit_flash_tween.kill()
	collision_layer = 0
	collision_mask = 0
	var collider := get_node_or_null("CollisionShape3D") as CollisionShape3D
	if collider:
		# collision_layer is already zero synchronously; defer shape mutation to a safe physics boundary.
		collider.set_deferred("disabled", true)
	died.emit(self, reward_coins, score_value)
	if enemy_type == EnemyType.INFANTRY or enemy_type == EnemyType.SCOUT:
		queue_free()
		return
	var exp_radius := 11.0 if is_boss() else (9.0 if enemy_type == EnemyType.LANDING_CRAFT else 6.5)
	VFX.spawn_explosion(get_parent(), global_position + Vector3(0.0, 1.2, 0.0), exp_radius)
	if enemy_type == EnemyType.BOSS_JET:
		# Jet meledak di udara dengan efek ledakan ganda lalu jatuh terbakar
		VFX.spawn_explosion(get_parent(), global_position + Vector3(3.0, 0.5, -2.0), 8.0)
		queue_free()
		return
	VFX.spawn_burning_wreck(get_parent(), global_position + Vector3(0.0, 1.0, 0.0))
	if _charred_material == null:
		_charred_material = StandardMaterial3D.new()
		_charred_material.albedo_color = Color(0.075, 0.07, 0.06)
		_charred_material.roughness = 0.98
		_charred_material.metallic = 0.15
	_apply_overlay_recursive(_visual_root, _charred_material)
	var wreck_tween := create_tween()
	wreck_tween.tween_interval(3.0)
	wreck_tween.set_parallel(true)
	wreck_tween.tween_property(_visual_root, "position:y", -1.8, 1.2)
	wreck_tween.tween_property(_visual_root, "scale", Vector3.ONE * 0.72, 1.2)
	for mesh_node in _visual_root.find_children("*", "MeshInstance3D", true, false):
		var wreck_mesh := mesh_node as MeshInstance3D
		wreck_tween.parallel().tween_property(wreck_mesh, "transparency", 1.0, 1.2)
	wreck_tween.chain().tween_callback(queue_free)

func _begin_helicopter_crash() -> void:
	if _heli_crashing or _is_dead:
		return
	_is_dead = true
	_heli_crashing = true
	unregister_active_helicopter(self)
	_heli_crash_timer = 0.0
	_heli_crash_fx_timer = 0.0
	_heli_crash_velocity = _heli_previous_velocity if _heli_previous_velocity.length_squared() > 0.1 else velocity
	_heli_crash_velocity.y = minf(_heli_crash_velocity.y, -1.5)
	_heli_crash_spin = Vector3(randf_range(-1.2, 1.2), randf_range(2.2, 4.0), randf_range(-2.8, 2.8))
	_has_attack_token = false
	unregister_active_enemy(self)
	if _hit_flash_tween != null and _hit_flash_tween.is_running():
		_hit_flash_tween.kill()
	collision_layer = 0
	collision_mask = 0
	var collider := get_node_or_null("CollisionShape3D") as CollisionShape3D
	if is_instance_valid(collider):
		collider.set_deferred("disabled", true)
	died.emit(self, reward_coins, score_value)
	if is_instance_valid(_heli_rotor_audio):
		_heli_rotor_audio.pitch_scale = 0.58
		_heli_rotor_audio.volume_db = -8.0
	if is_instance_valid(sfx):
		sfx.call("play", "explosion", -7.0, 0.08)
	VFX.spawn_explosion(get_parent(), global_position + Vector3(0.0, 0.8, 0.0), 3.2)
	VFX.spawn_helicopter_damage_puff(get_parent(), global_position + global_transform.basis.z * 2.15 + Vector3(0.0, 0.6, 0.0), true)

func _update_helicopter_crash(delta: float) -> void:
	_heli_crash_timer += delta
	_heli_crash_velocity.y -= 9.8 * delta
	_heli_crash_velocity.x = move_toward(_heli_crash_velocity.x, 0.0, 1.2 * delta)
	_heli_crash_velocity.z = move_toward(_heli_crash_velocity.z, 0.0, 1.2 * delta)
	var rotor_spin_ratio := lerpf(1.0, 0.15, clampf(_heli_crash_timer / 1.6, 0.0, 1.0))
	if is_instance_valid(_heli_rotor_audio):
		_heli_rotor_audio.pitch_scale = lerpf(_heli_rotor_audio.pitch_scale, 0.45, 1.0 - exp(-2.4 * delta))
		_heli_rotor_audio.volume_db = lerpf(_heli_rotor_audio.volume_db, -18.0, 1.0 - exp(-1.8 * delta))
	_update_helicopter_rotors(delta, rotor_spin_ratio)
	global_position += _heli_crash_velocity * delta
	rotation.y += _heli_crash_spin.y * delta
	if is_instance_valid(_visual_root):
		_visual_root.rotation.x += _heli_crash_spin.x * delta
		_visual_root.rotation.z += _heli_crash_spin.z * delta
	_heli_crash_fx_timer -= delta
	if _heli_crash_fx_timer <= 0.0:
		_heli_crash_fx_timer = 0.085
		VFX.spawn_helicopter_damage_puff(get_parent(), global_position + global_transform.basis.z * 2.15 + Vector3(0.0, 0.45, 0.0), true)
	var surface_y := _terrain_height_at(global_position.x, global_position.z)
	if is_instance_valid(terrain) and bool(terrain.get("_has_ocean")) and global_position.z > 44.0:
		surface_y = float(terrain.get("_water_level"))
	if global_position.y <= surface_y + 1.25 or _heli_crash_timer >= 1.6:
		_finish_helicopter_crash(surface_y)

func _finish_helicopter_crash(surface_y: float) -> void:
	_heli_crashing = false
	_stop_helicopter_rotor_audio()
	global_position.y = maxf(global_position.y, surface_y + 0.25)
	var impact_pos := global_position
	if is_instance_valid(sfx):
		sfx.call("play", "explosion", -2.5, 0.12)
	VFX.spawn_helicopter_crash(get_parent(), impact_pos, 10.5)
	var cleanup := create_tween()
	cleanup.tween_interval(4.2)
	cleanup.tween_callback(queue_free)

func get_radar_color() -> Color:
	match enemy_type:
		EnemyType.INFANTRY:
			return Color(1.0, 0.22, 0.22)
		EnemyType.JEEP:
			return Color(1.0, 0.58, 0.18)
		EnemyType.TANK:
			return Color(1.0, 0.85, 0.15)
		EnemyType.HELICOPTER:
			return Color(0.25, 0.88, 1.0)
		EnemyType.SCOUT:
			return Color(0.95, 0.35, 0.55)
		EnemyType.BOSS:
			return Color(1.0, 0.12, 0.08)
		EnemyType.BOSS_JET:
			return Color(1.0, 0.28, 0.95)
	return Color.RED
