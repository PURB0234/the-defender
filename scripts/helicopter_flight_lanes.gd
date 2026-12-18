extends RefCounted

# Full 360-degree tactical airspace around the bunker.
const DEBUG_LOGS: bool = false
const MAP_LIMIT: float = 225.0
const MIN_RELOCATION_DISTANCE: float = 95.0
const MIN_SPAWN_SEPARATION_DEG: float = 50.0
const INNER_EXCLUSION_RADIUS: float = 48.0
const SPAWN_RADIUS_MIN: float = 310.0
const SPAWN_RADIUS_MAX: float = 690.0
const TERRAIN_HALF_SIZE: float = 235.0

const _SECTOR_NAMES: Array[String] = [
	"NORTH", "NORTH_EAST", "EAST", "SOUTH_EAST",
	"SOUTH_REAR", "SOUTH_WEST", "WEST", "NORTH_WEST"
]
const _SECTOR_ANGLES: Array[float] = [
	-157.5, -112.5, -67.5, -22.5, 22.5, 67.5, 112.5, 157.5
]
const _ALTITUDE_BANDS: Array[Vector2] = [
	Vector2(16.0, 28.0), Vector2(28.0, 48.0), Vector2(48.0, 74.0)
]

static var _rng: RandomNumberGenerator
static var _rng_ready: bool = false
static var _owners: Dictionary = {}
static var _history: Dictionary = {}
static var _orbit_directions: Dictionary = {}
static var _roaming_styles: Dictionary = {}
static var _last_spawn_angle: float = INF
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
	var key: int = owner.get_instance_id()
	if not _owners.has(key):
		_owners[key] = weakref(owner)
		_history[key] = []
		_orbit_directions[key] = -1.0 if _rng.randf() < 0.5 else 1.0
		_roaming_styles[key] = _rng.randi_range(0, 2)
	var slot: int = _next_slot
	_next_slot += 1
	return {"lane": posmod(slot, 8), "progress": 0.0}

static func release(owner: Node3D, _lane: int = -1) -> void:
	if not is_instance_valid(owner):
		return
	var key: int = owner.get_instance_id()
	_owners.erase(key)
	_history.erase(key)
	_orbit_directions.erase(key)
	_roaming_styles.erase(key)

static func clear() -> void:
	_owners.clear()
	_history.clear()
	_orbit_directions.clear()
	_roaming_styles.clear()
	_last_spawn_angle = INF
	_next_slot = 0

static func cleanup_all_lanes() -> void:
	clear()

static func get_active_count() -> int:
	_prune_owners()
	return _owners.size()

static func _prune_owners() -> void:
	for key: Variant in _owners.keys():
		var reference: WeakRef = _owners[key]
		if not is_instance_valid(reference.get_ref()):
			_owners.erase(key)
			_history.erase(key)
			_orbit_directions.erase(key)
			_roaming_styles.erase(key)

static func generate_spawn(bunker_pos: Vector3, terrain: Node3D, _forward: Vector3) -> Vector3:
	_ensure_rng()
	var chosen_angle: float = _rng.randf_range(0.0, TAU)
	var best_separation: float = -1.0
	for attempt: int in range(64):
		var candidate_angle: float = _rng.randf_range(0.0, TAU)
		var separation: float = absf(wrapf(candidate_angle - _last_spawn_angle, -PI, PI)) if is_finite(_last_spawn_angle) else PI
		if separation >= deg_to_rad(MIN_SPAWN_SEPARATION_DEG):
			chosen_angle = candidate_angle
			best_separation = separation
			break
		if separation > best_separation:
			best_separation = separation
			chosen_angle = candidate_angle
	if best_separation < deg_to_rad(MIN_SPAWN_SEPARATION_DEG) and is_finite(_last_spawn_angle):
		chosen_angle = wrapf(_last_spawn_angle + deg_to_rad(MIN_SPAWN_SEPARATION_DEG + _rng.randf_range(0.0, 35.0)), 0.0, TAU)
	_last_spawn_angle = chosen_angle

	var active_fog_end: float = _get_active_fog_end(terrain)
	active_fog_end = minf(active_fog_end, SPAWN_RADIUS_MAX - 85.0)
	var spawn_radius_min: float = maxf(SPAWN_RADIUS_MIN, active_fog_end + 35.0)
	var spawn_radius_max: float = maxf(spawn_radius_min + 20.0, minf(SPAWN_RADIUS_MAX, active_fog_end + 85.0))
	var radius: float = _rng.randf_range(spawn_radius_min, spawn_radius_max)
	var point: Vector3 = bunker_pos + Vector3(sin(chosen_angle) * radius, 0.0, cos(chosen_angle) * radius)
	var edge_x: float = clampf(point.x, -TERRAIN_HALF_SIZE, TERRAIN_HALF_SIZE)
	var edge_z: float = clampf(point.z, -TERRAIN_HALF_SIZE, TERRAIN_HALF_SIZE)
	var boundary_ground: float = _ground_height(terrain, edge_x, edge_z)
	var spawn_agl: float = _rng.randf_range(28.0, 85.0)
	point.y = boundary_ground + spawn_agl
	return point

