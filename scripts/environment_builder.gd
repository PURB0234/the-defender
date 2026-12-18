@tool
extends Node3D

# Arena Pangkalan Militer Klasik 360 derajat (Multi-Map: Airfield, Desert, Highland):
# - Pencahayaan kontras realistis (tidak pucat / terlalu terang) ala The Last Defender
# - Tekstur bangunan, karung pasir, peti, drum, dan hanggar penuh detail usang (weathered)
# - Mendukung ganti map secara instan dari Main Menu

const PBRMaterials = preload("res://scripts/pbr_materials.gd")
const AssetLoader = preload("res://scripts/asset_loader.gd")
const ModelCalibration = preload("res://scripts/model_calibration.gd")
const TerrainSystemScript = preload("res://scripts/terrain_system.gd")
const MapPresets = preload("res://scripts/map_presets.gd")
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
	# Low, raised concrete pad (design A). Kept separate from both existing AA bunkers.
	var root := Node3D.new()
	root.name = "Flak88IndependentBunker"
	root.position = world_position
	root.rotation.y = initial_yaw
	var concrete := PBRMaterials.get_material("concrete", Color(0.53, 0.54, 0.51))
	var edge_concrete := PBRMaterials.get_material("concrete", Color(0.34, 0.36, 0.34))
	var steel := PBRMaterials.get_material("gunmetal", Color(0.30, 0.33, 0.32))
	# Main slab: broad enough for the cruciform carriage, but deliberately low-profile.
	_add_box(root, Vector3(14.4, 0.42, 9.2), Vector3(0.0, 0.21, 0.0), concrete)
	_add_box(root, Vector3(14.55, 0.12, 9.35), Vector3(0.0, 0.05, 0.0), edge_concrete)
	if current_map_id == "BEACHHEAD":
		for side in [-1.0, 1.0]:
			_add_box(root, Vector3(14.4, 3.8, 0.42), Vector3(0.0, -1.9, side * 4.39), edge_concrete)
			_add_box(root, Vector3(0.42, 3.8, 9.2), Vector3(side * 6.99, -1.9, 0.0), edge_concrete)
	# Four compact steel tie-down plates visually anchor the slab without enclosing the gun.
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_add_box(root, Vector3(0.52, 0.10, 0.52), Vector3(sx * 6.55, 0.47, sz * 3.95), steel)
	var operator_stand := Marker3D.new()
	operator_stand.name = "Flak88OperatorStand"
	operator_stand.position = Vector3(0.0, 0.42, 5.35)
	root.add_child(operator_stand)
	var weapon_mount := Node3D.new()
	weapon_mount.name = "Flak88WeaponMount"
	weapon_mount.position.y = 0.42
	root.add_child(weapon_mount)
	var model_root := Node3D.new()
	model_root.name = "Flak88ModelRoot"
	weapon_mount.add_child(model_root)
	# Editor preview must instantiate the authored GLB directly. The general
	# AssetLoader rewrites weapon mesh tangents/materials for runtime viewmodels;
	# that processing can make this large multi-part station disappear in the
	# editor preview. Keep this preview path isolated from runtime weapon loading.
	var flak_scene := ResourceLoader.load("res://assets/models/weapons/flak_88.glb") as PackedScene
	if flak_scene == null:
		push_error("[Flak88Preview] Could not load flak_88.glb as an imported PackedScene.")
	else:
		var imported_model := flak_scene.instantiate() as Node3D
		if imported_model == null:
			push_error("[Flak88Preview] flak_88.glb root is not a Node3D.")
		else:
			imported_model.name = "ExternalModel_flak_88"
			model_root.add_child(imported_model)
			var model_bounds: AABB = ModelCalibration.calibrate_instance(imported_model, "weapons", "flak_88", 1.0)
			var preview_mesh_count := 0
			for mesh_node in imported_model.find_children("*", "MeshInstance3D", true, false):
				var mesh_instance := mesh_node as MeshInstance3D
				if mesh_instance.mesh == null:
					continue
				mesh_instance.visible = true
				mesh_instance.layers = 1
				mesh_instance.visibility_range_begin = 0.0
				mesh_instance.visibility_range_end = 0.0
				mesh_instance.visibility_parent = NodePath()
				mesh_instance.extra_cull_margin = 1000.0
				mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				preview_mesh_count += 1
			if model_bounds.size.length() <= 0.001 or preview_mesh_count < 5:
				push_error("[Flak88Preview] GLB instantiated but has invalid bounds or too few renderable meshes. bounds=%s meshes=%d" % [str(model_bounds), preview_mesh_count])
			else:
				print("[Flak88Preview] Direct GLB preview ready: meshes=%d bounds=%s scale=%s" % [preview_mesh_count, str(model_bounds.size), str(imported_model.scale)])
				var turret_pivot := model_root.find_child("Turret_Pivot", true, false) as Node3D
				var elevation_pivot := model_root.find_child("Gun_Elevation_Pivot", true, false) as Node3D
				var recoil_pivot := model_root.find_child("Barrel_Recoil_Pivot", true, false) as Node3D
				var muzzle_marker := model_root.find_child("Muzzle_88mm", true, false) as Node3D
				if not is_instance_valid(turret_pivot) or not is_instance_valid(elevation_pivot) or not is_instance_valid(recoil_pivot) or not is_instance_valid(muzzle_marker):
					push_warning("[Flak88] Imported model is missing one or more authored control markers.")
	for mesh_node in root.find_children("*", "MeshInstance3D", true, false):
		(mesh_node as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(root)
	return root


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
	# The authored Blender/Godot ocean owns its appearance and material. Only create
	# the legacy visual fallback when neither supported authored node is present.
	_surf_foam_nodes.clear()
	_fleet_pivots.clear()
	_ocean_material = null
	if _has_authored_beachhead_ocean():
		_apply_beachhead_ocean_shader()
		return

	push_warning("[Beachhead] No authored Beachhead_Ocean or OceanSurface found; falling back to legacy CoastalOcean.")
	var water_height := float(current_map_preset.get("water_height", 0.0))
	_ocean_material = StandardMaterial3D.new()
	_ocean_material.albedo_texture = _load_tex(str(current_map_preset.get("ocean_albedo", "res://assets/textures/terrain/ocean_water_albedo.png")))
	_ocean_material.normal_enabled = true
	_ocean_material.normal_texture = _load_tex(str(current_map_preset.get("ocean_normal", "res://assets/textures/terrain/ocean_water_normal.png")))
	_ocean_material.albedo_color = Color(0.68, 0.78, 0.88)
	_ocean_material.normal_scale = 0.55
	_ocean_material.roughness = 0.42
	_ocean_material.metallic = 0.08
	_ocean_material.metallic_specular = 0.22
	_ocean_material.uv1_scale = Vector3(36.0, 20.0, 1.0)
	_ocean_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	var ocean := MeshInstance3D.new()
	ocean.name = "CoastalOcean"
	var ocean_mesh := PlaneMesh.new()
	ocean_mesh.size = Vector2(1200.0, 560.0)
	ocean.mesh = ocean_mesh
	ocean.material_override = _ocean_material
	ocean.position = Vector3(0.0, water_height, 315.0)
	ocean.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ocean)

	# Three thin surf bands are legacy-only and are omitted with an authored ocean.
	var foam_mat := StandardMaterial3D.new()
	foam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	foam_mat.albedo_color = Color(0.86, 0.94, 0.96, 0.34)
	foam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	foam_mat.roughness = 0.95
	foam_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	foam_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	for i in range(3):
		var foam := MeshInstance3D.new()
		foam.name = "SurfFoam_%d" % i
		var foam_mesh := PlaneMesh.new()
		foam_mesh.size = Vector2(245.0 - float(i) * 12.0, 0.62)
		foam.mesh = foam_mesh
		foam.material_override = foam_mat
		foam.position = Vector3(0.0, water_height + 0.055 + float(i) * 0.003, 44.5 + float(i) * 2.6)
		foam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(foam)
		_surf_foam_nodes.append(foam)


