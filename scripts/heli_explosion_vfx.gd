class_name HeliExplosionVFX
extends Node3D

# Compatibility-renderer-safe helicopter detonation. No custom shaders or 3D blob meshes.
static var _cache_ready: bool = false
static var _smoke_albedo: Array[Texture2D] = []
static var _smoke_normal: Array[Texture2D] = []
static var _fire_textures: Array[Texture2D] = []
static var _spark_texture: Texture2D
static var _glow_texture: Texture2D
static var _flare_texture: Texture2D
static var _ring_texture: Texture2D
static var _vapor_shell_tex: Texture2D
static var _ember_flake_tex: Texture2D
static var _vapor_material: StandardMaterial3D
static var _ember_flake_material: StandardMaterial3D
static var _smoke_materials: Array[StandardMaterial3D] = []
static var _fire_materials: Array[StandardMaterial3D] = []
static var _spark_material: StandardMaterial3D
static var _glow_material: StandardMaterial3D
static var _flare_material: StandardMaterial3D
static var _ring_material: StandardMaterial3D
static var _shard_material: StandardMaterial3D
static var _ember_material: StandardMaterial3D
static var _prewarm_ms: float = 0.0

var _elapsed: float = 0.0
var _scale_mult: float = 1.0
var _max_life: float = 3.9
var _light: OmniLight3D
var _active_camera: Camera3D
var _batches: Dictionary = {}
var _fire: Array[Dictionary] = []
var _smoke: Array[Dictionary] = []
var _sparks: Array[Dictionary] = []
var _embers: Array[Dictionary] = []
var _shards: Array[Dictionary] = []
var _trails: Array[Dictionary] = []
var _trail_accumulator: float = 0.0
var _thermal_embers: Array[Dictionary] = []
var _wind: Vector3 = Vector3.ZERO
var _lighting_mode: String = "DAY"
var _initial_velocity: Vector3 = Vector3.ZERO
var _camera_shake_timer: float = -1.0
var _camera_shake_amount: float = 0.0

static func prewarm() -> void:
	if _cache_ready:
		return
	var started: int = Time.get_ticks_usec()
	_build_texture_bank()
	_build_material_bank()
	_cache_ready = true
	_prewarm_ms = float(Time.get_ticks_usec() - started) / 1000.0
	print("[HeliExplosionVFX] texture/material prewarm: %.2f ms" % _prewarm_ms)

static func get_prewarm_time_ms() -> float:
	return _prewarm_ms

static func _noise_image(seed_value: int, noise_type: int, frequency: float, octaves: int, size: int) -> PackedByteArray:
	var noise := FastNoiseLite.new()
	noise.seed = seed_value
	noise.noise_type = noise_type
	noise.frequency = frequency
	noise.fractal_octaves = octaves
	noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	var image: Image = noise.get_image(size, size, false, false, true)
	return image.get_data()

static func _smooth(a: float, b: float, value: float) -> float:
	var t: float = clampf((value - a) / maxf(0.00001, b - a), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)

