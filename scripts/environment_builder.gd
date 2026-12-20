@tool
extends Node3D

# Arena Pangkalan Militer Klasik 360 derajat (Multi-Map: Airfield, Desert, Highland):
# - Pencahayaan kontras realistis (tidak pucat / terlalu terang) ala The Last Defender
# - Tekstur bangunan, karung pasir, peti, drum, dan hanggar penuh detail usang (weathered)
# - Mendukung ganti map secara instan dari Main Menu

const PBRMaterials = preload("res://scripts/pbr_materials.gd")
const AssetLoader = preload("res://scripts/asset_loader.gd")
const ModelCalibration = preload("res://scripts/model_calibration.gd")
const TerrainSystemScript = preload("res://scripts/world/terrain_system.gd")
const MapPresets = preload("res://scripts/world/map_presets.gd")
const WorldBunkerBuilder = preload("res://scripts/world/world_bunker_builder.gd")
const WorldBeachheadBuilder = preload("res://scripts/world/world_beachhead_builder.gd")
const WorldBasePropsBuilder = preload("res://scripts/world/world_base_props_builder.gd")
const DUAL_AA_DECK_HEIGHT: float = 5.0
const DUAL_AA_PARAPET_HEIGHT: float = 0.36
const DUAL_AA_PEDESTAL_TOP_Y: float = 5.75
const DUAL_AA_WEAPON_MOUNT_Y: float = DUAL_AA_PEDESTAL_TOP_Y
const DUAL_AA_PLAYER_CAMERA_Y: float = 6.45

var graphics_quality: String = "MEDIUM"
var current_map_id: String = "AIRFIELD"
var active_fog_phase: int = 0
var current_map_preset: Dictionary = {}
var bunker_origin_xz: Vector2 = Vector2.ZERO
var extra_bunker_pads: Array[Vector2] = []
var flak88_exclusion_xz: Vector2 = Vector2(-99999.0, -99999.0)
var has_flak88_exclusion: bool = false
var _searchlight_pivots: Array[Node3D] = []
var _radar_pivot: Node3D
var _is_night: bool = false
var _quality_allows_searchlights: bool = true
var terrain: Node3D
var _beachhead_layout_root: Node
var _sky_panorama: PanoramaSkyMaterial
var _sky_textures: Dictionary = {}
var _ocean_material: StandardMaterial3D
var _surf_foam_nodes: Array[MeshInstance3D] = []
var _fleet_pivots: Array[Node3D] = []
var _coast_time: float = 0.0

func _process(delta: float) -> void:
	_coast_time += delta
	for pivot in _searchlight_pivots:
		if is_instance_valid(pivot):
			pivot.rotation.y += delta * 0.24
	if is_instance_valid(_radar_pivot):
		_radar_pivot.rotation.y += delta * 1.4
	if is_instance_valid(_ocean_material):
		_ocean_material.uv1_offset = Vector3(
			fposmod(_ocean_material.uv1_offset.x + delta * 0.008, 1.0),
			fposmod(_ocean_material.uv1_offset.y - delta * 0.028, 1.0),
			0.0
		)
	for i in range(_surf_foam_nodes.size()):
		var foam := _surf_foam_nodes[i]
		if is_instance_valid(foam):
			foam.position.z = 44.5 + float(i) * 2.6 + sin(_coast_time * 1.15 + float(i) * 0.8) * 0.42
	for i in range(_fleet_pivots.size()):
		var ship := _fleet_pivots[i]
		if is_instance_valid(ship):
			ship.rotation.z = sin(_coast_time * 0.7 + float(i) * 0.9) * deg_to_rad(0.6)
			ship.rotation.x = cos(_coast_time * 0.7 + float(i) * 0.9) * deg_to_rad(0.35)

func get_map_preset() -> Dictionary:
	if current_map_preset.is_empty():
		current_map_preset = MapPresets.get_preset(current_map_id)
	return current_map_preset

