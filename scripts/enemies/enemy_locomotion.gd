extends RefCounted

# ==============================================================================
# ENEMIES — TERRAIN SAMPLING, CARRIER DISEMBARK & ARCHETYPE LOCOMOTION
# ==============================================================================

const EnemyConfig = preload("res://scripts/enemies/enemy_config.gd")

var tactic_style: int = 0
var tactic_side: float = 1.0
var tactic_timer: float = 0.0
var reposition_timer: float = 0.0
var shots_before_reposition: int = 2
var shots_since_reposition: int = 0

var ai_timer: float = 0.0
var ground_move_intent: Vector3 = Vector3.ZERO
var ground_move_speed: float = 0.0
var terrain_align_timer: float = 0.0
var terrain_sample_timer: float = 0.0
var cached_ground_height: float = 0.0
var target_ground_pitch: float = 0.0
var target_ground_roll: float = 0.0

var jet_orbit_dir: float = 1.0
var jet_orbit_angle: float = 0.0
var jet_pass_radius: float = 48.0
var jet_altitude: float = 27.0

var landing_curve_phase: float = 0.0
var landing_curve_side: float = 1.0
var landing_state: int = 0 # 0 approach, 1 ramp/deploy, 2 support
var landing_state_timer: float = 0.0
var landing_water_height: float = 0.0
var landing_deployed: bool = false

var carrier: Node3D = null
var carrier_slot: Node3D = null
var carrier_ramp_start: Vector3 = Vector3.ZERO
var carrier_exit: Vector3 = Vector3.ZERO
var carrier_walk_speed: float = 4.6
var carrier_disembark_segment: int = 0
var carrier_foot_offset: float = 0.06

static func terrain_height_at(terrain: Node3D, x: float, z: float) -> float:
	if is_instance_valid(terrain) and terrain.has_method("get_terrain_height"):
		return float(terrain.call("get_terrain_height", x, z))
	return 0.0

static func terrain_normal_at(terrain: Node3D, x: float, z: float) -> Vector3:
	if is_instance_valid(terrain) and terrain.has_method("get_terrain_normal"):
		var normal: Vector3 = terrain.call("get_terrain_normal", x, z) as Vector3
		return normal
	return Vector3.UP

func reset_for_spawn(enemy_type: int, spawn_pos: Vector3, bunker_position: Vector3, p_tactic_style: int, p_tactic_side: float) -> void:
	carrier = null
	carrier_slot = null
	ai_timer = randf_range(0.0, 0.25)
	ground_move_intent = Vector3.ZERO
	ground_move_speed = 0.0
	terrain_align_timer = randf_range(0.0, 0.08)
	terrain_sample_timer = randf_range(0.0, 0.045)
	cached_ground_height = spawn_pos.y
	target_ground_pitch = 0.0
	target_ground_roll = 0.0

	tactic_style = p_tactic_style
	tactic_side = p_tactic_side
	tactic_timer = randf_range(1.2, 3.2)
	reposition_timer = 0.0
	shots_before_reposition = randi_range(1, 2)
	shots_since_reposition = 0

	if enemy_type == EnemyConfig.TYPE_LANDING_CRAFT:
		landing_state = 0
		landing_state_timer = 0.0
		landing_deployed = false
		landing_curve_phase = randf_range(0.0, TAU)
		landing_curve_side = -1.0 if randf() < 0.5 else 1.0
		landing_water_height = spawn_pos.y
	elif enemy_type == EnemyConfig.TYPE_BOSS_JET:
		jet_orbit_dir = -1.0 if randf() < 0.5 else 1.0
		jet_altitude = 27.0
		jet_orbit_angle = atan2(spawn_pos.z - bunker_position.z, spawn_pos.x - bunker_position.x)
		jet_pass_radius = 48.0

func clear_carrier() -> void:
	carrier = null
	carrier_slot = null

func stop_ground_intent() -> void:
	ground_move_intent = Vector3.ZERO
	ground_move_speed = 0.0

func register_bunker_shot(enemy_type: int) -> void:
	if enemy_type in [EnemyConfig.TYPE_INFANTRY, EnemyConfig.TYPE_SCOUT, EnemyConfig.TYPE_SHERMAN]:
		shots_since_reposition += 1
		if shots_since_reposition >= shots_before_reposition:
			shots_since_reposition = 0
			shots_before_reposition = randi_range(1, 2)
			reposition_timer = randf_range(1.0, 2.0)

