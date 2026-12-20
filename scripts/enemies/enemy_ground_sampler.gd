extends RefCounted

# ==============================================================================
# ENEMIES — TERRAIN & GROUND HEIGHT SAMPLER
# ==============================================================================

static func terrain_height_at(unit: CharacterBody3D, x: float, z: float) -> float:
	if is_instance_valid(unit.terrain) and unit.terrain.has_method("get_terrain_height"):
		return float(unit.terrain.call("get_terrain_height", x, z))
	return 0.0

static func terrain_normal_at(unit: CharacterBody3D, x: float, z: float) -> Vector3:
	if is_instance_valid(unit.terrain) and unit.terrain.has_method("get_terrain_normal"):
		var normal: Vector3 = unit.terrain.call("get_terrain_normal", x, z)
		return normal
	return Vector3.UP

static func sample_ground_height(unit: CharacterBody3D, x: float, z: float, reference_y: float, allow_high_search: bool = false) -> float:
	var fallback_y: float = terrain_height_at(unit, x, z)
	_cached_ground_normal = terrain_normal_at(unit, x, z)
	if not unit.is_inside_tree():
		return fallback_y
	var world: World3D = unit.get_world_3d()
	if world == null:
		return fallback_y
	var space_state: PhysicsDirectSpaceState3D = world.direct_space_state
	if space_state == null:
		return fallback_y

	var top_margin: float = 3.0 if unit.enemy_type == EnemyType.SHERMAN else 2.4
	var start_y: float = maxf(reference_y, fallback_y) + top_margin
	var end_y: float = minf(reference_y, fallback_y) - 6.0
	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(
		Vector3(x, start_y, z),
		Vector3(x, end_y, z),
		1
	)
	query.exclude = [unit.get_rid()]
	query.collide_with_areas = false
	query.collide_with_bodies = true
	var hit: Dictionary = space_state.intersect_ray(query)
	if not hit.is_empty():
		var hit_normal: Vector3 = hit["normal"]
		if hit_normal.y >= 0.30:
			var hit_pos: Vector3 = hit["position"]
			_cached_ground_normal = hit_normal
			return hit_pos.y

	if allow_high_search or hit.is_empty():
		var high_y: float = maxf(reference_y, fallback_y) + 55.0
		var high_query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(
			Vector3(x, high_y, z),
			Vector3(x, -20.0, z),
			1
		)
		high_query.exclude = [unit.get_rid()]
		high_query.collide_with_areas = false
		high_query.collide_with_bodies = true
		var high_hit: Dictionary = space_state.intersect_ray(high_query)
		if not high_hit.is_empty():
			var high_normal: Vector3 = high_hit["normal"]
			if high_normal.y >= 0.30:
				var high_pos: Vector3 = high_hit["position"]
				_cached_ground_normal = high_normal
				return high_pos.y

	return fallback_y
