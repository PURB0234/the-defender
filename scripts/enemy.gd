extends CharacterBody3D

# Enemy roster: Infantry, M4 Sherman, Helicopter, Scout, Boss Attack Jet, and legacy LCVP target.
# Boss Attack Jet remains the only boss enemy and is scheduled on waves 10, 20, ...

const VFX = preload("res://scripts/vfx.gd")
const AssetLoader = preload("res://scripts/asset_loader.gd")
const HelicopterFlightLanes = preload("res://scripts/enemies/helicopter/helicopter_flight_lanes.gd")
const EnemyConfig = preload("res://scripts/enemies/enemy_config.gd")
const EnemyVisuals = preload("res://scripts/enemies/enemy_visuals.gd")
const EnemyLocomotion = preload("res://scripts/enemies/enemy_locomotion.gd")

static var _active_enemy_refs: Array[WeakRef] = []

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
var _damage_fx_timer: float = 0.0
var _is_dead: bool = false
var _wave_ticket_resolved: bool = false
var carrier_state: CarrierState = CarrierState.NONE

var _visual_root: Node3D
var _turret_node: Node3D
var _exhaust_left: Node3D = null
var _exhaust_right: Node3D = null
var _wheels: Array[Node3D] = []
var _afterburners: Array[MeshInstance3D] = []
var _nav_lights: Array[MeshInstance3D] = []
var _leg_l: Node3D
var _leg_r: Node3D
var _arm_l: Node3D
var _arm_r: Node3D
var _landing_ramp: Node3D
var _landing_gun: Node3D
var _variant_marker: MeshInstance3D = null
var _hp_bar_fill: MeshInstance3D
var _hit_overlay_material: StandardMaterial3D
var _hit_flash_tween: Tween

# --- M4 SHERMAN MODULE DAMAGE STATE (WoT) ---
var _tracks_disabled_timer: float = 0.0
var _engine_damaged: bool = false
var _engine_smoke_timer: float = 0.0
var _ammo_rack_detonated: bool = false
var _turret_tossed: bool = false

var _locomotion: EnemyLocomotion = EnemyLocomotion.new()

func set_terrain(surface: Node3D) -> void:
	terrain = surface

func set_bunker_position(world_position: Vector3) -> void:
	bunker_position = world_position

func is_vehicle() -> bool:
	return EnemyConfig.is_vehicle(enemy_type)

func is_boss() -> bool:
	return EnemyConfig.is_boss(enemy_type)

func get_display_name() -> String:
	return EnemyConfig.get_display_name(enemy_type)

func get_radar_color() -> Color:
	return EnemyConfig.get_radar_color(enemy_type)

func set_attack_token(allowed: bool) -> void:
	if _is_dead:
		return
	_has_attack_token = allowed

func set_embarked(carrier: Node3D, slot: Node3D) -> bool:
	if not _locomotion.begin_embark(self, carrier, slot):
		return false
	carrier_state = CarrierState.EMBARKED
	return true

func begin_disembark(ramp_start_pos: Vector3, exit_world_pos: Vector3) -> void:
	if _is_dead or carrier_state != CarrierState.EMBARKED:
		return
	_locomotion.begin_disembark(self, ramp_start_pos, exit_world_pos)
	carrier_state = CarrierState.DISEMBARKING
	call_deferred("_detach_from_carrier_for_disembark")

func _detach_from_carrier_for_disembark() -> void:
	if carrier_state != CarrierState.DISEMBARKING:
		return
	_locomotion.detach_from_carrier(self)

