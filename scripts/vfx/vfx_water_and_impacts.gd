extends RefCounted

# ==============================================================================
# VFX WATER, TRACERS & IMPACTS — WAKE, SPLASH, TRACERS & IMPACT PARTICLE POOL
# ==============================================================================

const GraphicsSettings = preload("res://scripts/core/graphics_settings.gd")
const VfxCommon = preload("res://scripts/vfx/vfx_common.gd")
const VfxMuzzle = preload("res://scripts/vfx/vfx_muzzle.gd")

static var _impact_nodes: Array[WeakRef] = []
static var _impact_particle_pool: Array[CPUParticles3D] = []
static var _impact_particle_cursor: int = 0
static var _impact_pool_parent_id: int = -1
static var _boat_wake_nodes: Array[MeshInstance3D] = []
static var _boat_wake_cursor: int = 0
static var _boat_wake_parent_id: int = -1
static var _tracer_mesh: CylinderMesh
static var _tracer_mat: Dictionary = {}
static var _flak_heli_puff_nodes: Array[WeakRef] = []
static var _flak_heli_puff_mesh: SphereMesh
static var _flak_heli_flash_mesh: SphereMesh
const FLAK_HELI_PUFF_MAX_ACTIVE: int = 20

static func clear_state() -> void:
	_impact_nodes.clear()
	_impact_particle_pool.clear()
	_impact_particle_cursor = 0
	_impact_pool_parent_id = -1
	_boat_wake_nodes.clear()
	_boat_wake_cursor = 0
	_boat_wake_parent_id = -1
	_flak_heli_puff_nodes.clear()

static func spawn_boat_wake_puff(parent: Node, pos: Vector3, dir: Vector3) -> void:
	if not is_instance_valid(parent) or not (parent is Node3D):
		return
	var parent_id := parent.get_instance_id()
	if _boat_wake_parent_id != parent_id or _boat_wake_nodes.is_empty() or not is_instance_valid(_boat_wake_nodes[0]):
		_boat_wake_nodes.clear()
		_boat_wake_cursor = 0
		_boat_wake_parent_id = parent_id
		var foam_mesh := SphereMesh.new()
		foam_mesh.radius = 0.25
		foam_mesh.height = 0.14
		foam_mesh.radial_segments = 8
		foam_mesh.rings = 4
		for i in range(18):
			var puff := MeshInstance3D.new()
			puff.name = "BoatWakePuff_%02d" % i
			puff.mesh = foam_mesh
			puff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var material := StandardMaterial3D.new()
			material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			material.albedo_color = Color(0.88, 0.96, 1.0, 0.0)
			material.roughness = 1.0
			puff.material_override = material
			puff.visible = false
			(parent as Node3D).add_child(puff)
			puff.add_to_group("transient_vfx")
			_boat_wake_nodes.append(puff)
	var index := _boat_wake_cursor % _boat_wake_nodes.size()
	_boat_wake_cursor = (_boat_wake_cursor + 1) % _boat_wake_nodes.size()
	var puff := _boat_wake_nodes[index]
	if not is_instance_valid(puff):
		return
	if puff.has_meta("wake_tween"):
		var previous_tween := puff.get_meta("wake_tween") as Tween
		if is_instance_valid(previous_tween) and previous_tween.is_running():
			previous_tween.kill()
	var material := puff.material_override as StandardMaterial3D
	if not is_instance_valid(material):
		return
	var drift_dir := dir.normalized() if dir.length_squared() > 0.001 else Vector3.BACK
	puff.global_position = pos
	puff.global_rotation = Vector3.ZERO
	puff.scale = Vector3(0.62, 0.16, 0.82)
	puff.visible = true
	material.albedo_color.a = 0.62
	var tween := puff.create_tween()
	puff.set_meta("wake_tween", tween)
	tween.set_parallel(true)
	tween.tween_property(puff, "global_position", pos + drift_dir * 1.7 + Vector3.UP * 0.08, 0.82)
	tween.tween_property(puff, "scale", Vector3(1.8, 0.12, 2.0), 0.82)
	tween.tween_property(material, "albedo_color:a", 0.0, 0.82)
	tween.chain().tween_callback(func() -> void:
		if is_instance_valid(puff):
			puff.visible = false
	)

