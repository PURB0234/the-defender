extends RefCounted
class_name PBRMaterials

# Cached procedural PBR material library. External PNGs override generated maps.
static var _cache: Dictionary = {}
static var _texture_cache: Dictionary = {}

static func get_material(kind: String, tint: Color = Color.WHITE) -> StandardMaterial3D:
	var key := "%s_%s" % [kind, tint.to_html(false)]
	if _cache.has(key):
		return _cache[key] as StandardMaterial3D
	var material := StandardMaterial3D.new()
	material.albedo_color = tint
	material.roughness = 0.82
	match kind:
		"terrain":
			material.roughness = 0.94
			material.albedo_texture = _texture_or_noise(kind, "albedo", Color(0.18, 0.22, 0.13), Color(0.52, 0.48, 0.32))
			material.roughness_texture = _texture_or_noise(kind, "roughness", Color(0.72, 0.72, 0.72), Color(1.0, 1.0, 1.0))
			material.normal_enabled = true
			material.normal_scale = 0.42
			material.normal_texture = _texture_or_noise(kind, "normal", Color(0.35, 0.35, 0.35), Color(0.65, 0.65, 0.65), true)
		"sandbag":
			material.roughness = 0.98
			material.albedo_texture = _texture_or_noise(kind, "albedo", Color(0.32, 0.27, 0.17), Color(0.72, 0.63, 0.43))
			material.roughness_texture = _texture_or_noise(kind, "roughness", Color(0.72, 0.72, 0.72), Color(1.0, 1.0, 1.0))
			material.normal_enabled = true
			material.normal_scale = 0.7
			material.normal_texture = _texture_or_noise(kind, "normal", Color(0.30, 0.30, 0.30), Color(0.70, 0.70, 0.70), true)
		"gunmetal":
			material.metallic = 0.75
			material.roughness = 0.38
			material.albedo_texture = _texture_or_noise(kind, "albedo", Color(0.10, 0.11, 0.12), Color(0.42, 0.44, 0.43))
			material.roughness_texture = _texture_or_noise(kind, "roughness", Color(0.24, 0.24, 0.24), Color(0.58, 0.58, 0.58))
			material.normal_enabled = true
			material.normal_scale = 0.24
			material.normal_texture = _texture_or_noise(kind, "normal", Color(0.42, 0.42, 0.42), Color(0.58, 0.58, 0.58), true)
		"tank_armor":
			material.metallic = 0.42
			material.roughness = 0.68
			material.albedo_texture = _texture_or_noise(kind, "albedo", Color(0.12, 0.16, 0.10), Color(0.38, 0.43, 0.27))
			material.roughness_texture = _texture_or_noise(kind, "roughness", Color(0.38, 0.38, 0.38), Color(0.82, 0.82, 0.82))
			material.normal_enabled = true
			material.normal_scale = 0.32
			material.normal_texture = _texture_or_noise(kind, "normal", Color(0.40, 0.40, 0.40), Color(0.60, 0.60, 0.60), true)
		"asphalt":
			material.roughness = 0.96
			material.albedo_texture = _texture_or_noise(kind, "albedo", Color(0.07, 0.08, 0.08), Color(0.30, 0.31, 0.29))
			material.roughness_texture = _texture_or_noise(kind, "roughness", Color(0.74, 0.74, 0.74), Color(1.0, 1.0, 1.0))
			material.normal_enabled = true
			material.normal_scale = 0.32
			material.normal_texture = _texture_or_noise(kind, "normal", Color(0.35, 0.35, 0.35), Color(0.65, 0.65, 0.65), true)
		"concrete":
			material.roughness = 0.9
			material.albedo_texture = _texture_or_noise(kind, "albedo", Color(0.24, 0.25, 0.23), Color(0.58, 0.57, 0.52))
			material.roughness_texture = _texture_or_noise(kind, "roughness", Color(0.62, 0.62, 0.62), Color(0.98, 0.98, 0.98))
			material.normal_enabled = true
			material.normal_scale = 0.28
			material.normal_texture = _texture_or_noise(kind, "normal", Color(0.38, 0.38, 0.38), Color(0.62, 0.62, 0.62), true)
		"tinted_glass":
			material.albedo_color = tint.darkened(0.55)
			material.metallic = 0.72
			material.roughness = 0.08
			material.clearcoat_enabled = true
			material.clearcoat = 0.7
		_:
			material.roughness = 0.8
	_cache[key] = material
	return material

static func _texture_or_noise(kind: String, map_type: String, dark: Color, light: Color, normal_map: bool = false) -> Texture2D:
	var cache_key := "%s_%s" % [kind, map_type]
	if _texture_cache.has(cache_key):
		return _texture_cache[cache_key] as Texture2D
	var base_path := "res://assets/textures/%s_%s.png" % [kind, map_type]
	if ResourceLoader.exists(base_path):
		var external_texture := load(base_path) as Texture2D
		_texture_cache[cache_key] = external_texture
		return external_texture
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.035 if kind == "terrain" or kind == "asphalt" else 0.09
	noise.fractal_octaves = 4
	noise.fractal_gain = 0.52
	noise.fractal_lacunarity = 2.1
	var texture := NoiseTexture2D.new()
	texture.width = 512
	texture.height = 512
	texture.seamless = true
	texture.noise = noise
	if normal_map:
		texture.as_normal_map = true
		texture.bump_strength = 3.0
	else:
		var gradient := Gradient.new()
		gradient.set_color(0, dark)
		gradient.set_color(1, light)
		var ramp := GradientTexture1D.new()
		ramp.gradient = gradient
		texture.color_ramp = ramp
	_texture_cache[cache_key] = texture
	return texture
