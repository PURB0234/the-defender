extends CharacterBody3D

# Enemy roster: Infantry, M4 Sherman, Helicopter, Scout, Boss Attack Jet, and legacy LCVP target.
# Boss Attack Jet remains the only boss enemy and is scheduled on waves 10, 20, ...

const VFX = preload("res://scripts/vfx.gd")
const AssetLoader = preload("res://scripts/asset_loader.gd")
const EnemyMeshes = preload("res://scripts/enemies/enemy_meshes.gd")
const HelicopterFlightLanes = preload("res://scripts/enemies/helicopter/helicopter_flight_lanes.gd")

static var _variant_marker_small_mesh: SphereMesh
static var _variant_marker_large_mesh: SphereMesh
static var _variant_marker_materials: Dictionary = {}
static var _active_enemy_refs: Array[WeakRef] = []
static var _hp_bar_mesh_normal: BoxMesh
static var _hp_bar_mesh_boss: BoxMesh
static var _hp_bar_material: StandardMaterial3D
static var _charred_material: StandardMaterial3D

static func get_active_enemies() -> Array[Node3D]:
	var result: Array[Node3D] = []
	for i in range(_active_enemy_refs.size() - 1, -1, -1):
		var enemy_obj: Object = _active_enemy_refs[i].get_ref()
		if not is_instance_valid(enemy_obj) or not (enemy_obj is Node3D):
			_active_enemy_refs.remove_at(i)
		else:
			result.append(enemy_obj as Node3D)
	return result

static func register_external_active_enemy(enemy: Node3D) -> void:
	if not is_instance_valid(enemy):
		return
	for enemy_ref in _active_enemy_refs:
		var current: Object = enemy_ref.get_ref()
		if current == enemy:
			return
	_active_enemy_refs.append(weakref(enemy))

static func unregister_active_enemy(enemy: Node) -> void:
	for i in range(_active_enemy_refs.size() - 1, -1, -1):
		var enemy_obj: Object = _active_enemy_refs[i].get_ref()
		if enemy_obj == null or enemy_obj == enemy:
			_active_enemy_refs.remove_at(i)

static func clear_active_enemy_registry() -> void:
	_active_enemy_refs.clear()
	HelicopterFlightLanes.cleanup_all_lanes()

enum EnemyType { INFANTRY = 0, SHERMAN = 1, HELICOPTER = 3, SCOUT = 4, BOSS_JET = 6, LANDING_CRAFT = 7 }
enum CarrierState { NONE, EMBARKED, DISEMBARKING }

signal died(enemy: Node3D, reward_coins: int, score_value: int)
signal attacked_bunker(damage: float, source_pos: Vector3)
signal landing_deploy_requested(beach_position: Vector3, infantry_count: int, scout_count: int, landing_craft: PhysicsBody3D)

var sfx: Node = null
var terrain: Node3D = null
var bunker_position: Vector3 = Vector3.ZERO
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
var _jet_orbit_dir: float = 1.0
var _landing_curve_phase: float = 0.0
var _landing_curve_side: float = 1.0
var _jet_orbit_angle: float = 0.0
var _jet_pass_radius: float = 52.0
var _jet_altitude: float = 28.0

var _visual_root: Node3D
var _turret_node: Node3D
var _exhaust_left: Node3D = null
var _exhaust_right: Node3D = null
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
var _wave_ticket_resolved: bool = false
var carrier_state: CarrierState = CarrierState.NONE
var _carrier: Node3D
var _carrier_slot: Node3D
var _carrier_ramp_start: Vector3 = Vector3.ZERO
var _carrier_exit: Vector3 = Vector3.ZERO
var _carrier_walk_speed: float = 4.6
var _carrier_disembark_segment: int = 0
var _carrier_foot_offset: float = 0.06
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

# --- M4 SHERMAN MODULE DAMAGE STATE (WoT) ---
var _tracks_disabled_timer: float = 0.0
var _engine_damaged: bool = false
var _engine_smoke_timer: float = 0.0
var _ammo_rack_detonated: bool = false
var _turret_tossed: bool = false

func set_terrain(surface: Node3D) -> void:
	terrain = surface

