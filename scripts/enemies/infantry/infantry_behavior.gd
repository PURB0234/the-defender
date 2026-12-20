extends RefCounted

# ==============================================================================
# ENEMIES / INFANTRY — TACTICAL MOVEMENT, STRIDE ANIMATION & ARM RECOIL
# ==============================================================================

const EnemyTerrainUtils = preload("res://scripts/enemies/shared/enemy_terrain_utils.gd")

const MIN_STANDOFF: float = 7.5
const FOOT_GROUND_OFFSET: float = 0.05

var tactic_style: int = 0
var tactic_side: float = 1.0
var tactic_timer: float = 0.0
var reposition_timer: float = 0.0
var shots_before_reposition: int = 2
var shots_since_reposition: int = 0

var ai_timer: float = 0.0
var move_intent: Vector3 = Vector3.ZERO
var move_speed_cmd: float = 0.0
var terrain_sample_timer: float = 0.0
var cached_ground_height: float = 0.0

var leg_l: Node3D = null
var leg_r: Node3D = null
var arm_l: Node3D = null
var arm_r: Node3D = null

func reset(spawn_y: float, p_tactic_style: int, p_tactic_side: float) -> void:
	tactic_style = p_tactic_style
	tactic_side = p_tactic_side
	tactic_timer = randf_range(1.2, 3.2)
	reposition_timer = 0.0
	shots_before_reposition = randi_range(1, 2)
	shots_since_reposition = 0
	ai_timer = randf_range(0.0, 0.25)
	move_intent = Vector3.ZERO
	move_speed_cmd = 0.0
	terrain_sample_timer = randf_range(0.0, 0.045)
	cached_ground_height = spawn_y

func bind_limbs(limbs: Dictionary) -> void:
	leg_l = limbs.get("leg_l") as Node3D
	leg_r = limbs.get("leg_r") as Node3D
	arm_l = limbs.get("arm_l") as Node3D
	arm_r = limbs.get("arm_r") as Node3D

func stop_intent() -> void:
	move_intent = Vector3.ZERO
	move_speed_cmd = 0.0

func register_shot() -> void:
	shots_since_reposition += 1
	if shots_since_reposition >= shots_before_reposition:
		shots_since_reposition = 0
		shots_before_reposition = randi_range(1, 2)
		reposition_timer = randf_range(1.0, 2.0)

func play_fire_recoil(unit: Node) -> void:
	if not is_instance_valid(arm_l) or not is_instance_valid(arm_r):
		return
	var arm_tween: Tween = unit.create_tween()
	arm_tween.tween_property(arm_l, "rotation:x", -0.14, 0.06)
	arm_tween.parallel().tween_property(arm_r, "rotation:x", -0.14, 0.06)
	arm_tween.tween_property(arm_l, "rotation:x", 0.0, 0.12)
	arm_tween.parallel().tween_property(arm_r, "rotation:x", 0.0, 0.12)

func step(
	unit: CharacterBody3D,
	terrain: Node3D,
	bunker_position: Vector3,
	move_speed: float,
	stop_distance: float,
	has_attack_token: bool,
	anim_time: float,
	flat_dist: float,
	dir_to_bunker: Vector3,
	visual_root: Node3D,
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
		var should_move: bool = flat_dist > stop_distance or not has_attack_token or reposition_timer > 0.0
		stop_intent()
		if should_move:
			var movement: Vector3 = Vector3.ZERO
			if reposition_timer > 0.0:
				movement = lateral
			else:
				match tactic_style:
					0:
						movement = (dir_to_bunker * 0.76 + lateral * (0.58 * sin(anim_time * 1.8))).normalized()
					1:
						movement = (dir_to_bunker * 0.82 + lateral * (0.30 + 0.22 * absf(sin(anim_time * 1.15)))).normalized()
						if not has_attack_token and flat_dist <= stop_distance + 7.0:
							movement = lateral
					_:
						movement = (dir_to_bunker * 0.94 + lateral * 0.16).normalized()
			move_intent = movement
			move_speed_cmd = move_speed * (0.78 if reposition_timer > 0.0 else 1.0)

	var movement_intent: Vector3 = move_intent
	if movement_intent.length_squared() > 0.001:
		if flat_dist <= MIN_STANDOFF + 2.0:
			var inward_component: float = movement_intent.dot(dir_to_bunker)
			if inward_component > 0.0:
				movement_intent -= dir_to_bunker * inward_component
			if flat_dist < MIN_STANDOFF:
				movement_intent += (-dir_to_bunker) * clampf((MIN_STANDOFF - flat_dist) * 0.8, 0.0, 1.0)
		if movement_intent.length_squared() > 0.001:
			movement_intent = movement_intent.normalized()

	var desired_velocity: Vector3 = movement_intent * move_speed_cmd
	unit.velocity = unit.velocity.lerp(desired_velocity, 1.0 - exp(-5.5 * delta))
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
	unit.global_position.y = cached_ground_height + FOOT_GROUND_OFFSET

	var horizontal_speed: float = Vector2(unit.velocity.x, unit.velocity.z).length()
	if horizontal_speed > 0.65:
		var travel_dir: Vector3 = Vector3(unit.velocity.x, 0.0, unit.velocity.z).normalized()
		var travel_yaw: float = atan2(-travel_dir.x, -travel_dir.z)
		unit.rotation.y = rotate_toward(unit.rotation.y, travel_yaw, 6.0 * delta)
	elif has_attack_token and flat_dist > 0.5:
		var aim_yaw: float = atan2(-dir_to_bunker.x, -dir_to_bunker.z)
		unit.rotation.y = rotate_toward(unit.rotation.y, aim_yaw, 6.0 * delta)

	var far_visual_lod: bool = flat_dist > 60.0
	var update_visuals: bool = not far_visual_lod or Engine.get_physics_frames() % 3 == 0
	var visual_delta: float = delta * (3.0 if far_visual_lod else 1.0)
	if update_visuals:
		var stride: float = clampf(horizontal_speed / maxf(move_speed, 0.1), 0.0, 1.0)
		if is_instance_valid(leg_l) and is_instance_valid(leg_r):
			var swing: float = sin(anim_time * 11.5) * 0.65 * stride
			leg_l.rotation.x = swing
			leg_r.rotation.x = -swing
		if is_instance_valid(visual_root):
			visual_root.rotation.z = lerpf(visual_root.rotation.z, clampf(-unit.velocity.x * 0.018, -0.10, 0.10), 1.0 - exp(-5.0 * visual_delta))