static func _get_active_fog_end(terrain: Node3D) -> float:
	if is_instance_valid(terrain) and terrain.get_parent() is Node:
		var environment_node: WorldEnvironment = terrain.get_parent().get_node_or_null("WorldEnvironment") as WorldEnvironment
		if is_instance_valid(environment_node) and is_instance_valid(environment_node.environment) and environment_node.environment.fog_enabled:
			return environment_node.environment.fog_depth_end
	return 265.0

static func generate_path(owner: Node3D, bunker_pos: Vector3, terrain: Node3D, forward: Vector3, mode: int = 0) -> Array[Vector3]:
	_ensure_rng()
	_prune_owners()
	var owner_key: int = owner.get_instance_id() if is_instance_valid(owner) else -1
	var history: Array = _history.get(owner_key, [])
	var current: Vector3 = owner.global_position if is_instance_valid(owner) else bunker_pos + _flat_forward(forward) * 150.0
	var forward_flat: Vector3 = _flat_forward(forward)
	var forward_angle: float = atan2(forward_flat.x, forward_flat.z)
	var roaming_style: int = int(_roaming_styles.get(owner_key, 1))

	var candidates: Array[int] = []
	for sector_index: int in range(_SECTOR_NAMES.size()):
		if not history.has(sector_index):
			candidates.append(sector_index)
	if candidates.is_empty():
		for sector_index: int in range(_SECTOR_NAMES.size()):
			candidates.append(sector_index)

	var selected_sector: int = candidates[_rng.randi_range(0, candidates.size() - 1)]
	var selected_point: Vector3 = current
	var best_distance: float = -1.0
	var found_valid: bool = false
	for attempt: int in range(72):
		var sector_index: int = candidates[_rng.randi_range(0, candidates.size() - 1)]
		var sector_offset: float = _SECTOR_ANGLES[sector_index] + _rng.randf_range(-22.5, 22.5)
		if roaming_style == 1:
			var current_angle: float = atan2(current.x - bunker_pos.x, current.z - bunker_pos.z)
			var candidate_angle: float = forward_angle + deg_to_rad(sector_offset)
			var cross_angle: float = absf(wrapf(candidate_angle - current_angle, -PI, PI))
			if cross_angle < deg_to_rad(95.0) and _rng.randf() < 0.68:
				continue
		elif roaming_style == 2:
			var current_angle_local: float = atan2(current.x - bunker_pos.x, current.z - bunker_pos.z)
			var candidate_angle_local: float = forward_angle + deg_to_rad(sector_offset)
			var side_angle: float = absf(wrapf(candidate_angle_local - current_angle_local, -PI, PI))
			if side_angle > deg_to_rad(125.0) and _rng.randf() < 0.72:
				continue

		var radius_band: Vector2 = Vector2(85.0, 185.0) if mode == 0 else _choose_radius_band(roaming_style)
		var radius: float = _rng.randf_range(radius_band.x, radius_band.y)
		var angle: float = forward_angle + deg_to_rad(sector_offset)
		var point: Vector3 = bunker_pos + Vector3(sin(angle) * radius, 0.0, cos(angle) * radius)
		point.x = clampf(point.x, -MAP_LIMIT, MAP_LIMIT)
		point.z = clampf(point.z, -MAP_LIMIT, MAP_LIMIT)
		var horizontal_distance: float = Vector2(point.x - current.x, point.z - current.z).length()
		if horizontal_distance > best_distance:
			best_distance = horizontal_distance
			selected_sector = sector_index
			selected_point = point
		if horizontal_distance >= MIN_RELOCATION_DISTANCE and not _sector_occupied(owner, point):
			selected_sector = sector_index
			selected_point = point
			found_valid = true
			break

	if not found_valid:
		var best_unoccupied_distance: float = -1.0
		var best_unoccupied_sector: int = selected_sector
		var best_unoccupied_point: Vector3 = selected_point
		var best_any_distance: float = -1.0
		var best_any_sector: int = selected_sector
		var best_any_point: Vector3 = selected_point
		for sector_index: int in candidates:
			var angle: float = forward_angle + deg_to_rad(_SECTOR_ANGLES[sector_index])
			var fallback_band: Vector2 = Vector2(85.0, 185.0) if mode == 0 else _choose_radius_band(roaming_style)
			var fallback_radius: float = fallback_band.y
			var fallback_point: Vector3 = bunker_pos + Vector3(sin(angle) * fallback_radius, 0.0, cos(angle) * fallback_radius)
			var fallback_distance: float = Vector2(fallback_point.x - current.x, fallback_point.z - current.z).length()
			if fallback_distance > best_any_distance:
				best_any_distance = fallback_distance
				best_any_sector = sector_index
				best_any_point = fallback_point
			if not _sector_occupied(owner, fallback_point) and fallback_distance > best_unoccupied_distance:
				best_unoccupied_distance = fallback_distance
				best_unoccupied_sector = sector_index
				best_unoccupied_point = fallback_point
		if best_unoccupied_distance >= MIN_RELOCATION_DISTANCE:
			selected_sector = best_unoccupied_sector
			selected_point = best_unoccupied_point
		elif best_any_distance > 0.0:
			selected_sector = best_any_sector
			selected_point = best_any_point

	var altitude_band: Vector2 = _choose_altitude_band(selected_sector, roaming_style, mode)
	if roaming_style == 1 and mode != 0:
		var current_agl: float = current.y - _ground_height(terrain, current.x, current.z)
		altitude_band = Vector2(48.0, 74.0) if current_agl < 38.0 else Vector2(16.0, 28.0)
	var altitude_agl: float = _rng.randf_range(altitude_band.x, altitude_band.y)
	selected_point.y = _ground_height(terrain, selected_point.x, selected_point.z) + altitude_agl
	selected_point.y = maxf(selected_point.y, _segment_terrain_ceiling(terrain, current, selected_point, 14.0))

	var points: Array[Vector3] = [current]
	var current_flat: Vector2 = Vector2(current.x - bunker_pos.x, current.z - bunker_pos.z)
	var target_flat: Vector2 = Vector2(selected_point.x - bunker_pos.x, selected_point.z - bunker_pos.z)
	var side_sign: float = -1.0 if _rng.randf() < 0.5 else 1.0
	var line_clearance: float = _segment_distance_to_origin(current_flat, target_flat)
	var needs_flank_waypoint: bool = line_clearance < 45.0
	if needs_flank_waypoint:
		var travel: Vector2 = (target_flat - current_flat).normalized()
		var perpendicular: Vector2 = Vector2(-travel.y, travel.x) * side_sign
		var flank_offset: Vector2 = perpendicular * 84.0
		var flank_point: Vector3 = bunker_pos + Vector3(flank_offset.x, 0.0, flank_offset.y)
		flank_point.y = lerpf(current.y, selected_point.y, 0.5)
		if _segment_distance_to_origin(current_flat, flank_offset) < 45.0 or _segment_distance_to_origin(flank_offset, target_flat) < 45.0:
			flank_offset = -flank_offset
			flank_point = bunker_pos + Vector3(flank_offset.x, 0.0, flank_offset.y)
			flank_point.y = lerpf(current.y, selected_point.y, 0.5)
		flank_point.y = maxf(flank_point.y, _segment_terrain_ceiling(terrain, current, flank_point, 18.0))
		points.append(flank_point)
	else:
		var point_count: int = _rng.randi_range(3, 4)
		var lateral: Vector2 = Vector2(-(target_flat - current_flat).y, (target_flat - current_flat).x).normalized()
		var curve_strength: float = _rng.randf_range(0.06, 0.14) * current_flat.distance_to(target_flat)
		for i: int in range(1, point_count):
			var t: float = float(i) / float(point_count)
			var base: Vector3 = current.lerp(selected_point, t)
			var arc: Vector2 = lateral * side_sign * curve_strength * sin(PI * t)
			var intermediate: Vector3 = base + Vector3(arc.x, _rng.randf_range(-5.0, 12.0), arc.y)
			intermediate = constrain_point(intermediate, bunker_pos, forward_flat)
			intermediate.y = maxf(intermediate.y, _segment_terrain_ceiling(terrain, current, intermediate, 16.0))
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
		print("[FlightLanes] %s -> %s | relocate %.1fm | mode=%d | style=%d" % [
			_SECTOR_NAMES[selected_sector], str(selected_point),
			Vector2(selected_point.x - current.x, selected_point.z - current.z).length(), mode, roaming_style
		])
	return points

