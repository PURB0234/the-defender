extends Node3D

const PBRMaterials = preload("res://scripts/pbr_materials.gd")
const AssetLoader = preload("res://scripts/asset_loader.gd")
const TerrainSystemScript = preload("res://scripts/terrain_system.gd")
const TextureBaker = preload("res://scripts/texture_baker.gd")

var graphics_quality: String = "HIGH"
var _searchlight_pivots: Array[Node3D] = []
var _radar_pivot: Node3D
var _is_night: bool = false
var _quality_allows_searchlights: bool = true
var terrain: Node3D
var _sky_material: PanoramaSkyMaterial
var _sky_textures: Array[Texture2D] = []
var _pbr_maps: Dictionary = {}

# Membangun arena pangkalan militer 360 derajat (bunker karung pasir, jalan aspal,
# menara pengawas, hanggar pesawat, barikade, dan cincin pegunungan) secara prosedural.
# Semua mesh di sini bisa kamu ganti dengan model 3D (.glb/.gltf) nantinya.

func _process(delta: float) -> void:
	for pivot in _searchlight_pivots:
		pivot.rotation.y += delta * 0.22
	if _radar_pivot:
		_radar_pivot.rotation.y += delta * 1.6

func build_arena() -> void:
	_build_lighting_and_sky()
	_build_ground_and_runway()
	_build_sandbag_bunker()
	_build_military_base_props()
	_build_natural_environment()


func _build_lighting_and_sky() -> void:
	var world_env := WorldEnvironment.new()
	world_env.name = "WorldEnvironment"
	var env := Environment.new()
	var sky := Sky.new()
	sky.radiance_size = Sky.RADIANCE_SIZE_64
	_sky_textures = [
		load("res://assets/textures/terrain/sky_clouds_day.png") as Texture2D,
		load("res://assets/textures/terrain/sky_clouds_dusk.png") as Texture2D,
		load("res://assets/textures/terrain/sky_clouds_night.png") as Texture2D
	]
	_sky_material = PanoramaSkyMaterial.new()
	_sky_material.panorama = _sky_textures[0]
	_sky_material.energy_multiplier = 1.0
	sky.sky_material = _sky_material

	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_color = Color(0.78, 0.83, 0.91)
	env.ambient_light_energy = 0.82
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_depth_begin = 95.0
	env.fog_depth_end = 280.0
	env.fog_light_color = Color("#C8D6E5")
	env.fog_sun_scatter = 0.0
	env.fog_aerial_perspective = false
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = false
	env.ssao_enabled = false
	env.ssr_enabled = false
	env.volumetric_fog_enabled = false
	world_env.environment = env
	add_child(world_env)

	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.light_color = Color(1.0, 0.94, 0.82)
	sun.light_energy = 1.15
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 90.0
	sun.rotation_degrees = Vector3(-42.0, -35.0, 0.0)
	add_child(sun)
	apply_graphics_quality(graphics_quality)

func apply_graphics_quality(level: String) -> void:
	graphics_quality = level
	_quality_allows_searchlights = level.to_lower() != "low"
	_refresh_searchlights()
	var world_env := get_node_or_null("WorldEnvironment") as WorldEnvironment
	var sun := get_node_or_null("Sun") as DirectionalLight3D
	if world_env == null or world_env.environment == null:
		return
	var env := world_env.environment
	env.glow_enabled = false
	env.ssao_enabled = false
	env.ssr_enabled = false
	env.volumetric_fog_enabled = false
	env.fog_enabled = level.to_lower() != "low"
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_depth_begin = 95.0
	env.fog_depth_end = 280.0
	env.fog_light_color = Color("#C8D6E5")
	if sun:
		sun.shadow_enabled = level.to_lower() != "low"
		sun.directional_shadow_max_distance = 90.0 if level.to_lower() == "high" else 65.0
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL

func set_night_lighting(enabled: bool) -> void:
	_is_night = enabled
	_refresh_searchlights()

func set_sky_day_factor(value: float) -> void:
	if _sky_material == null or _sky_textures.size() < 3:
		return
	var factor := clampf(value, 0.0, 1.0)
	if factor >= 0.75:
		_sky_material.panorama = _sky_textures[0]
		_sky_material.energy_multiplier = 1.0
	elif factor >= 0.25:
		_sky_material.panorama = _sky_textures[1]
		_sky_material.energy_multiplier = 0.9
	else:
		_sky_material.panorama = _sky_textures[2]
		_sky_material.energy_multiplier = 0.72

func _refresh_searchlights() -> void:
	for pivot in _searchlight_pivots:
		for child in pivot.get_children():
			if child is SpotLight3D:
				(child as SpotLight3D).light_energy = 4.2 if _is_night and _quality_allows_searchlights else 0.0

