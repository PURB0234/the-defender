extends RefCounted

# Full-battlefield tactical airspace, relative to the bunker forward axis.
const DEBUG_LOGS: bool = false
const MAP_LIMIT: float = 218.0
const MIN_RELOCATION_DISTANCE: float = 96.0
const MIN_SECTOR_SEPARATION_DEG: float = 42.0
const AZIMUTH_LIMIT_DEG: float = 75.0
const VISIBLE_RANGE_LIMIT: float = 218.0

const _SECTOR_NAMES = [
	"FAR_LEFT", "MID_LEFT", "CENTER_CLOSE", "CENTER_HIGH",
	"MID_RIGHT", "FAR_RIGHT", "DEEP_LEFT", "DEEP_RIGHT"
]
const _SECTOR_ANGLES = [-68.0, -43.0, -12.0, 8.0, 38.0, 66.0, -57.0, 57.0]
const _SECTOR_RANGES = [
	Vector2(165.0, 210.0), Vector2(95.0, 155.0),
	Vector2(48.0, 82.0), Vector2(115.0, 180.0),
	Vector2(95.0, 155.0), Vector2(165.0, 210.0),
	Vector2(175.0, 215.0), Vector2(175.0, 215.0)
]
const _SECTOR_ALTITUDES = [
	Vector2(14.0, 30.0), Vector2(22.0, 42.0),
	Vector2(14.0, 24.0), Vector2(44.0, 68.0),
	Vector2(22.0, 44.0), Vector2(14.0, 32.0),
	Vector2(14.0, 26.0), Vector2(24.0, 48.0)
]

static var _rng: RandomNumberGenerator
static var _rng_ready: bool = false
static var _owners: Dictionary = {}
static var _history: Dictionary = {}
static var _orbit_directions: Dictionary = {}
static var _last_spawn_angle: float = INF
static var _spawn_sequence: int = 0
static var _next_slot: int = 0

static func _ensure_rng() -> void:
	if not _rng_ready:
		_rng = RandomNumberGenerator.new()
		_rng.randomize()
		_rng_ready = true

static func acquire(owner: Node3D, _bunker_pos: Vector3 = Vector3.ZERO) -> Dictionary:
	_ensure_rng()
	if not is_instance_valid(owner):
		return {"lane": -1, "progress": 0.0}
	var key := owner.get_instance_id()
	if not _owners.has(key):
		_owners[key] = weakref(owner)
		_history[key] = []
		_orbit_directions[key] = -1.0 if _rng.randf() < 0.5 else 1.0
	var slot := _next_slot
	_next_slot += 1
	return {"lane": posmod(slot, 8), "progress": 0.0}

static func release(owner: Node3D, _lane: int = -1) -> void:
	if is_instance_valid(owner):
		var key := owner.get_instance_id()
		_owners.erase(key)
		_history.erase(key)
		_orbit_directions.erase(key)

static func clear() -> void:
	_owners.clear()
	_history.clear()
	_orbit_directions.clear()
	_last_spawn_angle = INF
	_spawn_sequence = 0
	_next_slot = 0

static func cleanup_all_lanes() -> void:
	clear()

static func get_active_count() -> int:
	_prune_owners()
	return _owners.size()

static func _prune_owners() -> void:
	for key in _owners.keys():
		var reference: WeakRef = _owners[key]
		if not is_instance_valid(reference.get_ref()):
			_owners.erase(key)
			_history.erase(key)
			_orbit_directions.erase(key)

