@tool
extends RefCounted

# ==============================================================================
# WORLD — MILITARY BASE STRUCTURES & PROPS BUILDER (BARRACKS, HANGAR, SILOS, RADAR)
# ==============================================================================

const PBRMaterials = preload("res://scripts/pbr_materials.gd")

static func build_military_base_props(env: Node3D) -> void:
	# 1. Barak Beton Usang + Kanopi Terpal Merah-Putih (seperti referensi)
	_create_white_barracks(env, Vector3(-42.0, 0.0, -56.0), 0.26, true)
	_create_white_barracks(env, Vector3(-64.0, 0.0, -20.0), 1.38, false)

	# 2. Menara Pengawas Pangkalan Udara
	_create_watchtower(env, Vector3(-6.0, 0.0, -68.0))
	_create_watchtower(env, Vector3(68.0, 0.0, 52.0))

	# 3. Hanggar Pesawat Berkarat Atap Melengkung
	_create_hangar(env, Vector3(54.0, 0.0, -34.0), -0.45)
	_create_hangar(env, Vector3(-56.0, 0.0, 42.0), 0.65)

	# 4. Silo Bahan Bakar Usang
	_create_fuel_silos(env, Vector3(34.0, 0.0, -76.0))

	# 5. Antena Radar Berputar
	_create_radar_dish(env)

	# 6. Barikade Beton Rendah di beberapa titik pertahanan
	_create_concrete_barriers(env)

	# 7. Peti kayu militer bertekstur
	var crate_positions: Array[Vector3] = [
		Vector3(18.0, 0.0, -22.0),
		Vector3(-20.0, 0.0, -26.0),
		Vector3(26.0, 0.0, 16.0),
		Vector3(-24.0, 0.0, 28.0),
		Vector3(10.0, 0.0, 34.0),
		Vector3(-38.0, 0.0, -6.0)
	]
	var crate_mat := StandardMaterial3D.new()
	crate_mat.albedo_texture = env._load_tex("res://assets/textures/terrain/crate_wood_military.png")
	crate_mat.roughness = 0.90
	var rng := RandomNumberGenerator.new()
	rng.seed = 4040
	for crate_index in range(crate_positions.size()):
		var pos := crate_positions[crate_index]
		if env._is_inside_bunker_exclusion(Vector2(pos.x, pos.z), 2.0):
			continue
		pos.y = env._get_ground_height(pos.x, pos.z)
		var yaw := rng.randf_range(0.0, TAU)
		var crate_asset := "supply_crate" if crate_index % 2 == 1 else "crate"
		if env._try_add_prop(crate_asset, pos, yaw, 1.0):
			continue
		var holder := Node3D.new()
		holder.position = pos
		holder.rotation.y = yaw
		env.add_child(holder)
		env._add_box(holder, Vector3(2.2, 1.35, 1.8), Vector3(0.0, 0.65, 0.0), crate_mat)

	# 8. Drum bahan bakar hazard bertekstur
	var barrel_positions: Array[Vector3] = [
		Vector3(34.0, 0.0, -16.0),
		Vector3(-34.0, 0.0, 18.0),
		Vector3(42.0, 0.0, 30.0),
		Vector3(-48.0, 0.0, -34.0)
	]
	var barrel_mat := StandardMaterial3D.new()
	barrel_mat.albedo_texture = env._load_tex("res://assets/textures/terrain/barrel_hazard_red.png")
	barrel_mat.roughness = 0.78
	for barrel_pos in barrel_positions:
		if env._is_inside_bunker_exclusion(Vector2(barrel_pos.x, barrel_pos.z), 1.0):
			continue
		var grounded_pos := Vector3(barrel_pos.x, env._get_ground_height(barrel_pos.x, barrel_pos.z), barrel_pos.z)
		if env._try_add_prop("explosive_barrel", grounded_pos, rng.randf_range(0.0, TAU), 1.0):
			continue
		var barrel := MeshInstance3D.new()
		var barrel_mesh := CylinderMesh.new()
		barrel_mesh.top_radius = 0.56
		barrel_mesh.bottom_radius = 0.56
		barrel_mesh.height = 1.28
		barrel_mesh.radial_segments = 14
		barrel.mesh = barrel_mesh
		barrel.material_override = barrel_mat
		barrel.position = grounded_pos + Vector3(0.0, 0.62, 0.0)
		env.add_child(barrel)