func _apply_beachhead_ocean_shader() -> void:
	var ocean_mesh := _find_authored_beachhead_ocean_mesh()
	if not is_instance_valid(ocean_mesh):
		push_warning("[Beachhead] Authored ocean node was found, but no MeshInstance3D named Beachhead_Ocean or OceanSurface was available.")
		return

	# A scene-authored ShaderMaterial is intentional user configuration; never replace it.
	if ocean_mesh.material_override is ShaderMaterial:
		return
	var active_material := ocean_mesh.get_active_material(0)
	if active_material is ShaderMaterial:
		return

	var ocean_shader := load("res://shaders/beachhead_ocean.gdshader") as Shader
	if ocean_shader == null:
		push_error("[Beachhead] Could not load res://shaders/beachhead_ocean.gdshader.")
		return

	# Imported materials can be supplied by either the active instance or the mesh surface.
	var source_material := active_material as BaseMaterial3D
	if source_material == null and ocean_mesh.mesh != null and ocean_mesh.mesh.get_surface_count() > 0:
		source_material = ocean_mesh.mesh.surface_get_material(0) as BaseMaterial3D

	var ocean_material := ShaderMaterial.new()
	ocean_material.shader = ocean_shader

	var has_uv2: bool = ocean_mesh.mesh != null and ocean_mesh.mesh.get_surface_count() > 0 and (ocean_mesh.mesh.surface_get_format(0) & Mesh.ARRAY_FORMAT_TEX_UV2) != 0
	ocean_material.set_shader_parameter("use_uv2_depth", has_uv2)

	var albedo_tex: Texture2D = source_material.albedo_texture if source_material != null else null
	var normal_tex: Texture2D = source_material.normal_texture if source_material != null else null
	var missing_texture: bool = false
	if albedo_tex == null:
		albedo_tex = _load_tex("res://assets/textures/terrain/ocean_water_albedo.png")
		missing_texture = true
	if normal_tex == null:
		normal_tex = _load_tex("res://assets/textures/terrain/ocean_water_normal.png")
		missing_texture = true
	ocean_material.set_shader_parameter("albedo_tex", albedo_tex)
	ocean_material.set_shader_parameter("normal_tex", normal_tex)
	if missing_texture:
		push_warning("[Beachhead] Ocean GLB material is missing an albedo and/or enabled normal texture; safe ocean_water fallback texture(s) were bound.")

	ocean_mesh.material_override = ocean_material
	ocean_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _find_authored_beachhead_ocean_mesh() -> MeshInstance3D:
	var ocean_mesh := _find_beachhead_ocean_mesh_in_root(terrain)
	if is_instance_valid(ocean_mesh):
		return ocean_mesh
	return _find_beachhead_ocean_mesh_in_root(_beachhead_layout_root)


func _find_beachhead_ocean_mesh_in_root(search_root: Node) -> MeshInstance3D:
	if not is_instance_valid(search_root):
		return null
	var candidate := search_root.find_child("Beachhead_Ocean", true, false)
	if candidate is MeshInstance3D:
		return candidate as MeshInstance3D
	candidate = search_root.find_child("OceanSurface", true, false)
	if candidate is MeshInstance3D:
		return candidate as MeshInstance3D
	return null


