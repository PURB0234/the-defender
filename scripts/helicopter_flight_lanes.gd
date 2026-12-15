extends RefCounted

const DEBUG_LOGS: bool = false

const LANE_COUNT: int = 6
const ATTACK_ZONE_HALF_LENGTH: float = 95.0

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
		var side: float = 1.0 if lane % 2 == 0 else -1.0
		var local_points: Array[Vector3] = []
		var attack_target := Vector2.ZERO

		match lane:
			0, 1:
				# Wide sweeping gunrun: diagonal battlefield crossing followed by an ocean-side turn.
				local_points = [
					Vector3(side * 135.0, 30.0, 125.0),
					Vector3(side * 55.0, 21.0, 56.0),
					Vector3(side * 8.0, 20.5, 52.0),
					Vector3(-side * 45.0, 22.0, 62.0),
					Vector3(-side * 135.0, 30.0, 118.0),
					Vector3(-side * 42.0, 32.0, 145.0),
					Vector3(side * 88.0, 32.0, 145.0)
				]
				attack_target = Vector2(0.0, 59.0)
			2, 3:
				# Broad figure-eight with two diagonal lobes and continuously changing arrival heading.
				for point_index in range(8):
					var angle: float = TAU * float(point_index) / 8.0
					var x: float = 145.0 * sin(angle) * side
					var z: float = 108.0 + 47.0 * sin(2.0 * angle)
					var y: float = 34.0 + 6.0 * cos(2.0 * angle + (0.25 if side < 0.0 else 0.0))
					local_points.append(Vector3(x, y, z))
				attack_target = Vector2(0.0, 84.0)
			4, 5:
				# High perimeter patrol/strafe with a broad turn at the far ocean edge.
				local_points = [
					Vector3(-side * 140.0, 42.0, 165.0),
					Vector3(-side * 150.0, 39.0, 118.0),
					Vector3(-side * 118.0, 45.0, 75.0),
					Vector3(side * 118.0, 50.0, 75.0),
					Vector3(side * 150.0, 43.0, 118.0),
					Vector3(side * 140.0, 48.0, 165.0)
				]
				attack_target = Vector2(0.0, 91.0)

		var curve := Curve3D.new()
		curve.closed = true
		curve.bake_interval = 0.35
		_append_smooth_combat_curve(curve, bunker_pos, local_points)
		_curves.append(curve)

		var curve_length: float = curve.get_baked_length()
		var best_distance: float = INF
		var best_progress: float = 0.0
		var samples: int = maxi(1, int(ceil(curve_length / 0.35)))
		var lane_min := Vector3(INF, INF, INF)
		var lane_max := Vector3(-INF, -INF, -INF)
		for sample_index in range(samples):
			var sample_progress: float = curve_length * float(sample_index) / float(samples)
			var sample: Vector3 = curve.sample_baked(sample_progress)
			var relative_sample: Vector3 = sample - bunker_pos
			lane_min = Vector3(minf(lane_min.x, relative_sample.x), minf(lane_min.y, relative_sample.y), minf(lane_min.z, relative_sample.z))
			lane_max = Vector3(maxf(lane_max.x, relative_sample.x), maxf(lane_max.y, relative_sample.y), maxf(lane_max.z, relative_sample.z))
			var distance: float = Vector2(relative_sample.x, relative_sample.z).distance_to(attack_target)
			if distance < best_distance:
				best_distance = distance
				best_progress = sample_progress
		_attack_centers.append(best_progress)
		if DEBUG_LOGS:
			print("[HeliLanes] Lane %d relative bounds X=%.1f..%.1f Y=%.1f..%.1f Z=%.1f..%.1f (length=%.1f m)." % [lane, lane_min.x, lane_max.x, lane_min.y, lane_max.y, lane_min.z, lane_max.z, curve_length])


static func _append_smooth_combat_curve(curve: Curve3D, bunker_pos: Vector3, local_points: Array[Vector3]) -> void:
	var count: int = local_points.size()
	for point_index in range(count):
		var local_point: Vector3 = local_points[point_index]
		var previous_point: Vector3 = local_points[(point_index - 1 + count) % count]
		var next_point: Vector3 = local_points[(point_index + 1) % count]
		var tangent: Vector3 = (next_point - previous_point) * 0.16
		curve.add_point(bunker_pos + local_point, -tangent, tangent)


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
