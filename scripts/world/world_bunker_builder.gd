@tool
extends RefCounted

# ==============================================================================
# WORLD — BUNKER & EMPLACEMENT BUILDER (FLAK 88, DUAL AA TOWER, SANDBAG BUNKER)
# ==============================================================================

const PBRMaterials = preload("res://scripts/pbr_materials.gd")
const AssetLoader = preload("res://scripts/asset_loader.gd")
const ModelCalibration = preload("res://scripts/model_calibration.gd")

static func build_flak88_emplacement(env: Node3D, world_position: Vector3, initial_yaw: float = 0.0) -> Node3D:
	var emplacement := Node3D.new()
	emplacement.name = "Flak88Emplacement"
	emplacement.position = world_position
	emplacement.rotation.y = initial_yaw
	env.add_child(emplacement)

	var concrete := PBRMaterials.get_material("concrete", Color(0.68, 0.65, 0.57))
	var dark_concrete := PBRMaterials.get_material("concrete_dark", Color(0.42, 0.41, 0.38))
	var steel := PBRMaterials.get_material("metal", Color(0.32, 0.36, 0.33))
	var sandbag := PBRMaterials.get_material("sandbag", Color(0.66, 0.60, 0.45))

	var pit: Node3D = env._add_box(emplacement, Vector3(13.2, 0.55, 13.2), Vector3(0.0, -0.25, 0.0), dark_concrete)
	var pit_body := StaticBody3D.new()
	pit_body.collision_layer = 1
	var pit_shape := CollisionShape3D.new()
	var pit_box := BoxShape3D.new()
	pit_box.size = Vector3(13.2, 0.55, 13.2)
	pit_shape.shape = pit_box
	pit_body.add_child(pit_shape)
	pit.add_child(pit_body)

	var parapet_h := 1.05
	var parapet_t := 0.72
	for side in [-1.0, 1.0]:
		var wall_z: Node3D = env._add_box(emplacement, Vector3(12.2, parapet_h, parapet_t), Vector3(0.0, parapet_h * 0.5, side * 5.75), concrete)
		var wall_z_body := StaticBody3D.new()
		wall_z_body.collision_layer = 1
		var wall_z_shape := CollisionShape3D.new()
		var wall_z_box := BoxShape3D.new()
		wall_z_box.size = Vector3(12.2, parapet_h, parapet_t)
		wall_z_shape.shape = wall_z_box
		wall_z_body.add_child(wall_z_shape)
		wall_z.add_child(wall_z_body)

		var wall_x: Node3D = env._add_box(emplacement, Vector3(parapet_t, parapet_h, 10.8), Vector3(side * 5.75, parapet_h * 0.5, 0.0), concrete)
		var wall_x_body := StaticBody3D.new()
		wall_x_body.collision_layer = 1
		var wall_x_shape := CollisionShape3D.new()
		var wall_x_box := BoxShape3D.new()
		wall_x_box.size = Vector3(parapet_t, parapet_h, 10.8)
		wall_x_shape.shape = wall_x_box
		wall_x_body.add_child(wall_x_shape)
		wall_x.add_child(wall_x_body)

	var bag_positions: Array[Vector3] = [
		Vector3(-4.5, 1.22, -5.2), Vector3(-3.3, 1.22, -5.2), Vector3(3.3, 1.22, -5.2), Vector3(4.5, 1.22, -5.2),
		Vector3(-4.5, 1.22, 5.2), Vector3(4.5, 1.22, 5.2), Vector3(-5.2, 1.22, -3.2), Vector3(5.2, 1.22, 3.2),
	]
	for bag_pos: Vector3 in bag_positions:
		env._add_box(emplacement, Vector3(0.95, 0.34, 0.52), bag_pos, sandbag)

	var ammo_rack: Node3D = env._add_box(emplacement, Vector3(1.5, 0.92, 0.72), Vector3(-4.2, 0.46, 3.6), steel)
	ammo_rack.rotation.y = 0.25

	var model_root := Node3D.new()
	model_root.name = "Flak88ModelRoot"
	model_root.position = Vector3(0.0, 0.42, 0.0)
	emplacement.add_child(model_root)

	if not AssetLoader.try_add_model(model_root, "weapons", "flak_88", 1.0):
		push_warning("[EnvironmentBuilder] flak_88.glb could not be loaded for Flak88Emplacement.")

	var operator_stand := Marker3D.new()
	operator_stand.name = "Flak88OperatorStand"
	operator_stand.position = Vector3(0.0, 0.0, 0.0)
	emplacement.add_child(operator_stand)

	var turret_pivot := model_root.find_child("Turret_Pivot", true, false) as Node3D
	var elevation_pivot := model_root.find_child("Gun_Elevation_Pivot", true, false) as Node3D
	var recoil_pivot := model_root.find_child("Barrel_Recoil_Pivot", true, false) as Node3D
	var muzzle_marker := model_root.find_child("Muzzle_88mm", true, false) as Node3D
	var sight_anchor := model_root.find_child("Aim_Sight_Camera", true, false) as Node3D
	if not is_instance_valid(turret_pivot) or not is_instance_valid(elevation_pivot) or not is_instance_valid(muzzle_marker):
		push_warning("[EnvironmentBuilder] flak_88.glb missing expected Turret_Pivot, Gun_Elevation_Pivot, or Muzzle_88mm nodes.")
	elif is_instance_valid(sight_anchor) and not elevation_pivot.is_ancestor_of(sight_anchor):
		sight_anchor.reparent(elevation_pivot, true)
	if is_instance_valid(recoil_pivot) and not elevation_pivot.is_ancestor_of(recoil_pivot):
		push_warning("[EnvironmentBuilder] Barrel_Recoil_Pivot is not under Gun_Elevation_Pivot in flak_88.glb.")

	var search_light_pivot := Node3D.new()
	search_light_pivot.name = "Flak88SearchlightPivot"
	search_light_pivot.position = Vector3(4.6, 1.35, -4.6)
	emplacement.add_child(search_light_pivot)
	env._add_box(search_light_pivot, Vector3(0.85, 0.85, 0.95), Vector3.ZERO, steel)
	var spot := SpotLight3D.new()
	spot.name = "Flak88Searchlight"
	spot.position = Vector3(0.0, 0.0, -0.52)
	spot.light_color = Color(1.0, 0.93, 0.78)
	spot.light_energy = 0.0
	spot.spot_range = 175.0
	spot.spot_angle = 22.0
	spot.spot_attenuation = 1.35
	spot.visible = false
	search_light_pivot.add_child(spot)
	env._searchlight_pivots.append(search_light_pivot)

	return emplacement