func _has_authored_beachhead_ocean() -> bool:
	if is_instance_valid(terrain):
		if is_instance_valid(terrain.find_child("Beachhead_Ocean", true, false)):
			return true
		if is_instance_valid(terrain.find_child("OceanSurface", true, false)):
			return true

	# In map-layout previews the GLB instance is a sibling of the transient builder,
	# so inspect the active layout root captured from terrain_instance as well.
	if is_instance_valid(_beachhead_layout_root):
		if is_instance_valid(_beachhead_layout_root.find_child("Beachhead_Ocean", true, false)):
			return true
		if is_instance_valid(_beachhead_layout_root.find_child("OceanSurface", true, false)):
			return true
	return false

func _build_naval_invasion_fleet() -> void:
	_fleet_pivots.clear()
	var hull_mat := StandardMaterial3D.new()
	hull_mat.albedo_texture = _load_tex("res://assets/textures/weapons/landing_craft_metal.png")
	hull_mat.albedo_color = Color(0.32, 0.36, 0.40)
	hull_mat.normal_enabled = true
	hull_mat.normal_texture = _load_tex("res://assets/textures/weapons/landing_craft_normal.png")
	hull_mat.normal_scale = 0.45
	hull_mat.metallic = 0.62
	hull_mat.roughness = 0.66
	var deck_mat := StandardMaterial3D.new()
	deck_mat.albedo_texture = _load_tex("res://assets/textures/weapons/receiver_detail.png")
	deck_mat.albedo_color = Color(0.40, 0.46, 0.48)
	deck_mat.metallic = 0.48
	deck_mat.roughness = 0.76
	var detail_mat := _make_mat(Color(0.30, 0.35, 0.37), 0.72)
	var dark_mat := _make_mat(Color(0.20, 0.25, 0.27), 0.72)

	_create_naval_ship("Battleship", Vector3(-68.0, 0.0, 178.0), 62.0, 15.0, "battleship", hull_mat, deck_mat, detail_mat, dark_mat)
	_create_naval_ship("AircraftCarrier", Vector3(12.0, 0.0, 235.0), 72.0, 18.0, "carrier", hull_mat, deck_mat, detail_mat, dark_mat)
	_create_naval_ship("Destroyer_Left", Vector3(-125.0, 0.0, 215.0), 36.0, 8.5, "destroyer", hull_mat, deck_mat, detail_mat, dark_mat)
	_create_naval_ship("Destroyer_Right", Vector3(78.0, 0.0, 195.0), 36.0, 8.5, "destroyer", hull_mat, deck_mat, detail_mat, dark_mat)
	_create_naval_ship("Cruiser_FarRight", Vector3(135.0, 0.0, 225.0), 40.0, 9.5, "destroyer", hull_mat, deck_mat, detail_mat, dark_mat)

func _create_naval_ship(ship_name: String, world_pos: Vector3, length: float, beam: float, role: String, hull_mat: Material, deck_mat: Material, detail_mat: Material, dark_mat: Material) -> void:
	var pivot := Node3D.new()
	pivot.name = ship_name + "_SwayPivot"
	pivot.position = Vector3(world_pos.x, float(current_map_preset.get("water_height", 0.0)) - 0.2, world_pos.z)
	pivot.scale = Vector3.ONE * 1.25
	add_child(pivot)
	_fleet_pivots.append(pivot)

	var hull := _add_box(pivot, Vector3(length, 2.8, beam), Vector3(0.0, 1.15, 0.0), hull_mat)
	hull.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var deck := _add_box(pivot, Vector3(length * 0.96, 0.34, beam * 0.94), Vector3(0.0, 2.68, 0.0), deck_mat)
	deck.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var bow := _add_box(pivot, Vector3(length * 0.16, 1.55, beam * 0.70), Vector3(-length * 0.43, 1.62, 0.0), hull_mat)
	bow.rotation.z = -0.10
	bow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	if role == "carrier":
		var flight_deck := _add_box(pivot, Vector3(length * 0.98, 0.22, beam * 1.16), Vector3(0.0, 2.98, 0.0), deck_mat)
		flight_deck.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_add_box(pivot, Vector3(9.0, 4.0, 5.0), Vector3(length * 0.22, 4.9, -beam * 0.24), hull_mat)
		_add_box(pivot, Vector3(4.0, 0.65, 4.0), Vector3(length * 0.22, 7.2, -beam * 0.24), detail_mat)
		_add_ship_mast(pivot, Vector3(length * 0.22, 8.2, -beam * 0.24), detail_mat)
		return

	var bridge_w := 8.0 if role == "battleship" else 5.2
	var bridge_h := 3.0 if role == "battleship" else 2.2
	_add_box(pivot, Vector3(bridge_w, bridge_h, beam * 0.48), Vector3(0.0, 4.25, 0.0), hull_mat)
	_add_box(pivot, Vector3(bridge_w * 0.62, 1.6, beam * 0.38), Vector3(-1.0, 6.45, 0.0), detail_mat)
	_add_ship_mast(pivot, Vector3(1.0, 7.5, 0.0), detail_mat)

	if role == "battleship":
		for funnel_index in range(2):
			var funnel_x: float = -8.0 if funnel_index == 0 else 8.0
			var funnel := MeshInstance3D.new()
			var funnel_mesh := CylinderMesh.new()
			funnel_mesh.top_radius = 0.82
			funnel_mesh.bottom_radius = 1.0
			funnel_mesh.height = 3.2
			funnel_mesh.radial_segments = 8
			funnel.mesh = funnel_mesh
			funnel.position = Vector3(funnel_x, 5.0, -1.4)
			funnel.material_override = dark_mat
			funnel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			pivot.add_child(funnel)
		_create_ship_turret(pivot, Vector3(-length * 0.34, 3.05, 0.0), detail_mat, 2)
		_create_ship_turret(pivot, Vector3(length * 0.34, 3.05, 0.0), detail_mat, 2)
		_create_ship_turret(pivot, Vector3(length * 0.12, 3.05, 0.0), detail_mat, 2)
	else:
		_create_ship_turret(pivot, Vector3(-length * 0.32, 3.05, 0.0), detail_mat, 1)

