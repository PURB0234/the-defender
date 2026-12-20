extends RefCounted

# ==============================================================================
# PLAYER BUNKER — TERRAIN SNAP & STATION GLIDE TRANSITIONS
# ==============================================================================

const EYE_HEIGHT_OFFSET: float = 1.85
const GLIDE_DURATION_SEC: float = 0.55

static func sample_bunker_base_y(
	world_root: Node3D,
	bunker_origin_xz: Vector2,
	bunker_anchor_y: float,
	auto_snap: bool
) -> float:
	if not auto_snap:
		return bunker_anchor_y
	var terrain_node: Node = world_root.find_child("TerrainSystem", true, false) if is_instance_valid(world_root) else null
	if is_instance_valid(terrain_node) and terrain_node.has_method("get_terrain_height"):
		return float(terrain_node.call("get_terrain_height", bunker_origin_xz.x, bunker_origin_xz.y))
	return 0.0

static func resolve_bunker_eye_position(
	world_root: Node3D,
	bunker_origin_xz: Vector2,
	bunker_anchor_y: float,
	auto_snap: bool
) -> Vector3:
	var base_y: float = sample_bunker_base_y(world_root, bunker_origin_xz, bunker_anchor_y, auto_snap)
	return Vector3(bunker_origin_xz.x, base_y + EYE_HEIGHT_OFFSET, bunker_origin_xz.y)

static func resolve_destination(
	world_root: Node3D,
	target_id: String,
	bunker_origin_xz: Vector2,
	bunker_anchor_y: float,
	bunker_initial_yaw: float,
	auto_snap: bool,
	dual_pos: Vector3,
	dual_yaw: float,
	flak88_pos: Vector3,
	flak88_yaw: float
) -> Dictionary:
	if target_id == "dual":
		return {"position": dual_pos, "yaw": dual_yaw}
	if target_id == "flak88":
		return {"position": flak88_pos, "yaw": flak88_yaw}
	var main_pos: Vector3 = resolve_bunker_eye_position(world_root, bunker_origin_xz, bunker_anchor_y, auto_snap)
	return {"position": main_pos, "yaw": bunker_initial_yaw}

static func create_glide_tween(
	owner_node: Node3D,
	start_position: Vector3,
	destination: Vector3,
	start_yaw: float,
	destination_yaw: float,
	on_step: Callable,
	on_complete: Callable
) -> Tween:
	var distance: float = start_position.distance_to(destination)
	var arc_lift: float = 1.8 + clampf(distance * 0.025, 0.0, 0.9)
	var tween: Tween = owner_node.create_tween()
	tween.set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	tween.tween_method(
		on_step.bind(start_position, destination, arc_lift, start_yaw, destination_yaw),
		0.0,
		1.0,
		GLIDE_DURATION_SEC
	)
	tween.tween_callback(on_complete)
	return tween

static func compute_glide_pose(
	t: float,
	start_position: Vector3,
	destination: Vector3,
	arc_lift: float,
	start_yaw: float,
	destination_yaw: float
) -> Dictionary:
	var eased: float = t * t * (3.0 - 2.0 * t)
	var pos: Vector3 = start_position.lerp(destination, eased)
	pos.y += sin(t * PI) * arc_lift
	var yaw: float = lerp_angle(start_yaw, destination_yaw, eased)
	return {"position": pos, "yaw": yaw}
