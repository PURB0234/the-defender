extends Node3D

# ==============================================================================
# LEOPARD 2A7A1 — POOLED VOLUMETRIC MUZZLE FIRE, SMOKE & LIGHT VFX CONTROLLER
# ==============================================================================

const LeopardConfig = preload("res://scripts/leopard/config/leopard_config.gd")

static var _fx_resources_ready: bool = false
static var _cached_smoke_textures: Array = []
static var _cached_fire_core_textures: Array = []
static var _cached_fire_core_materials: Array = []
static var _cached_fire_plume_textures: Array = []
static var _cached_fire_plume_materials: Array = []
static var _cached_ember_texture: ImageTexture = null
static var _cached_ember_material: StandardMaterial3D = null

var world_root: Node3D = null
var muzzle_marker: Node3D = null
var _barrel_smoke_timer: float = 0.0
var _barrel_smoke_tick: float = 0.0
var _active_smoke_puffs: Array = []
var _active_fire_puffs: Array = []
var _smoke_sprite_pool: Array[Sprite3D] = []
var _fire_sprite_pool: Array[Sprite3D] = []
var _fire_light: OmniLight3D = null

func setup(world_ref: Node3D, muzzle_ref: Node3D) -> void:
	world_root = world_ref
	muzzle_marker = muzzle_ref
	ensure_resources()
	_ensure_fire_light()

func reset_barrel_smoke() -> void:
	_barrel_smoke_timer = 0.0
	_barrel_smoke_tick = 0.0

func destroy() -> void:
	var active_lists: Array[Array] = [_active_smoke_puffs, _active_fire_puffs]
	for arr: Array in active_lists:
		for entry in arr:
			var n: Node = (entry as Dictionary).get("node") as Node
			if is_instance_valid(n):
				n.queue_free()
		arr.clear()
	for s in _smoke_sprite_pool:
		if is_instance_valid(s):
			s.queue_free()
	_smoke_sprite_pool.clear()
	for s in _fire_sprite_pool:
		if is_instance_valid(s):
			s.queue_free()
	_fire_sprite_pool.clear()
	if is_instance_valid(_fire_light):
		_fire_light.queue_free()
		_fire_light = null

func _ensure_fire_light() -> void:
	if not is_instance_valid(world_root) or is_instance_valid(_fire_light):
		return
	_fire_light = OmniLight3D.new()
	_fire_light.name = "Leopard120mmMuzzleLight"
	_fire_light.light_color = Color(1.0, 0.66, 0.24)
	_fire_light.light_energy = 0.0
	_fire_light.omni_range = 36.0
	_fire_light.omni_attenuation = 1.4
	world_root.add_child(_fire_light)

static func _hash2(ix: int, iy: int, seed_val: int) -> float:
	var n: int = ix * 374761393 + iy * 668265263 + seed_val * 1442695041
	n = (n ^ (n >> 13)) * 1274126177
	n = n ^ (n >> 16)
	return float(n & 0x7FFFFFFF) / 2147483647.0

static func _value_noise(x: float, y: float, seed_val: int) -> float:
	var ix: int = int(floor(x))
	var iy: int = int(floor(y))
	var fx: float = x - float(ix)
	var fy: float = y - float(iy)
	var ux: float = fx * fx * (3.0 - 2.0 * fx)
	var uy: float = fy * fy * (3.0 - 2.0 * fy)
	var a: float = _hash2(ix, iy, seed_val)
	var b: float = _hash2(ix + 1, iy, seed_val)
	var c: float = _hash2(ix, iy + 1, seed_val)
	var d: float = _hash2(ix + 1, iy + 1, seed_val)
	return lerpf(lerpf(a, b, ux), lerpf(c, d, ux), uy)

static func _fbm(x: float, y: float, seed_val: int, octaves: int = 4) -> float:
	var val: float = 0.0
	var amp: float = 0.52
	var freq: float = 1.0
	for o in range(octaves):
		val += amp * _value_noise(x * freq, y * freq, seed_val + o * 31)
		freq *= 2.07
		amp *= 0.5
	return val

static func _make_additive_fire_material(tex: Texture2D, priority: int) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.billboard_keep_scale = true
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = tex
	mat.render_priority = priority
	return mat