static func _build_texture_bank() -> void:
	for variant in range(4):
		var size: int = 128
		var seed_base: int = 17031 + variant * 7919
		var low: PackedByteArray = _noise_image(seed_base, FastNoiseLite.TYPE_SIMPLEX_SMOOTH, 0.022, 4, size)
		var cell: PackedByteArray = _noise_image(seed_base + 101, FastNoiseLite.TYPE_CELLULAR, 0.055, 1, size)
		var fine: PackedByteArray = _noise_image(seed_base + 211, FastNoiseLite.TYPE_SIMPLEX_SMOOTH, 0.085, 3, size)
		var heights := PackedFloat32Array()
		heights.resize(size * size)
		var rgba := PackedByteArray()
		rgba.resize(size * size * 4)
		for y in range(size):
			for x in range(size):
				var idx: int = y * size + x
				var nx: float = (float(x) / float(size - 1)) * 2.0 - 1.0
				var ny: float = (float(y) / float(size - 1)) * 2.0 - 1.0
				var r: float = sqrt(nx * nx + ny * ny)
				var lo: float = float(low[idx]) / 255.0
				var billow: float = 1.0 - float(cell[idx]) / 255.0
				var wispy: float = float(fine[idx]) / 255.0
				var warped_r: float = r + (lo - 0.5) * 0.48
				var edge: float = 1.0 - _smooth(0.22, 0.90, warped_r)
				var h: float = clampf(edge * (0.45 + 0.55 * billow) * (0.72 + 0.38 * wispy), 0.0, 1.0)
				var alpha: float = clampf(_smooth(0.06, 0.42, h) * (1.0 - _smooth(0.72, 0.94, r)), 0.0, 1.0)
				if r >= 0.92 or x < 3 or y < 3 or x >= size - 3 or y >= size - 3:
					alpha = 0.0
				heights[idx] = h
				var lum: float = lerpf(0.55, 1.0, h)
				rgba[idx * 4] = int(clampf(lum * 255.0, 0.0, 255.0))
				rgba[idx * 4 + 1] = int(clampf(lum * 255.0, 0.0, 255.0))
				rgba[idx * 4 + 2] = int(clampf(lum * 255.0, 0.0, 255.0))
				rgba[idx * 4 + 3] = int(alpha * 255.0)
		var albedo_image: Image = Image.create_from_data(size, size, false, Image.FORMAT_RGBA8, rgba)
		var normal_bytes := PackedByteArray()
		normal_bytes.resize(size * size * 3)
		for y in range(size):
			for x in range(size):
				var idx: int = y * size + x
				var nx: float = (float(x) / float(size - 1)) * 2.0 - 1.0
				var ny: float = (float(y) / float(size - 1)) * 2.0 - 1.0
				var r2: float = nx * nx + ny * ny
				var dome_z: float = sqrt(maxf(1.0 - r2, 0.05))
				var left: float = heights[y * size + maxi(0, x - 1)]
				var right: float = heights[y * size + mini(size - 1, x + 1)]
				var up: float = heights[maxi(0, y - 1) * size + x]
				var down: float = heights[mini(size - 1, y + 1) * size + x]
				var normal := Vector3(nx * 0.65 - (right - left) * 2.8, -ny * 0.65 - (down - up) * 2.8, dome_z).normalized()
				normal_bytes[idx * 3] = int((normal.x * 0.5 + 0.5) * 255.0)
				normal_bytes[idx * 3 + 1] = int((normal.y * 0.5 + 0.5) * 255.0)
				normal_bytes[idx * 3 + 2] = int((normal.z * 0.5 + 0.5) * 255.0)
		var normal_image: Image = Image.create_from_data(size, size, false, Image.FORMAT_RGB8, normal_bytes)
		_smoke_albedo.append(ImageTexture.create_from_image(albedo_image))
		_smoke_normal.append(ImageTexture.create_from_image(normal_image))

	for fire_variant in range(2):
		var size: int = 128
		var cell: PackedByteArray = _noise_image(9127 + fire_variant * 1709, FastNoiseLite.TYPE_CELLULAR, 0.052, 1, size)
		var warp: PackedByteArray = _noise_image(18239 + fire_variant * 2017, FastNoiseLite.TYPE_SIMPLEX_SMOOTH, 0.075, 4, size)
		var data := PackedByteArray()
		data.resize(size * size * 4)
		for y in range(size):
			for x in range(size):
				var idx: int = y * size + x
				var nx: float = (float(x) / float(size - 1)) * 2.0 - 1.0
				var ny: float = (float(y) / float(size - 1)) * 2.0 - 1.0
				var r: float = sqrt(nx * nx + ny * ny)
				var c: float = 1.0 - float(cell[idx]) / 255.0
				var w: float = float(warp[idx]) / 255.0
				var tendril: float = clampf((c * 0.68 + w * 0.52) * (1.0 - _smooth(0.45, 0.98, r)), 0.0, 1.0)
				var center: float = 1.0 - _smooth(0.05, 0.82, r)
				var alpha: float = clampf(maxf(center * 0.95, tendril * 0.9), 0.0, 1.0)
				if r >= 0.90 or x < 3 or y < 3 or x >= size - 3 or y >= size - 3:
					alpha = 0.0
				data[idx * 4] = int(255.0 * clampf(1.0, 0.0, 1.0))
				data[idx * 4 + 1] = int(255.0 * clampf(0.58 + center * 0.42, 0.0, 1.0))
				data[idx * 4 + 2] = int(255.0 * clampf(0.12 + tendril * 0.24, 0.0, 1.0))
				data[idx * 4 + 3] = int(alpha * 255.0)
		_fire_textures.append(ImageTexture.create_from_image(Image.create_from_data(size, size, false, Image.FORMAT_RGBA8, data)))

	_spark_texture = _make_streak_texture()
	_glow_texture = _make_glow_texture()
	_flare_texture = _make_flare_texture()
	_ring_texture = _make_ring_texture()
	_vapor_shell_tex = _make_vapor_shell_texture()
	_ember_flake_tex = _make_ember_flake_texture()

static func _make_streak_texture() -> Texture2D:
	var w: int = 64
	var h: int = 128
	var bytes := PackedByteArray()
	bytes.resize(w * h * 4)
	for y in range(h):
		for x in range(w):
			var u: float = float(x) / float(w - 1)
			var v: float = float(y) / float(h - 1)
			var width: float = 0.5 * (0.06 + 0.94 * pow(maxf(0.0, 1.0 - v), 0.72))
			var dx: float = absf(u - 0.5) / maxf(0.001, width)
			var along: float = _smooth(0.0, 0.10, v) * (1.0 - _smooth(0.80, 1.0, v))
			var alpha: float = exp(-dx * dx * 5.0) * along
			if x < 3 or y < 3 or x >= w - 3 or y >= h - 3:
				alpha = 0.0
			var idx: int = (y * w + x) * 4
			bytes[idx] = 255
			bytes[idx + 1] = 238
			bytes[idx + 2] = 190
			bytes[idx + 3] = int(clampf(alpha, 0.0, 1.0) * 255.0)
	return ImageTexture.create_from_image(Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, bytes))

static func _make_glow_texture() -> Texture2D:
	var size: int = 128
	var bytes := PackedByteArray()
	bytes.resize(size * size * 4)
	for y in range(size):
		for x in range(size):
			var nx: float = (float(x) / 127.0) * 2.0 - 1.0
			var ny: float = (float(y) / 127.0) * 2.0 - 1.0
			var r: float = sqrt(nx * nx + ny * ny)
			var fall: float = maxf(0.0, 1.0 - r)
			var alpha: float = pow(fall, 3.2) * 0.85 + pow(fall, 9.0)
			if r >= 0.94 or x < 3 or y < 3 or x >= 125 or y >= 125:
				alpha = 0.0
			var idx: int = (y * size + x) * 4
			bytes[idx] = 255
			bytes[idx + 1] = 220
			bytes[idx + 2] = 170
			bytes[idx + 3] = int(clampf(alpha, 0.0, 1.0) * 255.0)
	return ImageTexture.create_from_image(Image.create_from_data(size, size, false, Image.FORMAT_RGBA8, bytes))