static func _create_concrete_barriers(env: Node3D) -> void:
	var barrier_mat := StandardMaterial3D.new()
	barrier_mat.albedo_texture = env._load_tex("res://assets/textures/terrain/wall_bunker_dark.png")
	barrier_mat.roughness = 0.94
	var spots := [
		[Vector3(-18.0, 0.0, -38.0), 0.15],
		[Vector3(24.0, 0.0, -40.0), -0.35],
		[Vector3(-40.0, 0.0, 12.0), 1.35],
		[Vector3(38.0, 0.0, 10.0), -1.25]
	]
	for item in spots:
		var p: Vector3 = item[0]
		var y_rot: float = item[1]
		if env._is_inside_bunker_exclusion(Vector2(p.x, p.z), 3.0):
			continue
		p.y = env._get_ground_height(p.x, p.z) - 0.05
		var node := Node3D.new()
		node.position = p
		node.rotation.y = y_rot
		env.add_child(node)
		# Alas lebar + dinding beton atas (profil Jersey barrier)
		env._add_box(node, Vector3(5.6, 0.52, 1.15), Vector3(0.0, 0.26, 0.0), barrier_mat)
		env._add_box(node, Vector3(5.5, 0.85, 0.58), Vector3(0.0, 0.92, 0.0), barrier_mat)

static func _create_white_barracks(env: Node3D, pos: Vector3, yaw: float, with_striped_tarp: bool = true) -> void:
	if env._is_inside_bunker_exclusion(Vector2(pos.x, pos.z), 12.0):
		return
	pos.y = env._get_ground_height(pos.x, pos.z) - 0.15
	var bldg := Node3D.new()
	bldg.name = "MilitaryBarracks"
	bldg.position = pos
	bldg.rotation.y = yaw
	env.add_child(bldg)

	var wall_tint: Color = env.current_map_preset.get("wall_tint", Color(0.90, 0.89, 0.85))
	var wall_mat := StandardMaterial3D.new()
	wall_mat.albedo_texture = env._load_tex("res://assets/textures/terrain/wall_concrete_grungy.png")
	wall_mat.albedo_color = wall_tint
	wall_mat.roughness = 0.94
	wall_mat.uv1_scale = Vector3(2.4, 1.0, 1.0)

	var roof_mat := StandardMaterial3D.new()
	roof_mat.albedo_texture = env._load_tex("res://assets/textures/terrain/roof_tar_dark.png")
	roof_mat.roughness = 0.95
	roof_mat.uv1_scale = Vector3(3.0, 2.0, 1.0)

	var dark_win: Material = env._make_mat(Color(0.06, 0.07, 0.07), 0.55)
	var trim_red: Material = env._make_mat(Color(0.46, 0.16, 0.12), 0.88)

	env._add_box(bldg, Vector3(24.0, 6.2, 11.0), Vector3(0.0, 3.1, 0.0), wall_mat)
	env._add_box(bldg, Vector3(24.6, 0.55, 11.6), Vector3(0.0, 6.35, 0.0), roof_mat)

	for wx in [-8.0, -3.5, 2.5, 7.5]:
		env._add_box(bldg, Vector3(2.4, 2.0, 0.24), Vector3(wx, 3.9, 5.48), dark_win)
	env._add_box(bldg, Vector3(2.2, 3.2, 0.26), Vector3(-0.5, 1.6, 5.48), dark_win)
	env._add_box(bldg, Vector3(1.8, 0.65, 0.16), Vector3(5.0, 1.4, 5.50), trim_red)

	# Gudang rendah di sisi kanan barak
	env._add_box(bldg, Vector3(11.0, 4.4, 9.5), Vector3(17.5, 2.2, -0.5), wall_mat)
	env._add_box(bldg, Vector3(11.4, 0.4, 9.9), Vector3(17.5, 4.5, -0.5), roof_mat)
	for sx in [14.5, 18.0, 21.0]:
		env._add_box(bldg, Vector3(2.0, 1.6, 0.22), Vector3(sx, 2.9, 4.24), dark_win)

	if with_striped_tarp:
		var tarp_mat := StandardMaterial3D.new()
		tarp_mat.albedo_texture = env._load_tex("res://assets/textures/terrain/tarp_red_white_worn.png")
		tarp_mat.albedo_color = wall_tint
		tarp_mat.roughness = 0.92
		tarp_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		tarp_mat.uv1_scale = Vector3(1.5, 1.2, 1.0)

		var tarp := MeshInstance3D.new()
		var plane := PlaneMesh.new()
		plane.size = Vector2(12.5, 7.8)
		tarp.mesh = plane
		tarp.material_override = tarp_mat
		tarp.position = Vector3(-14.2, 3.35, 3.2)
		tarp.rotation_degrees = Vector3(28.0, 10.0, 22.0)
		bldg.add_child(tarp)

		var pole_mat: Material = env._make_mat(Color(0.18, 0.19, 0.18), 0.80)
		for px in [-19.0, -9.8]:
			var pole := MeshInstance3D.new()
			var pc := CylinderMesh.new()
			pc.top_radius = 0.12
			pc.bottom_radius = 0.14
			pc.height = 4.6
			pole.mesh = pc
			pole.material_override = pole_mat
			pole.position = Vector3(px, 2.3, 6.2)
			bldg.add_child(pole)