static func ensure_resources() -> void:
	if _fx_resources_ready:
		return
	_fx_resources_ready = true
	_cached_smoke_textures.clear()
	_cached_fire_core_textures.clear()
	_cached_fire_core_materials.clear()
	_cached_fire_plume_textures.clear()
	_cached_fire_plume_materials.clear()
	for s_idx in range(2):
		_cached_smoke_textures.append(_build_fbm_smoke_texture(96, 511 + s_idx * 47))
	for f_idx in range(2):
		var core_tex := _build_fbm_fire_texture(96, 613 + f_idx * 59, false)
		_cached_fire_core_textures.append(core_tex)
		_cached_fire_core_materials.append(_make_additive_fire_material(core_tex, 6))
		var plume_tex := _build_fbm_fire_texture(96, 733 + f_idx * 83, true)
		_cached_fire_plume_textures.append(plume_tex)
		_cached_fire_plume_materials.append(_make_additive_fire_material(plume_tex, 5))
	_cached_ember_texture = _build_ember_texture(40)
	_cached_ember_material = _make_additive_fire_material(_cached_ember_texture, 7)

static func _build_fbm_smoke_texture(size: int, seed_val: int) -> ImageTexture:
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var half: float = float(size) * 0.5
	for y in range(size):
		for x in range(size):
			var dx: float = (float(x) + 0.5 - half) / half
			var dy: float = (float(y) + 0.5 - half) / half
			var dist: float = sqrt(dx * dx + dy * dy)
			var n: float = _fbm(dx * 3.1 + 12.0, dy * 3.1 + 7.0, seed_val, 3)
			var radial: float = clampf(1.0 - dist * 0.94 + (n - 0.48) * 0.48, 0.0, 1.0)
			var cloud: float = pow(radial, 1.45)
			var shade: float = clampf(0.84 - dy * 0.14 + (n - 0.45) * 0.34, 0.62, 1.0)
			img.set_pixel(x, y, Color(shade, shade, shade, clampf(cloud, 0.0, 1.0)))
	return ImageTexture.create_from_image(img)

static func _build_fbm_fire_texture(size: int, seed_val: int, spiky_plume: bool) -> ImageTexture:
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var half: float = float(size) * 0.5
	for y in range(size):
		for x in range(size):
			var dx: float = (float(x) + 0.5 - half) / half
			var dy: float = (float(y) + 0.5 - half) / half
			var dist: float = sqrt(dx * dx + dy * dy)
			var turb: float = _fbm(dx * 4.0 + 5.0, dy * 4.0 + 11.0, seed_val, 3)
			var edge: float = clampf((1.0 - dist * 0.96) + (turb - 0.46) * (0.55 if spiky_plume else 0.42), 0.0, 1.0)
			var alpha: float = pow(edge, 1.3)
			var heat: float = clampf(pow(maxf(0.0, 1.0 - dist * 0.88), 1.35) * (0.72 + turb * 0.65), 0.0, 1.0)
			img.set_pixel(x, y, Color(clampf(0.84 + heat * 0.32, 0.0, 1.0), clampf(pow(heat, 1.35) * 1.05, 0.0, 1.0), clampf(pow(heat, 3.0) * 0.9, 0.0, 1.0), clampf(alpha, 0.0, 1.0)))
	return ImageTexture.create_from_image(img)

static func _build_ember_texture(size: int) -> ImageTexture:
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var half: float = float(size) * 0.5
	for y in range(size):
		for x in range(size):
			var dx: float = (float(x) + 0.5 - half) / half
			var dy: float = (float(y) + 0.5 - half) / half
			var core: float = clampf(1.0 - sqrt(dx * dx + dy * dy), 0.0, 1.0)
			img.set_pixel(x, y, Color(1.0, clampf(0.35 + pow(core, 1.2) * 0.65, 0.0, 1.0), clampf(pow(core, 2.8) * 0.85, 0.0, 1.0), pow(core, 2.2)))
	return ImageTexture.create_from_image(img)