static func generate_spawn(bunker_pos: Vector3, terrain: Node3D, forward: Vector3) -> Vector3:
	_ensure_rng()
	var direction := _flat_forward(forward)
	var forward_angle := atan2(direction.x, direction.z)
	# Rotate through randomized entry profiles so the first three gunships
	# deliberately cover flank / high-front / opposite-flank instead of clustering.
	var profile := posmod(_spawn_sequence, 4)
	_spawn_sequence += 1
	var angle_band := Vector2(-75.0, -52.0)
	var altitude_band := Vector2(16.0, 28.0)
	match profile:
		1:
			angle_band = Vector2(-18.0, 18.0)
			altitude_band = Vector2(44.0, 64.0)
		2:
			angle_band = Vector2(52.0, 75.0)
			altitude_band = Vector2(16.0, 30.0)
		3:
			angle_band = Vector2(-42.0, 42.0)
			altitude_band = Vector2(28.0, 48.0)

	var chosen_angle := forward_angle
	var best_separation := -1.0
	for attempt in range(32):
		var offset := deg_to_rad(_rng.randf_range(angle_band.x, angle_band.y))
		var candidate_angle := forward_angle + offset
		var separation := absf(wrapf(candidate_angle - _last_spawn_angle, -PI, PI)) if is_finite(_last_spawn_angle) else PI
		if separation >= deg_to_rad(MIN_SECTOR_SEPARATION_DEG):
			chosen_angle = candidate_angle
			best_separation = separation
			break
		if separation > best_separation:
			best_separation = separation
			chosen_angle = candidate_angle
	if best_separation < deg_to_rad(MIN_SECTOR_SEPARATION_DEG) and is_finite(_last_spawn_angle):
		# Preserve separation if a profile band is unusually constrained.
		var left_candidate := forward_angle + deg_to_rad(-AZIMUTH_LIMIT_DEG)
		var right_candidate := forward_angle + deg_to_rad(AZIMUTH_LIMIT_DEG)
		var left_separation := absf(wrapf(left_candidate - _last_spawn_angle, -PI, PI))
		var right_separation := absf(wrapf(right_candidate - _last_spawn_angle, -PI, PI))
		chosen_angle = left_candidate if left_separation >= right_separation else right_candidate
	_last_spawn_angle = chosen_angle

	var radius := _rng.randf_range(190.0, 214.0)
	var point := bunker_pos + Vector3(sin(chosen_angle) * radius, 0.0, cos(chosen_angle) * radius)
	point.x = clampf(point.x, -MAP_LIMIT, MAP_LIMIT)
	point.z = clampf(point.z, -MAP_LIMIT, MAP_LIMIT)
	var agl := _rng.randf_range(altitude_band.x, altitude_band.y)
	point.y = _ground_height(terrain, point.x, point.z) + agl
	return point