func _build_ambient_dust() -> void:
	var dust := GPUParticles3D.new()
	dust.name = "AmbientBattlefieldDust"
	dust.amount = 12
	dust.set_meta("base_amount", 12)
	dust.add_to_group("performance_particles")
	dust.lifetime = 6.0
	dust.emitting = true
	dust.position = Vector3(0.0, 2.0, 0.0)
	var process := ParticleProcessMaterial.new()
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	process.emission_box_extents = Vector3(22.0, 5.0, 22.0)
	process.direction = Vector3(0.2, 0.45, 0.1)
	process.spread = 55.0
	process.initial_velocity_min = 0.05
	process.initial_velocity_max = 0.32
	process.gravity = Vector3(0.0, -0.08, 0.0)
	process.scale_min = 0.018
	process.scale_max = 0.045
	process.color = Color(0.72, 0.68, 0.56, 0.28)
	dust.process_material = process
	var particle_mesh := SphereMesh.new()
	particle_mesh.radius = 0.10
	particle_mesh.height = 0.20
	var particle_mat := StandardMaterial3D.new()
	particle_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	particle_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	particle_mat.albedo_color = Color(0.72, 0.68, 0.56, 0.24)
	particle_mesh.material = particle_mat
	dust.draw_pass_1 = particle_mesh
	add_child(dust)

func _build_ground_and_runway() -> void:
	# Heightmap 460 m dengan collision mesh menggantikan plane datar dan box collider.
	_pbr_maps = TextureBaker.get_or_bake()
	terrain = TerrainSystemScript.new()
	terrain.name = "TerrainSystem"
	add_child(terrain)
	terrain.build(_pbr_maps)

	# Jalan mengikuti koridor datar yang sudah disediakan heightmap.
	var road_mat := PBRMaterials.get_material("asphalt", Color(0.8, 0.82, 0.8))
	var line_mat := _make_mat(Color(0.72, 0.69, 0.55), 0.88)
	var road1 := MeshInstance3D.new()
	var r1_mesh := BoxMesh.new()
	r1_mesh.size = Vector3(14.0, 0.045, 260.0)
	road1.mesh = r1_mesh
	road1.material_override = road_mat
	road1.position = Vector3(-28.0, 0.015, 0.0)
	add_child(road1)

	var road2 := MeshInstance3D.new()
	var r2_mesh := BoxMesh.new()
	r2_mesh.size = Vector3(260.0, 0.045, 14.0)
	road2.mesh = r2_mesh
	road2.material_override = road_mat
	road2.position = Vector3(0.0, 0.015, -46.0)
	add_child(road2)

	# Marka jalan dibuat tipis agar tidak tampak seperti balok tebal.
	for i in range(-10, 11):
		var dash := MeshInstance3D.new()
		var dm := BoxMesh.new()
		dm.size = Vector3(0.16, 0.012, 4.5)
		dash.mesh = dm
		dash.material_override = line_mat
		dash.position = Vector3(-28.0, 0.043, float(i) * 11.0)
		add_child(dash)

func _build_sandbag_bunker() -> void:
	# Benteng karung pasir melingkar 360 derajat mengelilingi pemain
	var bunker := Node3D.new()
	bunker.name = "SandbagBunker"
	add_child(bunker)

	var burlap_material := StandardMaterial3D.new()
	burlap_material.albedo_texture = _pbr_maps.get("burlap_albedo") as Texture2D
	burlap_material.normal_enabled = true
	burlap_material.normal_texture = _pbr_maps.get("burlap_normal") as Texture2D
	burlap_material.roughness_texture = _pbr_maps.get("burlap_roughness") as Texture2D
	burlap_material.roughness = 0.95
	var bag_mat_a := burlap_material.duplicate() as StandardMaterial3D
	bag_mat_a.albedo_color = Color(0.95, 0.87, 0.70)
	var bag_mat_b := burlap_material.duplicate() as StandardMaterial3D
	bag_mat_b.albedo_color = Color(0.80, 0.72, 0.56)
	var bag_mesh := _create_sandbag_mesh()

	var radius := 2.95
	var bags_per_ring := 16
	for row in range(3):
		var angle_offset := 0.5 * (TAU / float(bags_per_ring)) if (row % 2 == 1) else 0.0
		for i in range(bags_per_ring):
			var ang := float(i) / float(bags_per_ring) * TAU + angle_offset
			var bag_position := Vector3(cos(ang) * radius, 0.22 + float(row) * 0.38, sin(ang) * radius)
			var bag_yaw := -ang + PI * 0.5
			if _try_add_prop("sandbag", bag_position, bag_yaw, 0.9):
				continue
			var bag := MeshInstance3D.new()
			bag.mesh = bag_mesh
			bag.material_override = bag_mat_a if ((i + row) % 2 == 0) else bag_mat_b
			bag.position = bag_position
			bag.rotation.y = bag_yaw
			bunker.add_child(bag)

	# Lantai beton bunker
	var floor_mesh := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 2.9
	cyl.bottom_radius = 3.1
	cyl.height = 0.2
	floor_mesh.mesh = cyl
	floor_mesh.material_override = PBRMaterials.get_material("concrete", Color(0.78, 0.78, 0.75))
	floor_mesh.position = Vector3(0.0, 0.08, 0.0)
	bunker.add_child(floor_mesh)

