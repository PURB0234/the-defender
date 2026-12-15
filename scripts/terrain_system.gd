@tool
extends Node3D
class_name TerrainSystem

# Lightweight Classic 3D Terrain dengan dukungan Multi-Map Preset:
# - Lapangan tempur terbuka rata-landai (radius 0..96m) dengan garis pandang bersih
# - Kaki bukit & cincin pegunungan 360 derajat berlekuk tajam (radius 96..235m) ala The Last Defender
# - Winding segitiga Godot CW (+Y up) terverifikasi

const MapPresets = preload("res://scripts/map_presets.gd")

const TERRAIN_SIZE := 470.0
const GRID_SEGMENTS := 148
const COLLISION_SEGMENTS := 56
const HALF_SIZE := TERRAIN_SIZE * 0.5

var _field_noise := FastNoiseLite.new()
var _mountain_noise := FastNoiseLite.new()
var _ridge_noise := FastNoiseLite.new()
var _erosion_noise := FastNoiseLite.new()
var _crater_noise := FastNoiseLite.new()
var _has_ocean: bool = false
var _water_level: float = 0.0
var _terrain_material: ShaderMaterial
var _preset: Dictionary = {}
var _mountain_height_mult: float = 1.08
var _mountain_ridge_sharpness: float = 1.25
var bunker_origin_xz: Vector2 = Vector2.ZERO
var extra_bunker_pads: Array[Vector2] = []

func _init() -> void:
	_setup_noises(4217)

func _setup_noises(base_seed: int) -> void:
	_field_noise.seed = base_seed
	_field_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_field_noise.frequency = 0.015
	_field_noise.fractal_octaves = 2

	_mountain_noise.seed = base_seed + 4614
	_mountain_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_mountain_noise.frequency = 0.0095
	_mountain_noise.fractal_octaves = 3
	_mountain_noise.fractal_lacunarity = 2.05
	_mountain_noise.fractal_gain = 0.48

	_ridge_noise.seed = base_seed + 4920
	_ridge_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_ridge_noise.frequency = 0.0125
	_ridge_noise.fractal_octaves = 3
	_ridge_noise.fractal_lacunarity = 2.15
	_ridge_noise.fractal_gain = 0.52

	_erosion_noise.seed = base_seed + 7731
	_erosion_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_erosion_noise.frequency = 0.028
	_erosion_noise.fractal_octaves = 3

	_crater_noise.seed = base_seed + 9187
	_crater_noise.noise_type = FastNoiseLite.TYPE_PERLIN
	_crater_noise.frequency = 0.045
	_crater_noise.fractal_octaves = 2

func build(map_preset: Dictionary = {}, bunker_origin: Vector2 = Vector2.ZERO, extra_pads: Array[Vector2] = []) -> void:
	bunker_origin_xz = bunker_origin
	extra_bunker_pads = extra_pads.duplicate()
	for child in get_children():
		child.queue_free()

	_preset = map_preset if not map_preset.is_empty() else MapPresets.get_preset("AIRFIELD")
	_mountain_height_mult = float(_preset.get("mountain_height_mult", 1.08))
	_mountain_ridge_sharpness = float(_preset.get("mountain_ridge_sharpness", 1.25))
	_has_ocean = bool(_preset.get("has_ocean", false))
	_water_level = float(_preset.get("water_height", 0.0))
	_setup_noises(int(_preset.get("noise_seed", 4217)))

	_terrain_material = ShaderMaterial.new()
	_terrain_material.shader = load("res://shaders/terrain.gdshader") as Shader
	_terrain_material.set_shader_parameter("tex_primary", _load_tex(str(_preset.get("tex_primary", ""))))
	_terrain_material.set_shader_parameter("tex_secondary", _load_tex(str(_preset.get("tex_secondary", ""))))
	_terrain_material.set_shader_parameter("tex_dark", _load_tex(str(_preset.get("tex_dark", ""))))
	_terrain_material.set_shader_parameter("tex_mountain", _load_tex(str(_preset.get("tex_mountain", ""))))
	_terrain_material.set_shader_parameter("tex_asphalt", _load_tex(str(_preset.get("tex_asphalt", ""))))
	_terrain_material.set_shader_parameter("tex_splat", _load_tex("res://assets/textures/terrain/ground_splat_macro.png"))
	_terrain_material.set_shader_parameter("tex_normal", _load_tex("res://assets/textures/terrain/ground_normal.png"))
	_terrain_material.set_shader_parameter("tex_beach_normal", _load_tex(str(_preset.get("wet_sand_normal", ""))))
	_terrain_material.set_shader_parameter("tex_cliff_normal", _load_tex("res://assets/textures/terrain/cliff_rock_normal.png", Color(0.5, 0.5, 1.0)))
	_terrain_material.set_shader_parameter("tex_detail_normal", _load_tex("res://assets/textures/terrain/terrain_detail_normal.png", Color(0.5, 0.5, 1.0)))
	_terrain_material.set_shader_parameter("tex_macro_ao", _load_tex("res://assets/textures/terrain/terrain_macro_ao.png", Color(0.72, 0.78, 0.72)))
	_terrain_material.set_shader_parameter("has_ocean", 1.0 if _has_ocean else 0.0)
	_terrain_material.set_shader_parameter("water_level", _water_level)
	_terrain_material.set_shader_parameter("field_tile", float(_preset.get("field_tile", 0.10)))
	_terrain_material.set_shader_parameter("rock_tile", float(_preset.get("rock_tile", 0.028)))
	_terrain_material.set_shader_parameter("road_enabled", float(_preset.get("road_enabled", 1.0)))
	var rt: Color = _preset.get("road_tint", Color(0.92, 0.92, 0.90))
	var sh: Color = _preset.get("shoulder_color", Color(0.32, 0.29, 0.22))
	_terrain_material.set_shader_parameter("road_tint", Vector3(rt.r, rt.g, rt.b))
	_terrain_material.set_shader_parameter("shoulder_color", Vector3(sh.r, sh.g, sh.b))
	_terrain_material.set_shader_parameter("normal_strength", 0.55)

	var visual_mesh := _create_terrain_mesh(GRID_SEGMENTS, true)
	var visual := MeshInstance3D.new()
	visual.name = "ClassicTerrainMesh"
	visual.mesh = visual_mesh
	visual.material_override = _terrain_material
	visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	add_child(visual)

	var collision_mesh := _create_terrain_mesh(COLLISION_SEGMENTS, false)
	var terrain_body := StaticBody3D.new()
	terrain_body.name = "TerrainCollision"
	terrain_body.collision_layer = 1
	terrain_body.collision_mask = 0
	var collision := CollisionShape3D.new()
	collision.shape = collision_mesh.create_trimesh_shape()
	terrain_body.add_child(collision)
	add_child(terrain_body)