static func _make_flare_texture() -> Texture2D:
	var w: int = 128
	var h: int = 64
	var bytes := PackedByteArray()
	bytes.resize(w * h * 4)
	for y in range(h):
		for x in range(w):
			var nx: float = (float(x) / 127.0) * 2.0 - 1.0
			var ny: float = (float(y) / 63.0) * 2.0 - 1.0
			var alpha: float = exp(-nx * nx * 7.0) * exp(-ny * ny * 30.0)
			if x < 3 or y < 3 or x >= 125 or y >= 61:
				alpha = 0.0
			var idx: int = (y * w + x) * 4
			bytes[idx] = 255
			bytes[idx + 1] = 194
			bytes[idx + 2] = 120
			bytes[idx + 3] = int(clampf(alpha, 0.0, 1.0) * 255.0)
	return ImageTexture.create_from_image(Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, bytes))

static func _make_ring_texture() -> Texture2D:
	var size: int = 128
	var noise := FastNoiseLite.new()
	noise.seed = 45671
	noise.frequency = 0.09
	var bytes := PackedByteArray()
	bytes.resize(size * size * 4)
	for y in range(size):
		for x in range(size):
			var nx: float = (float(x) / 127.0) * 2.0 - 1.0
			var ny: float = (float(y) / 127.0) * 2.0 - 1.0
			var r: float = sqrt(nx * nx + ny * ny)
			var n: float = noise.get_noise_2d(float(x), float(y)) * 0.06
			var d: float = absf(r - (0.76 + n))
			var alpha: float = exp(-d * d / 0.0028) * (1.0 - _smooth(0.86, 0.94, r))
			if r >= 0.94 or x < 3 or y < 3 or x >= 125 or y >= 125:
				alpha = 0.0
			var idx: int = (y * size + x) * 4
			bytes[idx] = 220
			bytes[idx + 1] = 190
			bytes[idx + 2] = 150
			bytes[idx + 3] = int(clampf(alpha, 0.0, 1.0) * 255.0)
	return ImageTexture.create_from_image(Image.create_from_data(size, size, false, Image.FORMAT_RGBA8, bytes))

static func _make_vapor_shell_texture() -> Texture2D:
	var size: int = 128
	var noise := FastNoiseLite.new()
	noise.seed = 72831
	noise.frequency = 0.075
	noise.fractal_octaves = 4
	noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	var bytes := PackedByteArray()
	bytes.resize(size * size * 4)
	for y in range(size):
		for x in range(size):
			var nx: float = float(x) / 127.0 * 2.0 - 1.0
			var ny: float = float(y) / 127.0 * 2.0 - 1.0
			var r: float = sqrt(nx * nx + ny * ny)
			var n: float = noise.get_noise_2d(float(x), float(y))
			var ring: float = exp(-pow((r - (0.58 + n * 0.075)) / 0.13, 2.0))
			var alpha: float = clampf(ring * (0.20 + 0.30 * (n * 0.5 + 0.5)), 0.0, 0.5)
			if r >= 0.92 or x < 3 or y < 3 or x >= 125 or y >= 125:
				alpha = 0.0
			var idx: int = (y * size + x) * 4
			bytes[idx] = 225
			bytes[idx + 1] = 239
			bytes[idx + 2] = 255
			bytes[idx + 3] = int(alpha * 255.0)
	return ImageTexture.create_from_image(Image.create_from_data(size, size, false, Image.FORMAT_RGBA8, bytes))

static func _make_ember_flake_texture() -> Texture2D:
	var size: int = 64
	var noise := FastNoiseLite.new()
	noise.seed = 44891
	noise.frequency = 0.12
	var bytes := PackedByteArray()
	bytes.resize(size * size * 4)
	for y in range(size):
		for x in range(size):
			var nx: float = float(x) / 63.0 * 2.0 - 1.0
			var ny: float = float(y) / 63.0 * 2.0 - 1.0
			var r: float = sqrt(nx * nx + ny * ny)
			var n: float = noise.get_noise_2d(float(x), float(y))
			var jagged: float = r + n * 0.20
			var core: float = 1.0 - _smooth(0.22, 0.78, jagged)
			var aura: float = 1.0 - _smooth(0.42, 1.0, r)
			var alpha: float = clampf(maxf(core, aura * 0.34), 0.0, 1.0)
			if r >= 0.92 or x < 3 or y < 3 or x >= 61 or y >= 61:
				alpha = 0.0
			var idx: int = (y * size + x) * 4
			bytes[idx] = 255
			bytes[idx + 1] = int(lerpf(90.0, 205.0, aura))
			bytes[idx + 2] = int(lerpf(18.0, 62.0, aura))
			bytes[idx + 3] = int(alpha * 255.0)
	return ImageTexture.create_from_image(Image.create_from_data(size, size, false, Image.FORMAT_RGBA8, bytes))

static func _make_additive(texture: Texture2D, tint: Color, emission: float = 1.0) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.vertex_color_use_as_albedo = true
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_DISABLED
	mat.albedo_texture = texture
	mat.albedo_color = tint
	mat.emission_enabled = true
	mat.emission = tint
	mat.emission_energy_multiplier = emission
	return mat

