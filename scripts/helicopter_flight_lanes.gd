extends RefCounted

const LANE_COUNT: int = 6
const ATTACK_ZONE_HALF_LENGTH: float = 30.0

static var _curves: Array[Curve3D] = []
static var _lane_owners: Array = []
static var _attack_centers: Array[float] = []
static var _built_bunker_pos: Vector3 = Vector3.ZERO
static var _has_built: bool = false


static func _ensure_built(bunker_pos: Vector3) -> void:
	if _has_built and _built_bunker_pos.is_equal_approx(bunker_pos) and _curves.size() == LANE_COUNT:
		return

	_curves.clear()
	_lane_owners.clear()
	_attack_centers.clear()
	_built_bunker_pos = bunker_pos
	_has_built = true

	for lane in range(LANE_COUNT):
		_lane_owners.append([])

	for lane in range(LANE_COUNT):
		var side := 1.0 if lane % 2 == 0 else -1.0
		var center_x := 0.0
		var center_z := 0.0
		var half_straight := 0.0
		var turn_radius := 0.0
		var altitude := 0.0
		var attack_target := Vector2.ZERO

		match lane:
			0, 1:
				# Low gunrun racetrack: 27 m end turns and a diagonal forward attack leg.
				center_x = -4.0 * side
				center_z = 82.0
				half_straight = 36.0
				turn_radius = 27.0
				altitude = 24.0
				attack_target = Vector2(-63.0 * side, 68.5)
			2, 3:
				# Mid-altitude racetrack, with the same smooth 27 m turn radius.
				center_x = -6.0 * side
				center_z = 95.0
				half_straight = 25.0
				turn_radius = 27.0
				altitude = 33.0
				attack_target = Vector2(-54.0 * side, 81.5)
			4, 5:
				# High overwatch racetrack: 30 m end turns; it can decelerate into a hover.
				center_x = -5.0 * side
				center_z = 106.0
				half_straight = 30.0
				turn_radius = 30.0
				altitude = 44.0
				attack_target = Vector2(-5.0 * side, 76.0)

		var curve := Curve3D.new()
		curve.closed = true
		curve.bake_interval = 0.35
		_append_stadium_curve(
			curve,
			bunker_pos,
			center_x,
			center_z,
			half_straight,
			turn_radius,
			altitude,
			side
		)
		_curves.append(curve)

		var curve_length := curve.get_baked_length()
		var best_distance := INF
		var best_progress := 0.0
		var samples := maxi(1, int(ceil(curve_length / 0.35)))
		for sample_index in range(samples):
			var sample_progress := curve_length * float(sample_index) / float(samples)
			var sample := curve.sample_baked(sample_progress)
			var distance := Vector2(sample.x - bunker_pos.x, sample.z - bunker_pos.z).distance_to(attack_target)
			if distance < best_distance:
				best_distance = distance
				best_progress = sample_progress
		_attack_centers.append(best_progress)


static func _append_stadium_curve(
	curve: Curve3D,
	bunker_pos: Vector3,
	center_x: float,
	center_z: float,
	half_straight: float,
	turn_radius: float,
	altitude: float,
	side: float
) -> void:
	# Start at the rear/top-left junction so spawn approach enters the loop from +Z.
	# The six anchors form two straight legs and four exact cubic quarter-circle turns.
	var quarter_turn_handle := turn_radius * 0.55228475
	var straight_handle := half_straight * 2.0 / 3.0
	var altitude_offsets: Array[float] = [4.5, -2.5, -2.5, -2.5, 2.0, 4.5]
	var local_points: Array[Vector3] = [
		Vector3(-half_straight, altitude_offsets[0], turn_radius),
		Vector3(-half_straight - turn_radius, altitude_offsets[1], 0.0),
		Vector3(-half_straight, altitude_offsets[2], -turn_radius),
		Vector3(half_straight, altitude_offsets[3], -turn_radius),
		Vector3(half_straight + turn_radius, altitude_offsets[4], 0.0),
		Vector3(half_straight, altitude_offsets[5], turn_radius)
	]
	var in_handles: Array[Vector3] = [
		Vector3(straight_handle, 0.0, 0.0),
		Vector3(0.0, 0.0, quarter_turn_handle),
		Vector3(-quarter_turn_handle, 0.0, 0.0),
		Vector3(-straight_handle, 0.0, 0.0),
		Vector3(0.0, 0.0, -quarter_turn_handle),
		Vector3(quarter_turn_handle, 0.0, 0.0)
	]
	var out_handles: Array[Vector3] = [
		Vector3(-quarter_turn_handle, 0.0, 0.0),
		Vector3(0.0, 0.0, -quarter_turn_handle),
		Vector3(straight_handle, 0.0, 0.0),
		Vector3(quarter_turn_handle, 0.0, 0.0),
		Vector3(0.0, 0.0, quarter_turn_handle),
		Vector3(-straight_handle, 0.0, 0.0)
	]

	for point_index in range(local_points.size()):
		var local_point := local_points[point_index]
		var point := Vector3(
			bunker_pos.x + center_x + local_point.x * side,
			bunker_pos.y + altitude + local_point.y,
			bunker_pos.z + center_z + local_point.z
		)
		var previous_index := (point_index - 1 + local_points.size()) % local_points.size()
		var next_index := (point_index + 1) % local_points.size()
		var in_handle := in_handles[point_index]
		var out_handle := out_handles[point_index]
		in_handle.x *= side
		out_handle.x *= side
		in_handle.y = (local_points[previous_index].y - local_point.y) * 0.35
		out_handle.y = (local_points[next_index].y - local_point.y) * 0.35
		curve.add_point(point, in_handle, out_handle)