static func build_dual_aa_bunker_tower(env: Node3D, with_collision: bool = true) -> Dictionary:
	var root := Node3D.new()
	root.name = "DualAABunkerTower"
	var tower_pos := Vector3(env.bunker_origin_xz.x, env._get_ground_height(env.bunker_origin_xz.x, env.bunker_origin_xz.y), env.bunker_origin_xz.y)
	root.position = tower_pos
	env.add_child(root)

	var concrete := PBRMaterials.get_material("concrete", Color(0.68, 0.65, 0.57))
	var dark_concrete := PBRMaterials.get_material("concrete_dark", Color(0.40, 0.39, 0.36))
	var steel := PBRMaterials.get_material("metal", Color(0.28, 0.32, 0.30))
	var sandbag := PBRMaterials.get_material("sandbag", Color(0.64, 0.58, 0.43))
	var crate_mat := StandardMaterial3D.new()
	crate_mat.albedo_texture = env._load_tex("res://assets/textures/terrain/crate_wood_military.png")
	crate_mat.albedo_color = Color(0.72, 0.68, 0.52)
	crate_mat.roughness = 0.88
	env._add_box(root, Vector3(7.0, 1.8, 7.0), Vector3(0.0, -0.9, 0.0), dark_concrete)
	if env.current_map_id == "BEACHHEAD":
		for side in [-1.0, 1.0]:
			env._add_box(root, Vector3(7.0, 3.8, 0.42), Vector3(0.0, -1.9, side * 3.29), dark_concrete)
			env._add_box(root, Vector3(0.42, 3.8, 7.0), Vector3(side * 3.29, -1.9, 0.0), dark_concrete)
	env._add_box(root, Vector3(6.2, 4.85, 6.2), Vector3(0.0, 2.42, 0.0), concrete)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var buttress: Node3D = env._add_box(root, Vector3(0.72, 5.0, 0.72), Vector3(sx * 2.72, 2.48, sz * 2.72), dark_concrete)
			buttress.rotation.y = deg_to_rad(45.0)
	env._add_box(root, Vector3(6.8, 0.34, 6.8), Vector3(0.0, float(env.DUAL_AA_DECK_HEIGHT) - 0.17, 0.0), concrete)
	# Open coastal AA deck: low perimeter curb leaves the full turret silhouette exposed.
	var curb_center_y: float = float(env.DUAL_AA_DECK_HEIGHT) + float(env.DUAL_AA_PARAPET_HEIGHT) * 0.5
	for side in [-1.0, 1.0]:
		env._add_box(root, Vector3(6.8, float(env.DUAL_AA_PARAPET_HEIGHT), 0.38), Vector3(0.0, curb_center_y, side * 3.22), concrete)
		env._add_box(root, Vector3(0.38, float(env.DUAL_AA_PARAPET_HEIGHT), 6.8), Vector3(side * 3.22, curb_center_y, 0.0), concrete)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var corner: Node3D = env._add_box(root, Vector3(1.35, float(env.DUAL_AA_PARAPET_HEIGHT), 0.38), Vector3(sx * 2.76, curb_center_y, sz * 2.76), concrete)
			corner.rotation.y = deg_to_rad(45.0 * sx * sz)
	# Rear armored door and narrow slit embrasure.
	env._add_box(root, Vector3(1.45, 2.35, 0.12), Vector3(0.0, 1.18, 3.13), steel)
	env._add_box(root, Vector3(1.95, 0.16, 0.16), Vector3(0.0, 3.72, 3.16), dark_concrete)
	env._add_box(root, Vector3(1.35, 0.10, 0.08), Vector3(0.0, 3.72, 3.05), steel)
	# Rear ladder and rungs.
	for rung in range(13):
		env._add_box(root, Vector3(0.08, 0.08, 0.12), Vector3(0.68, 0.30 + float(rung) * 0.38, 3.20), steel)
	for rail_x in [0.56, 0.80]:
		env._add_box(root, Vector3(0.07, 5.0, 0.07), Vector3(rail_x, 2.48, 3.20), steel)
	# Stepped concrete pedestal rises from the 5.0 m deck to an exact 5.75 m top.
	var lower_pedestal := MeshInstance3D.new()
	lower_pedestal.name = "DualAAPedestalLower"
	var lower_mesh := CylinderMesh.new()
	lower_mesh.top_radius = 1.05
	lower_mesh.bottom_radius = 1.24
	lower_mesh.height = 0.42
	lower_mesh.radial_segments = 24
	lower_pedestal.mesh = lower_mesh
	lower_pedestal.position = Vector3(0.0, float(env.DUAL_AA_DECK_HEIGHT) + 0.21, 0.0)
	lower_pedestal.material_override = dark_concrete
	root.add_child(lower_pedestal)

	var upper_pedestal := MeshInstance3D.new()
	upper_pedestal.name = "DualAAPedestalUpper"
	var upper_mesh := CylinderMesh.new()
	upper_mesh.top_radius = 0.74
	upper_mesh.bottom_radius = 0.90
	upper_mesh.height = 0.33
	upper_mesh.radial_segments = 24
	upper_pedestal.mesh = upper_mesh
	upper_pedestal.position = Vector3(0.0, float(env.DUAL_AA_DECK_HEIGHT) + 0.42 + 0.165, 0.0)
	upper_pedestal.material_override = steel
	root.add_child(upper_pedestal)

	var flange_ring := MeshInstance3D.new()
	flange_ring.name = "DualAAPedestalFlange"
	var flange_mesh := CylinderMesh.new()
	flange_mesh.top_radius = 0.82
	flange_mesh.bottom_radius = 0.82
	flange_mesh.height = 0.05
	flange_mesh.radial_segments = 24
	flange_ring.mesh = flange_mesh
	flange_ring.position = Vector3(0.0, float(env.DUAL_AA_PEDESTAL_TOP_Y) - 0.025, 0.0)
	flange_ring.material_override = steel
	root.add_child(flange_ring)
	# Low deck ammo crates and sandbag trim keep the firing arc clear.
	for crate_pos in [Vector3(-2.35, float(env.DUAL_AA_DECK_HEIGHT) + 0.26, 2.25), Vector3(2.35, float(env.DUAL_AA_DECK_HEIGHT) + 0.26, 2.25)]:
		var crate: Node3D = env._add_box(root, Vector3(0.92, 0.52, 0.62), crate_pos, crate_mat)
		crate.rotation.y = 0.14 if crate_pos.x < 0.0 else -0.18
	for bag_x in [-1.85, -1.25, 1.25, 1.85]:
		env._add_box(root, Vector3(0.56, 0.24, 0.34), Vector3(bag_x, float(env.DUAL_AA_DECK_HEIGHT) + 0.12, -2.92), sandbag)

	var mount_marker := Marker3D.new()
	mount_marker.name = "DualAAWeaponMount"
	mount_marker.position = Vector3(0.0, float(env.DUAL_AA_WEAPON_MOUNT_Y), 0.0)
	root.add_child(mount_marker)

	var camera_anchor := Marker3D.new()
	camera_anchor.name = "DualAACameraAnchor"
	camera_anchor.position = Vector3(0.0, float(env.DUAL_AA_PLAYER_CAMERA_Y), 0.0)
	root.add_child(camera_anchor)

	var search_light_pivot := Node3D.new()
	search_light_pivot.name = "DualAASearchlightPivot"
	search_light_pivot.position = Vector3(-2.55, float(env.DUAL_AA_DECK_HEIGHT) + 0.58, -2.45)
	root.add_child(search_light_pivot)
	env._add_box(search_light_pivot, Vector3(0.62, 0.62, 0.72), Vector3.ZERO, steel)
	var spot := SpotLight3D.new()
	spot.name = "DualAASearchlight"
	spot.position = Vector3(0.0, 0.0, -0.38)
	spot.light_color = Color(1.0, 0.94, 0.80)
	spot.light_energy = 0.0
	spot.spot_range = 185.0
	spot.spot_angle = 24.0
	spot.spot_attenuation = 1.35
	spot.visible = false
	search_light_pivot.add_child(spot)
	env._searchlight_pivots.append(search_light_pivot)

	if with_collision:
		var body := StaticBody3D.new()
		body.collision_layer = 1
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(6.8, float(env.DUAL_AA_DECK_HEIGHT) + float(env.DUAL_AA_PARAPET_HEIGHT), 6.8)
		shape.shape = box
		body.position = Vector3(0.0, (float(env.DUAL_AA_DECK_HEIGHT) + float(env.DUAL_AA_PARAPET_HEIGHT)) * 0.5, 0.0)
		body.add_child(shape)
		root.add_child(body)

	return {
		"root": root,
		"mount": mount_marker,
		"camera_anchor": camera_anchor,
		"world_position": tower_pos + Vector3(0.0, float(env.DUAL_AA_PLAYER_CAMERA_Y), 0.0),
	}