func _add_ship_mast(parent: Node3D, pos: Vector3, mat: Material) -> void:
	var mast := MeshInstance3D.new()
	var mast_mesh := CylinderMesh.new()
	mast_mesh.top_radius = 0.07
	mast_mesh.bottom_radius = 0.12
	mast_mesh.height = 4.2
	mast_mesh.radial_segments = 6
	mast.mesh = mast_mesh
	mast.position = pos + Vector3(0.0, 2.1, 0.0)
	mast.material_override = mat
	mast.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mast)
	var crossbar := _add_box(parent, Vector3(2.2, 0.10, 0.10), pos + Vector3(0.0, 2.9, 0.0), mat)
	crossbar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _create_ship_turret(parent: Node3D, pos: Vector3, mat: Material, barrel_count: int) -> void:
	var turret := MeshInstance3D.new()
	var turret_mesh := CylinderMesh.new()
	turret_mesh.top_radius = 0.62
	turret_mesh.bottom_radius = 0.82
	turret_mesh.height = 0.75
	turret_mesh.radial_segments = 10
	turret.mesh = turret_mesh
	turret.position = pos
	turret.material_override = mat
	turret.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(turret)
	for i in range(barrel_count):
		var barrel := MeshInstance3D.new()
		var barrel_mesh := CylinderMesh.new()
		barrel_mesh.top_radius = 0.075
		barrel_mesh.bottom_radius = 0.10
		barrel_mesh.height = 2.8
		barrel_mesh.radial_segments = 6
		barrel.mesh = barrel_mesh
		barrel.rotation.z = -PI * 0.5
		barrel.position = pos + Vector3(-1.55, 0.16, (float(i) - float(barrel_count - 1) * 0.5) * 0.25)
		barrel.material_override = mat
		barrel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(barrel)