func _acquire_smoke_sprite() -> Sprite3D:
	while not _smoke_sprite_pool.is_empty():
		var s: Sprite3D = _smoke_sprite_pool.pop_back()
		if is_instance_valid(s) and s.get_parent() == world_root:
			s.visible = true
			return s
	var sprite := Sprite3D.new()
	sprite.pixel_size = 0.012
	sprite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sprite.transparent = true
	sprite.shaded = false
	sprite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sprite.render_priority = 4
	world_root.add_child(sprite)
	return sprite

func _release_smoke_sprite(sprite: Sprite3D) -> void:
	if not is_instance_valid(sprite):
		return
	sprite.visible = false
	if _smoke_sprite_pool.size() < LeopardConfig.MAX_ACTIVE_SMOKE_PUFFS:
		_smoke_sprite_pool.append(sprite)
	else:
		sprite.queue_free()

func _acquire_fire_sprite() -> Sprite3D:
	while not _fire_sprite_pool.is_empty():
		var s: Sprite3D = _fire_sprite_pool.pop_back()
		if is_instance_valid(s) and s.get_parent() == world_root:
			s.visible = true
			return s
	var sprite := Sprite3D.new()
	sprite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	world_root.add_child(sprite)
	return sprite

func _release_fire_sprite(sprite: Sprite3D) -> void:
	if not is_instance_valid(sprite):
		return
	sprite.visible = false
	if _fire_sprite_pool.size() < LeopardConfig.MAX_ACTIVE_FIRE_PUFFS:
		_fire_sprite_pool.append(sprite)
	else:
		sprite.queue_free()

func spawn_smoke(pos: Vector3, vel: Vector3, start_scale: float, end_scale: float, lifetime: float, peak_alpha: float, tint: Color, fire_lit: bool) -> void:
	if not is_instance_valid(world_root) or _cached_smoke_textures.is_empty():
		return
	if _active_smoke_puffs.size() >= LeopardConfig.MAX_ACTIVE_SMOKE_PUFFS:
		var oldest: Dictionary = _active_smoke_puffs.pop_front()
		_release_smoke_sprite(oldest.get("node") as Sprite3D)
	var sprite := _acquire_smoke_sprite()
	sprite.texture = _cached_smoke_textures[randi() % _cached_smoke_textures.size()] as ImageTexture
	sprite.flip_h = randf() < 0.5
	sprite.flip_v = randf() < 0.5
	sprite.scale = Vector3.ONE * start_scale
	sprite.modulate = Color(tint.r, tint.g, tint.b, 0.0)
	sprite.global_position = pos
	_active_smoke_puffs.append({
		"node": sprite, "vel": vel, "start_scale": start_scale, "end_scale": end_scale,
		"age": 0.0, "lifetime": lifetime, "peak_alpha": peak_alpha, "tint": tint, "fire_lit": fire_lit
	})

func _spawn_fire(pos: Vector3, vel: Vector3, start_scale: float, end_scale: float, lifetime: float, peak_alpha: float, tint: Color, kind: String, drag: float = 9.5, gravity: float = 0.0) -> void:
	if not is_instance_valid(world_root):
		return
	if _active_fire_puffs.size() >= LeopardConfig.MAX_ACTIVE_FIRE_PUFFS:
		var oldest: Dictionary = _active_fire_puffs.pop_front()
		_release_fire_sprite(oldest.get("node") as Sprite3D)
	var tex: ImageTexture = null
	var mat: StandardMaterial3D = null
	var px_size: float = 0.011
	if kind == "core" and not _cached_fire_core_textures.is_empty():
		var idx: int = randi() % _cached_fire_core_textures.size()
		tex = _cached_fire_core_textures[idx]
		mat = _cached_fire_core_materials[idx]
	elif kind == "ember":
		tex = _cached_ember_texture
		mat = _cached_ember_material
		px_size = 0.022
	elif not _cached_fire_plume_textures.is_empty():
		var idx: int = randi() % _cached_fire_plume_textures.size()
		tex = _cached_fire_plume_textures[idx]
		mat = _cached_fire_plume_materials[idx]
	if tex == null or mat == null:
		return
	var sprite := _acquire_fire_sprite()
	sprite.texture = tex
	sprite.pixel_size = px_size
	sprite.material_override = mat
	sprite.scale = Vector3.ONE * start_scale
	sprite.modulate = Color(tint.r, tint.g, tint.b, peak_alpha)
	sprite.global_position = pos
	_active_fire_puffs.append({
		"node": sprite, "vel": vel, "start_scale": start_scale, "end_scale": end_scale,
		"age": 0.0, "lifetime": lifetime, "peak_alpha": peak_alpha, "tint": tint,
		"drag": drag, "gravity": gravity, "is_ember": kind == "ember"
	})

