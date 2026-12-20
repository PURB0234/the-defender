extends RefCounted

# ==============================================================================
# ENEMIES / TANK — M4 SHERMAN LOCOMOTION, SLOPE ALIGN, TURRET AIM & MODULE CRITS
# ==============================================================================

const VFX = preload("res://scripts/vfx.gd")
const EnemyTerrainUtils = preload("res://scripts/enemies/shared/enemy_terrain_utils.gd")
const ShermanVisuals = preload("res://scripts/enemies/tank/sherman_visuals.gd")

const MIN_STANDOFF: float = 23.0

var turret_node: Node3D = null
var exhaust_left: Node3D = null
var exhaust_right: Node3D = null
var wheels: Array[Node3D] = []

var tactic_side: float = 1.0
var tactic_timer: float = 0.0
var reposition_timer: float = 0.0
var shots_before_reposition: int = 2
var shots_since_reposition: int = 0

var ai_timer: float = 0.0
var move_intent: Vector3 = Vector3.ZERO
var move_speed_cmd: float = 0.0
var terrain_align_timer: float = 0.0
var terrain_sample_timer: float = 0.0
var cached_ground_height: float = 0.0
var target_ground_pitch: float = 0.0
var target_ground_roll: float = 0.0

# M4 Sherman WoT module damage state
var tracks_disabled_timer: float = 0.0
var engine_damaged: bool = false
var engine_smoke_timer: float = 0.0
var ammo_rack_detonated: bool = false
var turret_tossed: bool = false

func reset(spawn_y: float, p_tactic_side: float) -> void:
	turret_node = null
	exhaust_left = null
	exhaust_right = null
	wheels.clear()
	tactic_side = p_tactic_side
	tactic_timer = randf_range(1.2, 3.2)
	reposition_timer = 0.0
	shots_before_reposition = randi_range(1, 2)
	shots_since_reposition = 0
	ai_timer = randf_range(0.0, 0.25)
	move_intent = Vector3.ZERO
	move_speed_cmd = 0.0
	terrain_align_timer = randf_range(0.0, 0.08)
	terrain_sample_timer = randf_range(0.0, 0.045)
	cached_ground_height = spawn_y
	target_ground_pitch = 0.0
	target_ground_roll = 0.0
	tracks_disabled_timer = 0.0
	engine_damaged = false
	engine_smoke_timer = 0.0
	ammo_rack_detonated = false
	turret_tossed = false

func bind_visuals(parts: Dictionary) -> void:
	turret_node = parts.get("turret_node") as Node3D
	exhaust_left = parts.get("exhaust_left") as Node3D
	exhaust_right = parts.get("exhaust_right") as Node3D
	wheels.assign(parts.get("wheels", []))

func stop_intent() -> void:
	move_intent = Vector3.ZERO
	move_speed_cmd = 0.0

func register_shot() -> void:
	shots_since_reposition += 1
	if shots_since_reposition >= shots_before_reposition:
		shots_since_reposition = 0
		shots_before_reposition = randi_range(1, 2)
		reposition_timer = randf_range(1.0, 2.0)

func apply_track_crit(duration: float = 5.5) -> void:
	tracks_disabled_timer = maxf(tracks_disabled_timer, duration)
	stop_intent()

func apply_module_crit(module_crit: String, current_hp: float, max_hp: float) -> float:
	match module_crit:
		"TRACKS":
			tracks_disabled_timer = maxf(tracks_disabled_timer, 5.5)
		"ENGINE":
			engine_damaged = true
		"AMMO RACK":
			if current_hp <= 0.0 or (current_hp < max_hp * 0.32 and randf() < 0.35):
				ammo_rack_detonated = true
				return 0.0
	return current_hp

func step_module_timers_and_smoke(unit: Node3D, delta: float) -> void:
	if tracks_disabled_timer > 0.0:
		tracks_disabled_timer = maxf(0.0, tracks_disabled_timer - delta)
	if engine_damaged and is_instance_valid(unit.get_parent()):
		engine_smoke_timer -= delta
		if engine_smoke_timer <= 0.0:
			engine_smoke_timer = 0.18
			if is_instance_valid(exhaust_left):
				VFX.spawn_smoke_puff(unit.get_parent(), exhaust_left.global_position)
			if is_instance_valid(exhaust_right):
				VFX.spawn_smoke_puff(unit.get_parent(), exhaust_right.global_position)
			if not is_instance_valid(exhaust_left) and not is_instance_valid(exhaust_right):
				var rear_pos: Vector3 = unit.global_position + unit.global_transform.basis.z * 2.8 + Vector3(0.0, 1.4, 0.0)
				VFX.spawn_smoke_puff(unit.get_parent(), rear_pos)

func trigger_cookoff_if_detonated(parent_world: Node) -> void:
	if ammo_rack_detonated and not turret_tossed:
		if ShermanVisuals.launch_turret_cookoff(turret_node, parent_world):
			turret_tossed = true