func build_dual_aa_bunker_tower(with_collision: bool = true) -> Dictionary:
	var root := Node3D.new()
	root.name = "DualAABunkerTower"
	var concrete := PBRMaterials.get_material("concrete", Color(0.56, 0.57, 0.54))
	var dark_concrete := PBRMaterials.get_material("concrete", Color(0.32, 0.34, 0.33))
	var steel := PBRMaterials.get_material("gunmetal", Color(0.42, 0.46, 0.44))
	var sandbag := PBRMaterials.get_material("sandbag", Color(0.64, 0.58, 0.43))
	var crate_mat := StandardMaterial3D.new()
	crate_mat.albedo_texture = _load_tex("res://assets/textures/terrain/crate_wood_military.png")
	crate_mat.albedo_color = Color(0.72, 0.68, 0.52)
	crate_mat.roughness = 0.88
	_add_box(root, Vector3(7.0, 1.8, 7.0), Vector3(0.0, -0.9, 0.0), dark_concrete)
	if current_map_id == "BEACHHEAD":
		for side in [-1.0, 1.0]:
			_add_box(root, Vector3(7.0, 3.8, 0.42), Vector3(0.0, -1.9, side * 3.29), dark_concrete)
			_add_box(root, Vector3(0.42, 3.8, 7.0), Vector3(side * 3.29, -1.9, 0.0), dark_concrete)
	_add_box(root, Vector3(6.2, 4.85, 6.2), Vector3(0.0, 2.42, 0.0), concrete)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var buttress := _add_box(root, Vector3(0.72, 5.0, 0.72), Vector3(sx * 2.72, 2.48, sz * 2.72), dark_concrete)
			buttress.rotation.y = deg_to_rad(45.0)
	_add_box(root, Vector3(6.8, 0.34, 6.8), Vector3(0.0, DUAL_AA_DECK_HEIGHT - 0.17, 0.0), concrete)
	# Open coastal AA deck: low perimeter curb leaves the full turret silhouette exposed.
	var curb_center_y := DUAL_AA_DECK_HEIGHT + DUAL_AA_PARAPET_HEIGHT * 0.5
	for side in [-1.0, 1.0]:
		_add_box(root, Vector3(6.8, DUAL_AA_PARAPET_HEIGHT, 0.38), Vector3(0.0, curb_center_y, side * 3.22), concrete)
		_add_box(root, Vector3(0.38, DUAL_AA_PARAPET_HEIGHT, 6.8), Vector3(side * 3.22, curb_center_y, 0.0), concrete)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var corner := _add_box(root, Vector3(1.35, DUAL_AA_PARAPET_HEIGHT, 0.38), Vector3(sx * 2.76, curb_center_y, sz * 2.76), concrete)
			corner.rotation.y = deg_to_rad(45.0 * sx * sz)
	# Rear armored door and narrow slit embrasure.
	_add_box(root, Vector3(1.45, 2.35, 0.12), Vector3(0.0, 1.18, 3.13), steel)
	_add_box(root, Vector3(1.95, 0.16, 0.16), Vector3(0.0, 3.72, 3.16), dark_concrete)
	_add_box(root, Vector3(1.35, 0.10, 0.08), Vector3(0.0, 3.72, 3.05), steel)
	# Rear ladder and rungs.
	for rung in range(13):
		_add_box(root, Vector3(0.08, 0.08, 0.12), Vector3(0.68, 0.30 + float(rung) * 0.38, 3.20), steel)
	for rail_x in [0.56, 0.80]:
		_add_box(root, Vector3(0.07, 5.0, 0.07), Vector3(rail_x, 2.48, 3.20), steel)
	# Stepped concrete pedestal rises from the 5.0 m deck to an exact 5.75 m top.
	var lower_pedestal := MeshInstance3D.new()
	var lower_mesh := CylinderMesh.new()
	lower_mesh.top_radius = 0.86
	lower_mesh.bottom_radius = 0.98
	lower_mesh.height = 0.36
	lower_mesh.radial_segments = 24
	lower_pedestal.mesh = lower_mesh
	lower_pedestal.position.y = DUAL_AA_DECK_HEIGHT + 0.18
	lower_pedestal.material_override = dark_concrete
	root.add_child(lower_pedestal)

	var pedestal := MeshInstance3D.new()
	var pedestal_mesh := CylinderMesh.new()
	pedestal_mesh.top_radius = 0.70
	pedestal_mesh.bottom_radius = 0.82
	pedestal_mesh.height = DUAL_AA_PEDESTAL_TOP_Y - (DUAL_AA_DECK_HEIGHT + 0.36)
	pedestal_mesh.radial_segments = 24
	pedestal.mesh = pedestal_mesh
	pedestal.position.y = (DUAL_AA_DECK_HEIGHT + 0.36 + DUAL_AA_PEDESTAL_TOP_Y) * 0.5
	pedestal.material_override = concrete
	root.add_child(pedestal)

	# Central bolted steel traverse ring sits on the raised pedestal.
	var ring := MeshInstance3D.new()
	var ring_mesh := TorusMesh.new()
	ring_mesh.inner_radius = 0.72
	ring_mesh.outer_radius = 0.91
	ring_mesh.rings = 12
	ring_mesh.ring_segments = 32
	ring.mesh = ring_mesh
	ring.position.y = DUAL_AA_PEDESTAL_TOP_Y - 0.045
	ring.material_override = steel
	root.add_child(ring)
	for i in range(12):
		var angle := TAU * float(i) / 12.0
		var bolt := MeshInstance3D.new()
		var bolt_mesh := CylinderMesh.new()
		bolt_mesh.top_radius = 0.055
		bolt_mesh.bottom_radius = 0.055
		bolt_mesh.height = 0.08
		bolt.mesh = bolt_mesh
		bolt.position = Vector3(cos(angle) * 0.82, DUAL_AA_PEDESTAL_TOP_Y - 0.04, sin(angle) * 0.82)
		bolt.material_override = steel
		root.add_child(bolt)
	for bag_pos in [Vector3(-2.35, 5.20, 0.0), Vector3(2.35, 5.20, 0.0), Vector3(0.0, 5.20, -2.35), Vector3(0.0, 5.20, 2.35)]:
		_add_box(root, Vector3(1.05, 0.22, 0.42), bag_pos, sandbag)
	for crate_pos in [Vector3(-2.15, 5.24, -1.95), Vector3(2.10, 5.24, -1.95), Vector3(0.0, 5.24, 2.15)]:
		_add_box(root, Vector3(0.78, 0.48, 0.68), crate_pos, crate_mat)
		_add_box(root, Vector3(0.82, 0.06, 0.72), crate_pos + Vector3(0.0, 0.24, 0.0), steel)
	if with_collision:
		var body := StaticBody3D.new()
		body.name = "TowerCollision"
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(6.0, 5.0, 6.0)
		shape.shape = box
		shape.position.y = 2.5
		body.add_child(shape)
		root.add_child(body)
	return {"root": root, "weapon_mount_y": DUAL_AA_WEAPON_MOUNT_Y}

func _build_beachhead_props() -> void:
	_create_watchtower(Vector3(-44.0, 0.0, -43.0))
	_create_watchtower(Vector3(44.0, 0.0, -43.0))
	_create_radar_dish()
	_create_concrete_barriers()
	_build_beachhead_hedgehogs()

func _build_beachhead_hedgehogs() -> void:
	var steel_mat := StandardMaterial3D.new()
	steel_mat.albedo_texture = _load_tex("res://assets/textures/weapons/receiver_detail.png")
	steel_mat.albedo_color = Color(0.45, 0.42, 0.38)
	steel_mat.metallic = 0.55
	steel_mat.roughness = 0.78
	var positions: Array[float] = [-72.0, -55.0, -38.0, -21.0, -4.0, 13.0, 30.0, 47.0, 64.0]
	for i in range(positions.size()):
		var x: float = float(positions[i])
		var z: float = 25.0 + float(i % 3) * 4.2
		if _is_inside_bunker_exclusion(Vector2(x, z), 2.0):
			continue
		var hedge := Node3D.new()
		hedge.name = "CzechHedgehog_%02d" % i
		hedge.position = Vector3(x, _get_ground_height(x, z) + 1.18, z)
		hedge.rotation_degrees = Vector3(35.0, randf_range(0.0, 360.0), 45.0)
		add_child(hedge)

		# Three full-length steel beams intersect at their centers on X, Y and Z axes.
		var beam_y := _add_box(hedge, Vector3(0.22, 2.35, 0.22), Vector3.ZERO, steel_mat)
		var beam_x := _add_box(hedge, Vector3(0.22, 2.35, 0.22), Vector3.ZERO, steel_mat)
		beam_x.rotation.z = deg_to_rad(90.0)
		var beam_z := _add_box(hedge, Vector3(0.22, 2.35, 0.22), Vector3.ZERO, steel_mat)
		beam_z.rotation.x = deg_to_rad(90.0)
		beam_y.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		beam_x.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		beam_z.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	# Low bunker-side sandbag piles removed to keep the firing lane unobstructed.