static func spawn_water_splash(parent: Node, pos: Vector3, scale_mult: float = 1.0) -> void:
	if not is_instance_valid(parent):
		return
	var splash_root := Node3D.new()
	splash_root.name = "WaterImpactSplash"
	parent.add_child(splash_root)
	splash_root.add_to_group("transient_vfx")
	splash_root.global_position = pos

	var particles := CPUParticles3D.new()
	particles.name = "WhiteWaterColumn"
	particles.amount = 34
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	particles.lifetime = 1.15
	particles.one_shot = true
	particles.explosiveness = 0.92
	particles.direction = Vector3(0.0, 1.0, 0.0)
	particles.spread = 24.0
	particles.initial_velocity_min = 6.5 * scale_mult
	particles.initial_velocity_max = 11.5 * scale_mult
	particles.gravity = Vector3(0.0, -13.5, 0.0)
	particles.scale_amount_min = 0.16 * scale_mult
	particles.scale_amount_max = 0.42 * scale_mult
	particles.color = Color(0.92, 0.96, 1.0, 0.90)
	var droplet_mesh := SphereMesh.new()
	droplet_mesh.radius = 0.16
	droplet_mesh.height = 0.38
	var droplet_mat := StandardMaterial3D.new()
	droplet_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	droplet_mat.albedo_color = Color(0.92, 0.97, 1.0, 0.88)
	droplet_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	droplet_mat.roughness = 0.18
	droplet_mesh.material = droplet_mat
	particles.mesh = droplet_mesh
	particles.position.y = 0.9
	splash_root.add_child(particles)
	particles.emitting = true

	var foam_ring := MeshInstance3D.new()
	var ring_mesh := TorusMesh.new()
	ring_mesh.inner_radius = 1.45 * scale_mult
	ring_mesh.outer_radius = 2.15 * scale_mult
	ring_mesh.rings = 4
	ring_mesh.ring_segments = 28
	foam_ring.mesh = ring_mesh
	foam_ring.position.y = 0.08
	var foam_mat := StandardMaterial3D.new()
	foam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	foam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	foam_mat.albedo_color = Color(0.90, 0.97, 1.0, 0.82)
	foam_mat.roughness = 0.28
	foam_ring.material_override = foam_mat
	foam_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	splash_root.add_child(foam_ring)

	var ring_tween := splash_root.create_tween()
	ring_tween.set_parallel(true)
	ring_tween.tween_property(foam_ring, "scale", Vector3.ONE * 2.25, 1.1)
	ring_tween.tween_property(foam_mat, "albedo_color:a", 0.0, 1.1)
	VfxCommon.free_after(splash_root, 1.5)

static func spawn_tracer(parent: Node, from_pos: Vector3, to_pos: Vector3, color: Color = Color(1.0, 0.86, 0.35)) -> void:
	var dist := from_pos.distance_to(to_pos)
	if dist < 0.2 or parent == null:
		return
	if _tracer_mesh == null:
		_tracer_mesh = CylinderMesh.new()
		_tracer_mesh.top_radius = 0.008
		_tracer_mesh.bottom_radius = 0.026
		_tracer_mesh.height = 1.25
		_tracer_mesh.radial_segments = 6
	var color_key := color.to_html(false)
	if not _tracer_mat.has(color_key):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = color
		mat.emission_enabled = true
		mat.emission = color
		mat.emission_energy_multiplier = 4.2
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_tracer_mat[color_key] = mat
	var beam := MeshInstance3D.new()
	beam.mesh = _tracer_mesh
	beam.material_override = _tracer_mat[color_key] as StandardMaterial3D
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(beam)
	beam.add_to_group("transient_vfx")
	beam.global_position = from_pos
	var dir := (to_pos - from_pos).normalized()
	beam.look_at(from_pos + dir, Vector3.UP)
	beam.rotate_object_local(Vector3.RIGHT, PI * 0.5)
	var tw := beam.create_tween()
	tw.tween_property(beam, "global_position", to_pos, clampf(dist / 900.0, 0.025, 0.16))
	tw.tween_callback(beam.queue_free)


