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
		noise.frequency = 0.055 if material_name == "grass" or material_name == "asphalt" else 0.085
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
		var colors: Array[Color] = _colors(material_name)
		albedo_ramp.set_color(0, colors[0])
		albedo_ramp.set_color(1, colors[1])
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

static func _colors(kind: String) -> Array[Color]:
	match kind:
		"grass":
			# Rumput kering/olive seperti medan perang semi-arid.
			return [Color(0.25, 0.25, 0.14), Color(0.52, 0.48, 0.30)]
		"dirt":
			return [Color(0.25, 0.17, 0.10), Color(0.57, 0.42, 0.26)]
		"rock":
			return [Color(0.27, 0.25, 0.21), Color(0.62, 0.56, 0.43)]
		"asphalt":
			return [Color(0.12, 0.12, 0.11), Color(0.34, 0.33, 0.29)]
		_:
			return [Color(0.22, 0.17, 0.10), Color(0.58, 0.45, 0.28)]

static func _solid_texture(color: Color) -> Texture2D:
	var image := Image.create(1, 1, false, Image.FORMAT_RGBA8)
	image.set_pixel(0, 0, color)
	return ImageTexture.create_from_image(image)