func trigger_muzzle_fire_burst(barrel_dir: Vector3) -> void:
	if not is_instance_valid(muzzle_marker):
		return
	_ensure_fire_light()
	var mp: Vector3 = muzzle_marker.global_position
	var right_axis: Vector3 = barrel_dir.cross(Vector3.UP).normalized()
	if right_axis.length_squared() < 0.001:
		right_axis = Vector3.RIGHT
	var up_axis: Vector3 = right_axis.cross(barrel_dir).normalized()
	if is_instance_valid(_fire_light):
		_fire_light.global_position = mp + barrel_dir * 2.2
		_fire_light.light_energy = LeopardConfig.FIRE_LIGHT_PEAK_ENERGY
	for c in range(2):
		_spawn_fire(mp + barrel_dir * (0.7 + float(c) * 0.6), barrel_dir * (6.0 + float(c) * 4.0), 3.0, 10.0, 0.16, 1.0, Color(1.0, 0.95, 0.78), "core", 11.0)
	for i in range(6):
		var frac: float = float(i) / 5.0
		var j: Vector3 = right_axis * randf_range(-0.35, 0.35) + up_axis * randf_range(-0.30, 0.35)
		_spawn_fire(mp + barrel_dir * (0.8 + frac * 3.8) + j, barrel_dir * lerpf(9.0, 24.0, frac) + j * 3.0, 2.2, 8.8, randf_range(0.18, 0.30), 0.90, Color(1.0, lerpf(0.86, 0.46, frac), 0.18), "plume", 10.5)
	for i in range(10):
		var ed: Vector3 = (barrel_dir * randf_range(0.7, 1.9) + right_axis * randf_range(-1.1, 1.1) + up_axis * randf_range(-0.2, 0.9)).normalized()
		_spawn_fire(mp + barrel_dir * 0.4, ed * randf_range(9.0, 22.0), 0.36, 0.12, randf_range(0.35, 0.78), 0.95, Color(1.0, 0.78, 0.32), "ember", 2.4, 9.5)

func trigger_muzzle_smoke_burst(barrel_dir: Vector3) -> void:
	if not is_instance_valid(muzzle_marker):
		return
	var mp: Vector3 = muzzle_marker.global_position
	var right_axis: Vector3 = barrel_dir.cross(Vector3.UP).normalized()
	if right_axis.length_squared() < 0.001:
		right_axis = Vector3.RIGHT
	for i in range(12):
		var p_pos: Vector3 = mp + barrel_dir * randf_range(0.2, 2.8) + right_axis * randf_range(-0.9, 0.9)
		spawn_smoke(p_pos, barrel_dir * randf_range(2.5, 9.0) + right_axis * randf_range(-4.2, 4.2) + Vector3.UP * randf_range(0.8, 3.0), 2.1, 8.8, randf_range(1.1, 1.8), 0.72 if i < 6 else 0.50, Color(0.84, 0.82, 0.78), i < 6)
	_barrel_smoke_timer = LeopardConfig.BARREL_SMOKE_DURATION
	_barrel_smoke_tick = 0.16