static func acquire(owner: Node3D, bunker_pos: Vector3 = Vector3.ZERO) -> Dictionary:
	_ensure_built(bunker_pos)
	if not is_instance_valid(owner):
		return {"lane": -1, "progress": 0.0}

	for lane in range(LANE_COUNT):
		_prune_lane(lane)
		var lane_owners: Array = _lane_owners[lane]
		if lane_owners.is_empty():
			lane_owners.append(owner)
			return {"lane": lane, "progress": 0.0}

	var overflow_lane := int(owner.get_instance_id() % LANE_COUNT)
	var owners: Array = _lane_owners[overflow_lane]
	var curve_length := _curves[overflow_lane].get_baked_length()
	var slot_index := owners.size()
	owners.append(owner)
	var base_progress := 0.0
	if slot_index > 0:
		var first_owner := owners[0] as Node3D
		if is_instance_valid(first_owner):
			var stored_progress: Variant = first_owner.get("_heli_lane_progress")
			if stored_progress is float or stored_progress is int:
				base_progress = float(stored_progress)
	return {
		"lane": overflow_lane,
		"progress": fposmod(base_progress + curve_length * 0.5 * float(slot_index), curve_length)
	}


static func _prune_lane(lane: int) -> void:
	var owners: Array = _lane_owners[lane]
	for index in range(owners.size() - 1, -1, -1):
		if not is_instance_valid(owners[index]):
			owners.remove_at(index)


static func release(owner: Node3D, lane: int) -> void:
	if lane < 0 or lane >= _lane_owners.size():
		return
	var owners: Array = _lane_owners[lane]
	for index in range(owners.size() - 1, -1, -1):
		if not is_instance_valid(owners[index]) or owners[index] == owner:
			owners.remove_at(index)


static func clear() -> void:
	_lane_owners.clear()
	_curves.clear()
	_attack_centers.clear()
	_built_bunker_pos = Vector3.ZERO
	_has_built = false


static func cleanup_all_lanes() -> void:
	clear()


static func get_curve(lane: int) -> Curve3D:
	if not _has_built or _curves.size() != LANE_COUNT:
		_ensure_built(Vector3.ZERO)
	return _curves[clampi(lane, 0, LANE_COUNT - 1)]


static func sample(lane: int, progress: float) -> Vector3:
	var curve := get_curve(lane)
	return curve.sample_baked(fposmod(progress, curve.get_baked_length()))


static func sample_ahead(lane: int, progress: float, distance: float = 6.0) -> Vector3:
	var curve := get_curve(lane)
	return curve.sample_baked(fposmod(progress + distance, curve.get_baked_length()))


static func length(lane: int) -> float:
	return get_curve(lane).get_baked_length()


static func is_attack_zone(lane: int, progress: float) -> bool:
	if not _has_built or _curves.size() != LANE_COUNT:
		_ensure_built(Vector3.ZERO)
	var safe_lane := clampi(lane, 0, LANE_COUNT - 1)
	var curve_length := _curves[safe_lane].get_baked_length()
	var delta := absf(fposmod(progress - _attack_centers[safe_lane] + curve_length * 0.5, curve_length) - curve_length * 0.5)
	return delta <= ATTACK_ZONE_HALF_LENGTH