func _create_sandbag_mesh() -> ArrayMesh:
	# Karung memanjang dengan badan menggembung, ujung terjepit, dan bagian bawah sedikit slump.
	var length_segments := 20
	var radial_segments := 12
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for x_index in range(length_segments + 1):
		var along := float(x_index) / float(length_segments) * 2.0 - 1.0
		var end_shape := pow(maxf(0.0, 1.0 - pow(absf(along), 3.4)), 0.58)
		var center_drop := -0.035 * (1.0 - along * along)
		for ring_index in range(radial_segments + 1):
			var angle := float(ring_index) / float(radial_segments) * TAU
			var vertical_radius := 0.255 * end_shape
			var depth_radius := 0.285 * end_shape
			var seam_pinched := 1.0 - 0.08 * absf(along)
			var organic := 1.0 + 0.025 * sin(along * 19.0 + angle * 3.0) * sin(angle * 2.0)
			var vertex := Vector3(
				along * 0.59,
				0.27 + center_drop + sin(angle) * vertical_radius * seam_pinched * organic,
				cos(angle) * depth_radius * organic
			)
			surface.set_uv(Vector2(float(x_index) / float(length_segments), float(ring_index) / float(radial_segments)))
			surface.add_vertex(vertex)
	for x_index in range(length_segments):
		for ring_index in range(radial_segments):
			var a := x_index * (radial_segments + 1) + ring_index
			var b := a + 1
			var c := a + radial_segments + 1
			var d := c + 1
			surface.add_index(a)
			surface.add_index(c)
			surface.add_index(b)
			surface.add_index(b)
			surface.add_index(c)
			surface.add_index(d)
	surface.generate_normals()
	surface.generate_tangents()
	return surface.commit()

func _build_military_base_props() -> void:
	# Menara Pengawas (seperti di screenshot The Last Defender)
	_create_watchtower(Vector3(-8.0, 0.0, -58.0))
	_create_watchtower(Vector3(64.0, 0.0, 48.0))

	# Hanggar pesawat di sisi kanan
	_create_hangar(Vector3(52.0, 0.0, -36.0), 0.35)
	_create_barracks(Vector3(-62.0, 0.0, -28.0), 0.10)
	_create_barracks(Vector3(-74.0, 0.0, -8.0), -0.08)
	_create_silo_cluster(Vector3(76.0, 0.0, -26.0))
	_create_perimeter_wire()
	_create_radar_dish()

	# Peti amunisi & barikade di sekitar arena
	var crate_positions: Array[Vector3] = [
		Vector3(16.0, 0.0, -18.0),
		Vector3(-19.0, 0.0, -24.0),
		Vector3(24.0, 0.0, 14.0),
		Vector3(-22.0, 0.0, 26.0),
		Vector3(8.0, 0.0, 32.0),
		Vector3(-36.0, 0.0, -8.0)
	]
	var crate_mat := _make_mat(Color(0.32, 0.37, 0.24), 0.85)
	for crate_index in range(crate_positions.size()):
		var pos := crate_positions[crate_index]
		pos.y = _get_ground_height(pos.x, pos.z)
		var crate_asset := "supply_crate" if crate_index % 2 == 1 else "crate"
		if _try_add_prop(crate_asset, pos, randf_range(0.0, TAU), 1.0):
			continue
		var crate := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(2.4, 1.5, 2.0)
		crate.mesh = bm
		crate.material_override = crate_mat
		crate.position = pos + Vector3(0.0, 0.75, 0.0)
		crate.rotation.y = randf_range(0.0, TAU)
		add_child(crate)

	# Drum peledak sebagai cover tambahan; model eksternal opsional.
	var barrel_positions: Array[Vector3] = [
		Vector3(34.0, 0.0, -16.0),
		Vector3(-34.0, 0.0, 18.0),
		Vector3(42.0, 0.0, 30.0),
		Vector3(-48.0, 0.0, -34.0)
	]
	for barrel_pos in barrel_positions:
		var grounded_pos := Vector3(barrel_pos.x, _get_ground_height(barrel_pos.x, barrel_pos.z), barrel_pos.z)
		if _try_add_prop("explosive_barrel", grounded_pos, randf_range(0.0, TAU), 1.0):
			continue
		var barrel := MeshInstance3D.new()
		var barrel_mesh := CylinderMesh.new()
		barrel_mesh.top_radius = 0.62
		barrel_mesh.bottom_radius = 0.62
		barrel_mesh.height = 1.35
		barrel.mesh = barrel_mesh
		barrel.material_override = _make_mat(Color(0.42, 0.24, 0.12), 0.78)
		barrel.position = grounded_pos + Vector3(0.0, 0.68, 0.0)
		add_child(barrel)


