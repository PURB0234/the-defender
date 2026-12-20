extends RefCounted

# ==============================================================================
# PLAYER BUNKER — BUILDER & CACHE VIEWMODEL (FLAKVIERLING 38 & DUAL AA-CANNON)
# ==============================================================================

const AssetLoader = preload("res://scripts/asset_loader.gd")
const WeaponMeshes = preload("res://scripts/weapon_meshes.gd")
const VFX = preload("res://scripts/vfx.gd")

const DUAL_AA_HIPFIRE_MOUNT_OFFSET: Vector3 = Vector3(0.0, -0.52, -1.28)
const DUAL_AA_CAMERA_CLEARANCE_Z: float = -0.35
const DUAL_AA_RETICLE_CLEARANCE_Y: float = -0.14
const FLAK38_HIP_SIGHT_TARGET: Vector3 = Vector3(0.0, -0.15, -0.48)
const FLAK38_ADS_SIGHT_TARGET: Vector3 = Vector3(0.0, 0.0, -0.38)

static func get_weapon_base_mount_pos(weapon_id: String) -> Vector3:
	if weapon_id == "dual_autocannon":
		return DUAL_AA_HIPFIRE_MOUNT_OFFSET
	return Vector3(0.0, -0.43, -0.84)

static func get_local_transform_relative_to(root: Node3D, node: Node3D) -> Transform3D:
	var relative := Transform3D.IDENTITY
	var cursor: Node = node
	while cursor != null and cursor != root:
		if cursor is Node3D:
			relative = (cursor as Node3D).transform * relative
		cursor = cursor.get_parent()
	return relative

static func get_node_local_pos_in_root(node: Node3D, root: Node3D) -> Vector3:
	return get_local_transform_relative_to(root, node).origin

static func measure_dual_aa_camera_clearance(model_root: Node3D) -> Vector3:
	var combined_bounds := AABB()
	var has_bounds := false
	for mesh_variant in model_root.find_children("*", "MeshInstance3D", true, false):
		var mesh_node := mesh_variant as MeshInstance3D
		if not is_instance_valid(mesh_node) or mesh_node.mesh == null:
			continue
		var local_transform := get_local_transform_relative_to(model_root, mesh_node)
		var mesh_bounds: AABB = mesh_node.get_aabb() * local_transform
		combined_bounds = mesh_bounds if not has_bounds else combined_bounds.merge(mesh_bounds)
		has_bounds = true
	if not has_bounds:
		return DUAL_AA_HIPFIRE_MOUNT_OFFSET
	var correction := Vector3.ZERO
	var camera_bounds := combined_bounds
	camera_bounds.position += DUAL_AA_HIPFIRE_MOUNT_OFFSET
	if camera_bounds.end.z > DUAL_AA_CAMERA_CLEARANCE_Z:
		correction.z = DUAL_AA_CAMERA_CLEARANCE_Z - camera_bounds.end.z - 0.02
	camera_bounds.position.z += correction.z
	if camera_bounds.end.y > DUAL_AA_RETICLE_CLEARANCE_Y:
		correction.y = DUAL_AA_RETICLE_CLEARANCE_Y - camera_bounds.end.y - 0.02
	return DUAL_AA_HIPFIRE_MOUNT_OFFSET + correction

