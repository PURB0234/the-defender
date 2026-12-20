extends RefCounted

# ==============================================================================
# VFX EXPLOSIONS — FLAK 88, STANDARD, FLAK BURST, HELICOPTER & WRECK SMOKE
# ==============================================================================

const GraphicsSettings = preload("res://scripts/core/graphics_settings.gd")
const HeliExplosionVFXModule = preload("res://scripts/vfx/heli_explosion_vfx.gd")
const VfxCommon = preload("res://scripts/vfx/vfx_common.gd")
const VfxMuzzle = preload("res://scripts/vfx/vfx_muzzle.gd")
const VfxWaterImpacts = preload("res://scripts/vfx/vfx_water_and_impacts.gd")

static var _large_burst_nodes: Array[WeakRef] = []
static var _flak88_fire_texture: Texture2D
static var _flak88_smoke_texture: Texture2D
static var _flak88_dust_texture: Texture2D
static var _heli_damage_mesh: SphereMesh
static var _heli_smoke_material: StandardMaterial3D
static var _heli_black_smoke_material: StandardMaterial3D
static var _heli_fire_material: StandardMaterial3D
static var _heli_smoke_nodes: Array[MeshInstance3D] = []
static var _heli_fire_nodes: Array[MeshInstance3D] = []
static var _heli_debris_mesh: BoxMesh
static var _heli_debris_material: StandardMaterial3D
static var _heli_debris_nodes: Array[MeshInstance3D] = []
static var _heli_debris_cursor: int = 0
static var _heli_smoke_cursor: int = 0
static var _heli_fire_cursor: int = 0
const HELI_SMOKE_POOL_SIZE: int = 24
const HELI_FIRE_POOL_SIZE: int = 12

static func clear_state() -> void:
	_large_burst_nodes.clear()
	_heli_smoke_nodes.clear()
	_heli_fire_nodes.clear()
	_heli_debris_nodes.clear()
	_heli_smoke_cursor = 0
	_heli_debris_cursor = 0
	_heli_fire_cursor = 0

static func _get_flak88_radial_texture(kind: String) -> Texture2D:
	var cached: Texture2D = _flak88_fire_texture if kind == "fire" else (_flak88_smoke_texture if kind == "smoke" else _flak88_dust_texture)
	if cached != null:
		return cached
	var gradient := Gradient.new()
	match kind:
		"fire":
			gradient.set_color(0, Color(1.0, 0.96, 0.72, 0.98))
			gradient.set_color(1, Color(0.82, 0.16, 0.025, 0.0))
		"smoke":
			gradient.set_color(0, Color(0.10, 0.105, 0.11, 0.72))
			gradient.set_color(1, Color(0.10, 0.105, 0.11, 0.0))
		_:
			gradient.set_color(0, Color(0.48, 0.39, 0.28, 0.54))
			gradient.set_color(1, Color(0.48, 0.39, 0.28, 0.0))
	var texture := GradientTexture2D.new()
	texture.width = 64
	texture.height = 64
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(0.5, 0.0)
	texture.gradient = gradient
	if kind == "fire":
		_flak88_fire_texture = texture
	elif kind == "smoke":
		_flak88_smoke_texture = texture
	else:
		_flak88_dust_texture = texture
	return texture


static func _add_flak88_particle_layer(
	parent: Node3D,
	count: int,
	life: float,
	tint: Color,
	velocity_min: float,
	velocity_max: float,
	scale_min: float,
	scale_max: float,
	sphere_radius: float,
	spread_degrees: float,
	gravity: Vector3,
	texture: Texture2D,
	additive: bool = false,
	direction: Vector3 = Vector3.UP,
	quad_size: Vector2 = Vector2(1.8, 1.8)
) -> void:
	var particles := GPUParticles3D.new()
	particles.amount = GraphicsSettings.scale_particle_count(count)
	particles.set_meta("base_amount", count)
	particles.add_to_group("performance_particles")
	particles.lifetime = life
	particles.one_shot = true
	particles.explosiveness = 0.96
	particles.emitting = true
	particles.draw_order = GPUParticles3D.DRAW_ORDER_LIFETIME
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var process := ParticleProcessMaterial.new()
	process.direction = direction
	process.spread = spread_degrees
	process.initial_velocity_min = velocity_min
	process.initial_velocity_max = velocity_max
	process.gravity = gravity
	process.scale_min = scale_min
	process.scale_max = scale_max
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	process.emission_sphere_radius = sphere_radius
	process.color = tint
	var fade := Gradient.new()
	fade.set_color(0, Color(1.0, 1.0, 1.0, 1.0))
	fade.set_color(1, Color(1.0, 1.0, 1.0, 0.0))
	var fade_texture := GradientTexture1D.new()
	fade_texture.gradient = fade
	process.color_ramp = fade_texture
	particles.process_material = process

	var quad := QuadMesh.new()
	quad.size = quad_size
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	material.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD if additive else BaseMaterial3D.BLEND_MODE_MIX
	material.albedo_texture = texture
	material.albedo_color = Color.WHITE
	quad.material = material
	particles.draw_pass_1 = quad
	parent.add_child(particles)


