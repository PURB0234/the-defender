extends RefCounted
class_name ModelCalibration

# Runtime AABB fitting; per-asset rotations/offsets remain explicit overrides.
const CONFIG := {
	"weapons": {
		"lmg": {"rotation_degrees": Vector3.ZERO, "position_offset": Vector3.ZERO, "target_size": 1.55},
		"minigun": {"rotation_degrees": Vector3.ZERO, "position_offset": Vector3.ZERO, "target_size": 1.75},
		"cannon": {"rotation_degrees": Vector3.ZERO, "position_offset": Vector3.ZERO, "target_size": 1.85},
		"bazooka": {"rotation_degrees": Vector3.ZERO, "position_offset": Vector3.ZERO, "target_size": 1.65},
		"missile": {"rotation_degrees": Vector3.ZERO, "position_offset": Vector3.ZERO, "target_size": 1.55},
		"mortar": {"rotation_degrees": Vector3.ZERO, "position_offset": Vector3.ZERO, "target_size": 1.45},
		"pda": {"rotation_degrees": Vector3.ZERO, "position_offset": Vector3.ZERO, "target_size": 0.65}
	},
	"enemies": {
		"infantry": {"rotation_degrees": Vector3.ZERO, "position_offset": Vector3.ZERO, "target_size": 2.0},
		"paratrooper": {"rotation_degrees": Vector3.ZERO, "position_offset": Vector3.ZERO, "target_size": 2.0},
		"jeep": {"rotation_degrees": Vector3.ZERO, "position_offset": Vector3.ZERO, "target_size": 4.5},
		"tank": {"rotation_degrees": Vector3.ZERO, "position_offset": Vector3.ZERO, "target_size": 5.8},
		"helicopter": {"rotation_degrees": Vector3.ZERO, "position_offset": Vector3.ZERO, "target_size": 7.0},
		"boss_jet": {"rotation_degrees": Vector3.ZERO, "position_offset": Vector3.ZERO, "target_size": 9.0},
		"boss_tank": {"rotation_degrees": Vector3.ZERO, "position_offset": Vector3.ZERO, "target_size": 8.0}
	},
	"props": {
		"sandbag": {"rotation_degrees": Vector3.ZERO, "position_offset": Vector3.ZERO, "target_size": 1.6},
		"watchtower": {"rotation_degrees": Vector3.ZERO, "position_offset": Vector3.ZERO, "target_size": 8.0},
		"hangar": {"rotation_degrees": Vector3.ZERO, "position_offset": Vector3.ZERO, "target_size": 18.0},
		"crate": {"rotation_degrees": Vector3.ZERO, "position_offset": Vector3.ZERO, "target_size": 1.2},
		"explosive_barrel": {"rotation_degrees": Vector3.ZERO, "position_offset": Vector3.ZERO, "target_size": 1.0},
		"supply_crate": {"rotation_degrees": Vector3.ZERO, "position_offset": Vector3.ZERO, "target_size": 1.4}
	}
}

static func get_config(category: String, asset_id: String) -> Dictionary:
	var group: Dictionary = CONFIG.get(category, {})
	return group.get(asset_id, {"rotation_degrees": Vector3.ZERO, "position_offset": Vector3.ZERO, "target_size": 1.0}).duplicate(true)

static func measure_bounds(root: Node3D) -> AABB:
	var result := AABB()
	var has_bounds := false
	for item in root.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := item as MeshInstance3D
		if mesh_instance.mesh == null:
			continue
		var relative_transform: Transform3D = root.global_transform.affine_inverse() * mesh_instance.global_transform
		var transformed := mesh_instance.get_aabb() * relative_transform
		if not has_bounds:
			result = transformed
			has_bounds = true
		else:
			result = result.merge(transformed)
	return result

static func calibrate_instance(instance: Node3D, category: String, asset_id: String, requested_scale: float = 1.0) -> AABB:
	var config := get_config(category, asset_id)
	instance.rotation_degrees = config.get("rotation_degrees", Vector3.ZERO)
	instance.position = config.get("position_offset", Vector3.ZERO)
	var bounds := measure_bounds(instance)
	if bounds.size.length() > 0.001:
		var extent := maxf(bounds.size.x, maxf(bounds.size.y, bounds.size.z))
		var fit_scale := float(config.get("target_size", extent)) / maxf(extent, 0.001)
		instance.scale = Vector3.ONE * fit_scale * requested_scale
		if category != "weapons":
			instance.position.y += -bounds.position.y * fit_scale * requested_scale
	else:
		instance.scale = Vector3.ONE * requested_scale
	return bounds