static func _ensure_impact_particle_pool(parent: Node) -> void:
	if not is_instance_valid(parent) or not (parent is Node3D):
		return
	var parent_id := parent.get_instance_id()
	if _impact_pool_parent_id == parent_id and not _impact_particle_pool.is_empty() and is_instance_valid(_impact_particle_pool[0]):
		return
	_impact_particle_pool.clear()
	_impact_particle_cursor = 0
	_impact_pool_parent_id = parent_id
	var spark_assets := VfxMuzzle.get_spark_assets()
	for i in range(32):
		var particles := CPUParticles3D.new()
		particles.name = "ImpactSparkPool_%02d" % i
		particles.local_coords = false
		particles.one_shot = true
		particles.explosiveness = 0.96
		particles.lifetime = 0.48
		particles.amount = 8
		particles.mesh = spark_assets["mesh"] as Mesh
		particles.color_ramp = spark_assets["color_ramp"] as Gradient
		particles.scale_amount_curve = spark_assets["scale_curve"] as Curve
		particles.scale_amount_min = 0.035
		particles.scale_amount_max = 0.085
		particles.initial_velocity_min = 1.5
		particles.initial_velocity_max = 6.0
		particles.gravity = Vector3(0.0, -9.8, 0.0)
		particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		particles.emitting = false
		particles.add_to_group("transient_vfx")
		(parent as Node3D).add_child(particles)
		_impact_particle_pool.append(particles)

static func prepare_impact_pool(parent: Node) -> void:
	_ensure_impact_particle_pool(parent)

static func spawn_impact(parent: Node, pos: Vector3, normal: Vector3, armored: bool = false) -> void:
	if not is_instance_valid(parent):
		return
	_ensure_impact_particle_pool(parent)
	if _impact_particle_pool.is_empty():
		return
	var index := _impact_particle_cursor % _impact_particle_pool.size()
	_impact_particle_cursor = (index + 1) % _impact_particle_pool.size()
	var particles := _impact_particle_pool[index]
	if not is_instance_valid(particles):
		return
	particles.global_position = pos
	particles.direction = normal.normalized() if normal.length_squared() > 0.001 else Vector3.UP
	particles.spread = 28.0 if armored else 36.0
	particles.amount = GraphicsSettings.scale_particle_count(10 if armored else 8)
	particles.color = Color(1.0, 0.72, 0.25, 1.0) if armored else Color(0.56, 0.48, 0.34, 0.85)
	particles.initial_velocity_min = 1.5 if armored else 1.1
	particles.initial_velocity_max = 6.0 if armored else 4.8
	particles.restart()
	particles.emitting = true