func _build_natural_environment() -> void:
	# Vegetasi dan batu dibuat dengan MultiMesh agar ratusan objek hanya memakai sedikit draw call.
	var rng := RandomNumberGenerator.new()
	rng.seed = 731942
	var tree_positions := _sample_environment_positions(34, 112.0, 202.0, rng, 0.86)
	var shrub_positions := _sample_environment_positions(92, 96.0, 208.0, rng, 0.78)
	var grass_positions := _sample_environment_positions(210, 88.0, 210.0, rng, 0.76)
	var rock_positions := _sample_environment_positions(54, 104.0, 214.0, rng, 0.82)

	var trunk_mesh := CylinderMesh.new()
	trunk_mesh.top_radius = 0.13
	trunk_mesh.bottom_radius = 0.25
	trunk_mesh.height = 2.5
	trunk_mesh.radial_segments = 7
	var branch_mesh := CylinderMesh.new()
	branch_mesh.top_radius = 0.055
	branch_mesh.bottom_radius = 0.11
	branch_mesh.height = 1.25
	branch_mesh.radial_segments = 6
	var trunk_mat := _make_mat(Color(0.22, 0.15, 0.09), 0.96)
	var canopy_mesh := _create_organic_foliage_mesh()
	var canopy_mat := _make_mat(Color(0.25, 0.27, 0.14), 0.98)
	var canopy_light_mat := _make_mat(Color(0.38, 0.37, 0.20), 0.98)
	var shrub_mesh := _create_organic_foliage_mesh()
	var shrub_mat := _make_mat(Color(0.34, 0.32, 0.17), 0.99)
	var grass_mesh := _create_grass_blade_mesh()
	var grass_mat := _make_mat(Color(0.43, 0.41, 0.23), 1.0)
	var rock_mesh := _create_rock_mesh()
	var rock_mat := PBRMaterials.get_material("rock", Color(0.72, 0.70, 0.63))

	var trunk_transforms: Array[Transform3D] = []
	var branch_transforms: Array[Transform3D] = []
	var canopy_transforms: Array[Transform3D] = []
	var canopy_light_transforms: Array[Transform3D] = []
	for position in tree_positions:
		var height_scale := rng.randf_range(0.68, 1.08)
		var yaw := rng.randf_range(0.0, TAU)
		trunk_transforms.append(_scatter_transform(position + Vector3(0.0, 1.22 * height_scale, 0.0), Vector3(0.9, height_scale, 0.9), yaw))
		for branch_index in range(3):
			var branch_angle := yaw + float(branch_index) * TAU / 3.0
			var branch_position := position + Vector3(cos(branch_angle) * 0.38, 2.05 * height_scale, sin(branch_angle) * 0.38)
			var branch_basis := Basis(Vector3.UP, branch_angle) * Basis(Vector3.RIGHT, -0.72)
			branch_transforms.append(Transform3D(branch_basis.scaled(Vector3(0.8, 0.8, 0.8) * height_scale), branch_position))
		canopy_transforms.append(_scatter_transform(position + Vector3(0.0, 3.0 * height_scale, 0.0), Vector3(1.05, 1.22, 1.05) * height_scale, yaw))
		for crown_index in range(3):
			var crown_angle := yaw + float(crown_index) * TAU / 3.0
			var crown_offset := Vector3(cos(crown_angle) * 0.78, 2.85 * height_scale, sin(crown_angle) * 0.78)
			canopy_light_transforms.append(_scatter_transform(position + crown_offset, Vector3(0.82, 0.92, 0.82) * height_scale, crown_angle))
	_add_scatter_multimesh("TreeTrunks", trunk_mesh, trunk_mat, trunk_transforms)
	_add_scatter_multimesh("TreeBranches", branch_mesh, trunk_mat, branch_transforms)
	_add_scatter_multimesh("TreeCanopies", canopy_mesh, canopy_mat, canopy_transforms)
	_add_scatter_multimesh("TreeCanopyClusters", canopy_mesh, canopy_light_mat, canopy_light_transforms)

	var shrub_transforms: Array[Transform3D] = []
	for position in shrub_positions:
		var size := rng.randf_range(0.45, 0.95)
		for lobe_index in range(3):
			var lobe_angle := float(lobe_index) * TAU / 3.0
			var lobe_offset := Vector3(cos(lobe_angle) * 0.34, 0.28 * size, sin(lobe_angle) * 0.34)
			shrub_transforms.append(_scatter_transform(position + lobe_offset, Vector3(0.62, 0.58, 0.62) * size, rng.randf_range(0.0, TAU)))
	_add_scatter_multimesh("ShrubPatches", shrub_mesh, shrub_mat, shrub_transforms)

	var grass_transforms: Array[Transform3D] = []
	for position in grass_positions:
		var size := rng.randf_range(0.48, 0.95)
		grass_transforms.append(_scatter_transform(position + Vector3(0.0, 0.27 * size, 0.0), Vector3(size, size, size), rng.randf_range(0.0, TAU)))
	_add_scatter_multimesh("GrassClumps", grass_mesh, grass_mat, grass_transforms)

	var rock_transforms: Array[Transform3D] = []
	for position in rock_positions:
		var size := rng.randf_range(0.45, 1.35)
		rock_transforms.append(_scatter_transform(position + Vector3(0.0, 0.34 * size, 0.0), Vector3(1.0, 0.72, 0.9) * size, rng.randf_range(0.0, TAU)))
	_add_scatter_multimesh("ScatteredRocks", rock_mesh, rock_mat, rock_transforms)

