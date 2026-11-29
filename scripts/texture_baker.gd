extends RefCounted
class_name TextureBaker

const SIZE := 1024
const CACHE_DIR := "user://terrain_texture_cache/"

static func get_or_bake() -> Dictionary:
	var root := DirAccess.open("user://")
	if root != null:
		root.make_dir_recursive("terrain_texture_cache")
	else:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(CACHE_DIR))
	var maps: Dictionary = {}
	for material_name in ["grass", "dirt", "rock", "asphalt", "concrete", "burlap", "corrugated_metal"]:
		var paths := {
			"albedo": CACHE_DIR + material_name + "_albedo.png",
			"normal": CACHE_DIR + material_name + "_normal.png",
			"roughness": CACHE_DIR + material_name + "_roughness.png"
		}
		var images: Dictionary = {}
		var needs_bake := false
		for map_name in paths:
			var image := Image.new()
			if image.load(paths[map_name]) != OK or image.get_width() != SIZE or image.get_height() != SIZE:
				needs_bake = true
				break
			images[map_name] = image
		if needs_bake:
			images = _generate_material_maps(material_name)
			for map_name in paths:
				(images[map_name] as Image).save_png(paths[map_name])
		for map_name in paths:
			maps[material_name + "_" + map_name] = ImageTexture.create_from_image(images[map_name])
	return maps

static func _generate_material_maps(material_name: String) -> Dictionary:
	var albedo := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	var normal_map := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	var roughness_map := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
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
	var rough_base := _roughness(material_name)
	for y in range(SIZE):
		for x in range(SIZE):
			var px := float(x)
			var py := float(y)
			var broad := noise.get_noise_2d(px, py)
			var detail := fine.get_noise_2d(px, py)
			var height := clampf(0.5 + broad * 0.28 + detail * 0.12, 0.0, 1.0)
			albedo.set_pixel(x, y, _base_color(material_name, height, detail))
			var rough := clampf(rough_base + broad * 0.035 + detail * 0.025, 0.0, 1.0)
			roughness_map.set_pixel(x, y, Color(rough, rough, rough, 1.0))
			var dx := fine.get_noise_2d(px + 1.0, py) - fine.get_noise_2d(px - 1.0, py)
			var dy := fine.get_noise_2d(px, py + 1.0) - fine.get_noise_2d(px, py - 1.0)
			var normal := Vector3(-dx * 2.4, -dy * 2.4, 1.0).normalized()
			normal_map.set_pixel(x, y, Color(normal.x * 0.5 + 0.5, normal.y * 0.5 + 0.5, normal.z * 0.5 + 0.5, 1.0))
	return {"albedo": albedo, "normal": normal_map, "roughness": roughness_map}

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