func build_arena(map_id: String = "", bunker_origin: Vector2 = Vector2.ZERO, extra_pads: Array[Vector2] = [], flak88_pad: Vector2 = Vector2(-99999.0, -99999.0), terrain_instance: Node3D = null, bunker_anchor_y: float = 0.0, snap_bunkers_to_terrain: bool = true, extra_pad_anchor_y: Array[float] = [], extra_pad_yaw: Array[float] = []) -> void:
	bunker_origin_xz = bunker_origin
	extra_bunker_pads = extra_pads.duplicate()
	flak88_exclusion_xz = flak88_pad
	has_flak88_exclusion = flak88_pad.x > -1000.0
	if map_id != "":
		current_map_id = MapPresets.normalize_id(map_id)
	current_map_preset = MapPresets.get_preset(current_map_id)
	_beachhead_layout_root = terrain_instance.get_parent() if is_instance_valid(terrain_instance) else null

	# Bersihkan arena sebelumnya jika dipanggil ulang untuk ganti map
	_searchlight_pivots.clear()
	_surf_foam_nodes.clear()
	_fleet_pivots.clear()
	_coast_time = 0.0
	_radar_pivot = null
	_ocean_material = null
	terrain = null
	for child in get_children():
		remove_child(child)
		child.queue_free()

	_build_lighting_and_sky()
	_build_terrain(terrain_instance)
	_build_natural_terrain_dressing()
	if current_map_preset.get("has_ocean", false) == true:
		_build_beachhead_coast()
	var manual_beachhead_anchor: bool = current_map_id == "BEACHHEAD" and not snap_bunkers_to_terrain
	var bunker_ground_y: float = bunker_anchor_y if manual_beachhead_anchor else _get_ground_height(bunker_origin_xz.x, bunker_origin_xz.y)
	_build_sandbag_bunker(bunker_ground_y)
	for pad_index in range(extra_bunker_pads.size()):
		var pad: Vector2 = extra_bunker_pads[pad_index]
		var pad_y: float = _get_ground_height(pad.x, pad.y)
		if manual_beachhead_anchor and pad_index < extra_pad_anchor_y.size():
			pad_y = extra_pad_anchor_y[pad_index]
		var tower_data := build_dual_aa_bunker_tower(true)
		var tower_root := tower_data.get("root") as Node3D
		if is_instance_valid(tower_root):
			tower_root.position = Vector3(pad.x, pad_y, pad.y)
			if current_map_id == "BEACHHEAD" and pad_index < extra_pad_yaw.size():
				tower_root.rotation.y = extra_pad_yaw[pad_index]
			add_child(tower_root)
	if current_map_id == "BEACHHEAD":
		_build_beachhead_props()
	else:
		_build_military_base_props()

func build_flak88_emplacement(world_position: Vector3, initial_yaw: float = 0.0) -> Node3D:
	return WorldBunkerBuilder.build_flak88_emplacement(self, world_position, initial_yaw)

func _build_lighting_and_sky() -> void:
	_sky_textures["DAY"] = _load_tex(str(current_map_preset.get("sky_day", "res://assets/textures/terrain/sky_airfield_day.png")))
	_sky_textures["DUSK"] = _load_tex("res://assets/textures/terrain/sky_clouds_dusk.png")
	_sky_textures["NIGHT"] = _load_tex("res://assets/textures/terrain/sky_clouds_night.png")

	var world_env := WorldEnvironment.new()
	world_env.name = "WorldEnvironment"
	var env := Environment.new()
	var sky := Sky.new()
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	_sky_panorama = PanoramaSkyMaterial.new()
	_sky_panorama.panorama = _sky_textures["DAY"] as Texture2D
	_sky_panorama.filter = true
	sky.sky_material = _sky_panorama

	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = float(current_map_preset.get("ambient_energy", 0.40))
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = float(current_map_preset.get("exposure", 0.87))

	# Depth Fog klasik ringan sesuai warna atmosfer map
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_light_color = current_map_preset.get("fog_color", Color(0.58, 0.64, 0.70))
	var has_ocean: bool = current_map_preset.get("has_ocean", false) == true
	env.fog_light_energy = 0.78 if has_ocean else 0.92
	var initial_fog_range: Vector2 = MapPresets.get_fog_depth_range(current_map_id, active_fog_phase)
	env.fog_depth_begin = initial_fog_range.x
	env.fog_depth_end = initial_fog_range.y
	env.fog_aerial_perspective = 0.0 if has_ocean else 0.25

	env.glow_enabled = false
	env.ssao_enabled = false
	env.volumetric_fog_enabled = false
	world_env.environment = env
	add_child(world_env)

	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.light_color = current_map_preset.get("sun_color", Color(0.98, 0.94, 0.86))
	sun.light_energy = float(current_map_preset.get("sun_energy", 1.04))
	sun.shadow_enabled = true
	sun.shadow_opacity = 0.86
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 170.0
	sun.rotation_degrees = Vector3(-28.0, -38.0, 0.0)
	add_child(sun)

	apply_graphics_quality(graphics_quality)