static func build_sandbag_bunker(env: Node3D, bunker_ground_y: float) -> void:
	var bunker := Node3D.new()
	bunker.name = "BunkerCover"
	bunker.position = Vector3(env.bunker_origin_xz.x, bunker_ground_y, env.bunker_origin_xz.y)
	env.add_child(bunker)

	var sandbag := PBRMaterials.get_material("sandbag", Color(0.68, 0.62, 0.46))
	var concrete := PBRMaterials.get_material("concrete", Color(0.55, 0.53, 0.47))
	var crate_mat := StandardMaterial3D.new()
	crate_mat.albedo_texture = env._load_tex("res://assets/textures/terrain/crate_wood_military.png")
	crate_mat.albedo_color = Color(0.75, 0.70, 0.54)
	crate_mat.roughness = 0.88

	var bag_mesh := _create_sandbag_mesh(env)
	var wall_radius := 4.4
	var segments := 14
	for i in range(segments):
		var angle := (TAU * float(i)) / float(segments)
		if cos(angle) > 0.72 and absf(sin(angle)) < 0.36:
			continue
		var pos := Vector3(cos(angle) * wall_radius, 0.0, sin(angle) * wall_radius)
		var rot_y := -angle + PI * 0.5
		for layer in range(3):
			var bag := MeshInstance3D.new()
			bag.mesh = bag_mesh
			bag.material_override = sandbag
			bag.position = pos + Vector3(0.0, 0.18 + float(layer) * 0.34, 0.0)
			bag.rotation.y = rot_y + (0.08 if layer % 2 == 1 else -0.05)
			bunker.add_child(bag)

	for corner_angle in [0.7, 2.4, -2.3, -0.7]:
		var post_pos := Vector3(cos(corner_angle) * (wall_radius + 0.35), 0.75, sin(corner_angle) * (wall_radius + 0.35))
		env._add_box(bunker, Vector3(0.45, 1.5, 0.45), post_pos, concrete)

	var crate_a: Node3D = env._add_box(bunker, Vector3(1.15, 0.78, 0.85), Vector3(-2.6, 0.39, 1.8), crate_mat)
	crate_a.rotation.y = 0.35
	var crate_b: Node3D = env._add_box(bunker, Vector3(0.95, 0.65, 0.72), Vector3(2.9, 0.325, 1.2), crate_mat)
	crate_b.rotation.y = -0.48

