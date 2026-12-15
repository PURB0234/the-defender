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
		var points: Array[Vector3] = []

		match lane:
			0, 1:
				# Wide, diagonal gunrun approach: tangent naturally points toward the bunker.
				points = [
					Vector3(-48.0 * side, 28.0, 108.0),
					Vector3(-22.0 * side, 21.0, 56.0),
					Vector3(18.0 * side, 25.0, 68.0),
					Vector3(32.0 * side, 28.0, 112.0),
					Vector3(12.0 * side, 27.0, 136.0),
					Vector3(-24.0 * side, 24.0, 134.0),
					Vector3(-56.0 * side, 23.0, 126.0),
					Vector3(-62.0 * side, 25.0, 116.0)
				]
			2, 3:
				# Wider mid-altitude sweep with a second diagonal attack leg.
				points = [
					Vector3(-56.0 * side, 38.0, 130.0),
					Vector3(-34.0 * side, 28.0, 64.0),
					Vector3(24.0 * side, 31.0, 70.0),
					Vector3(52.0 * side, 38.0, 98.0),
					Vector3(48.0 * side, 36.0, 128.0),
					Vector3(10.0 * side, 34.0, 136.0),
					Vector3(-34.0 * side, 34.0, 134.0),
					Vector3(-58.0 * side, 36.0, 132.0)
				]
			_:
				var radius_x := 50.0 if lane == 4 else 58.0
				var center_x := -5.0 if lane == 4 else 5.0
				var center_z := 106.0
				var radius_z := 30.0
				for point_index in range(8):
					var angle := PI * 0.5 - TAU * float(point_index) / 8.0
					var altitude := 44.0 + sin(angle) * 6.0
					points.append(Vector3(
						center_x + cos(angle) * radius_x,
						altitude,
						center_z + sin(angle) * radius_z
					))

		var curve := Curve3D.new()
		curve.closed = true
		curve.bake_interval = 0.35
		for point_index in range(points.size()):
			var previous: Vector3 = points[posmod(point_index - 1, points.size())]
			var point: Vector3 = points[point_index]
			var next: Vector3 = points[(point_index + 1) % points.size()]
			var incoming := (point - previous).normalized()
			var outgoing := (next - point).normalized()
			var tangent := (incoming + outgoing).normalized()
			if tangent.length_squared() < 0.001:
				tangent = outgoing
			var handle_length := minf(point.distance_to(previous), point.distance_to(next)) * 0.35
			var handle := tangent * handle_length
			curve.add_point(bunker_pos + point, -handle, handle)

		_curves.append(curve)

		var attack_target := Vector2.ZERO
		match lane:
			0:
				attack_target = Vector2(-35.0, 82.0)
			1:
				attack_target = Vector2(35.0, 82.0)
			2:
				attack_target = Vector2(-45.0, 97.0)
			3:
				attack_target = Vector2(45.0, 97.0)
			4:
				attack_target = Vector2(-5.0, 76.0)
			5:
				attack_target = Vector2(5.0, 76.0)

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