func set_sky_phase(phase_name: String) -> void:
	if _sky_panorama == null:
		return
	var key := phase_name.to_upper()
	if _sky_textures.has(key):
		_sky_panorama.panorama = _sky_textures[key] as Texture2D

func set_sky_day_factor(value: float) -> void:
	if value >= 0.75:
		set_sky_phase("DAY")
	elif value >= 0.25:
		set_sky_phase("DUSK")
	else:
		set_sky_phase("NIGHT")

func apply_graphics_quality(level: String) -> void:
	graphics_quality = level
	_quality_allows_searchlights = level.to_lower() != "low"
	_refresh_searchlights()
	var world_env := get_node_or_null("WorldEnvironment") as WorldEnvironment
	var sun := get_node_or_null("Sun") as DirectionalLight3D
	if world_env == null or world_env.environment == null:
		return
	var env := world_env.environment
	env.ssao_enabled = false
	env.volumetric_fog_enabled = false
	env.fog_mode = Environment.FOG_MODE_DEPTH
	var fog_range: Vector2 = MapPresets.get_fog_depth_range(current_map_id, active_fog_phase)
	var is_inland_quality_offset: bool = current_map_id != "BEACHHEAD" and not MapPresets.APPLY_BEACHHEAD_VISIBILITY_TO_ALL_MAPS
	match level.to_lower():
		"low":
			env.fog_enabled = true
			if is_inland_quality_offset and active_fog_phase == 0:
				fog_range = Vector2(98.0, 275.0)
			env.glow_enabled = false
			if sun:
				sun.shadow_enabled = false
		"medium":
			env.fog_enabled = true
			if is_inland_quality_offset and active_fog_phase == 0:
				fog_range = Vector2(90.0, 265.0)
			env.glow_enabled = false
			if sun:
				sun.shadow_enabled = true
				sun.directional_shadow_max_distance = 135.0
		"high", _:
			env.fog_enabled = true
			env.glow_enabled = MapPresets.HIGH_QUALITY_BLOOM_STRENGTH > 0.001
			env.glow_bloom = MapPresets.HIGH_QUALITY_BLOOM_STRENGTH
			env.glow_hdr_threshold = 1.30
			if sun:
				sun.shadow_enabled = true
				sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
				sun.directional_shadow_max_distance = 170.0
	env.fog_depth_begin = fog_range.x
	env.fog_depth_end = fog_range.y
	if current_map_preset.get("has_ocean", false) == true:
		env.fog_enabled = true
		env.fog_light_energy = 0.78
		env.fog_aerial_perspective = 0.0

func set_night_lighting(enabled: bool) -> void:
	_is_night = enabled
	_refresh_searchlights()

func _refresh_searchlights() -> void:
	for pivot in _searchlight_pivots:
		if not is_instance_valid(pivot):
			continue
		for child in pivot.get_children():
			if child is SpotLight3D:
				(child as SpotLight3D).light_energy = 4.5 if (_is_night and _quality_allows_searchlights) else 0.0

