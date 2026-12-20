extends CharacterBody3D

# ==============================================================================
# ENEMY FACADE & ACTIVE REGISTRY
# Mengoordinasikan modul spesifik per tipe musuh di `scripts/enemies/`:
#   - infantry/   : Infantry & Recon Scout
#   - tank/       : M4 Sherman (WoT module crit & turret cook-off)
#   - boss_jet/   : Strike Jet Overlord (Boss Wave 10/20/...)
#   - helicopter/ : AH-64 Apache (heli_controller.gd)
#   - lcvp/       : LCVP-24 Landing Craft (landing_craft.gd + legacy support)
#   - lcm/        : LCM-3 Sherman Carrier (lcm3_sherman_carrier.gd)
# ==============================================================================

const VFX = preload("res://scripts/vfx.gd")
const AssetLoader = preload("res://scripts/asset_loader.gd")
const HelicopterFlightLanes = preload("res://scripts/enemies/helicopter/helicopter_flight_lanes.gd")
const EnemyConfig = preload("res://scripts/enemies/shared/enemy_config.gd")
const EnemyCommonVisuals = preload("res://scripts/enemies/shared/enemy_common_visuals.gd")
const EnemyTerrainUtils = preload("res://scripts/enemies/shared/enemy_terrain_utils.gd")
const EnemyCarrierMotion = preload("res://scripts/enemies/shared/enemy_carrier_motion.gd")
const InfantryVisuals = preload("res://scripts/enemies/infantry/infantry_visuals.gd")
const InfantryBehavior = preload("res://scripts/enemies/infantry/infantry_behavior.gd")
const ShermanVisuals = preload("res://scripts/enemies/tank/sherman_visuals.gd")
const ShermanBehavior = preload("res://scripts/enemies/tank/sherman_behavior.gd")
const BossJetVisuals = preload("res://scripts/enemies/boss_jet/boss_jet_visuals.gd")
const BossJetBehavior = preload("res://scripts/enemies/boss_jet/boss_jet_behavior.gd")
const LcvpVisuals = preload("res://scripts/enemies/lcvp/lcvp_visuals.gd")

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
var _variant_marker: MeshInstance3D = null
var _hp_bar_fill: MeshInstance3D
var _hit_overlay_material: StandardMaterial3D
var _hit_flash_tween: Tween

# Komponen modular per tipe musuh
var _carrier_motion: EnemyCarrierMotion = EnemyCarrierMotion.new()
var _infantry: InfantryBehavior = InfantryBehavior.new()
var _sherman: ShermanBehavior = ShermanBehavior.new()
var _boss_jet: BossJetBehavior = BossJetBehavior.new()

# State ringan khusus fallback legacy EnemyType.LANDING_CRAFT
var _landing_ramp: Node3D = null
var _landing_gun: Node3D = null
var _landing_curve_phase: float = 0.0
var _landing_curve_side: float = 1.0
var _landing_state: int = 0
var _landing_state_timer: float = 0.0
var _landing_water_height: float = 0.0
var _landing_deployed: bool = false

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
	if not _carrier_motion.begin_embark(self, carrier, slot):
		return false
	_infantry.stop_intent()
	_sherman.stop_intent()
	carrier_state = CarrierState.EMBARKED
	return true

func begin_disembark(ramp_start_pos: Vector3, exit_world_pos: Vector3) -> void:
	if _is_dead or carrier_state != CarrierState.EMBARKED:
		return
	_carrier_motion.begin_disembark(self, ramp_start_pos, exit_world_pos)
	carrier_state = CarrierState.DISEMBARKING
	call_deferred("_detach_from_carrier_for_disembark")

func _detach_from_carrier_for_disembark() -> void:
	if carrier_state != CarrierState.DISEMBARKING:
		return
	_carrier_motion.detach_from_carrier(self)

func resolve_embarked_casualty() -> void:
	if _is_dead or carrier_state == CarrierState.NONE:
		return
	carrier_state = CarrierState.NONE
	_carrier_motion.clear()
	_die()

