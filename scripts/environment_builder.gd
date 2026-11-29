extends Node3D

const PBRMaterials = preload("res://scripts/pbr_materials.gd")
const AssetLoader = preload("res://scripts/asset_loader.gd")

var graphics_quality: String = "HIGH"
var _searchlight_pivots: Array[Node3D] = []
var _radar_pivot: Node3D
var _is_night: bool = false
var _quality_allows_searchlights: bool = true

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
	_build_ambient_dust()
	_build_ground_and_runway()
	_build_sandbag_bunker()
	_build_military_base_props()
	_build_mountains_ring()

func _build_lighting_and_sky() -> void:
	var world_env := WorldEnvironment.new()
	world_env.name = "WorldEnvironment"
	var env := Environment.new()
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.22, 0.44, 0.72)
	sky_mat.sky_horizon_color = Color(0.68, 0.78, 0.87)
	sky_mat.ground_bottom_color = Color(0.24, 0.25, 0.19)
	sky_mat.ground_horizon_color = Color(0.56, 0.60, 0.52)
	sky.sky_material = sky_mat

	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.65
	env.fog_enabled = true
	env.fog_light_color = Color(0.68, 0.75, 0.82)
	env.fog_density = 0.0042
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.glow_enabled = true
	env.glow_bloom = 0.25
	env.glow_hdr_threshold = 1.1
	env.ssao_enabled = true
	env.ssao_radius = 2.0
	env.ssao_intensity = 1.2
	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = 0.012
	env.volumetric_fog_length = 180.0
	world_env.environment = env
	add_child(world_env)

	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.light_color = Color(1.0, 0.96, 0.88)
	sun.light_energy = 1.35
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = 180.0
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
	match level.to_lower():
		"low":
			env.glow_enabled = false
			env.ssao_enabled = false
			env.volumetric_fog_enabled = false
			env.fog_density = 0.0025
			if sun:
				sun.shadow_enabled = false
		"medium":
			env.glow_enabled = true
			env.glow_bloom = 0.18
			env.ssao_enabled = false
			env.volumetric_fog_enabled = false
			env.fog_density = 0.0035
			if sun:
				sun.shadow_enabled = true
		"high", _:
			env.glow_enabled = true
			env.glow_bloom = 0.25
			env.ssao_enabled = true
			env.volumetric_fog_enabled = true
			env.fog_density = 0.0042
			if sun:
				sun.shadow_enabled = true

func set_night_lighting(enabled: bool) -> void:
	_is_night = enabled
	_refresh_searchlights()

func _refresh_searchlights() -> void:
	for pivot in _searchlight_pivots:
		for child in pivot.get_children():
			if child is SpotLight3D:
				(child as SpotLight3D).light_energy = 4.2 if _is_night and _quality_allows_searchlights else 0.0

func _build_ambient_dust() -> void:
	var dust := GPUParticles3D.new()
	dust.name = "AmbientBattlefieldDust"
	dust.amount = 34
	dust.set_meta("base_amount", 34)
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
	# Tanah utama + collision (Layer 1)
	var ground_body := StaticBody3D.new()
	ground_body.name = "Ground"
	ground_body.collision_layer = 1
	ground_body.collision_mask = 0
	add_child(ground_body)

	var col := CollisionShape3D.new()
	var box_shape := BoxShape3D.new()
	box_shape.size = Vector3(420.0, 2.0, 420.0)
	col.shape = box_shape
	col.position = Vector3(0.0, -1.0, 0.0)
	ground_body.add_child(col)

	var ground_mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(420.0, 420.0)
	ground_mesh.mesh = plane
	ground_mesh.material_override = PBRMaterials.get_material("terrain", Color(0.78, 0.76, 0.62))
	ground_body.add_child(ground_mesh)

	# Jalan aspal pangkalan (melintang di depan bunker)
	var road_mat := PBRMaterials.get_material("asphalt", Color(0.8, 0.82, 0.8))
	var line_mat := _make_mat(Color(0.85, 0.82, 0.62), 0.8)

	var road1 := MeshInstance3D.new()
	var r1_mesh := BoxMesh.new()
	r1_mesh.size = Vector3(14.0, 0.06, 260.0)
	road1.mesh = r1_mesh
	road1.material_override = road_mat
	road1.position = Vector3(-28.0, 0.02, 0.0)
	add_child(road1)

	var road2 := MeshInstance3D.new()
	var r2_mesh := BoxMesh.new()
	r2_mesh.size = Vector3(260.0, 0.06, 14.0)
	road2.mesh = r2_mesh
	road2.material_override = road_mat
	road2.position = Vector3(0.0, 0.02, -46.0)
	add_child(road2)

	# Marka jalan putus-putus
	for i in range(-10, 11):
		var dash := MeshInstance3D.new()
		var dm := BoxMesh.new()
		dm.size = Vector3(0.5, 0.08, 4.5)
		dash.mesh = dm
		dash.material_override = line_mat
		dash.position = Vector3(-28.0, 0.03, float(i) * 11.0)
		add_child(dash)

