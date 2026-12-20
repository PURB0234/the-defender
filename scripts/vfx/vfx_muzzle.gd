extends RefCounted

# ==============================================================================
# VFX MUZZLE — MUZZLE FLASH RIGS, SPARKS, SMOKE & SOFT GLOW TEXTURES
# ==============================================================================

const GraphicsSettings = preload("res://scripts/core/graphics_settings.gd")
const VfxCommon = preload("res://scripts/vfx/vfx_common.gd")

const MUZZLE_POOL_META: String = "_vfx_muzzle_particle_pool_v1"

static var _muzzle_star_tex: Texture2D
static var _muzzle_plume_tex: Texture2D
static var _soft_glow_tex: Texture2D
static var _spark_quad_mesh: QuadMesh
static var _spark_color_ramp: Gradient
static var _smoke_quad_mesh: QuadMesh
static var _smoke_color_ramp: Gradient
static var _spark_scale_curve: Curve
static var _smoke_scale_curve: Curve
static var _heavy_aa_plume_mesh: QuadMesh
static var _heavy_aa_core_mesh: QuadMesh
static var _heavy_aa_star_mesh: QuadMesh
static var _heavy_aa_ring_mesh: TorusMesh
static var _heavy_aa_plume_material: StandardMaterial3D
static var _heavy_aa_core_material: StandardMaterial3D
static var _heavy_aa_star_material: StandardMaterial3D
static var _heavy_aa_ring_material: StandardMaterial3D

static func clear_state(parent: Node) -> void:
	if is_instance_valid(parent) and parent.has_meta(MUZZLE_POOL_META):
		parent.remove_meta(MUZZLE_POOL_META)

static func get_spark_assets() -> Dictionary:
	ensure_muzzle_particle_assets()
	return {
		"mesh": _spark_quad_mesh,
		"color_ramp": _spark_color_ramp,
		"scale_curve": _spark_scale_curve,
	}

static func get_muzzle_star_texture() -> Texture2D:
	if _muzzle_star_tex != null:
		return _muzzle_star_tex
	var size := 128
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var half := float(size - 1) * 0.5
	for y in range(size):
		for x in range(size):
			var dx := (float(x) - half) / half
			var dy := (float(y) - half) / half
			var r := sqrt(dx * dx + dy * dy)
			if r >= 1.0:
				img.set_pixel(x, y, Color(0.0, 0.0, 0.0, 0.0))
				continue
			var ang := atan2(dy, dx)
			var rays := 0.56 + 0.24 * pow(maxf(0.0, cos(ang * 5.0 + 0.4)), 2.0) + 0.16 * pow(maxf(0.0, cos(ang * 7.0 - 1.1)), 3.0) + 0.10 * sin(ang * 11.0 + 0.7)
			var norm_r := r / maxf(0.22, rays)
			var flame := exp(-norm_r * norm_r * 4.4)
			var core := exp(-r * r * 14.5)
			var edge_fade := clampf((1.0 - r) * 3.2, 0.0, 1.0)
			var intensity := clampf((flame * 0.85 + core * 0.95) * edge_fade, 0.0, 1.0)
			var col_g := clampf(0.42 + core * 0.56 + flame * 0.25, 0.0, 1.0)
			var col_b := clampf(0.06 + core * 0.72, 0.0, 1.0)
			img.set_pixel(x, y, Color(1.0, col_g, col_b, intensity))
	_muzzle_star_tex = ImageTexture.create_from_image(img)
	return _muzzle_star_tex

static func get_muzzle_plume_texture() -> Texture2D:
	if _muzzle_plume_tex != null:
		return _muzzle_plume_tex
	var w := 128
	var h := 128
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in range(h):
		var v := float(y) / float(h - 1)
		for x in range(w):
			var u := (float(x) / float(w - 1)) * 2.0 - 1.0
			var width_profile := sin(pow(clampf(v, 0.0, 1.0), 0.55) * PI) * (1.0 - v * 0.35)
			var flicker := 1.0 + 0.14 * sin(v * 18.0) + 0.08 * cos(v * 29.0)
			var half_w := maxf(0.04, width_profile * 0.72 * flicker)
			var lateral := absf(u) / half_w
			var radial_soft := exp(-lateral * lateral * 3.0)
			var axial_soft := clampf(v * 6.5, 0.0, 1.0) * pow(maxf(0.0, 1.0 - v), 1.35)
			var core := exp(-lateral * lateral * 8.0) * exp(-v * 3.8)
			var alpha := clampf((radial_soft * axial_soft * 1.35 + core * 0.65), 0.0, 1.0)
			var col_g := clampf(0.38 + core * 0.58 + (1.0 - v) * 0.28, 0.0, 1.0)
			var col_b := clampf(0.04 + core * 0.75, 0.0, 1.0)
			img.set_pixel(x, y, Color(1.0, col_g, col_b, alpha))
	_muzzle_plume_tex = ImageTexture.create_from_image(img)
	return _muzzle_plume_tex