static func get_or_build(weapon_mount: Node3D, cache: Dictionary, w: Dictionary) -> Dictionary:
	var wid := str(w.get("id", ""))
	if cache.has(wid):
		var cached_entry: Dictionary = cache[wid]
		var cached_root := cached_entry.get("root") as Node3D
		if is_instance_valid(cached_root):
			return cached_entry

	var vm_root := Node3D.new()
	vm_root.name = "Viewmodel_%s" % wid
	vm_root.position = Vector3.ZERO
	vm_root.visible = false
	weapon_mount.add_child(vm_root)

	var base_mount_pos := get_weapon_base_mount_pos(wid)
	var muzzle_pos := Vector3(0.0, 0.04, -1.15)
	var muzzle_left_pos := Vector3(-0.145, 0.03, -1.60)
	var muzzle_right_pos := Vector3(0.145, 0.03, -1.60)
	var external_model := AssetLoader.try_add_model(vm_root, "weapons", wid, 1.0)
	if external_model and wid == "flakvierling_38":
		AssetLoader.set_flakvierling_first_person_mode(vm_root, true)
	var parts: Dictionary = {}
	if external_model:
		var external_muzzle := AssetLoader.find_muzzle(vm_root)
		if external_muzzle != null:
			muzzle_pos = get_local_transform_relative_to(vm_root, external_muzzle).origin
		if wid == "dual_autocannon":
			muzzle_left_pos = Vector3(-0.132, muzzle_pos.y, muzzle_pos.z)
			muzzle_right_pos = Vector3(0.132, muzzle_pos.y, muzzle_pos.z)
	else:
		parts = WeaponMeshes.build_weapon(vm_root, wid)
		base_mount_pos = parts.get("viewmodel_offset", base_mount_pos)
		muzzle_pos = parts.get("muzzle_pos", muzzle_pos)
		if wid != "dual_autocannon":
			muzzle_left_pos = Vector3(-0.145, muzzle_pos.y, muzzle_pos.z)
			muzzle_right_pos = Vector3(0.145, muzzle_pos.y, muzzle_pos.z)

	var dual_barrel_left: Node3D = parts.get("dual_barrel_left") as Node3D
	var dual_barrel_right: Node3D = parts.get("dual_barrel_right") as Node3D
	var dual_aa_sight_marker: Node3D = parts.get("aa_sight_point") as Node3D
	if external_model:
		dual_barrel_left = vm_root.find_child("DualBarrelLeft", true, false) as Node3D
		dual_barrel_right = vm_root.find_child("DualBarrelRight", true, false) as Node3D
		dual_aa_sight_marker = vm_root.find_child("AASightPoint", true, false) as Node3D

	var flak_barrels: Array[Node3D] = []
	var flak_muzzles: Array[Node3D] = []
	var flak_barrel_base_positions: Array[Vector3] = []
	var flak_recoil_offsets: Array[float] = []
	var flak_barrel_velocities: Array[float] = []
	var flak_flash_rigs: Array[Node3D] = []
	if wid == "flakvierling_38":
		var flak_suffixes: Array[String] = ["TL", "BR", "TR", "BL"]
		for suffix: String in flak_suffixes:
			var barrel_node := vm_root.find_child("Barrel_" + suffix, true, false) as Node3D
			var muzzle_node := vm_root.find_child("Muzzle_" + suffix, true, false) as Node3D
			if is_instance_valid(barrel_node) and is_instance_valid(muzzle_node):
				flak_barrels.append(barrel_node)
				flak_muzzles.append(muzzle_node)
				flak_barrel_base_positions.append(barrel_node.position)
				flak_recoil_offsets.append(0.0)
				flak_barrel_velocities.append(0.0)
				flak_flash_rigs.append(VFX.build_heavy_aa_muzzle_flash(muzzle_node))
		if is_instance_valid(dual_aa_sight_marker):
			var sight_local: Vector3 = get_node_local_pos_in_root(dual_aa_sight_marker, vm_root)
			base_mount_pos = FLAK38_HIP_SIGHT_TARGET - sight_local
			if not flak_muzzles.is_empty():
				var first_muzzle_local: Vector3 = get_node_local_pos_in_root(flak_muzzles[0], vm_root)
				if first_muzzle_local.z >= sight_local.z:
					push_warning("[Flakvierling38] Forward validation failed: muzzle must be at negative Z ahead of AASightPoint.")
		else:
			push_warning("[Flakvierling38] Missing AASightPoint node; 3D ADS cannot align.")
		if flak_barrels.size() != 4 or flak_muzzles.size() != 4:
			push_warning("[Flakvierling38] Expected four separate barrel and muzzle markers; found %d/%d." % [flak_barrels.size(), flak_muzzles.size()])

	if wid == "dual_autocannon":
		base_mount_pos = measure_dual_aa_camera_clearance(vm_root)
	var dual_left_base := dual_barrel_left.position if is_instance_valid(dual_barrel_left) else Vector3.ZERO
	var dual_right_base := dual_barrel_right.position if is_instance_valid(dual_barrel_right) else Vector3.ZERO
	var dual_recoil_axis := Vector3(1.0, 0.0, 0.0) if external_model and wid == "dual_autocannon" else Vector3(0.0, 0.0, 1.0)
	var dual_kick_amount := 0.088 if external_model and wid == "dual_autocannon" else 0.22
	var sight_local_pos: Vector3 = get_node_local_pos_in_root(dual_aa_sight_marker, vm_root) if is_instance_valid(dual_aa_sight_marker) else Vector3.ZERO
	if wid == "dual_autocannon" and not is_instance_valid(dual_aa_sight_marker):
		push_warning("[DualAA] Missing AASightPoint; keeping hipfire framing instead of applying a false centered ADS offset.")

	for mesh_node in vm_root.find_children("*", "MeshInstance3D", true, false):
		(mesh_node as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var entry: Dictionary = {
		"root": vm_root,
		"base_mount_pos": base_mount_pos,
		"muzzle_pos": muzzle_pos,
		"muzzle_left_pos": muzzle_left_pos,
		"muzzle_right_pos": muzzle_right_pos,
		"dual_barrel_left": dual_barrel_left,
		"dual_barrel_right": dual_barrel_right,
		"dual_barrel_left_base_pos": dual_left_base,
		"dual_barrel_right_base_pos": dual_right_base,
		"dual_barrel_recoil_axis": dual_recoil_axis,
		"dual_barrel_kick_amount": dual_kick_amount,
		"dual_aa_sight_marker": dual_aa_sight_marker,
		"dual_aa_sight_local_pos": sight_local_pos,
		"dual_autocannon_external": external_model and wid == "dual_autocannon",
		"flak_barrels": flak_barrels,
		"flak_muzzles": flak_muzzles,
		"flak_flash_rigs": flak_flash_rigs,
		"flak_barrel_base_positions": flak_barrel_base_positions,
		"flak_recoil_offsets": flak_recoil_offsets,
		"flak_barrel_velocities": flak_barrel_velocities
	}
	vm_root.visible = false
	cache[wid] = entry
	return entry

static func reset_recoil(entry: Dictionary) -> void:
	var left_barrel := entry.get("dual_barrel_left") as Node3D
	var right_barrel := entry.get("dual_barrel_right") as Node3D
	var left_base_pos: Vector3 = entry.get("dual_barrel_left_base_pos", Vector3.ZERO)
	var right_base_pos: Vector3 = entry.get("dual_barrel_right_base_pos", Vector3.ZERO)
	if is_instance_valid(left_barrel):
		left_barrel.position = left_base_pos
	if is_instance_valid(right_barrel):
		right_barrel.position = right_base_pos
	var flak_barrels: Array = entry.get("flak_barrels", [])
	var flak_base_positions: Array = entry.get("flak_barrel_base_positions", [])
	var flak_offsets: Array = entry.get("flak_recoil_offsets", [])
	for i in range(mini(flak_barrels.size(), flak_base_positions.size())):
		var flak_barrel := flak_barrels[i] as Node3D
		if is_instance_valid(flak_barrel):
			flak_barrel.position = flak_base_positions[i]
		if i < flak_offsets.size():
			flak_offsets[i] = 0.0