static func generate_path(owner: Node3D, bunker_pos: Vector3, terrain: Node3D, forward: Vector3, mode: int = 0) -> Array[Vector3]:
	_ensure_rng()
	_prune_owners()
	var owner_key := owner.get_instance_id() if is_instance_valid(owner) else -1
	var history: Array = _history.get(owner_key, [])
	var current := owner.global_position if is_instance_valid(owner) else bunker_pos + _flat_forward(forward) * 150.0
	var forward_flat := _flat_forward(forward)
	var forward_angle := atan2(forward_flat.x, forward_flat.z)
	var candidates: Array[int] = []
	for sector_index in range(_SECTOR_NAMES.size()):
		if history.has(sector_index):
			continue
		candidates.append(sector_index)
	if candidates.is_empty():
		for sector_index in range(_SECTOR_NAMES.size()):
			candidates.append(sector_index)

	var selected_sector := candidates[_rng.randi_range(0, candidates.size() - 1)]
	var selected_point := current
	var best_distance := -1.0
	var found_valid := false
	for attempt in range(36):
		var sector_index := candidates[_rng.randi_range(0, candidates.size() - 1)]
		var sector_offset := clampf(_SECTOR_ANGLES[sector_index] + _rng.randf_range(-9.0, 9.0), -AZIMUTH_LIMIT_DEG, AZIMUTH_LIMIT_DEG)
		var angle := forward_angle + deg_to_rad(sector_offset)
		var range_band: Vector2 = _SECTOR_RANGES[sector_index]
		var radius := _rng.randf_range(range_band.x, range_band.y)
		var point := bunker_pos + Vector3(sin(angle) * radius, 0.0, cos(angle) * radius)
		point.x = clampf(point.x, -MAP_LIMIT, MAP_LIMIT)
		point.z = clampf(point.z, -MAP_LIMIT, MAP_LIMIT)
		var horizontal_distance := Vector2(point.x - current.x, point.z - current.z).length()
		if horizontal_distance > best_distance:
			best_distance = horizontal_distance
			selected_sector = sector_index
			selected_point = point
		if horizontal_distance >= MIN_RELOCATION_DISTANCE and not _sector_occupied(owner, point):
			selected_sector = sector_index
			selected_point = point
			found_valid = true
			break
	if not found_valid and best_distance < MIN_RELOCATION_DISTANCE:
		# Deterministic sector sweep guarantees a farthest-point fallback if random
		# samples happen to cluster near the current position.
		for sector_index in candidates:
			var fallback_angle := forward_angle + deg_to_rad(_SECTOR_ANGLES[sector_index])
			var fallback_radius: float = _SECTOR_RANGES[sector_index].y
			var fallback_point := bunker_pos + Vector3(sin(fallback_angle) * fallback_radius, 0.0, cos(fallback_angle) * fallback_radius)
			fallback_point.x = clampf(fallback_point.x, -MAP_LIMIT, MAP_LIMIT)
			fallback_point.z = clampf(fallback_point.z, -MAP_LIMIT, MAP_LIMIT)
			var fallback_distance := Vector2(fallback_point.x - current.x, fallback_point.z - current.z).length()
			if fallback_distance > best_distance:
				best_distance = fallback_distance
				selected_sector = sector_index
				selected_point = fallback_point

	var altitude_band: Vector2 = _SECTOR_ALTITUDES[selected_sector]
	var mode_altitude := altitude_band
	if mode == 1: # diagonal rocket dive leg
		mode_altitude = Vector2(28.0, 54.0)
	elif mode == 2: # relocate first, then standoff at the destination
		mode_altitude = Vector2(30.0, 58.0)
	elif mode == 3: # climbing break-away
		mode_altitude = Vector2(42.0, 68.0)
	elif mode == 4: # hard jink with terrain clearance
		mode_altitude = Vector2(20.0, 48.0)
	selected_point.y = _ground_height(terrain, selected_point.x, selected_point.z) + _rng.randf_range(mode_altitude.x, mode_altitude.y)

	# Randomized 3–5 point one-shot leg. The intermediate points create a broad,
	# asymmetric cross-map arc rather than a repeated local orbit.
	var points: Array[Vector3] = [current]
	var start_flat := Vector2(current.x - bunker_pos.x, current.z - bunker_pos.z)
	var end_flat := Vector2(selected_point.x - bunker_pos.x, selected_point.z - bunker_pos.z)
	var side_sign := -1.0 if _rng.randf() < 0.5 else 1.0
	var lateral := Vector2(- (end_flat - start_flat).y, (end_flat - start_flat).x).normalized()
	var travel_direction := Vector3(selected_point.x - current.x, 0.0, selected_point.z - current.z).normalized()
	var current_forward := -owner.global_transform.basis.z if is_instance_valid(owner) else forward_flat
	current_forward.y = 0.0
	current_forward = current_forward.normalized()
	var straight_leg := current_forward.dot(travel_direction) >= cos(deg_to_rad(15.0))
	var curve_strength := _rng.randf_range(0.015, 0.045) * start_flat.distance_to(end_flat) if straight_leg else _rng.randf_range(0.10, 0.24) * start_flat.distance_to(end_flat)
	var point_count := 2 if straight_leg else _rng.randi_range(3, 4)
	for i in range(1, point_count):
		var t := float(i) / float(point_count)
		var base := current.lerp(selected_point, t)
		var arc := lateral * side_sign * curve_strength * sin(PI * t) * _rng.randf_range(0.65, 1.25)
		var intermediate := base + Vector3(arc.x, _rng.randf_range(-9.0, 14.0), arc.y)
		intermediate = constrain_point(intermediate, bunker_pos, forward_flat)
		var agl := maxf(_minimum_relocation_clearance(mode), intermediate.y - _ground_height(terrain, intermediate.x, intermediate.z))
		intermediate.y = _ground_height(terrain, intermediate.x, intermediate.z) + agl
		points.append(intermediate)
	points.append(selected_point)

	if owner_key >= 0:
		var updated_history: Array = history.duplicate()
		updated_history.push_front(selected_sector)
		while updated_history.size() > 2:
			updated_history.pop_back()
		_history[owner_key] = updated_history
		_orbit_directions[owner_key] = side_sign
	if DEBUG_LOGS:
		print("[FlightLanes] %s -> %s | relocate %.1fm | mode=%d" % [_SECTOR_NAMES[selected_sector], str(selected_point), Vector2(selected_point.x - current.x, selected_point.z - current.z).length(), mode])
	return points