func _build_terrain(terrain_instance: Node3D = null) -> void:
	terrain = TerrainSystemScript.new()
	terrain.name = "TerrainSystem"
	add_child(terrain)
	terrain.build(current_map_preset, bunker_origin_xz, extra_bunker_pads, terrain_instance)



func get_beachhead_enemy_spawn_position(enemy_type: int) -> Vector3:
	var terrain_ref := terrain
	var preset := get_map_preset()
	var water_y := float(preset.get("water_height", 0.0))
	var x := randf_range(-78.0, 78.0)
	match enemy_type:
		7: # LANDING_CRAFT
			return Vector3(randf_range(-65.0, 65.0), water_y, randf_range(115.0, 145.0))
		3, 6: # HELICOPTER / BOSS_JET
			return Vector3(x, 0.0, randf_range(120.0, 165.0))
		1: # SHERMAN (direct ground spawn on non-amphibious fallback only)
			var sherman_shore_z := float(terrain_ref.call("get_beachhead_shoreline_z", x)) if is_instance_valid(terrain_ref) and terrain_ref.has_method("get_beachhead_shoreline_z") else 44.0
			var sherman_z := minf(randf_range(38.0, 46.0), sherman_shore_z - 1.0)
			var sherman_y := float(terrain_ref.call("get_terrain_height", x, sherman_z)) if is_instance_valid(terrain_ref) else 0.0
			return Vector3(x, sherman_y, sherman_z)
		_:
			var infantry_shore_z := float(terrain_ref.call("get_beachhead_shoreline_z", x)) if is_instance_valid(terrain_ref) and terrain_ref.has_method("get_beachhead_shoreline_z") else 44.0
			var infantry_z := minf(randf_range(38.0, 46.0), infantry_shore_z - 1.0)
			var infantry_y := float(terrain_ref.call("get_terrain_height", x, infantry_z)) if is_instance_valid(terrain_ref) else 0.0
			return Vector3(x, infantry_y, infantry_z)