static func _build_material_bank() -> void:
	for i in range(4):
		var smoke := StandardMaterial3D.new()
		smoke.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		smoke.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		smoke.cull_mode = BaseMaterial3D.CULL_DISABLED
		smoke.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
		smoke.roughness = 1.0
		smoke.metallic = 0.0
		smoke.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
		smoke.vertex_color_use_as_albedo = true
		smoke.billboard_mode = BaseMaterial3D.BILLBOARD_DISABLED
		smoke.albedo_texture = _smoke_albedo[i]
		smoke.normal_enabled = true
		smoke.normal_texture = _smoke_normal[i]
		smoke.normal_scale = 1.35
		smoke.backlight_enabled = true
		smoke.backlight = Color(0.85, 0.32, 0.06)
		_smoke_materials.append(smoke)
	for i in range(2):
		_fire_materials.append(_make_additive(_fire_textures[i], Color.WHITE, 3.2))
	_spark_material = _make_additive(_spark_texture, Color.WHITE, 4.0)
	_glow_material = _make_additive(_glow_texture, Color.WHITE, 1.0)
	_flare_material = _make_additive(_flare_texture, Color.WHITE, 1.0)
	_ring_material = _make_additive(_ring_texture, Color.WHITE, 0.65)
	_vapor_material = _make_additive(_vapor_shell_tex, Color(0.92, 0.95, 1.0), 0.35)
	_vapor_material.blend_mode = BaseMaterial3D.BLEND_MODE_MIX
	_ember_flake_material = _make_additive(_ember_flake_tex, Color.WHITE, 2.8)
	_shard_material = StandardMaterial3D.new()
	_shard_material.albedo_color = Color(0.055, 0.05, 0.05)
	_shard_material.roughness = 0.8
	_shard_material.metallic = 0.35
	_shard_material.vertex_color_use_as_albedo = true
	_ember_material = StandardMaterial3D.new()
	_ember_material.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	_ember_material.albedo_color = Color(0.42, 0.10, 0.018)
	_ember_material.emission_enabled = true
	_ember_material.emission = Color(1.0, 0.22, 0.025)
	_ember_material.emission_energy_multiplier = 2.4
	_ember_material.roughness = 0.82
	_ember_material.vertex_color_use_as_albedo = true

static func _quad_mesh() -> QuadMesh:
	var mesh := QuadMesh.new()
	mesh.size = Vector2.ONE
	return mesh

static func _make_batch(parent: Node3D, mesh: Mesh, material: Material, count: int, batch_name: String) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = count
	var instance := MultiMeshInstance3D.new()
	instance.name = batch_name
	instance.multimesh = mm
	instance.material_override = material
	instance.extra_cull_margin = 40.0
	instance.custom_aabb = AABB(Vector3(-60.0, -60.0, -60.0), Vector3(120.0, 120.0, 120.0))
	parent.add_child(instance)
	return instance

static func spawn(parent: Node, world_pos: Vector3, scale_mult: float = 1.0, is_midair: bool = true, initial_velocity: Vector3 = Vector3.ZERO) -> HeliExplosionVFX:
	if not is_instance_valid(parent) or not (parent is Node3D):
		return null
	prewarm()
	var effect := HeliExplosionVFX.new()
	effect.name = "HelicopterVolumetricDetonation"
	effect._scale_mult = clampf(scale_mult, 0.45, 1.6)
	effect._max_life = 5.4 if is_midair else 5.0
	effect._initial_velocity = initial_velocity * 0.45
	effect._wind = Vector3(randf_range(-2.2, 2.2), 0.0, randf_range(-2.2, 2.2))
	var day_manager: Node = parent.get_tree().get_first_node_in_group("day_night_manager")
	if is_instance_valid(day_manager) and day_manager.has_method("get_phase_name"):
		effect._lighting_mode = str(day_manager.call("get_phase_name"))
	var camera: Camera3D = parent.get_viewport().get_camera_3d()
	if is_instance_valid(camera):
		var distance: float = camera.global_position.distance_to(world_pos)
		effect._camera_shake_timer = clampf(distance / 343.0, 0.04, 0.45)
		effect._camera_shake_amount = clampf(0.18 * (1.0 - distance / 240.0), 0.012, 0.18)
	(parent as Node3D).add_child(effect)
	effect.global_position = world_pos
	effect.add_to_group("transient_vfx")
	effect._build_layers()
	return effect

func _add_batch(key: String, mesh: Mesh, material: Material, count: int) -> MultiMeshInstance3D:
	var batch := _make_batch(self, mesh, material, count, key)
	_batches[key] = batch
	return batch