static func get_soft_glow_texture() -> Texture2D:
	if _soft_glow_tex != null:
		return _soft_glow_tex
	var size := 64
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var half := float(size - 1) * 0.5
	for y in range(size):
		for x in range(size):
			var dx := (float(x) - half) / half
			var dy := (float(y) - half) / half
			var r := sqrt(dx * dx + dy * dy)
			var a := clampf(exp(-r * r * 5.2) * maxf(0.0, 1.0 - r), 0.0, 1.0)
			img.set_pixel(x, y, Color(1.0, 0.92, 0.72, a))
	_soft_glow_tex = ImageTexture.create_from_image(img)
	return _soft_glow_tex

static func make_additive_flash_mat(tex: Texture2D, tint: Color, billboard: bool = false) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.albedo_texture = tex
	mat.albedo_color = tint
	if billboard:
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		mat.billboard_keep_scale = true
	return mat

static func build_player_muzzle_flash(parent: Node3D) -> Node3D:
	var rig := Node3D.new()
	rig.name = "MuzzleFlashRig"
	rig.visible = false
	parent.add_child(rig)

	var star_mat := make_additive_flash_mat(get_muzzle_star_texture(), Color(1.0, 0.92, 0.70, 0.96), false)
	var plume_mat := make_additive_flash_mat(get_muzzle_plume_texture(), Color(1.0, 0.80, 0.42, 0.92), false)
	var glow_mat := make_additive_flash_mat(get_soft_glow_texture(), Color(1.0, 0.86, 0.52, 0.88), true)

	var front_quad := MeshInstance3D.new()
	var fq_mesh := QuadMesh.new()
	fq_mesh.size = Vector2(0.42, 0.42)
	front_quad.mesh = fq_mesh
	front_quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	front_quad.position = Vector3(0.0, 0.0, -0.05)
	front_quad.material_override = star_mat
	rig.add_child(front_quad)

	for i in range(3):
		var plume := MeshInstance3D.new()
		var pq := QuadMesh.new()
		pq.size = Vector2(0.28, 0.58)
		plume.mesh = pq
		plume.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		plume.position = Vector3(0.0, 0.0, -0.29)
		plume.basis = Basis(Vector3.FORWARD, float(i) * (PI / 3.0)) * Basis(Vector3.RIGHT, PI * 0.5)
		plume.material_override = plume_mat
		rig.add_child(plume)

	var core_glow := MeshInstance3D.new()
	var cg := QuadMesh.new()
	cg.size = Vector2(0.30, 0.30)
	core_glow.mesh = cg
	core_glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	core_glow.position = Vector3(0.0, 0.0, -0.04)
	core_glow.material_override = glow_mat
	rig.add_child(core_glow)

	return rig

static func ensure_muzzle_particle_assets() -> void:
	if _spark_color_ramp == null:
		var spark_gradient := Gradient.new()
		spark_gradient.set_color(0, Color(1.0, 0.96, 0.78, 1.0))
		spark_gradient.set_color(1, Color(1.0, 0.35, 0.05, 0.0))
		_spark_color_ramp = spark_gradient
	if _smoke_color_ramp == null:
		var smoke_gradient := Gradient.new()
		smoke_gradient.set_color(0, Color(0.72, 0.74, 0.72, 0.30))
		smoke_gradient.set_color(1, Color(0.52, 0.54, 0.52, 0.0))
		_smoke_color_ramp = smoke_gradient
	if _spark_quad_mesh == null:
		_spark_quad_mesh = QuadMesh.new()
		_spark_quad_mesh.size = Vector2(1.0, 1.0)
		_spark_quad_mesh.material = make_additive_flash_mat(get_soft_glow_texture(), Color.WHITE, true)
	if _smoke_quad_mesh == null:
		_smoke_quad_mesh = QuadMesh.new()
		_smoke_quad_mesh.size = Vector2(1.0, 1.0)
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
		material.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		material.albedo_texture = get_soft_glow_texture()
		material.albedo_color = Color(0.62, 0.64, 0.62, 0.48)
		_smoke_quad_mesh.material = material
	if _spark_scale_curve == null:
		_spark_scale_curve = Curve.new()
		_spark_scale_curve.add_point(Vector2(0.0, 1.0))
		_spark_scale_curve.add_point(Vector2(1.0, 0.0))
	if _smoke_scale_curve == null:
		_smoke_scale_curve = Curve.new()
		_smoke_scale_curve.add_point(Vector2(0.0, 0.45))
		_smoke_scale_curve.add_point(Vector2(1.0, 1.0))


