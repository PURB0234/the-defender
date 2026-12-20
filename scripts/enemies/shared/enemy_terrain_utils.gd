extends RefCounted

# ==============================================================================
# ENEMIES / SHARED — TERRAIN HEIGHT & NORMAL SAMPLING
# ==============================================================================

static func terrain_height_at(terrain: Node3D, x: float, z: float) -> float:
	if is_instance_valid(terrain) and terrain.has_method("get_terrain_height"):
		return float(terrain.call("get_terrain_height", x, z))
	return 0.0

static func terrain_normal_at(terrain: Node3D, x: float, z: float) -> Vector3:
	if is_instance_valid(terrain) and terrain.has_method("get_terrain_normal"):
		var normal: Vector3 = terrain.call("get_terrain_normal", x, z) as Vector3
		return normal
	return Vector3.UP