func _build_layers() -> void:
	_light = OmniLight3D.new()
	_light.name = "DetonationInternalOmniLight"
	_light.light_color = Color(1.0, 0.48, 0.14)
	_light.omni_range = 48.0 * _scale_mult
	_light.light_energy = 26.0
	_light.shadow_enabled = false
	add_child(_light)

	_add_batch("core_flash", _quad_mesh(), _glow_material, 1)
	_add_batch("halo", _quad_mesh(), _glow_material, 1)
	_add_batch("flare", _quad_mesh(), _flare_material, 1)
	_add_batch("shockwave", _quad_mesh(), _ring_material, 1)
	_add_batch("shockwave_secondary", _quad_mesh(), _ring_material, 1)
	_add_batch("vapor_shell", _quad_mesh(), _vapor_material, 1)
	_add_batch("thermal_embers", _quad_mesh(), _ember_flake_material, 56)
	_add_batch("fire_a", _quad_mesh(), _fire_materials[0], 12)
	_add_batch("fire_b", _quad_mesh(), _fire_materials[1], 12)
	for i in range(4):
		_add_batch("smoke_%d" % i, _quad_mesh(), _smoke_materials[i], 16)
	_add_batch("sparks", _quad_mesh(), _spark_material, 46)
	_add_batch("trail_smoke", _quad_mesh(), _smoke_materials[0], 96)
	var ember_mesh := BoxMesh.new()
	ember_mesh.size = Vector3(0.62, 0.18, 0.30)
	var shrapnel_mesh := BoxMesh.new()
	shrapnel_mesh.size = Vector3(0.70, 0.13, 0.36)
	_add_batch("embers", ember_mesh, _ember_material, 8)
	_add_batch("shrapnel", shrapnel_mesh, _shard_material, 30)
	_build_particles()

func _build_particles() -> void:
	for i in range(24):
		var delay: float = randf_range(0.22, 0.35) if i >= 18 else 0.0
		var dir := Vector3(randf_range(-1.0, 1.0), randf_range(-0.85, 0.95), randf_range(-1.0, 1.0)).normalized()
		_fire.append({"pos": dir * randf_range(0.3, 2.2) * _scale_mult, "vel": dir * randf_range(6.0, 18.0), "life": -delay, "max": randf_range(0.68, 1.05), "roll": randf_range(-2.0, 2.0), "variant": i % 2, "size": randf_range(1.8, 5.8) * _scale_mult})
	for i in range(48):
		var inner: bool = i < 24
		var dir := Vector3(randf_range(-1.0, 1.0), randf_range(-0.65, 0.8), randf_range(-1.0, 1.0)).normalized()
		var jet: Vector3 = Vector3(randf_range(-1.0, 1.0), randf_range(-0.25, 0.7), randf_range(-1.0, 1.0)).normalized()
		if not inner:
			dir = (dir * 0.35 + jet * 0.85).normalized()
		var base: float = randf_range(2.2, 4.2) if inner else randf_range(1.4, 3.4)
		_smoke.append({"pos": dir * randf_range(0.4, 2.0 if inner else 4.2) * _scale_mult, "vel": dir * randf_range(10.0, 21.0) if inner else dir * randf_range(16.0, 32.0), "life": 0.0, "max": randf_range(2.6, 3.9) if inner else randf_range(1.8, 3.0), "size": base * _scale_mult, "roll": randf_range(-PI, PI), "spin": randf_range(-0.45, 0.45), "alpha": randf_range(0.82, 0.94), "variant": i % 4, "inner": inner, "heat": randf_range(0.0, 0.45)})
	for i in range(56):
		var ember_dir := Vector3(randf_range(-1.0, 1.0), randf_range(0.1, 1.0), randf_range(-1.0, 1.0)).normalized()
		_thermal_embers.append({"pos": ember_dir * randf_range(1.0, 4.5), "vel": Vector3(randf_range(-1.0, 1.0), randf_range(1.2, 3.4), randf_range(-1.0, 1.0)), "life": 0.0, "max": randf_range(2.5, 4.5), "phase": randf_range(0.0, TAU), "freq": randf_range(4.0, 10.0), "size": randf_range(0.08, 0.22) * _scale_mult})
	for i in range(16):
		var haze_dir := Vector3(randf_range(-1.0, 1.0), randf_range(-0.25, 0.65), randf_range(-1.0, 1.0)).normalized()
		_smoke.append({"pos": haze_dir * randf_range(4.5, 9.0) * _scale_mult, "vel": haze_dir * randf_range(1.0, 3.2), "life": 0.0, "max": randf_range(3.4, 5.2), "size": randf_range(3.8, 5.8) * _scale_mult, "roll": randf_range(-PI, PI), "spin": randf_range(-0.16, 0.16), "alpha": randf_range(0.35, 0.52), "variant": i % 4, "inner": false, "heat": 0.0, "haze": true})
	for i in range(46):
		var dir := Vector3(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)).normalized()
		var spark_delay: float = randf_range(0.20, 0.30) if i >= 38 else 0.0
		_sparks.append({"pos": Vector3.ZERO, "vel": dir * randf_range(22.0, 68.0), "life": -spark_delay, "max": randf_range(0.38, 1.25), "variant": i, "size": randf_range(0.7, 1.3)})
	for i in range(8):
		var dir := Vector3(randf_range(-1.0, 1.0), randf_range(-0.6, 1.0), randf_range(-1.0, 1.0)).normalized()
		_embers.append({"pos": dir * randf_range(0.6, 1.8) * _scale_mult, "vel": dir * randf_range(18.0, 38.0), "life": 0.0, "max": 1.85, "spin": Vector3(randf_range(-12.0, 12.0), randf_range(-12.0, 12.0), randf_range(-12.0, 12.0)), "size": randf_range(0.16, 0.32) * _scale_mult, "trail_clock": 0.0})
	for i in range(30):
		var dir := Vector3(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)).normalized()
		_shards.append({"pos": Vector3.ZERO, "vel": dir * randf_range(20.0, 56.0), "life": 0.0, "max": randf_range(1.5, 2.6), "spin": Vector3(randf_range(-22.0, 22.0), randf_range(-22.0, 22.0), randf_range(-22.0, 22.0)), "size": randf_range(0.16, 0.52) * _scale_mult, "rot": Vector3(randf_range(-PI, PI), randf_range(-PI, PI), randf_range(-PI, PI))})
	for i in range(96):
		_trails.append({"pos": Vector3.ZERO, "life": 99.0, "max": 0.85, "size": 0.45, "roll": randf_range(-PI, PI), "variant": 0})