static func _choose_radius_band(roaming_style: int) -> Vector2:
	var roll: float = _rng.randf()
	if roaming_style == 0:
		if roll < 0.52:
			return Vector2(160.0, 225.0)
		if roll < 0.88:
			return Vector2(95.0, 160.0)
		return Vector2(52.0, 95.0)
	if roaming_style == 1:
		if roll < 0.48:
			return Vector2(95.0, 160.0)
		if roll < 0.84:
			return Vector2(160.0, 225.0)
		return Vector2(52.0, 95.0)
	if roll < 0.42:
		return Vector2(52.0, 95.0)
	if roll < 0.88:
		return Vector2(95.0, 160.0)
	return Vector2(160.0, 225.0)

static func _choose_altitude_band(sector_index: int, roaming_style: int, mode: int) -> Vector2:
	if mode == 1:
		return Vector2(28.0, 48.0)
	if mode == 2:
		return Vector2(28.0, 54.0)
	if mode == 3:
		return Vector2(48.0, 74.0)
	if mode == 4:
		return Vector2(16.0, 48.0)
	if roaming_style == 1 and _rng.randf() < 0.55:
		return _ALTITUDE_BANDS[_rng.randi_range(0, 2)]
	return _ALTITUDE_BANDS[posmod(sector_index + _rng.randi_range(0, 2), 3)]