func resolve_embarked_casualty() -> void:
	if _is_dead or carrier_state == CarrierState.NONE:
		return
	carrier_state = CarrierState.NONE
	_locomotion.clear_carrier()
	_die()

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
	enemy_type = e_type
	collision_layer = 2
	collision_mask = 0
	add_to_group("enemies")
	register_external_active_enemy(self)
	velocity = Vector3.ZERO

	var profile: Dictionary = EnemyConfig.build_unit_profile(enemy_type)
	max_hp = float(profile["max_hp"])
	hp = max_hp
	armor = float(profile["armor"])
	armor_tier = str(profile["armor_tier"])
	_variant_name = str(profile["variant_name"])
	_variant_color = profile["variant_color"] as Color
	move_speed = float(profile["move_speed"])
	stop_distance = float(profile["stop_distance"])
	attack_damage = float(profile["attack_damage"])
	attack_interval = float(profile["attack_interval"])
	reward_coins = int(profile["reward_coins"])
	score_value = int(profile["score_value"])
	_attack_timer = randf_range(1.2, attack_interval)

	_locomotion.reset_for_spawn(enemy_type, spawn_pos, bunker_position, int(profile["tactic_style"]), float(profile["tactic_side"]))

	global_position = spawn_pos
	if enemy_type == EnemyType.BOSS_JET:
		global_position.y = EnemyLocomotion.terrain_height_at(terrain, global_position.x, global_position.z) + _locomotion.jet_altitude
	elif enemy_type == EnemyType.LANDING_CRAFT:
		global_position.y = _locomotion.landing_water_height
	else:
		var ground_offset: float = 0.05 if EnemyConfig.is_infantry(enemy_type) else 0.0
		var ground_y: float = EnemyLocomotion.terrain_height_at(terrain, global_position.x, global_position.z)
		global_position.y = ground_y + ground_offset
		_locomotion.cached_ground_height = ground_y

	var visuals: Dictionary = EnemyVisuals.build_unit_visuals(self, enemy_type, _variant_name, _variant_color)
	_visual_root = visuals["visual_root"] as Node3D
	_turret_node = visuals["turret_node"] as Node3D
	_exhaust_left = visuals["exhaust_left"] as Node3D
	_exhaust_right = visuals["exhaust_right"] as Node3D
	_leg_l = visuals["leg_l"] as Node3D
	_leg_r = visuals["leg_r"] as Node3D
	_arm_l = visuals["arm_l"] as Node3D
	_arm_r = visuals["arm_r"] as Node3D
	_landing_ramp = visuals["landing_ramp"] as Node3D
	_landing_gun = visuals["landing_gun"] as Node3D
	_afterburners.assign(visuals["afterburners"])
	_nav_lights.assign(visuals["nav_lights"])
	_variant_marker = visuals["variant_marker"] as MeshInstance3D
	_hp_bar_fill = visuals["hp_bar_fill"] as MeshInstance3D
	_hit_overlay_material = visuals["hit_overlay_material"] as StandardMaterial3D