func _load_tex(path: String, fallback_color: Color = Color(0.30, 0.31, 0.22)) -> Texture2D:
	if path != "" and ResourceLoader.exists(path):
		return load(path) as Texture2D
	var fallback_img := Image.create(2, 2, false, Image.FORMAT_RGB8)
	fallback_img.fill(fallback_color)
	return ImageTexture.create_from_image(fallback_img)

func _create_terrain_mesh(segments: int, with_tangents: bool) -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for z_index in range(segments + 1):
		for x_index in range(segments + 1):
			var x := -HALF_SIZE + TERRAIN_SIZE * float(x_index) / float(segments)
			var z := -HALF_SIZE + TERRAIN_SIZE * float(z_index) / float(segments)
			surface.set_uv(Vector2(float(x_index), float(z_index)) / float(segments))
			surface.add_vertex(Vector3(x, get_terrain_height(x, z), z))
	for z_index in range(segments):
		for x_index in range(segments):
			var a := z_index * (segments + 1) + x_index
			var b := a + 1
			var c := a + segments + 1
			var d := c + 1
			# CW winding (+Y normal)
			surface.add_index(a)
			surface.add_index(b)
			surface.add_index(c)
			surface.add_index(b)
			surface.add_index(d)
			surface.add_index(c)
	surface.generate_normals()
	if with_tangents:
		surface.generate_tangents()
	return surface.commit()

func get_terrain_height(x: float, z: float) -> float:
	var height := _get_base_terrain_height(x, z)
	for pad in extra_bunker_pads:
		var pad_distance := Vector2(x, z).distance_to(pad)
		var pad_blend := 1.0 - smoothstep(7.5, 13.5, pad_distance)
		var pad_height := _get_base_terrain_height(pad.x, pad.y)
		height = lerpf(height, pad_height, pad_blend)
	return clampf(height, -2.0, 70.0)