static func _get_muzzle_particle_pool(parent: Node3D, pool_kind: String) -> Dictionary:
	ensure_muzzle_particle_assets()
	var pools: Dictionary = parent.get_meta(MUZZLE_POOL_META, {})
	if not pools.has(pool_kind):
		var slots: Array[CPUParticles3D] = []
		var slot_count := 4 if pool_kind == "sparks" else 3
		for slot_index in range(slot_count):
			var particles := CPUParticles3D.new()
			particles.name = "Muzzle_%s_Pool_%d" % [pool_kind, slot_index]
			particles.add_to_group("transient_vfx")
			particles.local_coords = false
			particles.one_shot = true
			particles.explosiveness = 0.95 if pool_kind == "sparks" else 0.85
			particles.lifetime = 0.16 if pool_kind == "sparks" else 0.48
			particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			particles.emitting = false
			if pool_kind == "sparks":
				particles.mesh = _spark_quad_mesh
				particles.color_ramp = _spark_color_ramp
				particles.scale_amount_curve = _spark_scale_curve
				particles.scale_amount_min = 0.045
				particles.scale_amount_max = 0.085
				particles.gravity = Vector3(0.0, -6.5, 0.0)
				particles.color = Color.WHITE
			else:
				particles.mesh = _smoke_quad_mesh
				particles.color_ramp = _smoke_color_ramp
				particles.scale_amount_curve = _smoke_scale_curve
				particles.scale_amount_min = 0.12
				particles.scale_amount_max = 0.28
				particles.gravity = Vector3(0.0, 0.35, 0.0)
				particles.color = Color.WHITE
			parent.add_child(particles)
			slots.append(particles)
		pools[pool_kind] = {"slots": slots, "cursor": 0}
		parent.set_meta(MUZZLE_POOL_META, pools)
	return pools[pool_kind]



static func _ensure_heavy_aa_flash_assets() -> void:
	if _heavy_aa_plume_mesh == null:
		_heavy_aa_plume_mesh = QuadMesh.new()
		_heavy_aa_plume_mesh.size = Vector2(0.34, 0.92)
	if _heavy_aa_core_mesh == null:
		_heavy_aa_core_mesh = QuadMesh.new()
		_heavy_aa_core_mesh.size = Vector2(0.19, 0.38)
	if _heavy_aa_star_mesh == null:
		_heavy_aa_star_mesh = QuadMesh.new()
		_heavy_aa_star_mesh.size = Vector2(0.78, 0.78)
	if _heavy_aa_ring_mesh == null:
		_heavy_aa_ring_mesh = TorusMesh.new()
		_heavy_aa_ring_mesh.inner_radius = 0.12
		_heavy_aa_ring_mesh.outer_radius = 0.24
		_heavy_aa_ring_mesh.rings = 4
		_heavy_aa_ring_mesh.ring_segments = 16
	if _heavy_aa_plume_material == null:
		_heavy_aa_plume_material = make_additive_flash_mat(get_muzzle_plume_texture(), Color(1.0, 0.82, 0.48, 0.96), false)
	if _heavy_aa_core_material == null:
		_heavy_aa_core_material = make_additive_flash_mat(get_muzzle_plume_texture(), Color(1.0, 0.98, 0.76, 1.0), false)
	if _heavy_aa_star_material == null:
		_heavy_aa_star_material = make_additive_flash_mat(get_muzzle_star_texture(), Color(1.0, 0.91, 0.68, 0.92), false)
	if _heavy_aa_ring_material == null:
		_heavy_aa_ring_material = make_additive_flash_mat(get_soft_glow_texture(), Color(1.0, 0.62, 0.25, 0.72), false)