static func _create_watchtower(env: Node3D, pos: Vector3) -> void:
	if env._is_inside_bunker_exclusion(Vector2(pos.x, pos.z), 5.0):
		return
	pos.y = env._get_ground_height(pos.x, pos.z) - 0.15
	if env._try_add_prop("watchtower", pos, 0.0, 1.0):
		return
	var tower := Node3D.new()
	tower.name = "Watchtower"
	tower.position = pos
	env.add_child(tower)

	var wall_tint: Color = env.current_map_preset.get("wall_tint", Color(0.90, 0.89, 0.85))
	var concrete := StandardMaterial3D.new()
	concrete.albedo_texture = env._load_tex("res://assets/textures/terrain/wall_concrete_grungy.png")
	concrete.albedo_color = wall_tint.darkened(0.10)
	concrete.roughness = 0.94
	concrete.uv1_scale = Vector3(1.0, 3.0, 1.0)

	var dark_concrete := StandardMaterial3D.new()
	dark_concrete.albedo_texture = env._load_tex("res://assets/textures/terrain/wall_bunker_dark.png")
	dark_concrete.roughness = 0.94

	var glass := PBRMaterials.get_material("tinted_glass", Color(0.12, 0.20, 0.24))
	var steel: Material = env._make_mat(Color(0.18, 0.20, 0.19), 0.78)
	var accent: Material = env._make_mat(Color(0.50, 0.16, 0.13), 0.86)

	env._add_box(tower, Vector3(5.4, 4.0, 5.4), Vector3(0.0, 2.0, 0.0), dark_concrete)
	env._add_box(tower, Vector3(4.5, 15.8, 4.5), Vector3(0.0, 11.8, 0.0), concrete)
	env._add_box(tower, Vector3(4.8, 0.9, 4.8), Vector3(0.0, 14.8, 0.0), accent)
	env._add_box(tower, Vector3(4.8, 0.9, 4.8), Vector3(0.0, 9.2, 0.0), accent)
	env._add_box(tower, Vector3(8.2, 0.7, 8.2), Vector3(0.0, 19.8, 0.0), dark_concrete)
	env._add_box(tower, Vector3(7.2, 3.4, 7.2), Vector3(0.0, 21.8, 0.0), glass)
	for sx in [-3.55, 3.55]:
		for sz in [-3.55, 3.55]:
			env._add_box(tower, Vector3(0.45, 3.6, 0.45), Vector3(sx, 21.8, sz), steel)
	env._add_box(tower, Vector3(8.4, 0.75, 8.4), Vector3(0.0, 23.8, 0.0), dark_concrete)
	env._add_box(tower, Vector3(8.6, 0.25, 8.6), Vector3(0.0, 24.25, 0.0), accent)

	var search_pivot := Node3D.new()
	search_pivot.position = Vector3(0.0, 22.8, 0.0)
	tower.add_child(search_pivot)
	var searchlight := SpotLight3D.new()
	searchlight.light_color = Color(0.92, 0.96, 0.82)
	searchlight.light_energy = 0.0
	searchlight.spot_range = 105.0
	searchlight.spot_angle = 34.0
	searchlight.shadow_enabled = false
	searchlight.rotation_degrees.x = -28.0
	search_pivot.add_child(searchlight)
	env._searchlight_pivots.append(search_pivot)