func _physics_process(delta: float) -> void:
	if _is_dead:
		return
	_anim_time += delta
	if _tracks_disabled_timer > 0.0:
		_tracks_disabled_timer = maxf(0.0, _tracks_disabled_timer - delta)
	if carrier_state != CarrierState.NONE:
		var disembark_done: bool = _locomotion.step_carrier_motion(self, int(carrier_state), terrain, bunker_position, delta)
		if disembark_done:
			carrier_state = CarrierState.NONE
		if carrier_state != CarrierState.NONE:
			return

	var far_visual_lod: bool = Vector2(global_position.x - bunker_position.x, global_position.z - bunker_position.z).length_squared() > 3600.0
	var visual_lod_tick: bool = not far_visual_lod or Engine.get_physics_frames() % 3 == 0
	if _visual_root != null and visual_lod_tick:
		AssetLoader.rotate_model_components(_visual_root, delta * (3.0 if far_visual_lod else 1.0))
	if not _nav_lights.is_empty():
		var blink: bool = fmod(_anim_time, 1.1) < 0.55
		for nav in _nav_lights:
			if is_instance_valid(nav):
				nav.visible = blink
	if not _afterburners.is_empty() and visual_lod_tick:
		var pulse_z: float = 0.85 + sin(_anim_time * 38.0) * 0.25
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

	if not EnemyConfig.is_infantry(enemy_type) and hp < max_hp * 0.45:
		_damage_fx_timer -= delta
		if _damage_fx_timer <= 0.0:
			_damage_fx_timer = 0.28
			VFX.spawn_smoke_puff(get_parent(), global_position + Vector3(0.0, 1.8, 0.0))

	var to_bunker: Vector3 = bunker_position - global_position
	to_bunker.y = 0.0
	var flat_dist: float = to_bunker.length()
	var dir_to_bunker: Vector3 = to_bunker.normalized() if flat_dist > 0.01 else Vector3.FORWARD

	if enemy_type == EnemyType.LANDING_CRAFT:
		var deploy_pos: Vector3 = _locomotion.step_landing_craft(self, move_speed, _anim_time, bunker_position, _landing_ramp, _landing_gun, delta)
		if deploy_pos.is_finite():
			landing_deploy_requested.emit(deploy_pos, 5, 1, self)
	elif enemy_type == EnemyType.BOSS_JET:
		_locomotion.step_boss_jet(self, terrain, bunker_position, move_speed, _anim_time, _visual_root, delta)
	else:
		var tracks_broken: bool = enemy_type == EnemyType.SHERMAN and _tracks_disabled_timer > 0.0
		_locomotion.step_ground_unit(
			self,
			enemy_type,
			terrain,
			bunker_position,
			move_speed,
			stop_distance,
			_has_attack_token,
			tracks_broken,
			_engine_damaged,
			_anim_time,
			flat_dist,
			dir_to_bunker,
			_visual_root,
			_turret_node,
			_leg_l,
			_leg_r,
			_wheels,
			delta
		)

	if is_instance_valid(_hp_bar_fill) and _hp_bar_fill.visible and flat_dist > 0.5 and (flat_dist <= 60.0 or Engine.get_physics_frames() % 3 == 0):
		_hp_bar_fill.look_at(Vector3(bunker_position.x, _hp_bar_fill.global_position.y, bunker_position.z), Vector3.UP)

	var attack_range: float = stop_distance + (38.0 if enemy_type == EnemyType.BOSS_JET else 18.0)
	var attack_phase_ready: bool = _has_attack_token
	if enemy_type == EnemyType.LANDING_CRAFT:
		attack_phase_ready = attack_phase_ready and _locomotion.landing_state >= 2
	if attack_phase_ready and flat_dist <= attack_range:
		_attack_timer -= delta
		if _attack_timer <= 0.0:
			_attack_timer = attack_interval
			_fire_at_bunker()

func _fire_at_bunker() -> void:
	var muzzle: Vector3 = global_position + Vector3(0.0, 1.5, 0.0)
	if enemy_type == EnemyType.LANDING_CRAFT:
		muzzle = global_position + Vector3(0.0, 3.6, -1.2)
	var bunker_pos: Vector3 = bunker_position + Vector3(randf_range(-1.8, 1.8), randf_range(-1.05, -0.25), randf_range(-1.8, 1.8))
	if EnemyConfig.is_infantry(enemy_type) and is_instance_valid(_arm_l) and is_instance_valid(_arm_r):
		var arm_tween: Tween = create_tween()
		arm_tween.tween_property(_arm_l, "rotation:x", -0.14, 0.06)
		arm_tween.parallel().tween_property(_arm_r, "rotation:x", -0.14, 0.06)
		arm_tween.tween_property(_arm_l, "rotation:x", 0.0, 0.12)
		arm_tween.parallel().tween_property(_arm_r, "rotation:x", 0.0, 0.12)
	VFX.spawn_enemy_muzzle(get_parent(), muzzle, Color(1.0, 0.30, 0.12))
	if is_instance_valid(sfx):
		sfx.play("jet_flyby" if enemy_type == EnemyType.BOSS_JET else "enemy_fire", -14.0, 0.16)
	var tracer_col: Color = Color(1.0, 0.55, 0.12) if is_boss() else Color(1.0, 0.32, 0.18)
	VFX.spawn_tracer(get_parent(), muzzle, bunker_pos, tracer_col)
	attacked_bunker.emit(attack_damage, global_position)
	_locomotion.register_bunker_shot(enemy_type)