func _create_organic_foliage_mesh() -> ArrayMesh:
	var sphere := SphereMesh.new()
	sphere.radial_segments = 10
	sphere.rings = 6
	var arrays := sphere.get_mesh_arrays()
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	for index in range(vertices.size()):
		var vertex := vertices[index]
		var variation := 1.0 + 0.075 * sin(vertex.x * 17.0 + vertex.z * 11.0) * cos(vertex.y * 13.0)
		vertices[index] = vertex * variation
	arrays[Mesh.ARRAY_VERTEX] = vertices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh

func _create_grass_blade_mesh() -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for blade_index in range(3):
		var angle := float(blade_index) * TAU / 3.0
		var direction := Vector3(cos(angle), 0.0, sin(angle))
		var side := Vector3(-direction.z, 0.0, direction.x) * 0.085
		var base := Vector3.ZERO
		var tip := direction * 0.16 + Vector3(0.0, 0.46 + float(blade_index % 2) * 0.12, 0.0)
		surface.set_uv(Vector2(0.0, 1.0))
		surface.add_vertex(base - side)
		surface.set_uv(Vector2(1.0, 1.0))
		surface.add_vertex(base + side)
		surface.set_uv(Vector2(0.5, 0.0))
		surface.add_vertex(tip)
	surface.generate_normals()
	return surface.commit()

func _create_rock_mesh() -> ArrayMesh:
	var sphere := SphereMesh.new()
	sphere.radial_segments = 9
	sphere.rings = 5
	var arrays := sphere.get_mesh_arrays()
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	for index in range(vertices.size()):
		var vertex := vertices[index]
		var variation := 1.0 + 0.13 * sin(vertex.x * 9.0 + vertex.z * 5.0) * cos(vertex.y * 7.0)
		var shaped := vertex * variation
		shaped.y = maxf(-0.72, shaped.y * 0.82)
		vertices[index] = shaped
	arrays[Mesh.ARRAY_VERTEX] = vertices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh

func _sample_environment_positions(count: int, min_radius: float, max_radius: float, rng: RandomNumberGenerator, min_normal_y: float) -> Array[Vector3]:
	var positions: Array[Vector3] = []
	var attempts := 0
	while positions.size() < count and attempts < count * 28:
		attempts += 1
		var angle := rng.randf_range(0.0, TAU)
		var radius := sqrt(rng.randf_range(min_radius * min_radius, max_radius * max_radius))
		var x := cos(angle) * radius
		var z := sin(angle) * radius
		# Koridor jalan dan area pangkalan dibiarkan terbuka.
		if absf(x + 28.0) < 13.0 or absf(z + 46.0) < 13.0:
			continue
		if terrain != null and terrain.has_method("get_terrain_normal"):
			var normal: Vector3 = terrain.call("get_terrain_normal", x, z)
			if normal.y < min_normal_y:
				continue
		var y := float(terrain.call("get_terrain_height", x, z)) if terrain != null else 0.0
		positions.append(Vector3(x, y, z))
	return positions