static func spawn_flak88_explosion(parent: Node, pos: Vector3, radius: float = 12.0) -> void:
	if not is_instance_valid(parent) or not (parent is Node3D):
		return
	var terrain_node := parent.find_child("TerrainSystem", true, false)
	var has_ocean := is_instance_valid(terrain_node) and bool(terrain_node.get("_has_ocean"))
	var water_level := float(terrain_node.get("_water_level")) if has_ocean else -INF
	var water_impact := has_ocean and pos.z > 44.0 and absf(pos.y - water_level) < 1.5
	if water_impact:
		VfxWaterImpacts.spawn_water_splash(parent, Vector3(pos.x, water_level, pos.z), clampf(radius / 6.0, 0.75, 1.6))

	var root := Node3D.new()
	root.name = "Flak88_HE_Detonation"
	parent.add_child(root)
	root.add_to_group("transient_vfx")
	VfxCommon.track_limited_effect(root, _large_burst_nodes, 6)
	root.global_position = pos

	var visual_radius := clampf(radius * 0.30, 2.4, 4.2)
	var outer_fire := MeshInstance3D.new()
	var outer_mesh := SphereMesh.new()
	outer_mesh.radius = 0.82
	outer_mesh.height = 1.64
	outer_mesh.radial_segments = 16
	outer_mesh.rings = 10
	outer_fire.mesh = outer_mesh
	var outer_material := StandardMaterial3D.new()
	outer_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	outer_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	outer_material.albedo_color = Color(1.0, 0.34, 0.055, 0.92)
	outer_material.emission_enabled = true
	outer_material.emission = Color(1.0, 0.19, 0.025)
	outer_material.emission_energy_multiplier = 3.2
	outer_fire.material_override = outer_material
	outer_fire.scale = Vector3.ONE * 0.12
	root.add_child(outer_fire)

	var hot_core := MeshInstance3D.new()
	var core_mesh := SphereMesh.new()
	core_mesh.radius = 0.48
	core_mesh.height = 0.96
	core_mesh.radial_segments = 16
	core_mesh.rings = 10
	hot_core.mesh = core_mesh
	var core_material := StandardMaterial3D.new()
	core_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	core_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	core_material.albedo_color = Color(1.0, 0.91, 0.66, 0.96)
	core_material.emission_enabled = true
	core_material.emission = Color(1.0, 0.73, 0.30)
	core_material.emission_energy_multiplier = 7.0
	hot_core.material_override = core_material
	hot_core.scale = Vector3.ONE * 0.08
	root.add_child(hot_core)

	_add_flak88_particle_layer(root, 28, 0.58, Color(1.0, 0.48, 0.12, 0.98), 3.0, 10.0, 0.42, 1.18, 0.35, 180.0, Vector3(0.0, -6.5, 0.0), _get_flak88_radial_texture("fire"), true)
	_add_flak88_particle_layer(root, 26, 3.2, Color(0.12, 0.125, 0.13, 0.78), 0.75, 2.6, 0.72, 1.55, visual_radius * 0.22, 34.0, Vector3(0.0, -0.28, 0.0), _get_flak88_radial_texture("smoke"), false, Vector3.UP, Vector2(2.4, 2.4))
	_add_flak88_particle_layer(root, 18, 0.82, Color(1.0, 0.76, 0.36, 0.98), 7.0, 16.0, 0.045, 0.14, 0.25, 180.0, Vector3(0.0, -12.0, 0.0), _get_flak88_radial_texture("fire"), true, Vector3.UP, Vector2(0.16, 0.42))

	var ground_impact := VfxCommon.is_valid_scorch_impact(parent, pos)
	if ground_impact:
		_add_flak88_particle_layer(root, 20, 1.55, Color(0.52, 0.43, 0.32, 0.66), 1.0, 4.2, 0.58, 1.35, visual_radius * 0.20, 72.0, Vector3(0.0, -1.8, 0.0), _get_flak88_radial_texture("dust"), false, Vector3.UP, Vector2(2.2, 2.2))
		VfxCommon.add_scorch_decal(parent, pos, minf(radius, 10.0))

	var shockwave := MeshInstance3D.new()
	var shock_mesh := TorusMesh.new()
	shock_mesh.inner_radius = 0.44
	shock_mesh.outer_radius = 0.62
	shock_mesh.rings = 6
	shock_mesh.ring_segments = 36
	shockwave.mesh = shock_mesh
	shockwave.rotation_degrees.x = 90.0
	shockwave.scale = Vector3.ONE * 0.08
	var shock_material := StandardMaterial3D.new()
	shock_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	shock_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	shock_material.albedo_color = Color(1.0, 0.73, 0.42, 0.72)
	shock_material.emission_enabled = true
	shock_material.emission = Color(1.0, 0.38, 0.12)
	shock_material.emission_energy_multiplier = 1.4
	shockwave.material_override = shock_material
	shockwave.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(shockwave)

	var flash_light := OmniLight3D.new()
	flash_light.light_color = Color(1.0, 0.58, 0.28)
	flash_light.light_energy = 3.0
	flash_light.omni_range = visual_radius * 2.4
	flash_light.shadow_enabled = false
	root.add_child(flash_light)

	var tween := root.create_tween()
	tween.set_parallel(true)
	tween.tween_property(outer_fire, "scale", Vector3.ONE * visual_radius, 0.28).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(outer_material, "albedo_color:a", 0.0, 0.42)
	tween.tween_property(hot_core, "scale", Vector3.ONE * (visual_radius * 0.68), 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(core_material, "albedo_color:a", 0.0, 0.14)
	tween.tween_property(shockwave, "scale", Vector3.ONE * (visual_radius * 1.65), 0.52).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(shock_material, "albedo_color:a", 0.0, 0.52)
	tween.tween_property(flash_light, "light_energy", 0.0, 0.36)
	VfxCommon.free_after(root, 3.8)


static func spawn_explosion(parent: Node, pos: Vector3, radius: float = 6.0) -> void:
	# Any explosion over Beachhead water also creates a separate, short-lived water column.
	var terrain_node := parent.find_child("TerrainSystem", true, false) if is_instance_valid(parent) else null
	var has_ocean := is_instance_valid(terrain_node) and bool(terrain_node.get("_has_ocean"))
	var water_level := float(terrain_node.get("_water_level")) if has_ocean else -INF
	var is_water_impact := has_ocean and pos.z > 44.0 and absf(pos.y - water_level) < 1.5
	if is_water_impact:
		VfxWaterImpacts.spawn_water_splash(parent, Vector3(pos.x, water_level, pos.z), clampf(radius / 6.0, 0.75, 1.6))
	var root := Node3D.new()
	root.position = pos
	parent.add_child(root)
	root.add_to_group("transient_vfx")
	VfxCommon.track_limited_effect(root, _large_burst_nodes, 6)

	var flash := MeshInstance3D.new()
	var flash_mesh := SphereMesh.new()
	flash_mesh.radius = maxf(0.7, radius * 0.20)
	flash_mesh.height = flash_mesh.radius * 2.0
	flash.mesh = flash_mesh
	var flash_mat := StandardMaterial3D.new()
	flash_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flash_mat.albedo_color = Color(1.0, 0.82, 0.48, 0.9)
	flash_mat.emission_enabled = true
	flash_mat.emission = Color(1.0, 0.48, 0.12)
	flash_mat.emission_energy_multiplier = 7.0
	flash_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	flash.material_override = flash_mat
	root.add_child(flash)


	# Kurangi beban ledakan; detail utama tetap dipertahankan pada semua preset.
	VfxCommon.add_particle_layer(root, 16, 0.72, Color(1.0, 0.32, 0.055, 0.95), 2.0, 9.0, 0.10, 0.24, radius * 0.10, 28.0)
	VfxCommon.add_particle_layer(root, 12, 3.2, Color(0.18, 0.17, 0.16, 0.58), 1.0, 5.5, 0.12, 0.38, radius * 0.12, 18.0)
	VfxCommon.add_particle_layer(root, 14, 1.05, Color(1.0, 0.76, 0.28, 1.0), 5.0, 16.0, 0.035, 0.09, radius * 0.08, 42.0)

	var shock := MeshInstance3D.new()
	var ring := TorusMesh.new()
	ring.inner_radius = maxf(0.25, radius * 0.22)
	ring.outer_radius = maxf(0.4, radius * 0.28)
	ring.rings = 4
	ring.ring_segments = 24
	shock.mesh = ring
	shock.position.y = 0.18
	var ring_mat := StandardMaterial3D.new()
	ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring_mat.albedo_color = Color(1.0, 0.68, 0.28, 0.75)
	ring_mat.emission_enabled = true
	ring_mat.emission = Color(1.0, 0.34, 0.08)
	ring_mat.emission_energy_multiplier = 2.4
	ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	shock.material_override = ring_mat
	root.add_child(shock)

	var tw := root.create_tween()
	tw.set_parallel(true)
	tw.tween_property(flash, "scale", Vector3.ONE * 2.8, 0.14)
	tw.tween_property(flash_mat, "albedo_color:a", 0.0, 0.16)
	tw.tween_property(shock, "scale", Vector3.ONE * 3.8, 0.42)
	tw.tween_property(ring_mat, "albedo_color:a", 0.0, 0.42)
	if VfxCommon.is_valid_scorch_impact(parent, pos):
		VfxCommon.add_scorch_decal(parent, pos, radius)
	VfxCommon.free_after(root, 3.8)

static func _ensure_helicopter_damage_pool(parent: Node) -> void:
	if not is_instance_valid(parent) or not (parent is Node3D):
		return
	if not _heli_smoke_nodes.is_empty() and is_instance_valid(_heli_smoke_nodes[0]) and _heli_smoke_nodes[0].get_parent() == parent:
		return
	_heli_smoke_nodes.clear()
	_heli_fire_nodes.clear()
	_heli_debris_nodes.clear()
	_heli_smoke_cursor = 0
	_heli_fire_cursor = 0
	_heli_debris_cursor = 0
	if _heli_damage_mesh == null:
		_heli_damage_mesh = SphereMesh.new()
		_heli_damage_mesh.radius = 0.34
		_heli_damage_mesh.height = 0.68
		_heli_damage_mesh.radial_segments = 7
		_heli_damage_mesh.rings = 4
	if _heli_smoke_material == null:
		_heli_smoke_material = StandardMaterial3D.new()
		_heli_smoke_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_heli_smoke_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_heli_smoke_material.albedo_color = Color(0.16, 0.17, 0.17, 0.62)
		_heli_smoke_material.roughness = 1.0
	if _heli_fire_material == null:
		_heli_fire_material = StandardMaterial3D.new()
		_heli_fire_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_heli_fire_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_heli_fire_material.albedo_color = Color(1.0, 0.24, 0.035, 0.94)
		_heli_fire_material.emission_enabled = true
		_heli_fire_material.emission = Color(1.0, 0.16, 0.015)
		_heli_fire_material.emission_energy_multiplier = 2.8
	if _heli_black_smoke_material == null:
		_heli_black_smoke_material = StandardMaterial3D.new()
		_heli_black_smoke_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_heli_black_smoke_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_heli_black_smoke_material.albedo_color = Color(0.025, 0.03, 0.035, 0.90)
		_heli_black_smoke_material.roughness = 1.0
	if _heli_debris_mesh == null:
		_heli_debris_mesh = BoxMesh.new()
		_heli_debris_mesh.size = Vector3(0.13, 0.10, 0.34)
	if _heli_debris_material == null:
		_heli_debris_material = StandardMaterial3D.new()
		_heli_debris_material.albedo_color = Color(0.16, 0.13, 0.10)
		_heli_debris_material.metallic = 0.72
		_heli_debris_material.roughness = 0.62
		_heli_debris_material.emission_enabled = true
		_heli_debris_material.emission = Color(1.0, 0.19, 0.025)
		_heli_debris_material.emission_energy_multiplier = 1.4
	for i in range(HELI_SMOKE_POOL_SIZE):
		var puff := MeshInstance3D.new()
		puff.name = "HeliSmokePuff_%02d" % i
		puff.mesh = _heli_damage_mesh
		puff.material_override = _heli_smoke_material
		puff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		puff.visible = false
		puff.add_to_group("transient_vfx")
		(parent as Node3D).add_child(puff)
		_heli_smoke_nodes.append(puff)
	for i in range(HELI_FIRE_POOL_SIZE):
		var puff := MeshInstance3D.new()
		puff.name = "HeliFirePuff_%02d" % i
		puff.mesh = _heli_damage_mesh
		puff.material_override = _heli_fire_material
		puff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		puff.visible = false
		puff.add_to_group("transient_vfx")
		(parent as Node3D).add_child(puff)
		_heli_fire_nodes.append(puff)
	for i in range(12):
		var debris := MeshInstance3D.new()
		debris.name = "HeliDebris_%02d" % i
		debris.mesh = _heli_debris_mesh
		debris.material_override = _heli_debris_material
		debris.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		debris.visible = false
		debris.add_to_group("transient_vfx")
		(parent as Node3D).add_child(debris)
		_heli_debris_nodes.append(debris)

static func prepare_helicopter_damage_pool(parent: Node) -> void:
	_ensure_helicopter_damage_pool(parent)

static func spawn_helicopter_damage_puff(parent: Node, pos: Vector3, critical: bool = false) -> void:
	if not is_instance_valid(parent) or not (parent is Node3D):
		return
	_ensure_helicopter_damage_pool(parent)
	if critical:
		_emit_helicopter_puff(_heli_smoke_nodes, true, pos, _heli_black_smoke_material, randf_range(0.30, 0.42), randf_range(0.82, 1.05), 2.8, 1.45)
		_emit_helicopter_puff(_heli_fire_nodes, false, pos, _heli_fire_material, randf_range(0.20, 0.34), randf_range(0.30, 0.46), 2.0, 0.75)
	else:
		_emit_helicopter_puff(_heli_smoke_nodes, true, pos, _heli_smoke_material, randf_range(0.25, 0.42), randf_range(0.72, 0.96), 2.8, 1.25)

static func _emit_helicopter_puff(slots: Array[MeshInstance3D], smoke_pool: bool, pos: Vector3, material: Material, start_scale: float, life: float, scale_multiplier: float, rise: float) -> void:
	if slots.is_empty():
		return
	var index := _heli_smoke_cursor % slots.size() if smoke_pool else _heli_fire_cursor % slots.size()
	if smoke_pool:
		_heli_smoke_cursor = (index + 1) % slots.size()
	else:
		_heli_fire_cursor = (index + 1) % slots.size()
	var puff := slots[index]
	if not is_instance_valid(puff):
		return
	var old_tween: Variant = puff.get_meta("heli_puff_tween", null)
	if old_tween is Tween and old_tween.is_valid():
		old_tween.kill()
	puff.material_override = material
	puff.visible = true
	puff.transparency = 0.0
	puff.global_position = pos
	puff.scale = Vector3.ONE * start_scale
	var tween := puff.create_tween()
	tween.set_parallel(true)
	tween.tween_property(puff, "transparency", 1.0, life)
	tween.tween_property(puff, "scale", Vector3.ONE * (start_scale * scale_multiplier), life)
	tween.tween_property(puff, "global_position:y", pos.y + rise, life)
	tween.chain().tween_callback(Callable(puff, "hide"))
	puff.set_meta("heli_puff_tween", tween)

static func _spawn_helicopter_debris(pos: Vector3) -> void:
	if _heli_debris_nodes.is_empty():
		return
	var index := _heli_debris_cursor % _heli_debris_nodes.size()
	_heli_debris_cursor = (index + 1) % _heli_debris_nodes.size()
	var debris := _heli_debris_nodes[index]
	if not is_instance_valid(debris):
		return
	var old_tween: Variant = debris.get_meta("heli_debris_tween", null)
	if old_tween is Tween and old_tween.is_valid():
		old_tween.kill()
	debris.visible = true
	debris.transparency = 0.0
	debris.global_position = pos
	debris.rotation = Vector3(randf_range(-PI, PI), randf_range(-PI, PI), randf_range(-PI, PI))
	debris.scale = Vector3.ONE * randf_range(0.75, 1.35)
	var velocity := Vector3(randf_range(-5.5, 5.5), randf_range(3.0, 7.0), randf_range(-5.5, 5.5))
	var apex := pos + velocity * 0.42 + Vector3(0.0, 0.85, 0.0)
	var landing := pos + velocity * 0.9 + Vector3(0.0, -3.97, 0.0)
	var tween := debris.create_tween()
	tween.tween_property(debris, "global_position", apex, 0.42)
	tween.parallel().tween_property(debris, "rotation", debris.rotation + Vector3(2.8, 3.4, 2.1), 0.42)
	tween.tween_property(debris, "global_position", landing, 0.48)
	tween.parallel().tween_property(debris, "rotation", debris.rotation + Vector3(5.6, 6.8, 4.2), 0.48)
	tween.tween_interval(0.45)
	tween.tween_property(debris, "transparency", 1.0, 0.75)
	tween.tween_callback(Callable(debris, "hide"))
	debris.set_meta("heli_debris_tween", tween)


static func prewarm_helicopter_explosion() -> void:
	HeliExplosionVFXModule.prewarm()

static func spawn_helicopter_explosion(parent: Node, world_pos: Vector3, scale_mult: float = 1.0, is_midair: bool = true, initial_velocity: Vector3 = Vector3.ZERO) -> void:
	HeliExplosionVFXModule.spawn(parent, world_pos, scale_mult, is_midair, initial_velocity)

static func spawn_helicopter_crash(parent: Node, pos: Vector3, radius: float = 10.5, initial_velocity: Vector3 = Vector3.ZERO) -> void:
	if not is_instance_valid(parent):
		return
	var terrain_node := parent.find_child("TerrainSystem", true, false)
	var has_ocean := is_instance_valid(terrain_node) and bool(terrain_node.get("_has_ocean"))
	var water_level := float(terrain_node.get("_water_level")) if has_ocean else -INF
	if has_ocean and pos.z > 44.0 and absf(pos.y - water_level) < 1.5:
		VfxWaterImpacts.spawn_water_splash(parent, Vector3(pos.x, water_level, pos.z), clampf(radius / 6.0, 0.75, 1.6))
	spawn_helicopter_explosion(parent, pos, 1.35, false, initial_velocity)
	spawn_burning_wreck(parent, pos)
	if VfxCommon.is_valid_scorch_impact(parent, pos):
		VfxCommon.add_scorch_decal(parent, pos, minf(radius, 10.0))

static func spawn_flak_burst(parent: Node, pos: Vector3, radius: float = 6.0) -> void:
	if not is_instance_valid(parent):
		return
	var burst_root := Node3D.new()
	burst_root.name = "FlakAirburst"
	parent.add_child(burst_root)
	burst_root.add_to_group("transient_vfx")
	VfxCommon.track_limited_effect(burst_root, _large_burst_nodes, 6)
	burst_root.global_position = pos

	var flash := MeshInstance3D.new()
	var flash_mesh := SphereMesh.new()
	var visual_radius := minf(radius * 1.55, 18.0)
	flash_mesh.radius = maxf(0.45, visual_radius * 0.16)
	flash_mesh.height = flash_mesh.radius * 2.0
	flash.mesh = flash_mesh
	var flash_mat := StandardMaterial3D.new()
	flash_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flash_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	flash_mat.albedo_color = Color(1.0, 0.78, 0.42, 0.96)
	flash_mat.emission_enabled = true
	flash_mat.emission = Color(1.0, 0.34, 0.055)
	flash_mat.emission_energy_multiplier = 8.0
	flash.material_override = flash_mat
	burst_root.add_child(flash)

	var shockwave := MeshInstance3D.new()
	var shock_mesh := TorusMesh.new()
	shock_mesh.inner_radius = maxf(0.18, visual_radius * 0.27)
	shock_mesh.outer_radius = maxf(0.24, visual_radius * 0.34)
	shock_mesh.rings = 4
	shock_mesh.ring_segments = 28
	shockwave.mesh = shock_mesh
	shockwave.rotation_degrees.x = 90.0
	var shock_mat := VfxMuzzle.make_additive_flash_mat(null, Color(1.0, 0.66, 0.28, 0.86))
	shockwave.material_override = shock_mat
	shockwave.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	burst_root.add_child(shockwave)


	VfxCommon.add_particle_layer(burst_root, 18, 1.4, Color(0.14, 0.14, 0.15, 0.82), 0.8, 3.8, 0.18, 0.48, visual_radius * 0.13, 32.0)
	VfxCommon.add_particle_layer(burst_root, 22, 1.4, Color(1.0, 0.62, 0.18, 1.0), 4.0, 13.0, 0.035, 0.10, visual_radius * 0.085, 48.0)

	var burst_tween := burst_root.create_tween()
	burst_tween.set_parallel(true)
	burst_tween.tween_property(flash, "scale", Vector3.ONE * 2.2, 0.14)
	burst_tween.tween_property(flash_mat, "albedo_color:a", 0.0, 0.16)
	burst_tween.tween_property(shockwave, "scale", Vector3.ONE * 1.9, 0.48)
	burst_tween.tween_property(shock_mat, "albedo_color:a", 0.0, 0.48)

	if VfxCommon.is_valid_scorch_impact(parent, pos):
		VfxCommon.add_scorch_decal(parent, pos, minf(visual_radius, 10.0))
	VfxCommon.free_after(burst_root, 1.6)



static func spawn_burning_wreck(parent: Node, pos: Vector3) -> void:
	var root := Node3D.new()
	parent.add_child(root)
	root.add_to_group("transient_vfx")
	root.global_position = pos
	var smoke := GPUParticles3D.new()
	smoke.amount = GraphicsSettings.scale_particle_count(22)
	smoke.set_meta("base_amount", 22)
	smoke.add_to_group("performance_particles")
	smoke.lifetime = 2.8
	smoke.emitting = true
	var smoke_process := ParticleProcessMaterial.new()
	smoke_process.direction = Vector3.UP
	smoke_process.spread = 24.0
	smoke_process.initial_velocity_min = 0.8
	smoke_process.initial_velocity_max = 2.8
	smoke_process.gravity = Vector3(0.0, -0.6, 0.0)
	smoke_process.scale_min = 0.22
	smoke_process.scale_max = 0.52
	smoke_process.color = Color(0.12, 0.11, 0.10, 0.66)
	smoke.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	smoke.process_material = smoke_process
	var smoke_mesh := SphereMesh.new()
	smoke_mesh.radius = 0.22
	smoke_mesh.height = 0.44
	var smoke_material := StandardMaterial3D.new()
	smoke_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	smoke_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smoke_material.albedo_color = Color(0.18, 0.17, 0.16, 0.68)
	smoke_mesh.material = smoke_material
	smoke.draw_pass_1 = smoke_mesh
	root.add_child(smoke)
	var fire := GPUParticles3D.new()
	fire.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fire.amount = GraphicsSettings.scale_particle_count(14)
	fire.set_meta("base_amount", 14)
	fire.add_to_group("performance_particles")
	fire.lifetime = 0.8
	fire.emitting = true
	var fire_process := ParticleProcessMaterial.new()
	fire_process.direction = Vector3.UP
	fire_process.spread = 42.0
	fire_process.initial_velocity_min = 0.4
	fire_process.initial_velocity_max = 2.0
	fire_process.scale_min = 0.10
	fire_process.scale_max = 0.25
	fire_process.color = Color(1.0, 0.28, 0.035, 0.9)
	fire.process_material = fire_process
	var fire_mesh := SphereMesh.new()
	fire_mesh.radius = 0.13
	fire_mesh.height = 0.26
	var fire_material := StandardMaterial3D.new()
	fire_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fire_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fire_material.emission_enabled = true
	fire_material.emission = Color(1.0, 0.22, 0.025)
	fire_material.emission_energy_multiplier = 2.8
	fire_mesh.material = fire_material
	fire.draw_pass_1 = fire_mesh
	fire.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(fire)
	VfxCommon.free_after(root, 4.6)

static func spawn_smoke_puff(parent: Node, pos: Vector3) -> void:
	var root := Node3D.new()
	root.position = pos
	parent.add_child(root)
	root.add_to_group("transient_vfx")
	VfxCommon.add_particle_layer(root, 8, 0.8, Color(0.68, 0.69, 0.66, 0.42), 0.5, 2.4, 0.12, 0.26, 0.08, 8.0)
	VfxCommon.free_after(root, 1.1)
