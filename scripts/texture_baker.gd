extends RefCounted
class_name TextureBaker

# NoiseTexture2D dibuat oleh engine secara asynchronous; hindari jutaan set_pixel()
# di main thread ketika game mulai.
const SIZE := 256
const MATERIALS := ["grass", "dirt", "rock", "asphalt", "burlap"]

static func get_or_bake() -> Dictionary:
	var maps: Dictionary = {}
	for material_name in MATERIALS:
		var noise := FastNoiseLite.new()
		noise.seed = abs(material_name.hash())
		noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		noise.frequency = 0.035 if material_name == "grass" or material_name == "asphalt" else 0.075
		noise.fractal_octaves = 3
		noise.fractal_lacunarity = 2.0
		noise.fractal_gain = 0.52

		var albedo_noise := NoiseTexture2D.new()
		albedo_noise.width = SIZE
		albedo_noise.height = SIZE
		albedo_noise.seamless = true
		albedo_noise.generate_mipmaps = true
		albedo_noise.noise = noise
		var albedo_ramp := Gradient.new()
		var colors := _colors(material_name)
		albedo_ramp.set_color(0, colors.x)
		albedo_ramp.set_color(1, colors.y)
		albedo_noise.color_ramp = albedo_ramp
		maps[material_name + "_albedo"] = albedo_noise

		# Normal map hanya diperlukan pada karung pasir; terrain memakai normal geometri.
		if material_name == "burlap":
			var normal_noise := NoiseTexture2D.new()
			normal_noise.width = SIZE
			normal_noise.height = SIZE
			normal_noise.seamless = true
			normal_noise.generate_mipmaps = true
			normal_noise.as_normal_map = true
			normal_noise.bump_strength = 1.2
			normal_noise.noise = noise
			maps["burlap_normal"] = normal_noise
			maps["burlap_roughness"] = _solid_texture(Color(0.96, 0.96, 0.96, 1.0))
	return maps

static func _colors(kind: String) -> Vector2:
	match kind:
		"grass":
			return Vector2(Color(0.16, 0.22, 0.11), Color(0.40, 0.43, 0.25))
		"dirt":
			return Vector2(Color(0.18, 0.12, 0.07), Color(0.44, 0.31, 0.18))
		"rock":
			return Vector2(Color(0.20, 0.21, 0.20), Color(0.55, 0.52, 0.46))
		"asphalt":
			return Vector2(Color(0.10, 0.11, 0.11), Color(0.32, 0.33, 0.31))
		_:
			return Vector2(Color(0.22, 0.17, 0.10), Color(0.58, 0.45, 0.28))

static func _solid_texture(color: Color) -> Texture2D:
	var image := Image.create(1, 1, false, Image.FORMAT_RGBA8)
	image.set_pixel(0, 0, color)
	return ImageTexture.create_from_image(image)