func _build_sandbag_bunker() -> void:
	# Benteng karung pasir melingkar 360 derajat mengelilingi pemain
	var bunker := Node3D.new()
	bunker.name = "SandbagBunker"
	add_child(bunker)

	var bag_mat_a := PBRMaterials.get_material("sandbag", Color(0.88, 0.80, 0.63))
	var bag_mat_b := PBRMaterials.get_material("sandbag", Color(0.76, 0.68, 0.52))
	var bag_mesh := CapsuleMesh.new()
	bag_mesh.radius = 0.31
	bag_mesh.height = 1.18
	bag_mesh.radial_segments = 12
	bag_mesh.rings = 4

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
			bag.rotation = Vector3(PI * 0.5, bag_yaw, 0.0)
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

func _build_military_base_props() -> void:
	# Menara Pengawas (seperti di screenshot The Last Defender)
	_create_watchtower(Vector3(-8.0, 0.0, -58.0))
	_create_watchtower(Vector3(64.0, 0.0, 48.0))

	# Hanggar pesawat di sisi kanan
	_create_hangar(Vector3(52.0, 0.0, -36.0), 0.35)
	_create_hangar(Vector3(-62.0, 0.0, 28.0), -0.4)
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
		if _try_add_prop("explosive_barrel", barrel_pos, randf_range(0.0, TAU), 1.0):
			continue
		var barrel := MeshInstance3D.new()
		var barrel_mesh := CylinderMesh.new()
		barrel_mesh.top_radius = 0.62
		barrel_mesh.bottom_radius = 0.62
		barrel_mesh.height = 1.35
		barrel.mesh = barrel_mesh
		barrel.material_override = _make_mat(Color(0.42, 0.24, 0.12), 0.78)
		barrel.position = barrel_pos + Vector3(0.0, 0.68, 0.0)
		add_child(barrel)

func _create_watchtower(pos: Vector3) -> void:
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
	base.position = Vector3(-12.0, 0.0, -12.0)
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
	bm.size = Vector3(24.0, 10.0, 18.0)
	body.mesh = bm
	body.material_override = wall_mat
	body.position = Vector3(0.0, 5.0, 0.0)
	hangar.add_child(body)

	var roof := MeshInstance3D.new()
	var rm := BoxMesh.new()
	rm.size = Vector3(25.2, 1.4, 19.2)
	roof.mesh = rm
	roof.material_override = roof_mat
	roof.position = Vector3(0.0, 10.6, 0.0)
	hangar.add_child(roof)

	var door := MeshInstance3D.new()
	var dm := BoxMesh.new()
	dm.size = Vector3(16.0, 7.2, 0.4)
	door.mesh = dm
	door.material_override = door_mat
	door.position = Vector3(0.0, 3.6, 9.05)
	hangar.add_child(door)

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