func set_embarked(carrier: Node3D, slot: Node3D) -> bool:
	if not is_inside_tree() or not is_instance_valid(carrier) or not is_instance_valid(slot):
		return false
	_carrier = carrier
	_carrier_slot = slot
	carrier_state = CarrierState.EMBARKED
	velocity = Vector3.ZERO
	_ground_move_intent = Vector3.ZERO
	_ground_move_speed = 0.0
	global_position = slot.global_position + Vector3.UP * _carrier_foot_offset
	rotation.y = carrier.global_rotation.y
	return true

func begin_disembark(ramp_start_pos: Vector3, exit_world_pos: Vector3) -> void:
	if _is_dead or carrier_state != CarrierState.EMBARKED:
		return
	_carrier_ramp_start = ramp_start_pos
	_carrier_exit = exit_world_pos
	_carrier_disembark_segment = 0
	carrier_state = CarrierState.DISEMBARKING
	_carrier_slot = null
	velocity = Vector3.ZERO
	call_deferred("_detach_from_carrier_for_disembark")

func _detach_from_carrier_for_disembark() -> void:
	if carrier_state != CarrierState.DISEMBARKING or not is_instance_valid(_carrier):
		return
	var destination := _carrier.get_parent()
	if is_instance_valid(destination) and get_parent() != destination:
		reparent(destination, true)

func resolve_embarked_casualty() -> void:
	if _is_dead or carrier_state == CarrierState.NONE:
		return
	carrier_state = CarrierState.NONE
	_carrier = null
	_carrier_slot = null
	_die()

func _update_carrier_motion(delta: float) -> void:
	if carrier_state == CarrierState.EMBARKED:
		if is_instance_valid(_carrier) and is_instance_valid(_carrier_slot):
			global_position = _carrier_slot.global_position + Vector3.UP * _carrier_foot_offset
			rotation.y = _carrier.global_rotation.y
		return
	if carrier_state != CarrierState.DISEMBARKING:
		return
	var target := _carrier_ramp_start if _carrier_disembark_segment == 0 else _carrier_exit
	var offset := target - global_position
	var step := _carrier_walk_speed * delta
	if offset.length() > step:
		global_position += offset.normalized() * step
	else:
		global_position = target
	var terrain_y := _terrain_height_at(global_position.x, global_position.z)
	global_position.y = maxf(global_position.y, terrain_y + _carrier_foot_offset)
	if global_position.distance_to(target) <= 0.20:
		if _carrier_disembark_segment == 0:
			_carrier_disembark_segment = 1
		else:
			carrier_state = CarrierState.NONE
			_carrier = null
			_carrier_slot = null
			global_position.y = maxf(_carrier_exit.y, terrain_y + _carrier_foot_offset)
			_ground_move_intent = Vector3.ZERO
			_ground_move_speed = 0.0
			var to_bunker := bunker_position - global_position
			to_bunker.y = 0.0
			if to_bunker.length_squared() > 0.001:
				rotation.y = atan2(-to_bunker.x, -to_bunker.z)

func set_bunker_position(world_position: Vector3) -> void:
	bunker_position = world_position

func is_vehicle() -> bool:
	return enemy_type in [EnemyType.SHERMAN, EnemyType.BOSS_JET, EnemyType.LANDING_CRAFT]

func is_boss() -> bool:
	return enemy_type == EnemyType.BOSS_JET

func get_display_name() -> String:
	match enemy_type:
		EnemyType.INFANTRY: return "INFANTRY"
		EnemyType.SCOUT: return "RECON SCOUT"
		EnemyType.SHERMAN: return "M4 SHERMAN"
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
	_wave_ticket_resolved = false
	_is_dead = false
	_exhaust_left = null
	_exhaust_right = null
	_tracks_disabled_timer = 0.0
	_engine_damaged = false
	_engine_smoke_timer = 0.0
	_ammo_rack_detonated = false
	_turret_tossed = false
	carrier_state = CarrierState.NONE
	_carrier = null
	_carrier_slot = null
	enemy_type = e_type
	collision_layer = 2
	collision_mask = 0
	add_to_group("enemies")
	register_external_active_enemy(self)
	velocity = Vector3.ZERO
	_ai_timer = randf_range(0.0, 0.25)
	_ground_move_intent = Vector3.ZERO
	_ground_move_speed = 0.0
	_terrain_align_timer = randf_range(0.0, 0.08)
	_terrain_sample_timer = randf_range(0.0, 0.045)
	_cached_ground_height = spawn_pos.y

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
		EnemyType.SHERMAN:
			max_hp = 520.0
			armor = 0.82
			armor_tier = "heavy_armor"
			_variant_name = "m4_sherman"
			_variant_color = Color(0.72, 0.70, 0.48)
			_tactic_side = -1.0 if randf() < 0.5 else 1.0
			move_speed = 4.2
			stop_distance = randf_range(30.0, 38.0)
			attack_damage = 13.0
			attack_interval = 3.0
			reward_coins = 280
			score_value = 560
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
			_jet_orbit_dir = -1.0 if randf() < 0.5 else 1.0
			_jet_altitude = 27.0
			_jet_orbit_angle = atan2(spawn_pos.z - bunker_position.z, spawn_pos.x - bunker_position.x)
			_jet_pass_radius = 48.0

	# Semua kendaraan tempur memiliki 5x HP dasar; infanteri/scout tetap normal.
	if enemy_type in [EnemyType.SHERMAN, EnemyType.LANDING_CRAFT, EnemyType.BOSS_JET]:
		max_hp *= 5.0
	hp = max_hp
	_attack_timer = randf_range(1.2, attack_interval)
	_tactic_timer = randf_range(1.2, 3.2)
	_shots_before_reposition = randi_range(1, 2)
	_shots_since_reposition = 0
	global_position = spawn_pos
	if enemy_type == EnemyType.BOSS_JET:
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