static func _create_hangar(env: Node3D, pos: Vector3, yaw: float) -> void:
	if env._is_inside_bunker_exclusion(Vector2(pos.x, pos.z), 13.0):
		return
	pos.y = env._get_ground_height(pos.x, pos.z) - 0.15
	if env._try_add_prop("hangar", pos, yaw, 1.0):
		return
	var hangar := Node3D.new()
	hangar.name = "AircraftHangar"
	hangar.position = pos
	hangar.rotation.y = yaw
	env.add_child(hangar)

	var hangar_tint: Color = env.current_map_preset.get("hangar_tint", Color(0.88, 0.87, 0.84))
	var wall_mat := StandardMaterial3D.new()
	wall_mat.albedo_texture = env._load_tex("res://assets/textures/terrain/hangar_rusted.png")
	wall_mat.albedo_color = hangar_tint
	wall_mat.roughness = 0.86
	wall_mat.uv1_scale = Vector3(3.0, 1.0, 1.0)

	var roof_mat := StandardMaterial3D.new()
	roof_mat.albedo_texture = env._load_tex("res://assets/textures/terrain/roof_tar_dark.png")
	roof_mat.roughness = 0.92
	roof_mat.uv1_scale = Vector3(3.0, 2.0, 1.0)

	var door_mat: Material = env._make_mat(Color(0.09, 0.10, 0.11), 0.85)
	var trim_mat: Material = env._make_mat(Color(0.45, 0.18, 0.14), 0.88)

	env._add_box(hangar, Vector3(24.0, 5.4, 18.0), Vector3(0.0, 2.7, 0.0), wall_mat)
	env._add_box(hangar, Vector3(24.2, 0.5, 0.4), Vector3(0.0, 5.35, 9.02), trim_mat)
	env._add_box(hangar, Vector3(17.0, 4.8, 0.4), Vector3(0.0, 2.4, 9.02), door_mat)

	var roof := MeshInstance3D.new()
	roof.mesh = _create_hangar_roof_mesh(env)
	roof.material_override = roof_mat
	hangar.add_child(roof)

static func _create_hangar_roof_mesh(env: Node3D) -> ArrayMesh:
	var length_segments := 14
	var arc_segments := 14
	var half_len := 12.3
	var radius_z := 9.35
	var arch_h := 4.8
	var base_y := 5.35

	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for x_index in range(length_segments + 1):
		var x := -half_len + (half_len * 2.0) * float(x_index) / float(length_segments)
		for arc_index in range(arc_segments + 1):
			var angle := PI * float(arc_index) / float(arc_segments)
			var y := base_y + sin(angle) * arch_h
			var z := cos(angle) * radius_z
			surface.set_uv(Vector2(float(x_index) / float(length_segments), float(arc_index) / float(arc_segments)))
			surface.add_vertex(Vector3(x, y, z))
	for x_index in range(length_segments):
		for arc_index in range(arc_segments):
			var a := x_index * (arc_segments + 1) + arc_index
			var b := a + 1
			var d := a + arc_segments + 1
			var cc := d + 1
			surface.add_index(a)
			surface.add_index(b)
			surface.add_index(d)
			surface.add_index(b)
			surface.add_index(cc)
			surface.add_index(d)

	var base_v := (length_segments + 1) * (arc_segments + 1)
	surface.set_uv(Vector2(0.5, 0.0))
	surface.add_vertex(Vector3(half_len, base_y, 0.0))
	var right_center := base_v
	base_v += 1
	for arc_index in range(arc_segments + 1):
		var angle := PI * float(arc_index) / float(arc_segments)
		surface.set_uv(Vector2(0.5 + cos(angle) * 0.5, sin(angle)))
		surface.add_vertex(Vector3(half_len, base_y + sin(angle) * arch_h, cos(angle) * radius_z))
	for arc_index in range(arc_segments):
		surface.add_index(right_center)
		surface.add_index(right_center + 1 + arc_index)
		surface.add_index(right_center + 1 + arc_index + 1)
	base_v += arc_segments + 1

	surface.set_uv(Vector2(0.5, 0.0))
	surface.add_vertex(Vector3(-half_len, base_y, 0.0))
	var left_center := base_v
	for arc_index in range(arc_segments + 1):
		var angle := PI * float(arc_index) / float(arc_segments)
		surface.set_uv(Vector2(0.5 + cos(angle) * 0.5, sin(angle)))
		surface.add_vertex(Vector3(-half_len, base_y + sin(angle) * arch_h, cos(angle) * radius_z))
	for arc_index in range(arc_segments):
		surface.add_index(left_center)
		surface.add_index(left_center + 1 + arc_index + 1)
		surface.add_index(left_center + 1 + arc_index)

	surface.generate_normals()
	return surface.commit()