func _build_natural_terrain_dressing() -> void:
	var quality := graphics_quality.to_lower()
	var rock_target := 92 if quality == "low" else (116 if quality == "medium" else 140)
	var grass_target := 220 if quality == "low" else (300 if quality == "medium" else 380)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(current_map_preset.get("noise_seed", 4217)) + 5501

	var rock_mesh := SphereMesh.new()
	rock_mesh.radial_segments = 8
	rock_mesh.rings = 5
	rock_mesh.radius = 0.78
	rock_mesh.height = 1.25
	var rock_mat := StandardMaterial3D.new()
	rock_mat.albedo_texture = _load_tex("res://assets/textures/terrain/boulder_rock_albedo.png")
	rock_mat.normal_enabled = true
	rock_mat.normal_texture = _load_tex("res://assets/textures/terrain/boulder_rock_normal.png")
	rock_mat.roughness = 0.84
	rock_mat.albedo_color = Color(0.66, 0.68, 0.70) if current_map_id == "HIGHLAND" else (Color(0.86, 0.77, 0.61) if current_map_id in ["DESERT", "BEACHHEAD"] else Color(0.78, 0.80, 0.70))
	var rock_transforms: Array[Transform3D] = []
	var attempts := 0
	while rock_transforms.size() < rock_target and attempts < rock_target * 10:
		attempts += 1
		var x := rng.randf_range(-220.0, 220.0)
		var z := rng.randf_range(-220.0, 220.0)
		var dist := Vector2(x - bunker_origin_xz.x, z - bunker_origin_xz.y).length()
		if dist < 18.0 or _is_near_structure(x, z) or _is_on_main_road(x, z):
			continue
		var y := _get_ground_height(x, z)
		if current_map_id == "BEACHHEAD" and (z >= 12.0 or y <= 1.2):
			continue
		var normal: Vector3 = Vector3.UP
		if terrain != null and terrain.has_method("get_terrain_normal"):
			normal = terrain.call("get_terrain_normal", x, z)
		if 1.0 - normal.y < 0.12 and dist < 72.0:
			continue
		var scale := Vector3(rng.randf_range(0.65, 1.65), rng.randf_range(0.55, 1.25), rng.randf_range(0.65, 1.55))
		var basis := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(scale)
		rock_transforms.append(Transform3D(basis, Vector3(x, y - rng.randf_range(0.25, 0.45), z)))
	var rocks := MultiMesh.new()
	rocks.transform_format = MultiMesh.TRANSFORM_3D
	rocks.mesh = rock_mesh
	rocks.instance_count = rock_transforms.size()
	for i in range(rock_transforms.size()):
		rocks.set_instance_transform(i, rock_transforms[i])
	if not rock_transforms.is_empty():
		var rock_instance := MultiMeshInstance3D.new()
		rock_instance.name = "NaturalBoulderMultiMesh"
		rock_instance.multimesh = rocks
		rock_instance.material_override = rock_mat
		rock_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		add_child(rock_instance)

	if current_map_id == "BEACHHEAD":
		return

	var grass_surface := SurfaceTool.new()
	grass_surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for blade in range(2):
		var yaw := float(blade) * PI * 0.5
		var axis := Vector3(cos(yaw), 0.0, sin(yaw)) * 0.575
		var base: int = blade * 4
		grass_surface.set_uv(Vector2(0.0, 1.0))
		grass_surface.add_vertex(Vector3(-axis.x, 0.0, -axis.z))
		grass_surface.set_uv(Vector2(1.0, 1.0))
		grass_surface.add_vertex(Vector3(axis.x, 0.0, axis.z))
		grass_surface.set_uv(Vector2(1.0, 0.0))
		grass_surface.add_vertex(Vector3(axis.x, 0.85, axis.z))
		grass_surface.set_uv(Vector2(0.0, 0.0))
		grass_surface.add_vertex(Vector3(-axis.x, 0.85, -axis.z))
		grass_surface.add_index(base)
		grass_surface.add_index(base + 1)
		grass_surface.add_index(base + 2)
		grass_surface.add_index(base)
		grass_surface.add_index(base + 2)
		grass_surface.add_index(base + 3)
	grass_surface.generate_normals()
	var grass_mesh := grass_surface.commit()
	var foliage_path := "res://assets/textures/terrain/foliage_tuft_albedo.png"
	var foliage: Texture2D
	if ResourceLoader.exists(foliage_path):
		foliage = load(foliage_path) as Texture2D
	else:
		var img := Image.create(8, 8, false, Image.FORMAT_RGBA8)
		img.fill(Color(0.0, 0.0, 0.0, 0.0))
		for yy in range(8):
			for xx in range(8):
				if float(yy) > absf(float(xx) - 3.5) * 1.35:
					img.set_pixel(xx, yy, Color(0.42, 0.55, 0.27, 1.0))
		foliage = ImageTexture.create_from_image(img)
	var grass_mat := StandardMaterial3D.new()
	grass_mat.albedo_texture = foliage
	grass_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	grass_mat.alpha_scissor_threshold = 0.45
	grass_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	grass_mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	grass_mat.roughness = 0.98
	grass_mat.vertex_color_use_as_albedo = true
	var grass_transforms: Array[Transform3D] = []
	var grass_colors: Array[Color] = []
	attempts = 0
	while grass_transforms.size() < grass_target and attempts < grass_target * 12:
		attempts += 1
		var x := rng.randf_range(-218.0, 218.0)
		var z := rng.randf_range(-218.0, 218.0)
		if Vector2(x - bunker_origin_xz.x, z - bunker_origin_xz.y).length() < 16.0 or _is_near_structure(x, z) or _is_on_main_road(x, z):
			continue
		var y := _get_ground_height(x, z)
		if current_map_id == "BEACHHEAD" and (z >= 12.0 or y <= 1.2):
			continue
		if current_map_id == "DESERT" and rng.randf() < 0.58:
			continue
		var normal: Vector3 = Vector3.UP
		if terrain != null and terrain.has_method("get_terrain_normal"):
			normal = terrain.call("get_terrain_normal", x, z)
		if normal.y < 0.70:
			continue
		var scale := Vector3(rng.randf_range(0.72, 1.30), rng.randf_range(0.70, 1.18), 1.0)
		var basis := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(scale)
		grass_transforms.append(Transform3D(basis, Vector3(x, y - 0.02, z)))
		grass_colors.append(Color(0.76, 0.69, 0.49) if current_map_id == "DESERT" else (Color(0.82, 0.90, 0.72) if current_map_id == "BEACHHEAD" else Color(0.72, 0.88, 0.62)))
	var grass_mm := MultiMesh.new()
	grass_mm.transform_format = MultiMesh.TRANSFORM_3D
	grass_mm.use_colors = true
	grass_mm.mesh = grass_mesh
	grass_mm.instance_count = grass_transforms.size()
	for i in range(grass_transforms.size()):
		grass_mm.set_instance_transform(i, grass_transforms[i])
		grass_mm.set_instance_color(i, grass_colors[i])
	if not grass_transforms.is_empty():
		var grass_instance := MultiMeshInstance3D.new()
		grass_instance.name = "WildGrassMultiMesh"
		grass_instance.multimesh = grass_mm
		grass_instance.material_override = grass_mat
		grass_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(grass_instance)