static func _create_sandbag_mesh(env: Node3D) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segments_u := 12
	var segments_v := 6
	var half_len := 0.56
	var radius := 0.19
	for iv in range(segments_v):
		var v0 := float(iv) / float(segments_v)
		var v1 := float(iv + 1) / float(segments_v)
		var a0 := v0 * TAU
		var a1 := v1 * TAU
		for iu in range(segments_u):
			var u0 := float(iu) / float(segments_u)
			var u1 := float(iu + 1) / float(segments_u)
			var x0 := lerpf(-half_len, half_len, u0)
			var x1 := lerpf(-half_len, half_len, u1)
			var bulge0 := 1.0 - 0.22 * pow((u0 - 0.5) * 2.0, 2.0)
			var bulge1 := 1.0 - 0.22 * pow((u1 - 0.5) * 2.0, 2.0)
			var p00 := Vector3(x0, sin(a0) * radius * bulge0, cos(a0) * radius * bulge0)
			var p10 := Vector3(x1, sin(a0) * radius * bulge1, cos(a0) * radius * bulge0)
			var p11 := Vector3(x1, sin(a1) * radius * bulge1, cos(a1) * radius * bulge1)
			var p01 := Vector3(x0, sin(a1) * radius * bulge0, cos(a1) * radius * bulge1)
			st.set_normal((p00 + p10 + p11).normalized())
			st.add_vertex(p00)
			st.add_vertex(p10)
			st.add_vertex(p11)
			st.add_vertex(p00)
			st.add_vertex(p11)
			st.add_vertex(p01)
	st.generate_normals()
	return st.commit()