func step_locomotion(
	unit: CharacterBody3D,
	terrain: Node3D,
	bunker_position: Vector3,
	move_speed: float,
	stop_distance: float,
	has_attack_token: bool,
	flat_dist: float,
	dir_to_bunker: Vector3,
	delta: float
) -> void:
	var tracks_broken: bool = tracks_disabled_timer > 0.0
	ai_timer -= delta
	if ai_timer <= 0.0:
		var decision_step: float = randf_range(0.20, 0.30)
		ai_timer = decision_step
		tactic_timer -= decision_step
		if tactic_timer <= 0.0:
			tactic_timer = randf_range(1.8, 3.8)
			tactic_side = -1.0 if randf() < 0.5 else 1.0
		reposition_timer = maxf(0.0, reposition_timer - decision_step)

		var lateral := Vector3(-dir_to_bunker.z, 0.0, dir_to_bunker.x) * tactic_side
		var should_move: bool = (not tracks_broken) and (flat_dist > stop_distance or not has_attack_token or reposition_timer > 0.0)
		stop_intent()
		if should_move:
			var movement: Vector3 = Vector3.ZERO
			if reposition_timer > 0.0:
				movement = lateral
			elif has_attack_token:
				movement = dir_to_bunker
			else:
				movement = (dir_to_bunker * 0.56 + lateral * 0.83).normalized()
			move_intent = movement
			var engine_factor: float = 0.50 if engine_damaged else 1.0
			move_speed_cmd = move_speed * engine_factor * (0.42 if reposition_timer > 0.0 else 1.0)

	var movement_intent: Vector3 = Vector3.ZERO if tracks_broken else move_intent
	if movement_intent.length_squared() > 0.001:
		if flat_dist <= MIN_STANDOFF + 2.0:
			var inward_component: float = movement_intent.dot(dir_to_bunker)
			if inward_component > 0.0:
				movement_intent -= dir_to_bunker * inward_component
			if flat_dist < MIN_STANDOFF:
				movement_intent += (-dir_to_bunker) * clampf((MIN_STANDOFF - flat_dist) * 0.8, 0.0, 1.0)
		if movement_intent.length_squared() > 0.001:
			movement_intent = movement_intent.normalized()

	var desired_velocity: Vector3 = Vector3.ZERO if tracks_broken else movement_intent * move_speed_cmd
	var acceleration: float = 8.5 if tracks_broken else 1.25
	unit.velocity = unit.velocity.lerp(desired_velocity, 1.0 - exp(-acceleration * delta))
	unit.global_position += unit.velocity * delta

	var post_move_offset := Vector3(unit.global_position.x - bunker_position.x, 0.0, unit.global_position.z - bunker_position.z)
	var post_move_radius: float = Vector2(post_move_offset.x, post_move_offset.z).length()
	if post_move_radius < MIN_STANDOFF:
		var outward: Vector3 = post_move_offset.normalized()
		if outward.length_squared() < 0.001:
			outward = -dir_to_bunker
		unit.global_position.x = bunker_position.x + outward.x * MIN_STANDOFF
		unit.global_position.z = bunker_position.z + outward.z * MIN_STANDOFF
		var inward_speed: float = unit.velocity.dot(-outward)
		if inward_speed > 0.0:
			unit.velocity += outward * inward_speed

	terrain_sample_timer -= delta
	if terrain_sample_timer <= 0.0:
		terrain_sample_timer = 0.045
		cached_ground_height = EnemyTerrainUtils.terrain_height_at(terrain, unit.global_position.x, unit.global_position.z)
	unit.global_position.y = cached_ground_height

	var horizontal_speed: float = Vector2(unit.velocity.x, unit.velocity.z).length()
	if not tracks_broken:
		if horizontal_speed > 0.65:
			var travel_dir: Vector3 = Vector3(unit.velocity.x, 0.0, unit.velocity.z).normalized()
			var travel_yaw: float = atan2(-travel_dir.x, -travel_dir.z)
			unit.rotation.y = rotate_toward(unit.rotation.y, travel_yaw, 0.85 * delta)
		elif has_attack_token and flat_dist > 0.5:
			var aim_yaw: float = atan2(-dir_to_bunker.x, -dir_to_bunker.z)
			unit.rotation.y = rotate_toward(unit.rotation.y, aim_yaw, 1.1 * delta)

	var far_visual_lod: bool = flat_dist > 60.0
	var update_visuals: bool = not far_visual_lod or Engine.get_physics_frames() % 3 == 0
	var visual_delta: float = delta * (3.0 if far_visual_lod else 1.0)
	if update_visuals:
		for wheel in wheels:
			if is_instance_valid(wheel):
				wheel.rotation.x -= horizontal_speed * visual_delta * 1.9
		terrain_align_timer -= visual_delta
		if terrain_align_timer <= 0.0:
			terrain_align_timer = 0.09
			var terrain_normal: Vector3 = EnemyTerrainUtils.terrain_normal_at(terrain, unit.global_position.x, unit.global_position.z)
			target_ground_pitch = atan2(terrain_normal.z, terrain_normal.y)
			target_ground_roll = -atan2(terrain_normal.x, terrain_normal.y)
		unit.rotation.x = lerp_angle(unit.rotation.x, target_ground_pitch, 1.0 - exp(-3.2 * visual_delta))
		unit.rotation.z = lerp_angle(unit.rotation.z, target_ground_roll, 1.0 - exp(-3.2 * visual_delta))
		if is_instance_valid(turret_node):
			var local_aim: Vector3 = unit.global_transform.basis.inverse() * dir_to_bunker
			var turret_yaw: float = atan2(-local_aim.x, -local_aim.z)
			turret_node.rotation.y = rotate_toward(turret_node.rotation.y, turret_yaw, 1.15 * visual_delta)