# Dipanggil khusus oleh balistik WoT (Leopard 120mm / Flak 88) ketika rantai terkena (walau 0 HP damage)
func apply_flak88_track_crit(_hit_position: Vector3 = Vector3.ZERO, duration: float = 5.5) -> void:
	if _is_dead or enemy_type != EnemyType.SHERMAN:
		return
	_tracks_disabled_timer = maxf(_tracks_disabled_timer, duration)
	_locomotion.stop_ground_intent()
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
		_hp_bar_fill.scale.x = clampf(hp / max_hp, 0.02, 1.0)
	_flash_hit_overlay()

	if hp <= 0.0:
		_die()
		return {"killed": true, "ammo_rack_boom": _ammo_rack_detonated, "hp_left": 0.0}
	return {"killed": false, "ammo_rack_boom": false, "hp_left": hp}

func take_damage(raw_damage: float, armor_pen: float = 0.5, hit_position: Vector3 = Vector3.ZERO) -> bool:
	if _is_dead:
		return false
	var penetration: float = clampf(armor_pen, 0.0, 1.0)
	var damage_factor: float = 1.0
	match armor_tier:
		"light_armor":
			damage_factor = 0.38 if penetration < 0.8 else lerpf(0.82, 0.95, clampf((penetration - 0.8) / 0.2, 0.0, 1.0))
		"heavy_armor":
			damage_factor = 0.20 if penetration < 0.8 else lerpf(0.82, 1.0, clampf((penetration - 0.8) / 0.2, 0.0, 1.0))

	if armor_tier == "heavy_armor" and _variant_name in ["m4_sherman", "armored_transport"] and hit_position != Vector3.ZERO:
		var incoming_direction: Vector3 = hit_position - global_position
		incoming_direction.y = 0.0
		incoming_direction = incoming_direction.normalized()
		var vehicle_forward: Vector3 = -global_transform.basis.z
		vehicle_forward.y = 0.0
		vehicle_forward = vehicle_forward.normalized()
		if vehicle_forward.dot(incoming_direction) > 0.45:
			damage_factor *= 0.82 if _variant_name in ["armored_transport"] else 0.88

	var final_dmg: float = raw_damage * damage_factor
	hp -= maxf(final_dmg, raw_damage * 0.05)
	if is_instance_valid(_hp_bar_fill):
		_hp_bar_fill.visible = true
		_hp_bar_fill.scale.x = clampf(hp / max_hp, 0.02, 1.0)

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

func _die() -> void:
	if _is_dead or _wave_ticket_resolved:
		return
	_wave_ticket_resolved = true
	_is_dead = true
	carrier_state = CarrierState.NONE
	_locomotion.clear_carrier()
	unregister_active_enemy(self)
	if _hit_flash_tween != null and _hit_flash_tween.is_running():
		_hit_flash_tween.kill()
	collision_layer = 0
	collision_mask = 0
	var collider: CollisionShape3D = get_node_or_null("CollisionShape3D") as CollisionShape3D
	if collider != null:
		collider.set_deferred("disabled", true)
	died.emit(self, reward_coins, score_value)
	if EnemyConfig.is_infantry(enemy_type):
		queue_free()
		return
	var exp_radius: float = 11.0 if is_boss() else (9.0 if enemy_type == EnemyType.LANDING_CRAFT else 6.5)
	VFX.spawn_explosion(get_parent(), global_position + Vector3(0.0, 1.2, 0.0), exp_radius)
	if enemy_type == EnemyType.BOSS_JET:
		VFX.spawn_explosion(get_parent(), global_position + Vector3(3.0, 0.5, -2.0), 8.0)
		queue_free()
		return
	if enemy_type == EnemyType.SHERMAN and _ammo_rack_detonated and not _turret_tossed:
		if EnemyVisuals.launch_sherman_turret_cookoff(_turret_node, get_parent()):
			_turret_tossed = true
	VFX.spawn_burning_wreck(get_parent(), global_position + Vector3(0.0, 1.0, 0.0))
	EnemyVisuals.play_vehicle_wreck_dissolve(self, _visual_root)