func begin_embark(unit: CharacterBody3D, p_carrier: Node3D, slot: Node3D) -> bool:
	if not unit.is_inside_tree() or not is_instance_valid(p_carrier) or not is_instance_valid(slot):
		return false
	carrier = p_carrier
	carrier_slot = slot
	unit.velocity = Vector3.ZERO
	stop_ground_intent()
	unit.global_position = slot.global_position + Vector3.UP * carrier_foot_offset
	unit.rotation.y = p_carrier.global_rotation.y
	return true

func begin_disembark(unit: CharacterBody3D, ramp_start_pos: Vector3, exit_world_pos: Vector3) -> void:
	carrier_ramp_start = ramp_start_pos
	carrier_exit = exit_world_pos
	carrier_disembark_segment = 0
	carrier_slot = null
	unit.velocity = Vector3.ZERO

func detach_from_carrier(unit: CharacterBody3D) -> void:
	if not is_instance_valid(carrier):
		return
	var destination: Node = carrier.get_parent()
	if is_instance_valid(destination) and unit.get_parent() != destination:
		unit.reparent(destination, true)

# Returns true if disembark finished and carrier_state should become NONE
func step_carrier_motion(unit: CharacterBody3D, carrier_state_val: int, terrain: Node3D, bunker_position: Vector3, delta: float) -> bool:
	if carrier_state_val == 1: # EMBARKED
		if is_instance_valid(carrier) and is_instance_valid(carrier_slot):
			unit.global_position = carrier_slot.global_position + Vector3.UP * carrier_foot_offset
			unit.rotation.y = carrier.global_rotation.y
		return false
	if carrier_state_val != 2: # DISEMBARKING
		return false

	var target: Vector3 = carrier_ramp_start if carrier_disembark_segment == 0 else carrier_exit
	var offset: Vector3 = target - unit.global_position
	var step: float = carrier_walk_speed * delta
	if offset.length() > step:
		unit.global_position += offset.normalized() * step
	else:
		unit.global_position = target
	var terrain_y: float = terrain_height_at(terrain, unit.global_position.x, unit.global_position.z)
	unit.global_position.y = maxf(unit.global_position.y, terrain_y + carrier_foot_offset)
	if unit.global_position.distance_to(target) <= 0.20:
		if carrier_disembark_segment == 0:
			carrier_disembark_segment = 1
		else:
			clear_carrier()
			unit.global_position.y = maxf(carrier_exit.y, terrain_y + carrier_foot_offset)
			stop_ground_intent()
			var to_bunker: Vector3 = bunker_position - unit.global_position
			to_bunker.y = 0.0
			if to_bunker.length_squared() > 0.001:
				unit.rotation.y = atan2(-to_bunker.x, -to_bunker.z)
			return true
	return false