func _build_sandbag_bunker(bunker_ground_y: float) -> void:
	# Keep the low concrete bunker floor, but remove the surrounding sandbag ring.
	var bunker := Node3D.new()
	bunker.name = "BunkerFloor"
	bunker.position = Vector3(bunker_origin_xz.x, bunker_ground_y, bunker_origin_xz.y)
	add_child(bunker)

	var floor_mat := StandardMaterial3D.new()
	floor_mat.albedo_texture = _load_tex("res://assets/textures/terrain/wall_bunker_dark.png")
	floor_mat.roughness = 0.96
	if current_map_id == "BEACHHEAD":
		var foundation := MeshInstance3D.new()
		var foundation_mesh := CylinderMesh.new()
		foundation_mesh.top_radius = 3.05
		foundation_mesh.bottom_radius = 3.18
		foundation_mesh.height = 3.8
		foundation_mesh.radial_segments = 24
		foundation.mesh = foundation_mesh
		foundation.material_override = PBRMaterials.get_material("concrete", Color(0.43, 0.45, 0.43))
		foundation.position.y = -1.9
		bunker.add_child(foundation)
	var floor_mesh := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 2.92
	cyl.bottom_radius = 3.05
	cyl.height = 0.16
	cyl.radial_segments = 24
	floor_mesh.mesh = cyl
	floor_mesh.material_override = floor_mat
	floor_mesh.position = Vector3(0.0, 0.06, 0.0)
	bunker.add_child(floor_mesh)