func _build_mesh_and_collider() -> void:
	_visual_root = Node3D.new()
	_visual_root.name = "VisualRoot"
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
		EnemyType.SHERMAN:
			var box := BoxShape3D.new()
			box.size = Vector3(4.4, 4.3, 6.6)
			col.shape = box
			col.position = Vector3(0.0, 2.05, 0.0)
			if not AssetLoader.try_add_model(_visual_root, "vehicles", "Tank_M4_Sherman", 1.0):
				push_warning("[Sherman] Tank_M4_Sherman.glb failed to load; using procedural tank fallback.")
				var parts := EnemyMeshes.build_tank(_visual_root, false)
				_turret_node = parts.get("turret") as Node3D
			else:
				for turret_name in ["Turret_Pivot", "TurretPivot", "Turret", "turret", "MainTurret"]:
					_turret_node = _visual_root.find_child(turret_name, true, false) as Node3D
					if is_instance_valid(_turret_node):
						break
				_exhaust_left = _visual_root.find_child("Engine_Exhaust_L", true, false) as Node3D
				_exhaust_right = _visual_root.find_child("Engine_Exhaust_R", true, false) as Node3D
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
		EnemyType.SHERMAN:
			_variant_marker.position = Vector3(0.0, 3.1, 0.0)
		EnemyType.LANDING_CRAFT:
			_variant_marker.position = Vector3(0.0, 2.25, 0.0)
	_visual_root.add_child(_variant_marker)


func set_attack_token(allowed: bool) -> void:
	if _is_dead:
		return
	_has_attack_token = allowed