func _scatter_transform(position: Vector3, scale: Vector3, yaw: float) -> Transform3D:
	var basis := Basis(Vector3.UP, yaw).scaled(scale)
	return Transform3D(basis, position)

func _add_scatter_multimesh(node_name: String, mesh: Mesh, material: Material, transforms: Array[Transform3D]) -> void:
	if transforms.is_empty():
		return
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.mesh = mesh
	multi.instance_count = transforms.size()
	for index in range(transforms.size()):
		multi.set_instance_transform(index, transforms[index])
	var instance := MultiMeshInstance3D.new()
	instance.name = node_name
	instance.multimesh = multi
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)

func _create_watchtower(pos: Vector3) -> void:
	pos.y = _get_ground_height(pos.x, pos.z)
	if _try_add_prop("watchtower", pos, 0.0, 1.0):
		return
	var tower := Node3D.new()
	tower.position = pos
	add_child(tower)

	var concrete := PBRMaterials.get_material("concrete", Color(0.82, 0.82, 0.77))
	var dark := _make_mat(Color(0.20, 0.25, 0.28), 0.6)
	var accent := _make_mat(Color(0.68, 0.22, 0.18), 0.7)

	var shaft := MeshInstance3D.new()
	var sm := BoxMesh.new()
	sm.size = Vector3(4.5, 20.0, 4.5)
	shaft.mesh = sm
	shaft.material_override = concrete
	shaft.position = Vector3(0.0, 10.0, 0.0)
	tower.add_child(shaft)

	var cabin := MeshInstance3D.new()
	var cm := BoxMesh.new()
	cm.size = Vector3(7.2, 3.6, 7.2)
	cabin.mesh = cm
	cabin.material_override = dark
	cabin.position = Vector3(0.0, 21.8, 0.0)
	tower.add_child(cabin)

	var roof := MeshInstance3D.new()
	var rm := BoxMesh.new()
	rm.size = Vector3(8.0, 0.7, 8.0)
	roof.mesh = rm
	roof.material_override = accent
	roof.position = Vector3(0.0, 23.9, 0.0)
	tower.add_child(roof)

	var search_pivot := Node3D.new()
	search_pivot.position = Vector3(0.0, 22.8, 0.0)
	tower.add_child(search_pivot)
	var searchlight := SpotLight3D.new()
	searchlight.light_color = Color(0.86, 0.94, 0.78)
	searchlight.light_energy = 0.0
	searchlight.spot_range = 105.0
	searchlight.spot_angle = 34.0
	searchlight.shadow_enabled = false
	searchlight.rotation_degrees.x = -28.0
	search_pivot.add_child(searchlight)
	_searchlight_pivots.append(search_pivot)

func _create_perimeter_wire() -> void:
	var wire_root := Node3D.new()
	wire_root.name = "BarbedWirePerimeter"
	add_child(wire_root)
	var wire_mat := PBRMaterials.get_material("gunmetal", Color(0.36, 0.39, 0.34))
	for ring_index in range(3):
		var wire := MeshInstance3D.new()
		var torus := TorusMesh.new()
		torus.inner_radius = 11.45 + float(ring_index) * 0.10
		torus.outer_radius = 11.53 + float(ring_index) * 0.10
		torus.rings = 4
		torus.ring_segments = 64
		wire.mesh = torus
		wire.position.y = 0.68 + float(ring_index) * 0.36
		wire.material_override = wire_mat
		wire_root.add_child(wire)
	for i in range(24):
		var angle := float(i) / 24.0 * TAU
		var post := MeshInstance3D.new()
		var post_mesh := CylinderMesh.new()
		post_mesh.top_radius = 0.035
		post_mesh.bottom_radius = 0.055
		post_mesh.height = 1.65
		post.mesh = post_mesh
		post.position = Vector3(cos(angle) * 11.55, 0.82, sin(angle) * 11.55)
		post.material_override = wire_mat
		wire_root.add_child(post)