static func _create_fuel_silos(env: Node3D, pos: Vector3) -> void:
	if env._is_inside_bunker_exclusion(Vector2(pos.x, pos.z), 8.0):
		return
	pos.y = env._get_ground_height(pos.x, pos.z) - 0.2
	var group := Node3D.new()
	group.name = "FuelSilos"
	group.position = pos
	env.add_child(group)

	var wall_tint: Color = env.current_map_preset.get("wall_tint", Color(0.90, 0.89, 0.85))
	var silo_mat := StandardMaterial3D.new()
	silo_mat.albedo_texture = env._load_tex("res://assets/textures/terrain/silo_weathered.png")
	silo_mat.albedo_color = wall_tint
	silo_mat.roughness = 0.82
	silo_mat.metallic = 0.18
	silo_mat.uv1_scale = Vector3(2.0, 1.5, 1.0)

	var dome_mat: Material = env._make_mat(Color(0.52, 0.53, 0.52) * wall_tint, 0.82)

	var offsets: Array[Vector3] = [
		Vector3(0.0, 0.0, 0.0),
		Vector3(14.5, 0.0, 4.5),
		Vector3(7.2, 0.0, -11.0)
	]
	for off in offsets:
		var tank := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 5.4
		cyl.bottom_radius = 5.4
		cyl.height = 11.0
		cyl.radial_segments = 20
		tank.mesh = cyl
		tank.material_override = silo_mat
		tank.position = off + Vector3(0.0, 5.5, 0.0)
		group.add_child(tank)

		var dome := MeshInstance3D.new()
		var cap := CylinderMesh.new()
		cap.top_radius = 2.6
		cap.bottom_radius = 5.5
		cap.height = 2.0
		cap.radial_segments = 20
		dome.mesh = cap
		dome.material_override = dome_mat
		dome.position = off + Vector3(0.0, 12.0, 0.0)
		group.add_child(dome)

static func _create_radar_dish(env: Node3D) -> void:
	if env._is_inside_bunker_exclusion(Vector2(-16.0, -48.0), 2.0):
		return
	var base := Node3D.new()
	base.name = "RadarAntenna"
	base.position = Vector3(-16.0, env._get_ground_height(-16.0, -48.0), -48.0)
	env.add_child(base)
	var pole_mat: Material = env._make_mat(Color(0.24, 0.26, 0.24), 0.82)
	var pole := MeshInstance3D.new()
	var pole_mesh := CylinderMesh.new()
	pole_mesh.top_radius = 0.16
	pole_mesh.bottom_radius = 0.24
	pole_mesh.height = 8.5
	pole.mesh = pole_mesh
	pole.position.y = 4.25
	pole.material_override = pole_mat
	base.add_child(pole)
	env._radar_pivot = Node3D.new()
	env._radar_pivot.position.y = 8.5
	base.add_child(env._radar_pivot)
	env._add_box(env._radar_pivot, Vector3(4.2, 0.16, 0.20), Vector3.ZERO, pole_mat)
	var dish := MeshInstance3D.new()
	var dish_mesh := CylinderMesh.new()
	dish_mesh.top_radius = 0.0
	dish_mesh.bottom_radius = 1.25
	dish_mesh.height = 0.22
	dish_mesh.radial_segments = 18
	dish.mesh = dish_mesh
	dish.rotation_degrees.x = -65.0
	dish.position = Vector3(1.5, 0.0, 0.0)
	var dish_mat: Material = env._make_mat(Color(0.56, 0.58, 0.55), 0.78)
	dish.material_override = dish_mat
	env._radar_pivot.add_child(dish)