func _build_hp_bar() -> void:
	var bar_y := 2.75
	if enemy_type == EnemyType.BOSS_JET:
		bar_y = 3.6
	elif enemy_type == EnemyType.SHERMAN:
		bar_y = 4.6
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
	if _is_dead:
		return
	_anim_time += delta
	if _tracks_disabled_timer > 0.0:
		_tracks_disabled_timer = maxf(0.0, _tracks_disabled_timer - delta)
	if carrier_state != CarrierState.NONE:
		_update_carrier_motion(delta)
		if carrier_state != CarrierState.NONE:
			return
	var far_visual_lod := Vector2(global_position.x - bunker_position.x, global_position.z - bunker_position.z).length_squared() > 3600.0
	var visual_lod_tick := not far_visual_lod or Engine.get_physics_frames() % 3 == 0
	if _visual_root != null and visual_lod_tick:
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

	# Asap knalpot mesin rusak pada M4 Sherman (Engine_Exhaust_L & Engine_Exhaust_R)
	if enemy_type == EnemyType.SHERMAN and _engine_damaged and is_instance_valid(get_parent()):
		_engine_smoke_timer -= delta
		if _engine_smoke_timer <= 0.0:
			_engine_smoke_timer = 0.18
			if is_instance_valid(_exhaust_left):
				VFX.spawn_smoke_puff(get_parent(), _exhaust_left.global_position)
			if is_instance_valid(_exhaust_right):
				VFX.spawn_smoke_puff(get_parent(), _exhaust_right.global_position)
			if not is_instance_valid(_exhaust_left) and not is_instance_valid(_exhaust_right):
				var rear_pos: Vector3 = global_position + global_transform.basis.z * 2.8 + Vector3(0.0, 1.4, 0.0)
				VFX.spawn_smoke_puff(get_parent(), rear_pos)

	if enemy_type != EnemyType.INFANTRY and enemy_type != EnemyType.SCOUT and hp < max_hp * 0.45:
		# Asap kendaraan darat dipertahankan pada ambang lama.
		_damage_fx_timer -= delta
		if _damage_fx_timer <= 0.0:
			_damage_fx_timer = 0.28
			VFX.spawn_smoke_puff(get_parent(), global_position + Vector3(0.0, 1.8, 0.0))

	var to_bunker := bunker_position - global_position
	to_bunker.y = 0.0
	var flat_dist := to_bunker.length()
	var dir_to_bunker := to_bunker.normalized() if flat_dist > 0.01 else Vector3.FORWARD

	if enemy_type == EnemyType.LANDING_CRAFT:
		_update_landing_craft(delta)
	elif enemy_type == EnemyType.BOSS_JET:
		_update_boss_jet(delta)
	else:
		_update_ground_unit(delta, flat_dist, dir_to_bunker)

	if _hp_bar_fill.visible and flat_dist > 0.5 and (flat_dist <= 60.0 or Engine.get_physics_frames() % 3 == 0):
		_hp_bar_fill.look_at(Vector3(bunker_position.x, _hp_bar_fill.global_position.y, bunker_position.z), Vector3.UP)

	var attack_range := stop_distance + (38.0 if enemy_type == EnemyType.BOSS_JET else 18.0)
	var attack_phase_ready := _has_attack_token
	if enemy_type == EnemyType.LANDING_CRAFT:
		attack_phase_ready = attack_phase_ready and _landing_state >= 2
	if attack_phase_ready and flat_dist <= attack_range:
		_attack_timer -= delta
		if _attack_timer <= 0.0:
			_attack_timer = attack_interval
			_fire_at_bunker()

func _update_ground_unit(delta: float, flat_dist: float, dir_to_bunker: Vector3) -> void:
	var tracks_broken: bool = enemy_type == EnemyType.SHERMAN and _tracks_disabled_timer > 0.0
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
		var should_move: bool = (not tracks_broken) and (flat_dist > stop_distance or not _has_attack_token or _reposition_timer > 0.0)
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
			var engine_factor: float = 0.50 if (enemy_type == EnemyType.SHERMAN and _engine_damaged) else 1.0
			_ground_move_speed = move_speed * engine_factor * (0.42 if _reposition_timer > 0.0 and not is_infantry else (0.78 if _reposition_timer > 0.0 else 1.0))

	var is_infantry_unit := enemy_type == EnemyType.INFANTRY or enemy_type == EnemyType.SCOUT
	var min_standoff := 7.5 if is_infantry_unit else 23.0
	var movement_intent: Vector3 = Vector3.ZERO if tracks_broken else _ground_move_intent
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
	var desired_velocity: Vector3 = Vector3.ZERO if tracks_broken else movement_intent * _ground_move_speed
	var acceleration: float = 8.5 if tracks_broken else (5.5 if is_infantry_unit else 1.25)
	velocity = velocity.lerp(desired_velocity, 1.0 - exp(-acceleration * delta))
	global_position += velocity * delta
	# Resolve only the tiny residual inertia at the perimeter; remove inward momentum.
	var post_move_offset := Vector3(global_position.x - bunker_position.x, 0.0, global_position.z - bunker_position.z)
	var post_move_radius := Vector2(post_move_offset.x, post_move_offset.z).length()
	if post_move_radius < min_standoff:
		var outward := post_move_offset.normalized()
		if outward.length_squared() < 0.001:
			outward = -dir_to_bunker
		global_position.x = bunker_position.x + outward.x * min_standoff
		global_position.z = bunker_position.z + outward.z * min_standoff
		var inward_speed := velocity.dot(-outward)
		if inward_speed > 0.0:
			velocity += outward * inward_speed
	_terrain_sample_timer -= delta
	if _terrain_sample_timer <= 0.0:
		_terrain_sample_timer = 0.045
		_cached_ground_height = _terrain_height_at(global_position.x, global_position.z)
	global_position.y = _cached_ground_height + (0.05 if is_infantry_unit else 0.0)

	var horizontal_speed := Vector2(velocity.x, velocity.z).length()
	if not tracks_broken:
		if horizontal_speed > 0.65:
			var travel_dir := Vector3(velocity.x, 0.0, velocity.z).normalized()
			var travel_yaw := atan2(-travel_dir.x, -travel_dir.z)
			var turn_rate := 6.0 if is_infantry_unit else 0.85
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
			if enemy_type == EnemyType.SHERMAN:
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
			var assault_direction := Vector3(bunker_position.x - global_position.x, 0.0, bunker_position.z - global_position.z).normalized()
			var beach_pos := global_position + assault_direction * 12.5
			landing_deploy_requested.emit(beach_pos, 5, 1, self)
			_landing_state = 2
			_landing_state_timer = 2.5
	elif _landing_state == 2:
		_landing_state_timer = maxf(0.0, _landing_state_timer - delta)

	global_position.y = _landing_water_height + sin(_anim_time * 2.4) * 0.22
	rotation.y = lerp_angle(rotation.y, 0.0, clampf(delta * 2.0, 0.0, 1.0))
	if is_instance_valid(_landing_gun):
		var to_bunker := Vector3(bunker_position.x - global_position.x, 0.0, bunker_position.z - global_position.z)
		var desired_yaw := atan2(-to_bunker.x, -to_bunker.z)
		_landing_gun.rotation.y = lerp_angle(_landing_gun.rotation.y, desired_yaw, clampf(delta * 1.8, 0.0, 1.0))

