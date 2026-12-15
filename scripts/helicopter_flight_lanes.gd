extends RefCounted

const LANE_COUNT: int = 6
const ATTACK_ZONE_HALF_LENGTH: float = 30.0

static var _curves: Array[Curve3D] = []
static var _lane_owners: Array = []
static var _attack_centers: Array[float] = []

static func _ensure_built(bunker_pos: Vector3) -> void:
	if _curves.size() == LANE_COUNT:
		return
	_curves.clear()
	_lane_owners.clear()
	_attack_centers.clear()
	for lane in range(LANE_COUNT):
		_lane_owners.append([])
	for lane in range(LANE_COUNT):
		var rx: float = [8.0, 10.0, 12.0, 15.0, 18.0, 20.0][lane]
		var rz: float = [12.0, 14.0, 16.0, 18.0, 20.0, 22.0][lane]
		var base_altitude: float = [22.0, 24.0, 29.0, 32.0, 40.0, 43.0][lane]
		var center_x: float = [-4.0, 4.0, -6.0, 6.0, -8.0, 8.0][lane]
		var center_z: float = 68.0
		var curve := Curve3D.new()
		curve.closed = true
		curve.bake_interval = 0.5
		for point_index in range(8):
			var angle := -PI * 0.5 + TAU * float(point_index) / 8.0
			var point := Vector3(
				bunker_pos.x + center_x + cos(angle) * rx,
				bunker_pos.y + base_altitude + sin(angle) * (1.8 if lane < 2 else (2.4 if lane < 4 else 3.0)),
				bunker_pos.z + center_z + sin(angle) * rz
			)
			var tangent := Vector3(-sin(angle) * rx, cos(angle) * 2.0, cos(angle) * rz)
			var handle := tangent * 0.265
			curve.add_point(point, -handle, handle)
		_curves.append(curve)
		var length := curve.get_baked_length()
		var target := Vector2(bunker_pos.x + center_x, bunker_pos.z + center_z - rz)
		var best_distance := INF
		var best_progress := 0.0
		var samples := maxi(1, int(ceil(length / 0.5)))
		for sample_index in range(samples):
			var progress := length * float(sample_index) / float(samples)
			var sample := curve.sample_baked(progress)
			var distance := Vector2(sample.x, sample.z).distance_to(target)
			if distance < best_distance:
				best_distance = distance
				best_progress = progress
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
			return {"lane": lane, "progress": _curves[lane].get_baked_length() * 0.5}

	var overflow_lane := int(owner.get_instance_id() % LANE_COUNT)
	var owners: Array = _lane_owners[overflow_lane]
	var curve_length := _curves[overflow_lane].get_baked_length()
	var slot_index := owners.size()
	owners.append(owner)
	var base_progress := curve_length * 0.5
	if slot_index > 0:
		var first_owner := owners[0] as Node3D
		if is_instance_valid(first_owner):
			var stored_progress: Variant = first_owner.get("_heli_lane_progress")
			if stored_progress is float or stored_progress is int:
				base_progress = float(stored_progress)
	return {"lane": overflow_lane, "progress": fposmod(base_progress + curve_length * 0.5 * float(slot_index), curve_length)}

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

static func cleanup_all_lanes() -> void:
	clear()

static func get_curve(lane: int) -> Curve3D:
	if _curves.size() != LANE_COUNT:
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
	if _curves.size() != LANE_COUNT:
		_ensure_built(Vector3.ZERO)
	var safe_lane := clampi(lane, 0, LANE_COUNT - 1)
	var curve_length := _curves[safe_lane].get_baked_length()
	var delta := absf(fposmod(progress - _attack_centers[safe_lane] + curve_length * 0.5, curve_length) - curve_length * 0.5)
	return delta <= ATTACK_ZONE_HALF_LENGTH