func _is_on_main_road(x: float, z: float) -> bool:
	return absf(x + 28.0) < 11.0 or absf(z + 48.0) < 11.0

func _is_inside_bunker_exclusion(world_xz: Vector2, extra_radius: float = 0.0) -> bool:
	if world_xz.distance_to(bunker_origin_xz) < 15.0 + maxf(extra_radius, 0.0):
		return true
	for pad in extra_bunker_pads:
		if world_xz.distance_to(pad) < 12.5 + maxf(extra_radius, 0.0):
			return true
	# Flak 88 needs a completely open firing/operating lane. Unlike extra_bunker_pads,
	# this exclusion does not spawn a Dual AA tower.
	if has_flak88_exclusion and world_xz.distance_to(flak88_exclusion_xz) < 34.0 + maxf(extra_radius, 0.0):
		return true
	return false


func _is_near_structure(x: float, z: float) -> bool:
	if _is_inside_bunker_exclusion(Vector2(x, z)):
		return true
	var structure_points: Array[Vector2] = [Vector2(-42.0, -56.0), Vector2(-64.0, -20.0), Vector2(54.0, -34.0), Vector2(-56.0, 42.0), Vector2(34.0, -76.0), Vector2(-44.0, -43.0), Vector2(44.0, -43.0)]
	if current_map_id == "BEACHHEAD":
		structure_points.append(Vector2(-16.0, -48.0))
		structure_points.append(Vector2(-18.0, -38.0))
		structure_points.append(Vector2(24.0, -40.0))
	for point in structure_points:
		if Vector2(x, z).distance_to(point) < 18.0:
			return true
	return false


func _build_beachhead_coast() -> void:
	WorldBeachheadBuilder.build_beachhead_coast(self)

func _has_authored_beachhead_ocean() -> bool:
	return WorldBeachheadBuilder.has_authored_beachhead_ocean(self)

func build_dual_aa_bunker_tower(with_collision: bool = true) -> Dictionary:
	return WorldBunkerBuilder.build_dual_aa_bunker_tower(self, with_collision)

func _build_beachhead_props() -> void:
	WorldBeachheadBuilder.build_beachhead_props(self)

func _build_sandbag_bunker(bunker_ground_y: float) -> void:
	WorldBunkerBuilder.build_sandbag_bunker(self, bunker_ground_y)

func _build_military_base_props() -> void:
	WorldBasePropsBuilder.build_military_base_props(self)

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

func _load_tex(path: String) -> Texture2D:
	if ResourceLoader.exists(path):
		return load(path) as Texture2D
	var img := Image.create(2, 2, false, Image.FORMAT_RGB8)
	img.fill(Color(0.45, 0.44, 0.39))
	return ImageTexture.create_from_image(img)

func _add_box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	return mi

func _make_mat(color: Color, roughness: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	return m