static func _segment_distance_to_origin(a: Vector2, b: Vector2) -> float:
	var segment: Vector2 = b - a
	var length_squared: float = segment.length_squared()
	if length_squared <= 0.001:
		return a.length()
	var t: float = clampf(-a.dot(segment) / length_squared, 0.0, 1.0)
	return (a + segment * t).length()

static func _segment_terrain_ceiling(terrain: Node3D, a: Vector3, b: Vector3, clearance: float) -> float:
	var max_ground: float = -1000.0
	for sample_index: int in range(17):
		var t: float = float(sample_index) / 16.0
		var sample: Vector3 = a.lerp(b, t)
		max_ground = maxf(max_ground, _ground_height(terrain, sample.x, sample.z))
	return max_ground + clearance

static func _sector_occupied(owner: Node3D, point: Vector3) -> bool:
	if not is_instance_valid(owner) or not owner.is_inside_tree():
		return false
	for candidate: Node in owner.get_tree().get_nodes_in_group("helicopters"):
		if candidate == owner or not is_instance_valid(candidate) or not (candidate is Node3D):
			continue
		var other: Node3D = candidate as Node3D
		if Vector2(other.global_position.x - point.x, other.global_position.z - point.z).length() < 58.0:
			return true
	return false

static func constrain_point(point: Vector3, bunker_pos: Vector3, forward: Vector3) -> Vector3:
	var offset: Vector2 = Vector2(point.x - bunker_pos.x, point.z - bunker_pos.z)
	var radius: float = offset.length()
	if radius >= INNER_EXCLUSION_RADIUS:
		return point
	var direction: Vector2
	if radius > 0.001:
		direction = offset / radius
	else:
		var flat_forward: Vector3 = _flat_forward(forward)
		direction = Vector2(flat_forward.x, flat_forward.z)
	return Vector3(
		bunker_pos.x + direction.x * INNER_EXCLUSION_RADIUS,
		point.y,
		bunker_pos.z + direction.y * INNER_EXCLUSION_RADIUS
	)

static func sample(lane: int, progress: float, bunker_pos: Vector3 = Vector3.ZERO) -> Vector3:
	var angle: float = TAU * float(posmod(lane, 8)) / 8.0 + progress * 0.001
	return Vector3(bunker_pos.x + sin(angle) * 110.0, 30.0, bunker_pos.z + cos(angle) * 110.0)

static func sample_ahead(lane: int, progress: float, distance: float = 6.0, bunker_pos: Vector3 = Vector3.ZERO) -> Vector3:
	return sample(lane, progress + distance, bunker_pos)

static func length(_lane: int) -> float:
	return 420.0

static func is_attack_zone(_lane: int, _progress: float) -> bool:
	return true

static func _flat_forward(forward: Vector3) -> Vector3:
	var flat: Vector3 = Vector3(forward.x, 0.0, forward.z)
	if flat.length_squared() < 0.001:
		return Vector3(0.0, 0.0, -1.0)
	return flat.normalized()

static func _ground_height(terrain: Node3D, x: float, z: float) -> float:
	if not is_instance_valid(terrain) or not terrain.has_method("get_terrain_height"):
		return 0.0
	var sample_x: float = clampf(x, -TERRAIN_HALF_SIZE, TERRAIN_HALF_SIZE)
	var sample_z: float = clampf(z, -TERRAIN_HALF_SIZE, TERRAIN_HALF_SIZE)
	var ground: float = float(terrain.call("get_terrain_height", sample_x, sample_z))
	if terrain.get("_has_ocean") == true and sample_z > 38.0:
		ground = maxf(ground, float(terrain.get("_water_level")))
	return ground
