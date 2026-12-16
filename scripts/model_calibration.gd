@tool
extends RefCounted
class_name ModelCalibration

const USE_EXTERNAL_GLB := {
	"dual_autocannon": true,
	"flakvierling_38": true
}


static func is_external_enabled(category: String, asset_id: String) -> bool:
	if category != "weapons":
		return true
	return bool(USE_EXTERNAL_GLB.get(asset_id, true))


# Weapon model placement guide:
# Put files at res://assets/models/weapons/<weapon_id>.glb (or .gltf).
# If an AI model faces the wrong direction, try rotation_degrees.y = 90.0, -90.0, or 180.0.
const CONFIG := {
	"weapons": {
		"lmg": {"rotation_degrees": Vector3.ZERO, "position_offset": Vector3.ZERO, "target_size": 1.05, "muzzle_offset": Vector3.ZERO, "run_anim": "idle"},
		"minigun": {"rotation_degrees": Vector3.ZERO, "position_offset": Vector3.ZERO, "target_size": 1.25, "muzzle_offset": Vector3.ZERO, "run_anim": "idle"},
		"cannon": {"rotation_degrees": Vector3.ZERO, "position_offset": Vector3.ZERO, "target_size": 1.45, "muzzle_offset": Vector3.ZERO, "run_anim": "idle"},
		"missile": {"rotation_degrees": Vector3.ZERO, "position_offset": Vector3.ZERO, "target_size": 1.10, "muzzle_offset": Vector3.ZERO, "run_anim": "idle"},
		"mortar": {"rotation_degrees": Vector3.ZERO, "position_offset": Vector3.ZERO, "target_size": 1.05, "muzzle_offset": Vector3.ZERO, "run_anim": "idle"},
		"pda": {"rotation_degrees": Vector3.ZERO, "position_offset": Vector3.ZERO, "target_size": 0.45, "muzzle_offset": Vector3.ZERO, "run_anim": "idle"},
		"dual_autocannon": {"rotation_degrees": Vector3(0.0, -90.0, 0.0), "position_offset": Vector3(0.005, 0.0, -0.22), "target_size": 1.38, "muzzle_offset": Vector3(-0.493, 0.281, 0.030), "run_anim": "idle"},
		"flakvierling_38": {"rotation_degrees": Vector3.ZERO, "position_offset": Vector3.ZERO, "target_size": 0.72, "muzzle_offset": Vector3.ZERO, "run_anim": "idle"}
	},
	"enemies": {
		"infantry": {"rotation_degrees": Vector3.ZERO, "position_offset": Vector3.ZERO, "target_size": 2.0, "run_anim": "run"},
		"paratrooper": {"rotation_degrees": Vector3.ZERO, "position_offset": Vector3.ZERO, "target_size": 2.0},
		"jeep": {"rotation_degrees": Vector3.ZERO, "position_offset": Vector3.ZERO, "target_size": 4.5, "run_anim": "idle"},
		"tank": {"rotation_degrees": Vector3.ZERO, "position_offset": Vector3.ZERO, "target_size": 5.8, "turret_node_hint": "turret", "run_anim": "idle"},
		# The AH64_APACHE_3 vertex audit maps the nose to source +Z and tail to source -Z; rotate 180 degrees to face Godot -Z.
		"helicopter": {"rotation_degrees": Vector3(0.0, 180.0, 0.0), "position_offset": Vector3.ZERO, "target_size": 13.5, "rotor_node_hint": "rotor", "run_anim": "idle"},
		"boss_jet": {"rotation_degrees": Vector3.ZERO, "position_offset": Vector3.ZERO, "target_size": 9.0, "run_anim": "fly"},
		"boss_tank": {"rotation_degrees": Vector3.ZERO, "position_offset": Vector3.ZERO, "target_size": 8.0, "turret_node_hint": "turret", "run_anim": "idle"}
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
	return group.get(asset_id, {"rotation_degrees": Vector3.ZERO, "position_offset": Vector3.ZERO, "target_size": 1.0, "muzzle_offset": Vector3.ZERO, "run_anim": "idle"}).duplicate(true)


static func measure_bounds(root: Node3D) -> AABB:
	var result := AABB()
	var has_bounds := false
	var mesh_instances: Array[MeshInstance3D] = []
	if root is MeshInstance3D:
		mesh_instances.append(root as MeshInstance3D)
	for item in root.find_children("*", "MeshInstance3D", true, false):
		mesh_instances.append(item as MeshInstance3D)
	for mesh_instance in mesh_instances:
		if mesh_instance.mesh == null:
			continue
		var relative_transform: Transform3D = root.global_transform.affine_inverse() * mesh_instance.global_transform
		var transformed: AABB = relative_transform * mesh_instance.get_aabb()
		if not has_bounds:
			result = transformed
			has_bounds = true
		else:
			result = result.merge(transformed)
	return result


static func calibrate_instance(instance: Node3D, category: String, asset_id: String, requested_scale: float = 1.0) -> AABB:
	if category == "vehicles" and asset_id in ["lcvp_24", "lcm_3"]:
		var native_bounds := measure_bounds(instance)
		instance.rotation = Vector3.ZERO
		instance.position = Vector3.ZERO
		instance.scale = Vector3.ONE * requested_scale
		return native_bounds
	var config := get_config(category, asset_id)
	var rot_deg: Vector3 = config.get("rotation_degrees", Vector3.ZERO)
	instance.rotation_degrees = rot_deg
	var bounds := measure_bounds(instance)
	if category == "weapons" and asset_id == "flakvierling_38":
		# This mounted turret is aligned by its authored AASightPoint, never by the full deck/pedestal bounds.
		instance.rotation = Vector3.ZERO
		instance.scale = Vector3.ONE * 0.72 * requested_scale
		instance.position = Vector3.ZERO
		return bounds
	if bounds.size.length() <= 0.001:
		instance.scale = Vector3.ONE * requested_scale
		instance.position = config.get("position_offset", Vector3.ZERO)
		return bounds

	var extent := maxf(bounds.size.x, maxf(bounds.size.y, bounds.size.z))
	var fit_scale := float(config.get("target_size", 1.15)) / maxf(extent, 0.001) * requested_scale
	instance.scale = Vector3.ONE * fit_scale

	var position_offset: Vector3 = config.get("position_offset", Vector3.ZERO)
	if category == "weapons" and asset_id == "dual_autocannon":
		var rotation_basis := Basis.from_euler(instance.rotation)
		var rotated_center: Vector3 = rotation_basis * (bounds.get_center() * fit_scale)
		var rotated_bounds: AABB = Transform3D(rotation_basis, Vector3.ZERO) * bounds
		# Align the lowest point of the imported carriage exactly to local Y=0.
		instance.position = Vector3(
			-rotated_center.x + position_offset.x,
			-(rotated_bounds.position.y * fit_scale) + position_offset.y,
			-rotated_center.z + position_offset.z
		)
	elif category == "weapons":
		var rotated_center: Vector3 = Basis.from_euler(instance.rotation) * (bounds.get_center() * fit_scale)
		instance.position = -rotated_center + position_offset
	elif category == "enemies" and asset_id == "helicopter":
		var rotated_center: Vector3 = Basis.from_euler(instance.rotation) * (bounds.get_center() * fit_scale)
		instance.position = -rotated_center + position_offset
	else:
		instance.position = position_offset
		instance.position.y += -bounds.position.y * fit_scale
	return bounds