static func build_heavy_aa_muzzle_flash(parent: Node3D) -> Node3D:
	_ensure_heavy_aa_flash_assets()
	var rig := Node3D.new()
	rig.name = "Flak38ConicalMuzzleFlash"
	rig.visible = false
	parent.add_child(rig)
	var star := MeshInstance3D.new()
	star.mesh = _heavy_aa_star_mesh
	star.material_override = _heavy_aa_star_material
	star.position.z = -0.025
	star.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rig.add_child(star)
	# Four crossed tapered planes create a directional 0.9 m flame cone along -Z.
	for i in range(4):
		var plume := MeshInstance3D.new()
		plume.mesh = _heavy_aa_plume_mesh
		plume.material_override = _heavy_aa_plume_material
		plume.position.z = -0.43
		plume.basis = Basis(Vector3.FORWARD, float(i) * (PI / 4.0)) * Basis(Vector3.RIGHT, -PI * 0.5)
		plume.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		rig.add_child(plume)
	var core := MeshInstance3D.new()
	core.mesh = _heavy_aa_core_mesh
	core.material_override = _heavy_aa_core_material
	core.position.z = -0.18
	core.basis = Basis(Vector3.RIGHT, -PI * 0.5)
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rig.add_child(core)
	# Short lateral gas-port tongues, kept inside the muzzle flash envelope.
	for side_index in range(2):
		var side: float = -1.0 if side_index == 0 else 1.0
		var flare := MeshInstance3D.new()
		flare.mesh = _heavy_aa_plume_mesh
		flare.material_override = _heavy_aa_plume_material
		flare.position = Vector3(side * 0.12, 0.0, -0.12)
		flare.scale = Vector3(0.34, 0.42, 0.34)
		flare.basis = Basis(Vector3.FORWARD, side * 0.62) * Basis(Vector3.RIGHT, -PI * 0.5)
		flare.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		rig.add_child(flare)
	var blast_ring := MeshInstance3D.new()
	blast_ring.mesh = _heavy_aa_ring_mesh
	blast_ring.material_override = _heavy_aa_ring_material
	blast_ring.rotation.x = PI * 0.5
	blast_ring.position.z = -0.015
	blast_ring.scale = Vector3.ONE * 1.15
	blast_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rig.add_child(blast_ring)
	return rig



static func spawn_muzzle_sparks(parent: Node, pos: Vector3, forward_dir: Vector3, weapon_id: String = "lmg") -> void:
	if parent == null or not (parent is Node3D):
		return
	var spark_count := 8
	var speed_max := 9.0
	var spread_deg := 26.0
	match weapon_id:
		"minigun":
			spark_count = 6
			speed_max = 10.5
			spread_deg = 22.0
		"shotgun":
			spark_count = 14
			speed_max = 11.5
			spread_deg = 42.0
		"cannon":
			spark_count = 18
			speed_max = 15.0
			spread_deg = 48.0
		"mortar":
			spark_count = 16
			speed_max = 12.0
			spread_deg = 52.0
		"missile":
			spark_count = 14
			speed_max = 8.5
			spread_deg = 36.0
		"flakvierling_38":
			spark_count = 11
			speed_max = 13.5
			spread_deg = 32.0
	var pool := _get_muzzle_particle_pool(parent as Node3D, "sparks")
	var slots: Array = pool["slots"]
	var cursor := int(pool["cursor"]) % slots.size()
	var particles := slots[cursor] as CPUParticles3D
	pool["cursor"] = (cursor + 1) % slots.size()
	var pools: Dictionary = parent.get_meta(MUZZLE_POOL_META, {})
	pools["sparks"] = pool
	parent.set_meta(MUZZLE_POOL_META, pools)
	particles.global_position = pos
	particles.direction = forward_dir.normalized() if forward_dir.length_squared() > 0.001 else Vector3.FORWARD
	particles.spread = spread_deg
	particles.initial_velocity_min = speed_max * 0.42
	particles.initial_velocity_max = speed_max
	particles.amount = GraphicsSettings.scale_particle_count(spark_count)
	particles.restart()
	particles.emitting = true


static func spawn_muzzle_smoke(parent: Node, pos: Vector3) -> void:
	if parent == null or not (parent is Node3D):
		return
	var pool := _get_muzzle_particle_pool(parent as Node3D, "smoke")
	var slots: Array = pool["slots"]
	var cursor := int(pool["cursor"]) % slots.size()
	var particles := slots[cursor] as CPUParticles3D
	pool["cursor"] = (cursor + 1) % slots.size()
	var pools: Dictionary = parent.get_meta(MUZZLE_POOL_META, {})
	pools["smoke"] = pool
	parent.set_meta(MUZZLE_POOL_META, pools)
	particles.global_position = pos
	particles.direction = Vector3.UP
	particles.spread = 12.0
	particles.initial_velocity_min = 0.25
	particles.initial_velocity_max = 1.2
	particles.amount = GraphicsSettings.scale_particle_count(5)
	particles.restart()
	particles.emitting = true


static func spawn_enemy_muzzle(parent: Node, pos: Vector3, tint: Color) -> void:
	var flash := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(0.85, 0.85)
	flash.mesh = q
	var material := make_additive_flash_mat(get_muzzle_star_texture(), Color(tint.r, tint.g, tint.b, 0.95), true)
	flash.material_override = material
	parent.add_child(flash)
	flash.add_to_group("transient_vfx")
	flash.global_position = pos
	var tw := flash.create_tween()
	tw.set_parallel(true)
	tw.tween_property(flash, "scale", Vector3.ONE * 1.45, 0.08)
	tw.tween_property(material, "albedo_color:a", 0.0, 0.085)
	VfxCommon.free_after(flash, 0.11)