static func spawn_flak_heli_hit_puff(parent: Node, pos: Vector3) -> void:
	if not is_instance_valid(parent) or not (parent is Node3D):
		return
	for i in range(_flak_heli_puff_nodes.size() - 1, -1, -1):
		if _flak_heli_puff_nodes[i].get_ref() == null:
			_flak_heli_puff_nodes.remove_at(i)
	while _flak_heli_puff_nodes.size() >= FLAK_HELI_PUFF_MAX_ACTIVE:
		var oldest_ref: WeakRef = _flak_heli_puff_nodes.pop_front()
		var oldest_obj: Object = oldest_ref.get_ref()
		if is_instance_valid(oldest_obj) and oldest_obj is Node:
			(oldest_obj as Node).queue_free()

	if _flak_heli_puff_mesh == null:
		_flak_heli_puff_mesh = SphereMesh.new()
		_flak_heli_puff_mesh.radius = 0.72
		_flak_heli_puff_mesh.height = 1.44
		_flak_heli_puff_mesh.radial_segments = 8
		_flak_heli_puff_mesh.rings = 5
	if _flak_heli_flash_mesh == null:
		_flak_heli_flash_mesh = SphereMesh.new()
		_flak_heli_flash_mesh.radius = 0.55
		_flak_heli_flash_mesh.height = 1.10
		_flak_heli_flash_mesh.radial_segments = 8
		_flak_heli_flash_mesh.rings = 5

	var root := Node3D.new()
	root.name = "FlakHelicopterHitPuff"
	parent.add_child(root)
	root.add_to_group("transient_vfx")
	root.global_position = pos
	_flak_heli_puff_nodes.append(weakref(root))

	var flash := MeshInstance3D.new()
	flash.name = "AmberHitFlash"
	flash.mesh = _flak_heli_flash_mesh
	var flash_mat := StandardMaterial3D.new()
	flash_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flash_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	flash_mat.albedo_color = Color(1.0, 0.43, 0.08, 0.98)
	flash_mat.emission_enabled = true
	flash_mat.emission = Color(1.0, 0.27, 0.025)
	flash_mat.emission_energy_multiplier = 4.2
	flash.material_override = flash_mat
	flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(flash)

	var puff_specs: Array[Dictionary] = [
		{"offset": Vector3(-0.42, 0.08, 0.05), "scale": Vector3(0.92, 0.78, 0.82), "color": Color(0.08, 0.08, 0.09, 0.94)},
		{"offset": Vector3(0.38, -0.04, 0.12), "scale": Vector3(0.82, 0.92, 0.78), "color": Color(0.11, 0.11, 0.12, 0.92)},
		{"offset": Vector3(0.02, 0.34, -0.20), "scale": Vector3(0.78, 0.86, 0.82), "color": Color(0.15, 0.14, 0.13, 0.88)},
		{"offset": Vector3(0.02, -0.30, 0.28), "scale": Vector3(0.72, 0.76, 0.72), "color": Color(0.09, 0.09, 0.10, 0.92)}
	]
	for spec in puff_specs:
		var puff := MeshInstance3D.new()
		puff.mesh = _flak_heli_puff_mesh
		puff.position = spec["offset"]
		puff.scale = Vector3.ONE * 0.48
		var puff_mat := StandardMaterial3D.new()
		puff_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		puff_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		puff_mat.albedo_color = spec["color"]
		puff_mat.roughness = 1.0
		puff.material_override = puff_mat
		puff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(puff)
		var puff_tween := root.create_tween()
		puff_tween.set_parallel(true)
		puff_tween.tween_property(puff, "scale", spec["scale"], 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		puff_tween.tween_property(puff, "position", spec["offset"] + Vector3(randf_range(-0.22, 0.22), randf_range(0.12, 0.42), randf_range(-0.18, 0.18)), 0.95)
		puff_tween.tween_property(puff_mat, "albedo_color:a", 0.0, 0.88).set_delay(0.16)

	var flash_tween := root.create_tween()
	flash_tween.set_parallel(true)
	flash_tween.tween_property(flash, "scale", Vector3.ONE * 1.1, 0.10)
	flash_tween.tween_property(flash_mat, "albedo_color:a", 0.0, 0.12)
	VfxCommon.free_after(root, 1.08)


static func spawn_kinetic_impact(parent: Node, pos: Vector3, normal: Vector3, armored: bool = false, water: bool = false) -> void:
	if not is_instance_valid(parent) or not (parent is Node3D):
		return
	if water:
		var splash_root := Node3D.new()
		splash_root.name = "Heavy20mmWaterImpact"
		parent.add_child(splash_root)
		splash_root.add_to_group("transient_vfx")
		splash_root.global_position = pos
		var droplets := CPUParticles3D.new()
		droplets.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		droplets.amount = GraphicsSettings.scale_particle_count(9)
		droplets.lifetime = 0.42
		droplets.one_shot = true
		droplets.explosiveness = 0.95
		droplets.direction = Vector3.UP
		droplets.spread = 32.0
		droplets.initial_velocity_min = 2.2
		droplets.initial_velocity_max = 5.2
		droplets.gravity = Vector3(0.0, -9.8, 0.0)
		droplets.scale_amount_min = 0.045
		droplets.scale_amount_max = 0.12
		droplets.color = Color(0.82, 0.93, 1.0, 0.78)
		var droplet_mesh := SphereMesh.new()
		droplet_mesh.radius = 0.045
		droplet_mesh.height = 0.09
		droplets.mesh = droplet_mesh
		splash_root.add_child(droplets)
		droplets.emitting = true
		VfxCommon.free_after(splash_root, 0.55)
		return
	var root := Node3D.new()
	root.name = "Heavy20mmKineticImpact"
	parent.add_child(root)
	root.add_to_group("transient_vfx")
	root.global_position = pos
	var tint := Color(1.0, 0.78, 0.36, 1.0) if armored else Color(0.72, 0.62, 0.46, 0.82)
	VfxCommon.add_particle_layer(root, 10 if armored else 7, 0.34, tint, 2.8, 8.5, 0.025, 0.065, 0.045, 38.0)
	VfxCommon.free_after(root, 0.48)