func _update_boss_jet(delta: float) -> void:
	# Orbit serang elips berkecepatan tinggi dengan banking miring sinematik!
	var angular_speed := (move_speed / maxf(_jet_pass_radius, 24.0)) * _jet_orbit_dir
	_jet_orbit_angle += angular_speed * delta
	var dyn_radius := _jet_pass_radius + sin(_anim_time * 0.65) * 18.0
	var next_x := bunker_position.x + cos(_jet_orbit_angle) * dyn_radius
	var next_z := bunker_position.z + sin(_jet_orbit_angle) * dyn_radius
	var next_y := _terrain_height_at(next_x, next_z) + _jet_altitude + sin(_anim_time * 1.4) * 5.5
	var next_pos := Vector3(next_x, next_y, next_z)
	var vel := next_pos - global_position
	global_position = next_pos
	if vel.length_squared() > 0.001:
		look_at(global_position + vel.normalized() * 10.0, Vector3.UP)
		# Miringkan sayap ke arah dalam belokan (banking!)
		if is_instance_valid(_visual_root):
			_visual_root.rotation.z = lerpf(_visual_root.rotation.z, 0.48 * _jet_orbit_dir, delta * 3.5)

func _fire_at_bunker() -> void:
	var muzzle := global_position + Vector3(0.0, 1.5, 0.0)
	if enemy_type == EnemyType.LANDING_CRAFT:
		muzzle = global_position + Vector3(0.0, 3.6, -1.2)
	var bunker_pos := bunker_position + Vector3(randf_range(-1.8, 1.8), randf_range(-1.05, -0.25), randf_range(-1.8, 1.8))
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
	if enemy_type in [EnemyType.INFANTRY, EnemyType.SCOUT, EnemyType.SHERMAN]:
		_shots_since_reposition += 1
		if _shots_since_reposition >= _shots_before_reposition:
			_shots_since_reposition = 0
			_shots_before_reposition = randi_range(1, 2)
			_reposition_timer = randf_range(1.0, 2.0)

# Dipanggil khusus oleh balistik WoT (Leopard 120mm / Flak 88) ketika rantai terkena (walau 0 HP damage)
func apply_flak88_track_crit(_hit_position: Vector3 = Vector3.ZERO, duration: float = 5.5) -> void:
	if _is_dead or enemy_type != EnemyType.SHERMAN:
		return
	_tracks_disabled_timer = maxf(_tracks_disabled_timer, duration)
	_ground_move_intent = Vector3.ZERO
	_ground_move_speed = 0.0
	_flash_hit_overlay()

