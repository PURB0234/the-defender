extends RefCounted

# ==============================================================================
# LEOPARD 2A7A1 — MODEL LOADER, NODE RESOLVER & GROUND FOOT CALIBRATION
# ==============================================================================

const AssetLoader = preload("res://scripts/asset_loader.gd")
const LEOPARD_GLB_PATH: String = "res://assets/models/vehicles/Tank_Leopard_2A7A1.glb"

static func build_model_and_collider(tank: CharacterBody3D, visual_scale: float) -> Dictionary:
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(5.0, 3.8, 9.8)
	col.shape = box
	col.position = Vector3(0.0, 1.9, 0.0)
	tank.add_child(col)

	var model_root := Node3D.new()
	model_root.name = "LeopardModelRoot"
	tank.add_child(model_root)

	var result: Dictionary = {
		"loaded": false,
		"model_root": model_root,
		"turret_pivot": null,
		"elevation_pivot": null,
		"recoil_pivot": null,
		"muzzle_marker": null,
		"sight_anchor": null,
		"commander_anchor": null,
		"exhaust_left": null,
		"exhaust_right": null,
	}

	var loaded: bool = false
	if ResourceLoader.exists(LEOPARD_GLB_PATH):
		var packed: PackedScene = load(LEOPARD_GLB_PATH) as PackedScene
		if packed != null:
			var inst: Node = packed.instantiate()
			if inst != null:
				model_root.add_child(inst)
				loaded = true
	if not loaded:
		loaded = AssetLoader.try_add_model(model_root, "vehicles", "Tank_Leopard_2A7A1", 4.0)
	if not loaded:
		push_warning("[Leopard2A7A1] Gagal memuat %s!" % LEOPARD_GLB_PATH)
		return result

	result["loaded"] = true
	result["turret_pivot"] = model_root.find_child("Turret_Pivot", true, false) as Node3D
	result["elevation_pivot"] = model_root.find_child("Gun_Elevation_Pivot", true, false) as Node3D
	result["recoil_pivot"] = model_root.find_child("Barrel_Recoil_Pivot", true, false) as Node3D
	result["muzzle_marker"] = model_root.find_child("Muzzle_120mm", true, false) as Node3D
	result["sight_anchor"] = model_root.find_child("Aim_Sight_Camera", true, false) as Node3D
	result["commander_anchor"] = model_root.find_child("Commander_Camera_Anchor", true, false) as Node3D
	result["exhaust_left"] = model_root.find_child("Engine_Exhaust_L", true, false) as Node3D
	result["exhaust_right"] = model_root.find_child("Engine_Exhaust_R", true, false) as Node3D

	model_root.scale = Vector3.ONE * visual_scale
	_calibrate_ground_visual_feet(tank, model_root)
	return result

static func _calibrate_ground_visual_feet(tank: Node3D, model_root: Node3D) -> void:
	if not is_instance_valid(model_root):
		return
	var min_y: float = INF
	var mesh_nodes: Array[Node] = model_root.find_children("*", "MeshInstance3D", true, false)
	for node in mesh_nodes:
		var mesh_inst: MeshInstance3D = node as MeshInstance3D
		if not is_instance_valid(mesh_inst) or mesh_inst.mesh == null or not mesh_inst.visible:
			continue
		var aabb: AABB = mesh_inst.get_aabb()
		if aabb.size.length_squared() <= 0.000001:
			continue
		var rel_xform: Transform3D = _get_transform_relative_to_root(tank, mesh_inst)
		var pos: Vector3 = aabb.position
		var sz: Vector3 = aabb.size
		for ix in range(2):
			for iy in range(2):
				for iz in range(2):
					var corner := Vector3(
						pos.x + (sz.x if ix == 1 else 0.0),
						pos.y + (sz.y if iy == 1 else 0.0),
						pos.z + (sz.z if iz == 1 else 0.0)
					)
					var local_corner: Vector3 = rel_xform * corner
					min_y = minf(min_y, local_corner.y)
	if is_finite(min_y):
		var shift_y: float = clampf(-min_y, -2.5, 4.5)
		model_root.position.y += shift_y

static func _get_transform_relative_to_root(root_node: Node3D, node: Node3D) -> Transform3D:
	var result: Transform3D = Transform3D.IDENTITY
	var current: Node = node
	while is_instance_valid(current) and current != root_node:
		if current is Node3D:
			result = (current as Node3D).transform * result
		current = current.get_parent()
	return result