func _create_radar_dish() -> void:
	var base := Node3D.new()
	base.name = "RadarAntenna"
	base.position = Vector3(-12.0, _get_ground_height(-12.0, -12.0), -12.0)
	add_child(base)
	var pole := MeshInstance3D.new()
	var pole_mesh := CylinderMesh.new()
	pole_mesh.top_radius = 0.12
	pole_mesh.bottom_radius = 0.18
	pole_mesh.height = 5.8
	pole.mesh = pole_mesh
	pole.position.y = 2.9
	pole.material_override = PBRMaterials.get_material("gunmetal", Color(0.32, 0.36, 0.32))
	base.add_child(pole)
	_radar_pivot = Node3D.new()
	_radar_pivot.position.y = 5.8
	base.add_child(_radar_pivot)
	var arm := MeshInstance3D.new()
	var arm_mesh := BoxMesh.new()
	arm_mesh.size = Vector3(3.8, 0.12, 0.16)
	arm.mesh = arm_mesh
	arm.material_override = pole.material_override
	_radar_pivot.add_child(arm)
	var dish := MeshInstance3D.new()
	var dish_mesh := CylinderMesh.new()
	dish_mesh.top_radius = 0.0
	dish_mesh.bottom_radius = 1.05
	dish_mesh.height = 0.18
	dish_mesh.radial_segments = 24
	dish.mesh = dish_mesh
	dish.rotation_degrees.x = -65.0
	dish.position = Vector3(1.45, 0.0, 0.0)
	dish.material_override = PBRMaterials.get_material("gunmetal", Color(0.58, 0.62, 0.54))
	_radar_pivot.add_child(dish)

func _create_hangar(pos: Vector3, yaw: float) -> void:
	pos.y = _get_ground_height(pos.x, pos.z)
	if _try_add_prop("hangar", pos, yaw, 1.0):
		return
	var hangar := Node3D.new()
	hangar.position = pos
	hangar.rotation.y = yaw
	add_child(hangar)

	var wall_mat := PBRMaterials.get_material("concrete", Color(0.86, 0.85, 0.78))
	var roof_mat := _make_mat(Color(0.45, 0.34, 0.28), 0.85)
	var door_mat := PBRMaterials.get_material("gunmetal", Color(0.42, 0.45, 0.40))

	var body := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(24.0, 5.2, 18.0)
	body.mesh = bm
	body.material_override = wall_mat
	body.position = Vector3(0.0, 2.6, 0.0)
	hangar.add_child(body)

	# Atap lengkung semi-silinder memberi siluet hanggar pesawat, bukan balok datar.
	var roof := MeshInstance3D.new()
	roof.mesh = _create_hangar_roof_mesh()
	roof.material_override = roof_mat
	hangar.add_child(roof)

	# Garis rangka pada fasad untuk memecah bidang beton yang terlalu polos.
	var trim_mat := PBRMaterials.get_material("gunmetal", Color(0.28, 0.32, 0.29))
	for side in [-1.0, 1.0]:
		var trim := MeshInstance3D.new()
		var trim_mesh := BoxMesh.new()
		trim_mesh.size = Vector3(0.28, 5.4, 0.34)
		trim.mesh = trim_mesh
		trim.material_override = trim_mat
		trim.position = Vector3(side * 11.6, 2.7, 8.95)
		hangar.add_child(trim)

	var door := MeshInstance3D.new()
	var dm := BoxMesh.new()
	dm.size = Vector3(16.0, 5.0, 0.4)
	door.mesh = dm
	door.material_override = door_mat
	door.position = Vector3(0.0, 2.5, 9.05)
	hangar.add_child(door)



func _create_barracks(pos: Vector3, yaw: float) -> void:
	pos.y = _get_ground_height(pos.x, pos.z) - 0.15
	var root := Node3D.new()
	root.name = "WeatheredBarracks"
	root.position = pos
	root.rotation.y = yaw
	add_child(root)
	var wall := _textured_material("wall_concrete_weathered.png", Color.WHITE, 0.94)
	var metal := _textured_material("hangar_metal.png", Color.WHITE, 0.82)
	var body := MeshInstance3D.new()
	var body_mesh := BoxMesh.new()
	body_mesh.size = Vector3(22.0, 5.2, 11.0)
	body.mesh = body_mesh
	body.material_override = wall
	body.position.y = 2.6
	root.add_child(body)

	# Jendela berupa bukaan gelap dengan bibir beton sederhana.
	var window_mat := _make_mat(Color(0.045, 0.065, 0.075), 0.96)
	for x_offset in [-7.0, -2.4, 2.4, 7.0]:
		var opening := MeshInstance3D.new()
		var opening_mesh := BoxMesh.new()
		opening_mesh.size = Vector3(2.0, 1.35, 0.10)
		opening.mesh = opening_mesh
		opening.material_override = window_mat
		opening.position = Vector3(x_offset, 3.15, 5.56)
		root.add_child(opening)
	var door := MeshInstance3D.new()
	var door_mesh := BoxMesh.new()
	door_mesh.size = Vector3(2.1, 3.4, 0.16)
	door.mesh = door_mesh
	door.material_override = metal
	door.position = Vector3(-9.0, 1.7, 5.58)
	root.add_child(door)

	var tarp_material := _textured_material("tarp_red_white.png", Color.WHITE, 0.98)
	var tarp := MeshInstance3D.new()
	var tarp_surface := SurfaceTool.new()
	tarp_surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	tarp_surface.set_uv(Vector2(0.0, 0.0))
	tarp_surface.add_vertex(Vector3(-10.0, 4.2, 5.8))
	tarp_surface.set_uv(Vector2(1.0, 0.0))
	tarp_surface.add_vertex(Vector3(10.0, 4.2, 5.8))
	tarp_surface.set_uv(Vector2(0.0, 1.0))
	tarp_surface.add_vertex(Vector3(-10.0, 2.4, 9.8))
	tarp_surface.set_uv(Vector2(1.0, 1.0))
	tarp_surface.add_vertex(Vector3(10.0, 2.4, 9.8))
	tarp_surface.add_index(0)
	tarp_surface.add_index(2)
	tarp_surface.add_index(1)
	tarp_surface.add_index(1)
	tarp_surface.add_index(2)
	tarp_surface.add_index(3)
	tarp_surface.generate_normals()
	tarp.mesh = tarp_surface.commit()
	tarp.material_override = tarp_material
	root.add_child(tarp)