func _camera_facing_basis(position_world: Vector3, roll: float = 0.0) -> Basis:
	var cam: Camera3D = _active_camera
	if not is_instance_valid(cam):
		return Basis.IDENTITY
	var to_camera: Vector3 = (cam.global_position - position_world).normalized()
	var right: Vector3 = cam.global_transform.basis.x.normalized()
	var up: Vector3 = cam.global_transform.basis.y.normalized()
	if absf(right.dot(to_camera)) > 0.98:
		right = to_camera.cross(Vector3.UP).normalized()
		up = to_camera.cross(right).normalized()
	var base := Basis(right, up, to_camera)
	return base * Basis(Vector3(0.0, 0.0, 1.0), roll)

func _xform(pos: Vector3, basis: Basis, scale: Vector3) -> Transform3D:
	return Transform3D(basis.scaled(scale), pos)

func _write_single(key: String, pos: Vector3, size: Vector2, color: Color, roll: float = 0.0) -> void:
	var batch: MultiMeshInstance3D = _batches[key]
	var mm: MultiMesh = batch.multimesh
	var active: bool = color.a > 0.001
	var world_pos: Vector3 = global_position + pos
	var basis: Basis = _camera_facing_basis(world_pos, roll)
	var transform: Transform3D = _xform(pos, basis, Vector3(size.x, size.y, 1.0))
	mm.set_instance_transform(0, transform if active else Transform3D(Basis.IDENTITY.scaled(Vector3.ZERO), Vector3.ZERO))
	mm.set_instance_color(0, color if active else Color(0.0, 0.0, 0.0, 0.0))

func _write_array_batch(key: String, items: Array[Dictionary], camera_pos: Vector3) -> void:
	var batch: MultiMeshInstance3D = _batches[key]
	var mm: MultiMesh = batch.multimesh
	var sorted: Array[int] = []
	for i in range(items.size()):
		if float(items[i].get("life", 0.0)) >= 0.0 and float(items[i].get("life", 0.0)) < float(items[i].get("max", 999.0)):
			sorted.append(i)
	sorted.sort_custom(func(a: int, b: int) -> bool:
		var pa: Vector3 = global_position + items[a]["pos"]
		var pb: Vector3 = global_position + items[b]["pos"]
		return pa.distance_squared_to(camera_pos) > pb.distance_squared_to(camera_pos)
	)
	for slot in range(mm.instance_count):
		if slot < sorted.size():
			var item: Dictionary = items[sorted[slot]]
			var life: float = float(item["life"])
			var t: float = clampf(life / float(item["max"]), 0.0, 1.0)
			var pos: Vector3 = item["pos"]
			var world_pos: Vector3 = global_position + pos
			var size: float = float(item.get("size", 1.0))
			var roll: float = float(item.get("roll", 0.0))
			var basis: Basis = _camera_facing_basis(world_pos, roll)
			var width: float = size
			var height: float = size
			var color: Color = Color.WHITE
			if key.begins_with("smoke_"):
				var fade_in: float = _smooth(0.0, 0.10, life)
				var fade_out: float = 1.0 - _smooth(0.45, 1.0, t)
				var heat: float = 1.0 - clampf(life / maxf(0.01, float(item["heat"])), 0.0, 1.0)
				var haze_factor: float = 0.82 if bool(item.get("haze", false)) else 1.0
				var night_tint: float = 0.72 if _lighting_mode == "NIGHT" else 1.0
				var smoke_tint: Color = Color(0.19, 0.145, 0.105) if _lighting_mode == "DUSK" else Color(0.16, 0.14, 0.12)
				color = Color(smoke_tint.r * night_tint, smoke_tint.g * night_tint, smoke_tint.b * night_tint, float(item["alpha"]) * fade_in * fade_out * haze_factor)
				width = size * lerpf(1.0, 1.45, t)
				height = width
			elif key == "fire_a" or key == "fire_b":
				var fade: float = 1.0 - _smooth(0.72, 1.0, t)
				var ramp: Color
				if t < 0.15:
					ramp = Color(3.6, 2.7, 1.2).lerp(Color(2.8, 1.05, 0.16), t / 0.15)
				elif t < 0.45:
					ramp = Color(2.8, 1.05, 0.16).lerp(Color(1.5, 0.24, 0.03), (t - 0.15) / 0.30)
				else:
					ramp = Color(1.5, 0.24, 0.03)
				color = Color(ramp.r * fade, ramp.g * fade, ramp.b * fade, fade)
				width = size * (0.35 + 0.65 * t)
				height = width * 0.85
			elif key == "sparks":
				var fade: float = 1.0 - t
				var velocity: Vector3 = item["vel"]
				var vdir: Vector3 = velocity.normalized()
				var to_cam: Vector3 = (camera_pos - world_pos).normalized()
				var right: Vector3 = vdir.cross(to_cam)
				if right.length_squared() < 0.0001:
					right = vdir.cross(Vector3.UP if absf(vdir.y) < 0.9 else Vector3.RIGHT)
				right = right.normalized()
				var face_n: Vector3 = right.cross(vdir).normalized()
				var length: float = clampf(velocity.length() * 0.14, 0.9, 7.2) * _scale_mult
				width = lerpf(0.55, 0.16, t) * _scale_mult
				basis = Basis(right * width, vdir * length, face_n)
				pos -= vdir * length * 0.35
				color = Color(lerpf(4.2, 1.6, t) * fade, lerpf(3.2, 0.24, t) * fade, lerpf(1.6, 0.035, t) * fade, fade)
			elif key == "thermal_embers":
				var flicker: float = 0.45 + 0.55 * sin(life * float(item["freq"]) + float(item["phase"]))
				var cool: float = clampf(t, 0.0, 1.0)
				color = Color(lerpf(2.8, 0.45, cool) * flicker, lerpf(1.05, 0.08, cool) * flicker, lerpf(0.18, 0.015, cool) * flicker, (1.0 - t) * flicker)
				width = size
				height = size * 1.35
			elif key == "trail_smoke":
				var fade: float = 1.0 - _smooth(0.0, 1.0, t)
				color = Color(0.16 * fade, 0.14 * fade, 0.13 * fade, 0.58 * fade)
				width = lerpf(0.45, 1.9, t) * _scale_mult
				height = width
			var tr: Transform3D = _xform(pos, basis, Vector3(width, height, 1.0))
			mm.set_instance_transform(slot, tr)
			mm.set_instance_color(slot, color)
		else:
			mm.set_instance_transform(slot, Transform3D(Basis.IDENTITY.scaled(Vector3.ZERO), Vector3.ZERO))
			mm.set_instance_color(slot, Color(0.0, 0.0, 0.0, 0.0))