func _create_sandbag_mesh() -> ArrayMesh:
	var length_segments := 16
	var radial_segments := 10
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for x_index in range(length_segments + 1):
		var along := float(x_index) / float(length_segments) * 2.0 - 1.0
		var end_shape := pow(maxf(0.0, 1.0 - pow(absf(along), 3.6)), 0.55)
		var center_drop := -0.025 * (1.0 - along * along)
		for ring_index in range(radial_segments + 1):
			var angle := float(ring_index) / float(radial_segments) * TAU
			var vertical_radius := 0.21 * end_shape
			var depth_radius := 0.30 * end_shape
			var organic := 1.0 + 0.02 * sin(along * 15.0 + angle * 3.0)
			var vertex := Vector3(
				along * 0.60,
				0.21 + center_drop + sin(angle) * vertical_radius * organic,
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
			surface.add_index(b)
			surface.add_index(c)
			surface.add_index(b)
			surface.add_index(d)
			surface.add_index(c)
	surface.generate_normals()
	surface.generate_tangents()
	return surface.commit()

func _build_military_base_props() -> void:
	# 1. Barak Beton Usang + Kanopi Terpal Merah-Putih (seperti referensi)
	_create_white_barracks(Vector3(-42.0, 0.0, -56.0), 0.26, true)
	_create_white_barracks(Vector3(-64.0, 0.0, -20.0), 1.38, false)

	# 2. Menara Pengawas Pangkalan Udara
	_create_watchtower(Vector3(-6.0, 0.0, -68.0))
	_create_watchtower(Vector3(68.0, 0.0, 52.0))

	# 3. Hanggar Pesawat Berkarat Atap Melengkung
	_create_hangar(Vector3(54.0, 0.0, -34.0), -0.45)
	_create_hangar(Vector3(-56.0, 0.0, 42.0), 0.65)

	# 4. Silo Bahan Bakar Usang
	_create_fuel_silos(Vector3(34.0, 0.0, -76.0))

	# 5. Antena Radar Berputar
	_create_radar_dish()

	# 6. Barikade Beton Rendah di beberapa titik pertahanan
	_create_concrete_barriers()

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
	crate_mat.albedo_texture = _load_tex("res://assets/textures/terrain/crate_wood_military.png")
	crate_mat.roughness = 0.90
	var rng := RandomNumberGenerator.new()
	rng.seed = 4040
	for crate_index in range(crate_positions.size()):
		var pos := crate_positions[crate_index]
		if _is_inside_bunker_exclusion(Vector2(pos.x, pos.z), 2.0):
			continue
		pos.y = _get_ground_height(pos.x, pos.z)
		var yaw := rng.randf_range(0.0, TAU)
		var crate_asset := "supply_crate" if crate_index % 2 == 1 else "crate"
		if _try_add_prop(crate_asset, pos, yaw, 1.0):
			continue
		var holder := Node3D.new()
		holder.position = pos
		holder.rotation.y = yaw
		add_child(holder)
		_add_box(holder, Vector3(2.2, 1.35, 1.8), Vector3(0.0, 0.65, 0.0), crate_mat)

	# 8. Drum bahan bakar hazard bertekstur
	var barrel_positions: Array[Vector3] = [
		Vector3(34.0, 0.0, -16.0),
		Vector3(-34.0, 0.0, 18.0),
		Vector3(42.0, 0.0, 30.0),
		Vector3(-48.0, 0.0, -34.0)
	]
	var barrel_mat := StandardMaterial3D.new()
	barrel_mat.albedo_texture = _load_tex("res://assets/textures/terrain/barrel_hazard_red.png")
	barrel_mat.roughness = 0.78
	for barrel_pos in barrel_positions:
		if _is_inside_bunker_exclusion(Vector2(barrel_pos.x, barrel_pos.z), 1.0):
			continue
		var grounded_pos := Vector3(barrel_pos.x, _get_ground_height(barrel_pos.x, barrel_pos.z), barrel_pos.z)
		if _try_add_prop("explosive_barrel", grounded_pos, rng.randf_range(0.0, TAU), 1.0):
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
		add_child(barrel)

func _create_concrete_barriers() -> void:
	var barrier_mat := StandardMaterial3D.new()
	barrier_mat.albedo_texture = _load_tex("res://assets/textures/terrain/wall_bunker_dark.png")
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
		if _is_inside_bunker_exclusion(Vector2(p.x, p.z), 3.0):
			continue
		p.y = _get_ground_height(p.x, p.z) - 0.05
		var node := Node3D.new()
		node.position = p
		node.rotation.y = y_rot
		add_child(node)
		# Alas lebar + dinding beton atas (profil Jersey barrier)
		_add_box(node, Vector3(5.6, 0.52, 1.15), Vector3(0.0, 0.26, 0.0), barrier_mat)
		_add_box(node, Vector3(5.5, 0.85, 0.58), Vector3(0.0, 0.92, 0.0), barrier_mat)

func _create_white_barracks(pos: Vector3, yaw: float, with_striped_tarp: bool = true) -> void:
	if _is_inside_bunker_exclusion(Vector2(pos.x, pos.z), 12.0):
		return
	pos.y = _get_ground_height(pos.x, pos.z) - 0.15
	var bldg := Node3D.new()
	bldg.name = "MilitaryBarracks"
	bldg.position = pos
	bldg.rotation.y = yaw
	add_child(bldg)

	var wall_tint: Color = current_map_preset.get("wall_tint", Color(0.90, 0.89, 0.85))
	var wall_mat := StandardMaterial3D.new()
	wall_mat.albedo_texture = _load_tex("res://assets/textures/terrain/wall_concrete_grungy.png")
	wall_mat.albedo_color = wall_tint
	wall_mat.roughness = 0.94
	wall_mat.uv1_scale = Vector3(2.4, 1.0, 1.0)

	var roof_mat := StandardMaterial3D.new()
	roof_mat.albedo_texture = _load_tex("res://assets/textures/terrain/roof_tar_dark.png")
	roof_mat.roughness = 0.95
	roof_mat.uv1_scale = Vector3(3.0, 2.0, 1.0)

	var dark_win := _make_mat(Color(0.06, 0.07, 0.07), 0.55)
	var trim_red := _make_mat(Color(0.46, 0.16, 0.12), 0.88)

	_add_box(bldg, Vector3(24.0, 6.2, 11.0), Vector3(0.0, 3.1, 0.0), wall_mat)
	_add_box(bldg, Vector3(24.6, 0.55, 11.6), Vector3(0.0, 6.35, 0.0), roof_mat)

	for wx in [-8.0, -3.5, 2.5, 7.5]:
		_add_box(bldg, Vector3(2.4, 2.0, 0.24), Vector3(wx, 3.9, 5.48), dark_win)
	_add_box(bldg, Vector3(2.2, 3.2, 0.26), Vector3(-0.5, 1.6, 5.48), dark_win)
	_add_box(bldg, Vector3(1.8, 0.65, 0.16), Vector3(5.0, 1.4, 5.50), trim_red)

	# Gudang rendah di sisi kanan barak
	_add_box(bldg, Vector3(11.0, 4.4, 9.5), Vector3(17.5, 2.2, -0.5), wall_mat)
	_add_box(bldg, Vector3(11.4, 0.4, 9.9), Vector3(17.5, 4.5, -0.5), roof_mat)
	for sx in [14.5, 18.0, 21.0]:
		_add_box(bldg, Vector3(2.0, 1.6, 0.22), Vector3(sx, 2.9, 4.24), dark_win)

	if with_striped_tarp:
		var tarp_mat := StandardMaterial3D.new()
		tarp_mat.albedo_texture = _load_tex("res://assets/textures/terrain/tarp_red_white_worn.png")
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

		var pole_mat := _make_mat(Color(0.18, 0.19, 0.18), 0.80)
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

func _create_watchtower(pos: Vector3) -> void:
	if _is_inside_bunker_exclusion(Vector2(pos.x, pos.z), 5.0):
		return
	pos.y = _get_ground_height(pos.x, pos.z) - 0.15
	if _try_add_prop("watchtower", pos, 0.0, 1.0):
		return
	var tower := Node3D.new()
	tower.name = "Watchtower"
	tower.position = pos
	add_child(tower)

	var wall_tint: Color = current_map_preset.get("wall_tint", Color(0.90, 0.89, 0.85))
	var concrete := StandardMaterial3D.new()
	concrete.albedo_texture = _load_tex("res://assets/textures/terrain/wall_concrete_grungy.png")
	concrete.albedo_color = wall_tint.darkened(0.10)
	concrete.roughness = 0.94
	concrete.uv1_scale = Vector3(1.0, 3.0, 1.0)

	var dark_concrete := StandardMaterial3D.new()
	dark_concrete.albedo_texture = _load_tex("res://assets/textures/terrain/wall_bunker_dark.png")
	dark_concrete.roughness = 0.94

	var glass := PBRMaterials.get_material("tinted_glass", Color(0.12, 0.20, 0.24))
	var steel := _make_mat(Color(0.18, 0.20, 0.19), 0.78)
	var accent := _make_mat(Color(0.50, 0.16, 0.13), 0.86)

	_add_box(tower, Vector3(5.4, 4.0, 5.4), Vector3(0.0, 2.0, 0.0), dark_concrete)
	_add_box(tower, Vector3(4.5, 15.8, 4.5), Vector3(0.0, 11.8, 0.0), concrete)
	_add_box(tower, Vector3(4.8, 0.9, 4.8), Vector3(0.0, 14.8, 0.0), accent)
	_add_box(tower, Vector3(4.8, 0.9, 4.8), Vector3(0.0, 9.2, 0.0), accent)
	_add_box(tower, Vector3(8.2, 0.7, 8.2), Vector3(0.0, 19.8, 0.0), dark_concrete)
	_add_box(tower, Vector3(7.2, 3.4, 7.2), Vector3(0.0, 21.8, 0.0), glass)
	for sx in [-3.55, 3.55]:
		for sz in [-3.55, 3.55]:
			_add_box(tower, Vector3(0.45, 3.6, 0.45), Vector3(sx, 21.8, sz), steel)
	_add_box(tower, Vector3(8.4, 0.75, 8.4), Vector3(0.0, 23.8, 0.0), dark_concrete)
	_add_box(tower, Vector3(8.6, 0.25, 8.6), Vector3(0.0, 24.25, 0.0), accent)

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
	_searchlight_pivots.append(search_pivot)

func _create_hangar(pos: Vector3, yaw: float) -> void:
	if _is_inside_bunker_exclusion(Vector2(pos.x, pos.z), 13.0):
		return
	pos.y = _get_ground_height(pos.x, pos.z) - 0.15
	if _try_add_prop("hangar", pos, yaw, 1.0):
		return
	var hangar := Node3D.new()
	hangar.name = "AircraftHangar"
	hangar.position = pos
	hangar.rotation.y = yaw
	add_child(hangar)

	var hangar_tint: Color = current_map_preset.get("hangar_tint", Color(0.88, 0.87, 0.84))
	var wall_mat := StandardMaterial3D.new()
	wall_mat.albedo_texture = _load_tex("res://assets/textures/terrain/hangar_rusted.png")
	wall_mat.albedo_color = hangar_tint
	wall_mat.roughness = 0.86
	wall_mat.uv1_scale = Vector3(3.0, 1.0, 1.0)

	var roof_mat := StandardMaterial3D.new()
	roof_mat.albedo_texture = _load_tex("res://assets/textures/terrain/roof_tar_dark.png")
	roof_mat.roughness = 0.92
	roof_mat.uv1_scale = Vector3(3.0, 2.0, 1.0)

	var door_mat := _make_mat(Color(0.09, 0.10, 0.11), 0.85)
	var trim_mat := _make_mat(Color(0.45, 0.18, 0.14), 0.88)

	_add_box(hangar, Vector3(24.0, 5.4, 18.0), Vector3(0.0, 2.7, 0.0), wall_mat)
	_add_box(hangar, Vector3(24.2, 0.5, 0.4), Vector3(0.0, 5.35, 9.02), trim_mat)
	_add_box(hangar, Vector3(17.0, 4.8, 0.4), Vector3(0.0, 2.4, 9.02), door_mat)

	var roof := MeshInstance3D.new()
	roof.mesh = _create_hangar_roof_mesh()
	roof.material_override = roof_mat
	hangar.add_child(roof)

func _create_hangar_roof_mesh() -> ArrayMesh:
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

func _create_fuel_silos(pos: Vector3) -> void:
	if _is_inside_bunker_exclusion(Vector2(pos.x, pos.z), 8.0):
		return
	pos.y = _get_ground_height(pos.x, pos.z) - 0.2
	var group := Node3D.new()
	group.name = "FuelSilos"
	group.position = pos
	add_child(group)

	var wall_tint: Color = current_map_preset.get("wall_tint", Color(0.90, 0.89, 0.85))
	var silo_mat := StandardMaterial3D.new()
	silo_mat.albedo_texture = _load_tex("res://assets/textures/terrain/silo_weathered.png")
	silo_mat.albedo_color = wall_tint
	silo_mat.roughness = 0.82
	silo_mat.metallic = 0.18
	silo_mat.uv1_scale = Vector3(2.0, 1.5, 1.0)

	var dome_mat := _make_mat(Color(0.52, 0.53, 0.52) * wall_tint, 0.82)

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

func _create_radar_dish() -> void:
	if _is_inside_bunker_exclusion(Vector2(-16.0, -48.0), 2.0):
		return
	var base := Node3D.new()
	base.name = "RadarAntenna"
	base.position = Vector3(-16.0, _get_ground_height(-16.0, -48.0), -48.0)
	add_child(base)
	var pole_mat := _make_mat(Color(0.24, 0.26, 0.24), 0.82)
	var pole := MeshInstance3D.new()
	var pole_mesh := CylinderMesh.new()
	pole_mesh.top_radius = 0.16
	pole_mesh.bottom_radius = 0.24
	pole_mesh.height = 8.5
	pole.mesh = pole_mesh
	pole.position.y = 4.25
	pole.material_override = pole_mat
	base.add_child(pole)
	_radar_pivot = Node3D.new()
	_radar_pivot.position.y = 8.5
	base.add_child(_radar_pivot)
	_add_box(_radar_pivot, Vector3(4.2, 0.16, 0.20), Vector3.ZERO, pole_mat)
	var dish := MeshInstance3D.new()
	var dish_mesh := CylinderMesh.new()
	dish_mesh.top_radius = 0.0
	dish_mesh.bottom_radius = 1.25
	dish_mesh.height = 0.22
	dish_mesh.radial_segments = 18
	dish.mesh = dish_mesh
	dish.rotation_degrees.x = -65.0
	dish.position = Vector3(1.5, 0.0, 0.0)
	dish.material_override = _make_mat(Color(0.56, 0.58, 0.55), 0.78)
	_radar_pivot.add_child(dish)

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