func _get_base_terrain_height(x: float, z: float) -> float:
	var dist := Vector2(x, z).length()
	var ang := atan2(z, x)
	var field_noise := _field_noise.get_noise_2d(x, z)
	var erosion := _erosion_noise.get_noise_2d(x, z)

	if _has_ocean:
		# Beachhead faces +Z: bunker and low dunes are behind the shoreline.
		var shoreline_z := 42.0 + sin(x * 0.018) * 5.5 + cos(x * 0.043) * 2.2
		if z <= 12.0:
			var rear_t := 1.0 - smoothstep(-36.0, -12.0, z)
			var dune_wave := field_noise * 2.8 + sin(x * 0.052 + z * 0.031) * 0.42
			var rear_height := clampf(2.4 + rear_t * 3.4 + dune_wave * (0.38 + rear_t * 0.62), 2.4, 7.5)
			var bunker_distance := Vector2(x, z).distance_to(bunker_origin_xz)
			var bunker_flat := 1.0 - smoothstep(11.5, 16.0, bunker_distance)
			return lerpf(rear_height, 4.6, bunker_flat)
		if z <= shoreline_z:
			var beach_t := clampf((z - 12.0) / maxf(1.0, shoreline_z - 12.0), 0.0, 1.0)
			var beach_ripple := field_noise * 0.16 + sin(x * 0.11 + z * 0.08) * 0.10
			var beach_height := lerpf(4.6, 0.05, beach_t) + beach_ripple
			var crater_a := exp(-pow(Vector2(x + 58.0, z - 29.0).length() / 5.5, 2.0))
			var crater_b := exp(-pow(Vector2(x + 18.0, z - 36.0).length() / 6.0, 2.0))
			var crater_c := exp(-pow(Vector2(x - 27.0, z - 31.0).length() / 5.0, 2.0))
			var crater_d := exp(-pow(Vector2(x - 64.0, z - 39.0).length() / 6.5, 2.0))
			return beach_height - (crater_a + crater_b + crater_c + crater_d) * 0.45
		var sea_t := clampf((z - shoreline_z) / 50.0, 0.0, 1.0)
		return -6.0 * smoothstep(0.0, 1.0, sea_t)

	var height := 1.35 * (1.0 - smoothstep(18.0, 26.0, dist))
	var field_blend := smoothstep(20.0, 32.0, dist) * (1.0 - smoothstep(105.0, 124.0, dist))
	var broad_wave := field_noise * 2.4
	var elongated_berm := pow(absf(_ridge_noise.get_noise_2d(x * 0.78, z * 0.78)), 1.7) * 1.1
	var field_detail := erosion * 0.55 + _crater_noise.get_noise_2d(x, z) * 0.35
	height += (broad_wave + elongated_berm + field_detail) * field_blend

	var crater_centers := [
		Vector2(-48.0, 43.0), Vector2(56.0, 32.0), Vector2(-72.0, -16.0),
		Vector2(74.0, -42.0), Vector2(-24.0, -82.0), Vector2(24.0, 78.0)
	]
	for i in range(crater_centers.size()):
		var center: Vector2 = crater_centers[i]
		var crater_dist := Vector2(x, z).distance_to(center)
		var radius := 7.0 + float(i % 3) * 1.8
		var bowl := -1.15 * exp(-pow(crater_dist / radius, 2.0) * 1.35)
		var lip := 0.42 * exp(-pow((crater_dist - radius * 1.16) / 2.0, 2.0))
		var road_clear := maxf(1.0 - smoothstep(0.0, 18.0, absf(x + 28.0) - 7.0), 1.0 - smoothstep(0.0, 18.0, absf(z + 48.0) - 7.0))
		height += (bowl + lip) * field_blend * (1.0 - road_clear)

	var road_x := 1.0 - smoothstep(6.0, 13.0, absf(x + 28.0))
	var road_z := 1.0 - smoothstep(6.0, 13.0, absf(z + 48.0))
	var road_mask := maxf(road_x, road_z) * float(_preset.get("road_enabled", 1.0))
	var pads := 0.0
	for pad in [Vector2(-42.0, -56.0), Vector2(-64.0, -20.0), Vector2(54.0, -34.0), Vector2(-56.0, 42.0), Vector2(34.0, -76.0)]:
		pads = maxf(pads, 1.0 - smoothstep(11.0, 17.0, Vector2(x, z).distance_to(pad)))
	height = lerpf(height, 0.0, maxf(road_mask, pads) * 0.96)

	var mountain_start := 92.0 + 24.0 * sin(ang * 2.0 + 0.6) + 14.0 * cos(ang * 3.0 - 1.1)
	var mountain_t := clampf((dist - mountain_start) / 112.0, 0.0, 1.0)
	var foothills := smoothstep(0.0, 0.28, mountain_t) * (1.0 - smoothstep(0.25, 0.55, mountain_t))
	var stratified := smoothstep(0.16, 0.90, mountain_t)
	var ridge := pow(clampf(1.0 - absf(_ridge_noise.get_noise_2d(x, z)), 0.0, 1.0), _mountain_ridge_sharpness)
	var peak := 26.0 + ridge * 23.0 + absf(_mountain_noise.get_noise_2d(x, z)) * 13.0
	var valley_cut := pow(clampf(1.0 - absf(_erosion_noise.get_noise_2d(x * 0.72, z * 0.72)), 0.0, 1.0), 1.6)
	var foothill_height := (6.0 + absf(_mountain_noise.get_noise_2d(x * 1.2, z * 1.2)) * 8.0) * foothills
	var mountain_height := peak * stratified * valley_cut
	height += (foothill_height + mountain_height) * smoothstep(0.0, 1.0, mountain_t) * _mountain_height_mult
	if dist < 50.0:
		height = minf(height, 1.8)
	# Keep macro noise and landmarks world-anchored, but carve the bunker pad around its layout anchor.
	var bunker_distance := Vector2(x, z).distance_to(bunker_origin_xz)
	var bunker_flat := 1.0 - smoothstep(11.5, 16.0, bunker_distance)
	height = lerpf(height, 1.35, bunker_flat)
	return clampf(height, -2.0, 70.0)

func get_beachhead_shoreline_z(x: float) -> float:
	return 42.0 + sin(x * 0.018) * 5.5 + cos(x * 0.043) * 2.2

func get_terrain_normal(x: float, z: float) -> Vector3:
	var sample := 1.5
	var left := get_terrain_height(x - sample, z)
	var right := get_terrain_height(x + sample, z)
	var back := get_terrain_height(x, z - sample)
	var front := get_terrain_height(x, z + sample)
	return Vector3(left - right, sample * 2.0, back - front).normalized()
