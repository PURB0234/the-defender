extends RefCounted
class_name TextureBaker

const SIZE := 1024
const CACHE_DIR := "user://terrain_texture_cache/"

static func get_or_bake() -> Dictionary:
	var dir := DirAccess.open("user://")
	if dir == null:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(CACHE_DIR))
	else:
		dir.make_dir_recursive("terrain_texture_cache")
	var maps: Dictionary = {}
	for material_name in ["grass", "dirt", "rock", "asphalt", "concrete", "burlap", "corrugated_metal"]:
		for map_name in ["albedo", "normal", "roughness"]:
			var path := CACHE_DIR + material_name + "_" + map_name + ".png"
			var image := Image.new()
			if image.load(path) != OK or image.get_width() != SIZE or image.get_height() != SIZE:
				image = _generate_map(material_name, map_name)
				image.save_png(path)
			maps[material_name + "_" + map_name] = ImageTexture.create_from_image(image)
	return maps

static func _generate_map(material_name: String, map_name: String) -> Image:
	var image := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	var noise := FastNoiseLite.new()
	noise.seed = abs(material_name.hash())
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	noise.frequency = 0.018
	noise.fractal_octaves = 5
	noise.fractal_lacunarity = 2.0
	noise.fractal_gain = 0.52
	var fine := FastNoiseLite.new()
	fine.seed = noise.seed + 77
	fine.frequency = 0.11
	fine.fractal_octaves = 3
	for y in range(SIZE):
		for x in range(SIZE):
			var broad := noise.get_noise_2d(float(x), float(y))
			var detail := fine.get_noise_2d(float(x), float(y))
			var height := clampf(0.5 + broad * 0.28 + detail * 0.12, 0.0, 1.0)
			var color := _base_color(material_name, height, detail)
			match map_name:
				"albedo":
					image.set_pixel(x, y, color)
				"roughness":
					var rough := _roughness(material_name) + broad * 0.035 + detail * 0.025
					image.set_pixel(x, y, Color(clampf(rough, 0.0, 1.0), clampf(rough, 0.0, 1.0), clampf(rough, 0.0, 1.0), 1.0))
				"normal":
					var dx := fine.get_noise_2d(float(x + 1), float(y)) - fine.get_noise_2d(float(x - 1), float(y))
					var dy := fine.get_noise_2d(float(x), float(y + 1)) - fine.get_noise_2d(float(x), float(y - 1))
					var normal := Vector3(-dx * 2.4, -dy * 2.4, 1.0).normalized()
					image.set_pixel(x, y, Color(normal.x * 0.5 + 0.5, normal.y * 0.5 + 0.5, normal.z * 0.5 + 0.5, 1.0))
	return image

static func _base_color(kind: String, height: float, detail: float) -> Color:
	var value := 0.78 + detail * 0.16
	match kind:
		"grass":
			return Color(0.18, 0.24, 0.12).lerp(Color(0.39, 0.40, 0.22), height) * value
		"dirt":
			return Color(0.20, 0.13, 0.075).lerp(Color(0.43, 0.31, 0.19), height) * value
		"rock":
			return Color(0.22, 0.23, 0.22).lerp(Color(0.52, 0.49, 0.43), height) * value
		"concrete":
			return Color(0.24, 0.25, 0.24).lerp(Color(0.57, 0.56, 0.51), height) * value
		"burlap":
			return Color(0.22, 0.17, 0.10).lerp(Color(0.55, 0.43, 0.27), height) * value
		"corrugated_metal":
			return Color(0.10, 0.13, 0.14).lerp(Color(0.43, 0.46, 0.43), height) * value
		_:
			return Color(0.13, 0.14, 0.14).lerp(Color(0.31, 0.32, 0.30), height) * value

static func _roughness(kind: String) -> float:
	match kind:
		"grass": return 0.94
		"dirt": return 0.91
		"rock": return 0.88
		"concrete": return 0.92
		"burlap": return 0.98
		"corrugated_metal": return 0.68
		_: return 0.82