func _build_mountains_ring() -> void:
	# Pegunungan latar dibuat dari mesh berfaset tidak beraturan, bukan cone
	# sederhana. Mesh ini hanya dekorasi jauh sehingga collision arena tetap datar.
	var mountain_material := StandardMaterial3D.new()
	mountain_material.vertex_color_use_as_albedo = true
	mountain_material.roughness = 0.96
	var count := 24
	for i in range(count):
		var ang := float(i) / float(count) * TAU
		var dist := randf_range(142.0, 168.0)
		var height := randf_range(32.0, 62.0)
		var radius := randf_range(24.0, 40.0)
		var mountain := MeshInstance3D.new()
		mountain.name = "DistantMountain_%02d" % i
		mountain.mesh = _create_mountain_mesh(radius, height, randi())
		mountain.material_override = mountain_material
		mountain.position = Vector3(cos(ang) * dist, 0.0, sin(ang) * dist)
		mountain.rotation.y = randf_range(0.0, TAU)
		add_child(mountain)

		# Puncak tambahan di sebagian gunung membentuk siluet pegunungan bertingkat.
		if i % 3 == 0:
			var secondary := MeshInstance3D.new()
			secondary.name = "MountainPeak_%02d" % i
			var secondary_radius := radius * randf_range(0.48, 0.68)
			secondary.mesh = _create_mountain_mesh(secondary_radius, height * randf_range(0.55, 0.78), randi())
			secondary.material_override = mountain_material
			secondary.position = mountain.position + Vector3(
				randf_range(-radius * 0.48, radius * 0.48),
				0.0,
				randf_range(-radius * 0.48, radius * 0.48)
			)
			secondary.rotation.y = randf_range(0.0, TAU)
			add_child(secondary)

func _create_mountain_mesh(radius: float, height: float, seed_value: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var segments := 11
	var ring_count := 4
	var ring_vertices: Array[PackedVector3Array] = []
	var ring_heights := [0.0, 0.16, 0.43, 0.76]
	var ring_radii := [1.0, 0.84, 0.59, 0.31]

	for ring in range(ring_count):
		var vertices := PackedVector3Array()
		for segment in range(segments):
			var angle := float(segment) / float(segments) * TAU
			var variation := rng.randf_range(0.82, 1.18)
			var local_radius: float = radius * ring_radii[ring] * variation
			var local_height: float = height * ring_heights[ring] + rng.randf_range(-height * 0.035, height * 0.035)
			vertices.append(Vector3(cos(angle) * local_radius, maxf(0.0, local_height), sin(angle) * local_radius))
		ring_vertices.append(vertices)

	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_smooth_group(-1)
	for ring in range(ring_count - 1):
		for segment in range(segments):
			var next_segment := (segment + 1) % segments
			var a: Vector3 = ring_vertices[ring][segment]
			var b: Vector3 = ring_vertices[ring][next_segment]
			var c: Vector3 = ring_vertices[ring + 1][segment]
			var d: Vector3 = ring_vertices[ring + 1][next_segment]
			var average_height := (a.y + b.y + c.y + d.y) * 0.25 / maxf(height, 0.001)
			var facet_color := _mountain_facet_color(average_height, rng.randf())
			_add_mountain_triangle(surface, a, c, b, facet_color)
			_add_mountain_triangle(surface, b, c, d, facet_color)

	var peak := Vector3(rng.randf_range(-radius * 0.12, radius * 0.12), height, rng.randf_range(-radius * 0.12, radius * 0.12))
	for segment in range(segments):
		var next_segment := (segment + 1) % segments
		var a: Vector3 = ring_vertices[ring_count - 1][segment]
		var b: Vector3 = ring_vertices[ring_count - 1][next_segment]
		var facet_color := _mountain_facet_color(0.84, rng.randf())
		_add_mountain_triangle(surface, a, peak, b, facet_color)

	surface.generate_normals()
	var mesh := surface.commit()
	return mesh

func _add_mountain_triangle(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
	surface.set_color(color)
	surface.add_vertex(a)
	surface.set_color(color)
	surface.add_vertex(b)
	surface.set_color(color)
	surface.add_vertex(c)

func _mountain_facet_color(height_ratio: float, variation: float) -> Color:
	var base := Color(0.25, 0.30, 0.25).lerp(Color(0.48, 0.47, 0.39), clampf(height_ratio, 0.0, 1.0))
	if height_ratio > 0.72:
		base = base.lerp(Color(0.67, 0.67, 0.61), clampf((height_ratio - 0.72) * 1.8, 0.0, 0.55))
	return base * lerpf(0.82, 1.12, variation)

func _make_mat(color: Color, roughness: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	return m