func _update_particles(delta: float) -> void:
	for item in _fire:
		if float(item["life"]) < 0.0:
			item["life"] = float(item["life"]) + delta
			continue
		item["life"] = float(item["life"]) + delta
		var vel: Vector3 = item["vel"]
		vel *= exp(-4.8 * delta)
		item["vel"] = vel
		var p: Vector3 = item["pos"]
		item["pos"] = p + vel * delta
	for item in _smoke:
		item["life"] = float(item["life"]) + delta
		var vel: Vector3 = item["vel"]
		vel *= exp(-5.2 * delta) if bool(item["inner"]) else exp(-4.4 * delta)
		item["vel"] = vel
		var smoke_pos: Vector3 = item["pos"]
		var vortex: Vector3 = Vector3(-smoke_pos.z, 0.0, smoke_pos.x).normalized() * (0.12 if smoke_pos.length() > 4.0 else 0.045)
		item["pos"] = smoke_pos + (vel + Vector3.UP * 0.78 + _wind * 0.22 + vortex + _initial_velocity * maxf(0.0, 1.0 - float(item["life"]) / 0.25)) * delta
		item["roll"] = float(item["roll"]) + float(item["spin"]) * delta
	for item in _sparks:
		if float(item["life"]) < 0.0:
			item["life"] = float(item["life"]) + delta
			continue
		item["life"] = float(item["life"]) + delta
		var vel: Vector3 = item["vel"]
		vel *= exp(-1.55 * delta)
		vel.y -= 14.5 * delta
		item["vel"] = vel
		var particle_pos: Vector3 = item["pos"]
		item["pos"] = particle_pos + vel * delta
	for item in _embers:
		item["life"] = float(item["life"]) + delta
		var vel: Vector3 = item["vel"]
		vel *= exp(-0.9 * delta)
		vel.y -= 15.5 * delta
		item["vel"] = vel
		var updated_pos: Vector3 = item["pos"]
		item["pos"] = updated_pos + vel * delta
		item["trail_clock"] = float(item["trail_clock"]) + delta
		if float(item["trail_clock"]) >= 0.045 and float(item["life"]) < 1.1:
			item["trail_clock"] = 0.0
			_spawn_trail(item["pos"])
	for item in _shards:
		item["life"] = float(item["life"]) + delta
		var vel: Vector3 = item["vel"]
		vel.y -= 18.0 * delta
		item["vel"] = vel
		var updated_pos: Vector3 = item["pos"]
		item["pos"] = updated_pos + vel * delta
		var rot: Vector3 = item["rot"]
		var spin: Vector3 = item["spin"]
		rot += spin * delta
		item["rot"] = rot
	for item in _trails:
		if float(item["life"]) < float(item["max"]):
			item["life"] = float(item["life"]) + delta
	for item in _thermal_embers:
		item["life"] = float(item["life"]) + delta
		var ember_pos: Vector3 = item["pos"]
		var phase: float = float(item["life"]) * float(item["freq"]) + float(item["phase"])
		var turbulence := Vector3(cos(phase) * 0.65, 0.0, sin(phase * 0.73) * 0.65)
		item["pos"] = ember_pos + (item["vel"] + turbulence + _wind * 0.35) * delta

func _spawn_trail(position_local: Vector3) -> void:
	for item in _trails:
		if float(item["life"]) >= float(item["max"]):
			item["pos"] = position_local
			item["life"] = 0.0
			item["max"] = 0.85
			item["size"] = 0.45
			return