func update(dt: float) -> void:
	if is_instance_valid(_fire_light) and _fire_light.light_energy > 0.02:
		_fire_light.light_energy *= exp(-LeopardConfig.FIRE_LIGHT_DECAY_RATE * dt)
		if _fire_light.light_energy < 0.05:
			_fire_light.light_energy = 0.0

	for i in range(_active_fire_puffs.size() - 1, -1, -1):
		var entry: Dictionary = _active_fire_puffs[i]
		var sprite: Sprite3D = entry.get("node") as Sprite3D
		if not is_instance_valid(sprite):
			_active_fire_puffs.remove_at(i)
			continue
		var age: float = float(entry["age"]) + dt
		var lifetime: float = float(entry["lifetime"])
		if age >= lifetime:
			_release_fire_sprite(sprite)
			_active_fire_puffs.remove_at(i)
			continue
		entry["age"] = age
		var t: float = age / lifetime
		var vel: Vector3 = entry["vel"]
		vel = vel.lerp(Vector3.ZERO, 1.0 - exp(-float(entry["drag"]) * dt))
		if float(entry["gravity"]) > 0.0:
			vel.y -= float(entry["gravity"]) * dt
		entry["vel"] = vel
		sprite.global_position += vel * dt
		sprite.scale = Vector3.ONE * lerpf(float(entry["start_scale"]), float(entry["end_scale"]), pow(t, 0.42))
		var tint: Color = entry["tint"]
		sprite.modulate = Color(lerpf(tint.r, 0.92, t * 0.4), lerpf(tint.g, 0.16, pow(t, 0.75)), lerpf(tint.b, 0.02, pow(t, 0.55)), float(entry["peak_alpha"]) * pow(1.0 - t, 1.65))
		_active_fire_puffs[i] = entry

	for i in range(_active_smoke_puffs.size() - 1, -1, -1):
		var entry: Dictionary = _active_smoke_puffs[i]
		var sprite: Sprite3D = entry.get("node") as Sprite3D
		if not is_instance_valid(sprite):
			_active_smoke_puffs.remove_at(i)
			continue
		var age: float = float(entry["age"]) + dt
		var lifetime: float = float(entry["lifetime"])
		if age >= lifetime:
			_release_smoke_sprite(sprite)
			_active_smoke_puffs.remove_at(i)
			continue
		entry["age"] = age
		var t: float = age / lifetime
		var vel: Vector3 = entry["vel"]
		vel = vel.lerp(LeopardConfig.SMOKE_WIND_DRIFT, 1.0 - exp(-1.9 * dt))
		entry["vel"] = vel
		sprite.global_position += vel * dt
		sprite.scale = Vector3.ONE * lerpf(float(entry["start_scale"]), float(entry["end_scale"]), pow(t, 0.58))
		var alpha_curve: float = clampf(t / 0.14, 0.0, 1.0) if t < 0.14 else pow(1.0 - (t - 0.14) / 0.86, 1.35)
		var tint: Color = entry["tint"]
		var shade: float = lerpf(1.0, 0.62, t)
		var col := Color(tint.r * shade, tint.g * shade, tint.b * shade, float(entry["peak_alpha"]) * alpha_curve)
		if bool(entry.get("fire_lit", false)) and age < 0.24:
			var glow: float = pow(1.0 - age / 0.24, 1.6)
			col.r = lerpf(col.r, 1.0, glow * 0.72)
			col.g = lerpf(col.g, 0.58, glow * 0.65)
			col.b = lerpf(col.b, 0.24, glow * 0.65)
		sprite.modulate = col
		_active_smoke_puffs[i] = entry

	if _barrel_smoke_timer <= 0.0:
		return
	_barrel_smoke_timer = maxf(0.0, _barrel_smoke_timer - dt)
	_barrel_smoke_tick -= dt
	if _barrel_smoke_tick > 0.0 or not is_instance_valid(muzzle_marker):
		return
	_barrel_smoke_tick = randf_range(LeopardConfig.BARREL_SMOKE_INTERVAL_MIN, LeopardConfig.BARREL_SMOKE_INTERVAL_MAX)
	var fade: float = clampf(_barrel_smoke_timer / LeopardConfig.BARREL_SMOKE_DURATION, 0.0, 1.0)
	var bdir: Vector3 = (-muzzle_marker.global_transform.basis.z).normalized()
	spawn_smoke(muzzle_marker.global_position + bdir * 0.25, bdir * 0.6 + LeopardConfig.SMOKE_WIND_DRIFT * 0.85, lerpf(0.4, 0.7, fade), lerpf(1.8, 3.0, fade), 1.2, lerpf(0.12, 0.26, fade), Color(0.80, 0.79, 0.76), false)