func step_ground_unit(
	unit: CharacterBody3D,
	enemy_type: int,
	terrain: Node3D,
	bunker_position: Vector3,
	move_speed: float,
	stop_distance: float,
	has_attack_token: bool,
	tracks_broken: bool,
	engine_damaged: bool,
	anim_time: float,
	flat_dist: float,
	dir_to_bunker: Vector3,
	visual_root: Node3D,
	turret_node: Node3D,
	leg_l: Node3D,
	leg_r: Node3D,
	wheels: Array[Node3D],
	delta: float
) -> void:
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
		var is_infantry: bool = EnemyConfig.is_infantry(enemy_type)
		var should_move: bool = (not tracks_broken) and (flat_dist > stop_distance or not has_attack_token or reposition_timer > 0.0)
		stop_ground_intent()
		if should_move:
			var movement: Vector3 = Vector3.ZERO
			if reposition_timer > 0.0:
				movement = lateral
			elif is_infantry:
				match tactic_style:
					0:
						movement = (dir_to_bunker * 0.76 + lateral * (0.58 * sin(anim_time * 1.8))).normalized()
					1:
						movement = (dir_to_bunker * 0.82 + lateral * (0.30 + 0.22 * absf(sin(anim_time * 1.15)))).normalized()
						if not has_attack_token and flat_dist <= stop_distance + 7.0:
							movement = lateral
					_:
						movement = (dir_to_bunker * 0.94 + lateral * 0.16).normalized()
			elif has_attack_token:
				movement = dir_to_bunker
			else:
				movement = (dir_to_bunker * 0.56 + lateral * 0.83).normalized()
			ground_move_intent = movement
			var engine_factor: float = 0.50 if (enemy_type == EnemyConfig.TYPE_SHERMAN and engine_damaged) else 1.0
			ground_move_speed = move_speed * engine_factor * (0.42 if reposition_timer > 0.0 and not is_infantry else (0.78 if reposition_timer > 0.0 else 1.0))

	var is_infantry_unit: bool = EnemyConfig.is_infantry(enemy_type)
	var min_standoff: float = 7.5 if is_infantry_unit else 23.0
	var movement_intent: Vector3 = Vector3.ZERO if tracks_broken else ground_move_intent
	if movement_intent.length_squared() > 0.001:
		if flat_dist <= min_standoff + 2.0:
			var inward_component: float = movement_intent.dot(dir_to_bunker)
			if inward_component > 0.0:
				movement_intent -= dir_to_bunker * inward_component
			if flat_dist < min_standoff:
				movement_intent += (-dir_to_bunker) * clampf((min_standoff - flat_dist) * 0.8, 0.0, 1.0)
		if movement_intent.length_squared() > 0.001:
			movement_intent = movement_intent.normalized()
	var desired_velocity: Vector3 = Vector3.ZERO if tracks_broken else movement_intent * ground_move_speed
	var acceleration: float = 8.5 if tracks_broken else (5.5 if is_infantry_unit else 1.25)
	unit.velocity = unit.velocity.lerp(desired_velocity, 1.0 - exp(-acceleration * delta))
	unit.global_position += unit.velocity * delta

	var post_move_offset := Vector3(unit.global_position.x - bunker_position.x, 0.0, unit.global_position.z - bunker_position.z)
	var post_move_radius: float = Vector2(post_move_offset.x, post_move_offset.z).length()
	if post_move_radius < min_standoff:
		var outward: Vector3 = post_move_offset.normalized()
		if outward.length_squared() < 0.001:
			outward = -dir_to_bunker
		unit.global_position.x = bunker_position.x + outward.x * min_standoff
		unit.global_position.z = bunker_position.z + outward.z * min_standoff
		var inward_speed: float = unit.velocity.dot(-outward)
		if inward_speed > 0.0:
			unit.velocity += outward * inward_speed

	terrain_sample_timer -= delta
	if terrain_sample_timer <= 0.0:
		terrain_sample_timer = 0.045
		cached_ground_height = terrain_height_at(terrain, unit.global_position.x, unit.global_position.z)
	unit.global_position.y = cached_ground_height + (0.05 if is_infantry_unit else 0.0)

	var horizontal_speed: float = Vector2(unit.velocity.x, unit.velocity.z).length()
	if not tracks_broken:
		if horizontal_speed > 0.65:
			var travel_dir: Vector3 = Vector3(unit.velocity.x, 0.0, unit.velocity.z).normalized()
			var travel_yaw: float = atan2(-travel_dir.x, -travel_dir.z)
			var turn_rate: float = 6.0 if is_infantry_unit else 0.85
			unit.rotation.y = rotate_toward(unit.rotation.y, travel_yaw, turn_rate * delta)
		elif has_attack_token and flat_dist > 0.5:
			var aim_yaw: float = atan2(-dir_to_bunker.x, -dir_to_bunker.z)
			unit.rotation.y = rotate_toward(unit.rotation.y, aim_yaw, (6.0 if is_infantry_unit else 1.1) * delta)

	var far_visual_lod: bool = flat_dist > 60.0
	var update_visuals: bool = not far_visual_lod or Engine.get_physics_frames() % 3 == 0
	var visual_delta: float = delta * (3.0 if far_visual_lod else 1.0)
	if is_infantry_unit:
		if update_visuals:
			var stride: float = clampf(horizontal_speed / maxf(move_speed, 0.1), 0.0, 1.0)
			if is_instance_valid(leg_l) and is_instance_valid(leg_r):
				var swing: float = sin(anim_time * 11.5) * 0.65 * stride
				leg_l.rotation.x = swing
				leg_r.rotation.x = -swing
			if is_instance_valid(visual_root):
				visual_root.rotation.z = lerpf(visual_root.rotation.z, clampf(-unit.velocity.x * 0.018, -0.10, 0.10), 1.0 - exp(-5.0 * visual_delta))
	else:
		if update_visuals:
			for wheel in wheels:
				if is_instance_valid(wheel):
					wheel.rotation.x -= horizontal_speed * visual_delta * 1.9
			if enemy_type == EnemyConfig.TYPE_SHERMAN:
				terrain_align_timer -= visual_delta
				if terrain_align_timer <= 0.0:
					terrain_align_timer = 0.09
					var terrain_normal: Vector3 = terrain_normal_at(terrain, unit.global_position.x, unit.global_position.z)
					target_ground_pitch = atan2(terrain_normal.z, terrain_normal.y)
					target_ground_roll = -atan2(terrain_normal.x, terrain_normal.y)
				unit.rotation.x = lerp_angle(unit.rotation.x, target_ground_pitch, 1.0 - exp(-3.2 * visual_delta))
				unit.rotation.z = lerp_angle(unit.rotation.z, target_ground_roll, 1.0 - exp(-3.2 * visual_delta))
				if is_instance_valid(turret_node):
					var local_aim: Vector3 = unit.global_transform.basis.inverse() * dir_to_bunker
					var turret_yaw: float = atan2(-local_aim.x, -local_aim.z)
					turret_node.rotation.y = rotate_toward(turret_node.rotation.y, turret_yaw, 1.15 * visual_delta)

