extends RefCounted

# Dynamic per-helicopter tactical airspace. Coordinates are kept inside the
# terrain mesh while sectors remain in the bunker-facing hemisphere.
const DEBUG_LOGS: bool = false
const MAP_LIMIT: float = 220.0
const _RANGE_BANDS := {
	0: Vector2(76.0, 142.0), # orbit / strafe
	1: Vector2(42.0, 74.0),  # rocket attack run
	2: Vector2(105.0, 178.0), # ATGM standoff
	3: Vector2(148.0, 210.0), # break-away / ingress
	4: Vector2(82.0, 158.0)  # defensive jink
}
const _ALTITUDE_BANDS := {
	0: Vector2(24.0, 45.0),
	1: Vector2(14.0, 24.0),
	2: Vector2(30.0, 54.0),
	3: Vector2(45.0, 68.0),
	4: Vector2(24.0, 52.0)
}

static var _owners: Dictionary = {}
static var _orbit_directions: Dictionary = {}
static var _next_slot: int = 0

static func acquire(owner: Node3D, _bunker_pos: Vector3 = Vector3.ZERO) -> Dictionary:
	if not is_instance_valid(owner):
		return {"lane": -1, "progress": 0.0}
	var key := owner.get_instance_id()
	if not _owners.has(key):
		_owners[key] = weakref(owner)
		_orbit_directions[key] = -1.0 if randf() < 0.5 else 1.0
	var slot := _next_slot
	_next_slot += 1
	return {"lane": posmod(slot, 6), "progress": float(slot) * 0.5}

static func release(owner: Node3D, _lane: int = -1) -> void:
	if is_instance_valid(owner):
		_owners.erase(owner.get_instance_id())
		_orbit_directions.erase(owner.get_instance_id())

static func clear() -> void:
	_owners.clear()
	_orbit_directions.clear()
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
			_orbit_directions.erase(key)

static func generate_spawn(bunker_pos: Vector3, terrain: Node3D, forward: Vector3) -> Vector3:
	var direction := _flat_forward(forward)
	var angle := atan2(direction.x, direction.z) + deg_to_rad(randf_range(-70.0, 70.0))
	var radius := randf_range(166.0, 207.0)
	var point := bunker_pos + Vector3(sin(angle) * radius, 0.0, cos(angle) * radius)
	point.x = clampf(point.x, -MAP_LIMIT, MAP_LIMIT)
	point.z = clampf(point.z, -MAP_LIMIT, MAP_LIMIT)
	point.y = _ground_height(terrain, point.x, point.z) + randf_range(48.0, 66.0)
	return point

static func generate_path(owner: Node3D, bunker_pos: Vector3, terrain: Node3D, forward: Vector3, mode: int = 0) -> Array[Vector3]:
	_prune_owners()
	var safe_mode := clampi(mode, 0, 4)
	var range_band: Vector2 = _RANGE_BANDS[safe_mode]
	var altitude_band: Vector2 = _ALTITUDE_BANDS[safe_mode]
	var forward_flat := _flat_forward(forward)
	var forward_angle := atan2(forward_flat.x, forward_flat.z)
	var side := float(_orbit_directions.get(owner.get_instance_id(), 1.0)) if is_instance_valid(owner) else 1.0
	var sector_center := forward_angle + deg_to_rad(randf_range(-45.0, 45.0))
	if safe_mode == 2 and is_instance_valid(owner):
		var current_offset: Vector3 = owner.global_position - bunker_pos
		current_offset.y = 0.0
		if current_offset.length_squared() > 1.0:
			sector_center = atan2(current_offset.x, current_offset.z) + deg_to_rad(randf_range(-8.0, 8.0))
	var radius := randf_range(range_band.x, range_band.y)
	var altitude := randf_range(altitude_band.x, altitude_band.y)
	var orbit_direction := side
	var points: Array[Vector3] = []
	var angle_offsets := [-26.0, -9.0, 10.0, 27.0]
	if safe_mode == 2:
		angle_offsets = [-8.0, -3.0, 3.0, 8.0]
	if safe_mode == 3:
		angle_offsets = [-18.0, -4.0, 14.0, 30.0]
	elif safe_mode == 4:
		angle_offsets = [-32.0, -12.0, 13.0, 34.0]
	for i in range(angle_offsets.size()):
		var angle := sector_center + deg_to_rad(float(angle_offsets[i]) * orbit_direction)
		var radial_variation := randf_range(-8.0, 8.0)
		var lateral_variation := randf_range(-7.0, 7.0)
		var r := clampf(radius + radial_variation + float(i) * (2.0 if safe_mode == 3 else -1.0), 40.0, 214.0)
		var point := bunker_pos + Vector3(sin(angle) * r, 0.0, cos(angle) * r)
		point += Vector3(cos(angle), 0.0, -sin(angle)) * lateral_variation
		point.x = clampf(point.x, -MAP_LIMIT, MAP_LIMIT)
		point.z = clampf(point.z, -MAP_LIMIT, MAP_LIMIT)
		var terrain_y := _ground_height(terrain, point.x, point.z)
		var altitude_wave := sin(float(i) * 1.35 + randf_range(-0.3, 0.3)) * (3.0 if safe_mode != 2 else 4.5)
		var clearance := clampf(altitude + altitude_wave, altitude_band.x, altitude_band.y)
		point.y = terrain_y + clearance
		points.append(point)
	return points

static func sample(lane: int, progress: float) -> Vector3:
	# Backward-compatible fallback for legacy callers; tactical flight uses generated paths.
	var angle := TAU * float(posmod(lane, 6)) / 6.0 + progress * 0.001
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