static func _minimum_relocation_clearance(mode: int) -> float:
	return 14.0 if mode == 1 or mode == 4 else 18.0

static func _sector_occupied(owner: Node3D, point: Vector3) -> bool:
	if not is_instance_valid(owner) or not owner.is_inside_tree():
		return false
	for candidate in owner.get_tree().get_nodes_in_group("helicopters"):
		if candidate == owner or not is_instance_valid(candidate) or not (candidate is Node3D):
			continue
		var other := candidate as Node3D
		if Vector2(other.global_position.x - point.x, other.global_position.z - point.z).length() < 58.0:
			return true
	return false

static func constrain_point(point: Vector3, bunker_pos: Vector3, forward: Vector3) -> Vector3:
	var forward_flat := _flat_forward(forward)
	var forward_angle := atan2(forward_flat.x, forward_flat.z)
	var offset := Vector2(point.x - bunker_pos.x, point.z - bunker_pos.z)
	var radius := clampf(offset.length(), 45.0, VISIBLE_RANGE_LIMIT)
	var angle := forward_angle
	if offset.length_squared() > 0.001:
		angle = atan2(offset.x, offset.y)
	var relative_angle := clampf(wrapf(angle - forward_angle, -PI, PI), deg_to_rad(-AZIMUTH_LIMIT_DEG), deg_to_rad(AZIMUTH_LIMIT_DEG))
	var constrained_angle := forward_angle + relative_angle
	return Vector3(bunker_pos.x + sin(constrained_angle) * radius, point.y, bunker_pos.z + cos(constrained_angle) * radius)

static func sample(lane: int, progress: float) -> Vector3:
	var angle := TAU * float(posmod(lane, 8)) / 8.0 + progress * 0.001
	return Vector3(sin(angle) * 110.0, 30.0, cos(angle) * 110.0)

static func sample_ahead(lane: int, progress: float, distance: float = 6.0) -> Vector3:
	return sample(lane, progress + distance)

static func length(_lane: int) -> float:
	return 420.0

static func is_attack_zone(_lane: int, _progress: float) -> bool:
	return true

static func _flat_forward(forward: Vector3) -> Vector3:
	var flat := Vector3(forward.x, 0.0, forward.z)
	if flat.length_squared() < 0.001:
		return Vector3(0.0, 0.0, -1.0)
	return flat.normalized()

static func _ground_height(terrain: Node3D, x: float, z: float) -> float:
	if is_instance_valid(terrain) and terrain.has_method("get_terrain_height"):
		var ground := float(terrain.call("get_terrain_height", x, z))
		if bool(terrain.get("_has_ocean")) and z > 38.0:
			ground = maxf(ground, float(terrain.get("_water_level")))
		return ground
	return 0.0