# Returns deploy beach position if deployment should be emitted this tick, else Vector3.INF
func step_landing_craft(
	unit: CharacterBody3D,
	move_speed: float,
	anim_time: float,
	bunker_position: Vector3,
	landing_ramp: Node3D,
	landing_gun: Node3D,
	delta: float
) -> Vector3:
	var deploy_pos: Vector3 = Vector3.INF
	if landing_state == 0:
		var curve_target_x: float = sin(anim_time * 0.62 + landing_curve_phase) * 5.5 * landing_curve_side
		var approach_speed: float = move_speed * (0.78 + 0.16 * sin(anim_time * 0.9 + landing_curve_phase))
		unit.global_position.z = move_toward(unit.global_position.z, 43.0, approach_speed * delta)
		unit.global_position.x = move_toward(unit.global_position.x, curve_target_x, move_speed * 0.34 * delta)
		if unit.global_position.z <= 43.2:
			landing_state = 1
			landing_state_timer = 2.0
			if is_instance_valid(landing_ramp):
				var ramp_tween: Tween = unit.create_tween()
				ramp_tween.tween_property(landing_ramp, "rotation:x", 0.0, 1.8).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	elif landing_state == 1:
		landing_state_timer -= delta
		if landing_state_timer <= 0.0 and not landing_deployed:
			landing_deployed = true
			var assault_direction: Vector3 = Vector3(bunker_position.x - unit.global_position.x, 0.0, bunker_position.z - unit.global_position.z).normalized()
			deploy_pos = unit.global_position + assault_direction * 12.5
			landing_state = 2
			landing_state_timer = 2.5
	elif landing_state == 2:
		landing_state_timer = maxf(0.0, landing_state_timer - delta)

	unit.global_position.y = landing_water_height + sin(anim_time * 2.4) * 0.22
	unit.rotation.y = lerp_angle(unit.rotation.y, 0.0, clampf(delta * 2.0, 0.0, 1.0))
	if is_instance_valid(landing_gun):
		var to_bunker := Vector3(bunker_position.x - unit.global_position.x, 0.0, bunker_position.z - unit.global_position.z)
		var desired_yaw: float = atan2(-to_bunker.x, -to_bunker.z)
		landing_gun.rotation.y = lerp_angle(landing_gun.rotation.y, desired_yaw, clampf(delta * 1.8, 0.0, 1.0))
	return deploy_pos

func step_boss_jet(
	unit: CharacterBody3D,
	terrain: Node3D,
	bunker_position: Vector3,
	move_speed: float,
	anim_time: float,
	visual_root: Node3D,
	delta: float
) -> void:
	var angular_speed: float = (move_speed / maxf(jet_pass_radius, 24.0)) * jet_orbit_dir
	jet_orbit_angle += angular_speed * delta
	var dyn_radius: float = jet_pass_radius + sin(anim_time * 0.65) * 18.0
	var next_x: float = bunker_position.x + cos(jet_orbit_angle) * dyn_radius
	var next_z: float = bunker_position.z + sin(jet_orbit_angle) * dyn_radius
	var next_y: float = terrain_height_at(terrain, next_x, next_z) + jet_altitude + sin(anim_time * 1.4) * 5.5
	var next_pos := Vector3(next_x, next_y, next_z)
	var vel: Vector3 = next_pos - unit.global_position
	unit.global_position = next_pos
	if vel.length_squared() > 0.001:
		unit.look_at(unit.global_position + vel.normalized() * 10.0, Vector3.UP)
		if is_instance_valid(visual_root):
			visual_root.rotation.z = lerpf(visual_root.rotation.z, 0.48 * jet_orbit_dir, delta * 3.5)