func setup(e_type: int, spawn_pos: Vector3) -> void:
	_wave_ticket_resolved = false
	_is_dead = false
	carrier_state = CarrierState.NONE
	_carrier_motion.clear()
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

	var tactic_style: int = int(profile["tactic_style"])
	var tactic_side: float = float(profile["tactic_side"])
	global_position = spawn_pos

	_visual_root = Node3D.new()
	_visual_root.name = "VisualRoot"
	_visual_root.rotation = Vector3.ZERO
	add_child(_visual_root)

	var col := CollisionShape3D.new()
	col.name = "CollisionShape3D"
	add_child(col)

	match enemy_type:
		EnemyType.INFANTRY, EnemyType.SCOUT:
			var ground_y: float = EnemyTerrainUtils.terrain_height_at(terrain, global_position.x, global_position.z)
			global_position.y = ground_y + InfantryBehavior.FOOT_GROUND_OFFSET
			_infantry.reset(ground_y, tactic_style, tactic_side)
			var limbs: Dictionary = InfantryVisuals.build(_visual_root, col, enemy_type == EnemyType.SCOUT)
			_infantry.bind_limbs(limbs)
		EnemyType.SHERMAN:
			var ground_y: float = EnemyTerrainUtils.terrain_height_at(terrain, global_position.x, global_position.z)
			global_position.y = ground_y
			_sherman.reset(ground_y, tactic_side)
			var tank_parts: Dictionary = ShermanVisuals.build(_visual_root, col)
			_sherman.bind_visuals(tank_parts)
		EnemyType.BOSS_JET:
			_boss_jet.reset(spawn_pos, bunker_position)
			global_position.y = EnemyTerrainUtils.terrain_height_at(terrain, global_position.x, global_position.z) + _boss_jet.altitude
			var jet_parts: Dictionary = BossJetVisuals.build(_visual_root, col)
			_boss_jet.bind_visuals(jet_parts)
		EnemyType.LANDING_CRAFT:
			_landing_water_height = spawn_pos.y
			global_position.y = _landing_water_height
			_landing_state = 0
			_landing_state_timer = 0.0
			_landing_deployed = false
			_landing_curve_phase = randf_range(0.0, TAU)
			_landing_curve_side = -1.0 if randf() < 0.5 else 1.0
			var lcvp_parts: Dictionary = LcvpVisuals.build_legacy_procedural(_visual_root, col)
			_landing_ramp = lcvp_parts.get("ramp") as Node3D
			_landing_gun = lcvp_parts.get("gun") as Node3D

	_variant_marker = EnemyCommonVisuals.add_variant_marker(_visual_root, enemy_type, _variant_name, _variant_color)
	_hp_bar_fill = EnemyCommonVisuals.build_hp_bar(self, enemy_type)
	_hit_overlay_material = EnemyCommonVisuals.create_and_apply_hit_overlay(_visual_root)

func _physics_process(delta: float) -> void:
	if _is_dead:
		return
	_anim_time += delta

	if enemy_type == EnemyType.SHERMAN:
		_sherman.step_module_timers_and_smoke(self, delta)

	if carrier_state != CarrierState.NONE:
		if _carrier_motion.step(self, int(carrier_state), terrain, bunker_position, delta):
			carrier_state = CarrierState.NONE
			_infantry.stop_intent()
			_sherman.stop_intent()
		if carrier_state != CarrierState.NONE:
			return

	var far_visual_lod: bool = Vector2(global_position.x - bunker_position.x, global_position.z - bunker_position.z).length_squared() > 3600.0
	var visual_lod_tick: bool = not far_visual_lod or Engine.get_physics_frames() % 3 == 0
	if _visual_root != null and visual_lod_tick:
		AssetLoader.rotate_model_components(_visual_root, delta * (3.0 if far_visual_lod else 1.0))

	if enemy_type == EnemyType.BOSS_JET:
		_boss_jet.step_lights_and_afterburners(_anim_time, visual_lod_tick)

	if not EnemyConfig.is_infantry(enemy_type) and hp < max_hp * 0.45:
		_damage_fx_timer -= delta
		if _damage_fx_timer <= 0.0:
			_damage_fx_timer = 0.28
			VFX.spawn_smoke_puff(get_parent(), global_position + Vector3(0.0, 1.8, 0.0))

	var to_bunker: Vector3 = bunker_position - global_position
	to_bunker.y = 0.0
	var flat_dist: float = to_bunker.length()
	var dir_to_bunker: Vector3 = to_bunker.normalized() if flat_dist > 0.01 else Vector3.FORWARD

	match enemy_type:
		EnemyType.INFANTRY, EnemyType.SCOUT:
			_infantry.step(self, terrain, bunker_position, move_speed, stop_distance, _has_attack_token, _anim_time, flat_dist, dir_to_bunker, _visual_root, delta)
		EnemyType.SHERMAN:
			_sherman.step_locomotion(self, terrain, bunker_position, move_speed, stop_distance, _has_attack_token, flat_dist, dir_to_bunker, delta)
		EnemyType.BOSS_JET:
			_boss_jet.step_flight(self, terrain, bunker_position, move_speed, _anim_time, _visual_root, delta)
		EnemyType.LANDING_CRAFT:
			_step_legacy_landing_craft(delta)

	if is_instance_valid(_hp_bar_fill) and _hp_bar_fill.visible and flat_dist > 0.5 and (flat_dist <= 60.0 or Engine.get_physics_frames() % 3 == 0):
		_hp_bar_fill.look_at(Vector3(bunker_position.x, _hp_bar_fill.global_position.y, bunker_position.z), Vector3.UP)

	var attack_range: float = stop_distance + (38.0 if enemy_type == EnemyType.BOSS_JET else 18.0)
	var attack_phase_ready: bool = _has_attack_token
	if enemy_type == EnemyType.LANDING_CRAFT:
		attack_phase_ready = attack_phase_ready and _landing_state >= 2
	if attack_phase_ready and flat_dist <= attack_range:
		_attack_timer -= delta
		if _attack_timer <= 0.0:
			_attack_timer = attack_interval
			_fire_at_bunker()