# Dipanggil khusus oleh balistik WoT (Leopard 120mm / Flak 88 155mm BONUS) agar damage penetrasi 1:1 tepat tanpa double-mitigation
func apply_flak88_ballistic_damage(exact_damage: float, _hit_position: Vector3 = Vector3.ZERO, module_crit: String = "", _ammo_id: String = "AP") -> Dictionary:
	if _is_dead:
		return {"killed": false, "ammo_rack_boom": false, "hp_left": 0.0}
	var applied: float = maxf(0.0, exact_damage)
	hp -= applied

	if enemy_type == EnemyType.SHERMAN:
		match module_crit:
			"TRACKS":
				_tracks_disabled_timer = maxf(_tracks_disabled_timer, 5.5)
			"ENGINE":
				_engine_damaged = true
			"AMMO RACK":
				if hp <= 0.0 or (hp < max_hp * 0.32 and randf() < 0.35):
					_ammo_rack_detonated = true
					hp = 0.0

	if is_instance_valid(_hp_bar_fill):
		_hp_bar_fill.visible = true
		var ratio: float = clampf(hp / max_hp, 0.02, 1.0)
		_hp_bar_fill.scale.x = ratio
	_flash_hit_overlay()

	if hp <= 0.0:
		_die()
		return {"killed": true, "ammo_rack_boom": _ammo_rack_detonated, "hp_left": 0.0}
	return {"killed": false, "ammo_rack_boom": false, "hp_left": hp}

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

	# M4 Sherman and armored transports retain a tougher frontal plate; side/rear hits remain full-value.
	if armor_tier == "heavy_armor" and _variant_name in ["m4_sherman", "armored_transport"] and hit_position != Vector3.ZERO:
		var incoming_direction := hit_position - global_position
		incoming_direction.y = 0.0
		incoming_direction = incoming_direction.normalized()
		var vehicle_forward := -global_transform.basis.z
		vehicle_forward.y = 0.0
		vehicle_forward = vehicle_forward.normalized()
		if vehicle_forward.dot(incoming_direction) > 0.45:
			damage_factor *= 0.82 if _variant_name in ["armored_transport"] else 0.88

	var final_dmg := raw_damage * damage_factor
	hp -= maxf(final_dmg, raw_damage * 0.05)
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

func _launch_sherman_turret_cookoff() -> void:
	if _turret_tossed or not is_instance_valid(_turret_node):
		return
	var parent_world: Node = get_parent()
	if not is_instance_valid(parent_world):
		return
	_turret_tossed = true
	var turret: Node3D = _turret_node
	var start_xf: Transform3D = turret.global_transform
	if turret.get_parent() != null:
		turret.get_parent().remove_child(turret)
	parent_world.add_child(turret)
	turret.global_transform = start_xf

	var drift: Vector3 = Vector3(randf_range(-4.5, 4.5), 0.0, randf_range(-4.5, 4.5))
	var spin: Vector3 = Vector3(randf_range(-4.2, 4.2), randf_range(-5.0, 5.0), randf_range(-4.2, 4.2))
	var turret_tween: Tween = turret.create_tween()
	turret_tween.set_parallel(true)
	turret_tween.tween_property(turret, "global_position:y", start_xf.origin.y + 8.8, 0.52).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	turret_tween.tween_property(turret, "global_position:x", start_xf.origin.x + drift.x, 1.35)
	turret_tween.tween_property(turret, "global_position:z", start_xf.origin.z + drift.z, 1.35)
	turret_tween.tween_property(turret, "rotation", turret.rotation + spin, 1.35)
	turret_tween.chain().tween_property(turret, "global_position:y", maxf(0.25, start_xf.origin.y - 1.2), 0.72).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	turret_tween.chain().tween_callback(func() -> void:
		if is_instance_valid(parent_world):
			VFX.spawn_explosion(parent_world, turret.global_position, 5.8)
		if is_instance_valid(turret):
			turret.queue_free()
	)

func _die() -> void:
	if _is_dead or _wave_ticket_resolved:
		return
	_wave_ticket_resolved = true
	_is_dead = true
	carrier_state = CarrierState.NONE
	_carrier = null
	_carrier_slot = null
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
	if enemy_type == EnemyType.SHERMAN and _ammo_rack_detonated:
		_launch_sherman_turret_cookoff()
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

func get_radar_color() -> Color:
	match enemy_type:
		EnemyType.INFANTRY:
			return Color(1.0, 0.22, 0.22)
		EnemyType.SHERMAN:
			return Color(0.95, 0.72, 0.18)
		EnemyType.HELICOPTER:
			return Color(0.25, 0.88, 1.0)
		EnemyType.SCOUT:
			return Color(0.95, 0.35, 0.55)
		EnemyType.BOSS_JET:
			return Color(1.0, 0.28, 0.95)
	return Color.RED