func _create_silo_cluster(origin: Vector3) -> void:
	var silo_material := _textured_material("silo_metal.png", Color.WHITE, 0.76)
	for index in range(3):
		var silo := Node3D.new()
		silo.name = "DistantStorageSilo"
		var offset := Vector3(float(index) * 8.5, 0.0, (0.0 if index == 1 else 3.0))
		var base := origin + offset
		base.y = _get_ground_height(base.x, base.z) - 0.15
		silo.position = base
		add_child(silo)
		var tank := MeshInstance3D.new()
		var tank_mesh := CylinderMesh.new()
		tank_mesh.top_radius = 3.6
		tank_mesh.bottom_radius = 3.8
		tank_mesh.height = 11.0
		tank_mesh.radial_segments = 12
		tank.mesh = tank_mesh
		tank.material_override = silo_material
		tank.position.y = 5.5
		silo.add_child(tank)
		var dome := MeshInstance3D.new()
		var dome_mesh := SphereMesh.new()
		dome_mesh.radial_segments = 12
		dome_mesh.rings = 6
		dome_mesh.radius = 3.65
		dome_mesh.height = 2.0
		dome.mesh = dome_mesh
		dome.material_override = silo_material
		dome.position.y = 11.0
		silo.add_child(dome)

func _textured_material(file_name: String, tint: Color, roughness: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_texture = load("res://assets/textures/terrain/" + file_name) as Texture2D
	material.albedo_color = tint
	material.roughness = roughness
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	return material

func _create_hangar_roof_mesh() -> ArrayMesh:
	var length_segments := 24
	var arc_segments := 20
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for x_index in range(length_segments + 1):
		var x := -12.6 + 25.2 * float(x_index) / float(length_segments)
		for arc_index in range(arc_segments + 1):
			var angle := PI * float(arc_index) / float(arc_segments)
			var y := 5.15 + sin(angle) * 6.1
			var z := cos(angle) * 9.55
			surface.set_uv(Vector2(float(x_index) / float(length_segments), float(arc_index) / float(arc_segments)))
			surface.add_vertex(Vector3(x, y, z))
	for x_index in range(length_segments):
		for arc_index in range(arc_segments):
			var a := x_index * (arc_segments + 1) + arc_index
			var b := a + 1
			var d := a + arc_segments + 1
			var cc := d + 1
			surface.add_index(a)
			surface.add_index(d)
			surface.add_index(b)
			surface.add_index(b)
			surface.add_index(d)
			surface.add_index(cc)
	surface.generate_normals()
	return surface.commit()

func _try_add_prop(asset_id: String, pos: Vector3, yaw: float = 0.0, model_scale: float = 1.0) -> bool:
	var holder := Node3D.new()
	holder.name = "ExternalProp_" + asset_id
	holder.position = pos
	holder.rotation.y = yaw
	add_child(holder)
	if AssetLoader.try_add_model(holder, "props", asset_id, model_scale):
		return true
	holder.queue_free()
	return false


func _get_ground_height(x: float, z: float) -> float:
	if terrain != null and terrain.has_method("get_terrain_height"):
		return float(terrain.call("get_terrain_height", x, z))
	return 0.0

func _make_mat(color: Color, roughness: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	return m