func _step_legacy_landing_craft(delta: float) -> void:
	if _landing_state == 0:
		var curve_target_x: float = sin(_anim_time * 0.62 + _landing_curve_phase) * 5.5 * _landing_curve_side
		var approach_speed: float = move_speed * (0.78 + 0.16 * sin(_anim_time * 0.9 + _landing_curve_phase))
		global_position.z = move_toward(global_position.z, 43.0, approach_speed * delta)
		global_position.x = move_toward(global_position.x, curve_target_x, move_speed * 0.34 * delta)
		if global_position.z <= 43.2:
			_landing_state = 1
			_landing_state_timer = 2.0
			if is_instance_valid(_landing_ramp):
				var ramp_tween: Tween = create_tween()
				ramp_tween.tween_property(_landing_ramp, "rotation:x", 0.0, 1.8).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	elif _landing_state == 1:
		_landing_state_timer -= delta
		if _landing_state_timer <= 0.0 and not _landing_deployed:
			_landing_deployed = true
			var assault_direction: Vector3 = Vector3(bunker_position.x - global_position.x, 0.0, bunker_position.z - global_position.z).normalized()
			var beach_pos: Vector3 = global_position + assault_direction * 12.5
			landing_deploy_requested.emit(beach_pos, 5, 1, self)
			_landing_state = 2
			_landing_state_timer = 2.5
	elif _landing_state == 2:
		_landing_state_timer = maxf(0.0, _landing_state_timer - delta)

	global_position.y = _landing_water_height + sin(_anim_time * 2.4) * 0.22
	rotation.y = lerp_angle(rotation.y, 0.0, clampf(delta * 2.0, 0.0, 1.0))
	if is_instance_valid(_landing_gun):
		var to_bunker := Vector3(bunker_position.x - global_position.x, 0.0, bunker_position.z - global_position.z)
		var desired_yaw: float = atan2(-to_bunker.x, -to_bunker.z)
		_landing_gun.rotation.y = lerp_angle(_landing_gun.rotation.y, desired_yaw, clampf(delta * 1.8, 0.0, 1.0))

func _fire_at_bunker() -> void:
	var muzzle: Vector3 = global_position + Vector3(0.0, 1.5, 0.0)
	if enemy_type == EnemyType.LANDING_CRAFT:
		muzzle = global_position + Vector3(0.0, 3.6, -1.2)
	var bunker_pos: Vector3 = bunker_position + Vector3(randf_range(-1.8, 1.8), randf_range(-1.05, -0.25), randf_range(-1.8, 1.8))
	if EnemyConfig.is_infantry(enemy_type):
		_infantry.play_fire_recoil(self)
	VFX.spawn_enemy_muzzle(get_parent(), muzzle, Color(1.0, 0.30, 0.12))
	if is_instance_valid(sfx):
		sfx.play("jet_flyby" if enemy_type == EnemyType.BOSS_JET else "enemy_fire", -14.0, 0.16)
	var tracer_col: Color = Color(1.0, 0.55, 0.12) if is_boss() else Color(1.0, 0.32, 0.18)
	VFX.spawn_tracer(get_parent(), muzzle, bunker_pos, tracer_col)
	attacked_bunker.emit(attack_damage, global_position)
	if EnemyConfig.is_infantry(enemy_type):
		_infantry.register_shot()
	elif enemy_type == EnemyType.SHERMAN:
		_sherman.register_shot()

func apply_flak88_track_crit(_hit_position: Vector3 = Vector3.ZERO, duration: float = 5.5) -> void:
	if _is_dead or enemy_type != EnemyType.SHERMAN:
		return
	_sherman.apply_track_crit(duration)
	_flash_hit_overlay()

func apply_flak88_ballistic_damage(exact_damage: float, _hit_position: Vector3 = Vector3.ZERO, module_crit: String = "", _ammo_id: String = "AP") -> Dictionary:
	if _is_dead:
		return {"killed": false, "ammo_rack_boom": false, "hp_left": 0.0}
	hp -= maxf(0.0, exact_damage)
	if enemy_type == EnemyType.SHERMAN:
		hp = _sherman.apply_module_crit(module_crit, hp, max_hp)

	if is_instance_valid(_hp_bar_fill):
		_hp_bar_fill.visible = true
		_hp_bar_fill.scale.x = clampf(hp / max_hp, 0.02, 1.0)
	_flash_hit_overlay()

	if hp <= 0.0:
		_die()
		return {"killed": true, "ammo_rack_boom": _sherman.ammo_rack_detonated, "hp_left": 0.0}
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
	_carrier_motion.clear()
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
	if enemy_type == EnemyType.SHERMAN:
		_sherman.trigger_cookoff_if_detonated(get_parent())
	VFX.spawn_burning_wreck(get_parent(), global_position + Vector3(0.0, 1.0, 0.0))
	EnemyCommonVisuals.play_vehicle_wreck_dissolve(self, _visual_root)