func _update_batches() -> void:
	_active_camera = get_viewport().get_camera_3d() if is_inside_tree() else null
	var camera_pos: Vector3 = _active_camera.global_position if is_instance_valid(_active_camera) else global_position + Vector3(0.0, 0.0, 40.0)
	var core_t: float = clampf(_elapsed / 0.22, 0.0, 1.0)
	var core_fade: float = 1.0 - core_t
	_write_single("core_flash", Vector3.ZERO, Vector2.ONE * lerpf(2.5, 11.5, core_t) * _scale_mult, Color(3.4 * core_fade, 2.3 * core_fade, 1.2 * core_fade, core_fade), 0.0)
	var halo_t: float = clampf(_elapsed / 0.38, 0.0, 1.0)
	var halo_fade: float = 1.0 - halo_t
	_write_single("halo", Vector3.ZERO, Vector2.ONE * lerpf(6.0, 22.0, halo_t) * _scale_mult, Color(0.58 * halo_fade, 0.27 * halo_fade, 0.09 * halo_fade, halo_fade))
	var flare_t: float = clampf(_elapsed / 0.20, 0.0, 1.0)
	var flare_fade: float = 1.0 - flare_t
	_write_single("flare", Vector3.ZERO, Vector2(24.0, 3.5) * _scale_mult, Color(0.81 * flare_fade, 0.324 * flare_fade, 0.112 * flare_fade, flare_fade))
	var ring_t: float = clampf(_elapsed / 0.32, 0.0, 1.0)
	var ring_ease: float = 1.0 - pow(1.0 - ring_t, 3.0)
	var ring_fade: float = 0.48 * (1.0 - ring_t)
	_write_single("shockwave", Vector3.ZERO, Vector2.ONE * lerpf(2.0, 24.0, ring_ease) * _scale_mult, Color(0.16 * ring_fade, 0.14 * ring_fade, 0.11 * ring_fade, ring_fade))
	_write_array_batch("fire_a", _filter_variant(_fire, 0), camera_pos)
	_write_array_batch("fire_b", _filter_variant(_fire, 1), camera_pos)
	for i in range(4):
		_write_array_batch("smoke_%d" % i, _filter_variant(_smoke, i), camera_pos)
	_write_array_batch("sparks", _sparks, camera_pos)
	_write_array_batch("trail_smoke", _trails, camera_pos)
	_write_single("shockwave_secondary", Vector3(0.0, 0.28, 0.0), Vector2.ONE * lerpf(2.0, 28.0, clampf((_elapsed - 0.07) / 0.35, 0.0, 1.0)) * _scale_mult, Color(0.06, 0.07, 0.08, 0.30 * (1.0 - clampf((_elapsed - 0.07) / 0.35, 0.0, 1.0))) if _elapsed >= 0.07 else Color(0.0, 0.0, 0.0, 0.0), 0.12)
	var vapor_t: float = clampf(_elapsed / 0.17, 0.0, 1.0)
	var vapor_alpha: float = 0.42 * (1.0 - vapor_t) if _elapsed < 0.17 else 0.0
	_write_single("vapor_shell", Vector3.ZERO, Vector2.ONE * lerpf(3.5, 17.5, 1.0 - pow(1.0 - vapor_t, 3.0)) * _scale_mult, Color(0.92, 0.95, 1.0, vapor_alpha))
	_write_array_batch("thermal_embers", _thermal_embers, camera_pos)
	_write_mesh_batch("embers", _embers, 8)
	_write_mesh_batch("shrapnel", _shards, 30)
	if is_instance_valid(_light):
		var decay: float = 1.0 - clampf(_elapsed / 0.72, 0.0, 1.0)
		var pulse: float = maxf(exp(-pow((_elapsed - 0.24) / 0.045, 2.0)), maxf(exp(-pow((_elapsed - 0.40) / 0.05, 2.0)), exp(-pow((_elapsed - 0.57) / 0.05, 2.0))))
		var night_mult: float = 1.35 if _lighting_mode == "NIGHT" else 1.0
		_light.light_energy = 26.0 * night_mult * decay * (1.0 + 0.32 * pulse)

func _filter_variant(source: Array[Dictionary], variant: int) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for item in source:
		if int(item.get("variant", 0)) == variant:
			result.append(item)
	return result

func _write_mesh_batch(key: String, items: Array[Dictionary], count: int) -> void:
	var batch: MultiMeshInstance3D = _batches[key]
	var mm: MultiMesh = batch.multimesh
	for i in range(count):
		if i < items.size():
			var item: Dictionary = items[i]
			var t: float = clampf(float(item["life"]) / float(item["max"]), 0.0, 1.0)
			var size: float = float(item["size"]) * (1.0 - t)
			var shard_rotation: Vector3 = item.get("rot", Vector3.ZERO)
			var shard_position: Vector3 = item["pos"]
			var basis: Basis = Basis.from_euler(shard_rotation).scaled(Vector3.ONE * size)
			mm.set_instance_transform(i, Transform3D(basis, shard_position))
			var fade: float = 1.0 - t
			mm.set_instance_color(i, Color(fade, fade, fade, fade))
		else:
			mm.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3.ZERO), Vector3.ZERO))
			mm.set_instance_color(i, Color(0.0, 0.0, 0.0, 0.0))

	if _camera_shake_timer >= 0.0:
		_camera_shake_timer -= delta
		if _camera_shake_timer <= 0.0:
			var bunker: Node = get_tree().get_first_node_in_group("player_bunker")
			if is_instance_valid(bunker) and bunker.has_method("add_external_shake"):
				bunker.call("add_external_shake", _camera_shake_amount)
			_camera_shake_timer = -1.0

func _process(delta: float) -> void:
	_elapsed += delta
	_update_particles(delta)
	_update_batches()
	if _elapsed >= _max_life:
		queue_free()
