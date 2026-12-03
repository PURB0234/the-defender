extends Node3D
class_name TerrainSystem

# Lightweight Classic 3D Terrain dengan dukungan Multi-Map Preset:
# - Lapangan tempur terbuka rata-landai (radius 0..96m) dengan garis pandang bersih
# - Kaki bukit & cincin pegunungan 360 derajat berlekuk tajam (radius 96..235m) ala The Last Defender
# - Winding segitiga Godot CW (+Y up) terverifikasi

const MapPresets = preload("res://scripts/map_presets.gd")

const TERRAIN_SIZE := 470.0
const GRID_SEGMENTS := 104
const COLLISION_SEGMENTS := 44
const HALF_SIZE := TERRAIN_SIZE * 0.5

var _field_noise := FastNoiseLite.new()
var _mountain_noise := FastNoiseLite.new()
var _ridge_noise := FastNoiseLite.new()
var _terrain_material: ShaderMaterial
var _preset: Dictionary = {}
var _mountain_height_mult: float = 1.08
var _mountain_ridge_sharpness: float = 1.25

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

func build(map_preset: Dictionary = {}) -> void:
	for child in get_children():
		child.queue_free()

	_preset = map_preset if not map_preset.is_empty() else MapPresets.get_preset("AIRFIELD")
	_mountain_height_mult = float(_preset.get("mountain_height_mult", 1.08))
	_mountain_ridge_sharpness = float(_preset.get("mountain_ridge_sharpness", 1.25))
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
	visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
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

func _load_tex(path: String) -> Texture2D:
	if path != "" and ResourceLoader.exists(path):
		return load(path) as Texture2D
	var fallback_img := Image.create(2, 2, false, Image.FORMAT_RGB8)
	fallback_img.fill(Color(0.30, 0.31, 0.22))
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
	var dist := Vector2(x, z).length()
	if dist <= 22.0:
		return 0.0

	# Kontur medan tempur sangat halus (radius 22..98m) agar garis pandang tetap terbuka
	var field_blend := smoothstep(22.0, 40.0, dist) * (1.0 - smoothstep(86.0, 104.0, dist))
	var height := _field_noise.get_noise_2d(x, z) * 0.36 * field_blend

	# Ratakan jalur jalan pangkalan
	var road_x := 1.0 - smoothstep(7.0, 14.0, absf(x + 28.0))
	var road_z := 1.0 - smoothstep(7.0, 14.0, absf(z + 48.0))
	height = lerpf(height, 0.0, maxf(road_x, road_z))

	# Kaki bukit & pegunungan berlekuk tajam 360 derajat (radius 98..235m)
	if dist > 98.0:
		var ring_t := clampf((dist - 98.0) / 128.0, 0.0, 1.0)
		var rise := smoothstep(0.0, 1.0, ring_t)
		var ang := atan2(z, x)
		var harmonic := (
			0.46
			+ 0.25 * sin(ang * 3.0 + 0.8)
			+ 0.17 * cos(ang * 5.0 - 1.3)
			+ 0.12 * sin(ang * 8.0 + 2.1)
			+ 0.07 * cos(ang * 13.0 - 0.5)
		)
		var raw_ridge := 1.0 - absf(_ridge_noise.get_noise_2d(x, z))
		var sharp_ridge := pow(clampf(raw_ridge, 0.0, 1.0), _mountain_ridge_sharpness)
		var detail := _mountain_noise.get_noise_2d(x, z) * 0.5 + 0.5
		var peak_height := (18.0 + harmonic * 25.0 + sharp_ridge * 24.0 + detail * 10.0) * _mountain_height_mult
		var profile := pow(rise, 1.38) * (1.0 - 0.10 * smoothstep(0.86, 1.0, ring_t))
		height += profile * peak_height

	return height

func get_terrain_normal(x: float, z: float) -> Vector3:
	var sample := 1.5
	var left := get_terrain_height(x - sample, z)
	var right := get_terrain_height(x + sample, z)
	var back := get_terrain_height(x, z - sample)
	var front := get_terrain_height(x, z + sample)
	return Vector3(left - right, sample * 2.0, back - front).normalized()
