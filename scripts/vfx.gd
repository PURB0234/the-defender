extends Node3D

# Layered short-lived effects. Particle nodes and decals are explicitly bounded.
const GraphicsSettings = preload("res://scripts/graphics_settings.gd")
static var _scorch_nodes: Array[WeakRef] = []
static var _scorch_texture: Texture2D

static func spawn_explosion(parent: Node, pos: Vector3, radius: float = 6.0) -> void:
	var root := Node3D.new()
	root.position = pos
	parent.add_child(root)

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

	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.48, 0.16)
	light.light_energy = 7.5
	light.omni_range = radius * 3.0
	light.shadow_enabled = false
	root.add_child(light)

	# Kurangi beban ledakan; detail utama tetap dipertahankan pada semua preset.
	_add_particle_layer(root, 16, 0.72, Color(1.0, 0.32, 0.055, 0.95), 2.0, 9.0, 0.10, 0.24, radius * 0.10, 28.0)
	_add_particle_layer(root, 12, 3.2, Color(0.18, 0.17, 0.16, 0.58), 1.0, 5.5, 0.12, 0.38, radius * 0.12, 18.0)
	_add_particle_layer(root, 14, 1.05, Color(1.0, 0.76, 0.28, 1.0), 5.0, 16.0, 0.035, 0.09, radius * 0.08, 42.0)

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
	tw.tween_property(light, "light_energy", 0.0, 0.34)
	tw.tween_property(shock, "scale", Vector3.ONE * 3.8, 0.42)
	tw.tween_property(ring_mat, "albedo_color:a", 0.0, 0.42)
	_add_scorch_decal(parent, pos, radius)
	_free_after(root, 3.8)

static func spawn_tracer(parent: Node, from_pos: Vector3, to_pos: Vector3, color: Color = Color(1.0, 0.86, 0.35)) -> void:
	var dist := from_pos.distance_to(to_pos)
	if dist < 0.2:
		return
	var beam := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.008
	mesh.bottom_radius = 0.026
	mesh.height = 1.25
	mesh.radial_segments = 6
	beam.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 4.2
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	beam.material_override = mat
	parent.add_child(beam)
	beam.global_position = from_pos
	var dir := (to_pos - from_pos).normalized()
	beam.look_at(from_pos + dir, Vector3.UP)
	beam.rotate_object_local(Vector3.RIGHT, PI * 0.5)
	var tw := beam.create_tween()
	tw.tween_property(beam, "global_position", to_pos, clampf(dist / 900.0, 0.025, 0.16))
	tw.tween_callback(beam.queue_free)

static func spawn_impact(parent: Node, pos: Vector3, normal: Vector3, armored: bool = false) -> void:
	var root := Node3D.new()
	parent.add_child(root)
	root.global_position = pos
	var tint := Color(1.0, 0.72, 0.25, 1.0) if armored else Color(0.56, 0.48, 0.34, 0.85)
	_add_particle_layer(root, 12 if armored else 9, 0.55, tint, 1.5, 6.0, 0.035, 0.08, 0.12, 24.0)
	if armored:
		var spark_light := OmniLight3D.new()
		spark_light.light_color = Color(1.0, 0.54, 0.18)
		spark_light.light_energy = 1.3
		spark_light.omni_range = 2.8
		root.add_child(spark_light)
	_free_after(root, 0.9)

static func spawn_enemy_muzzle(parent: Node, pos: Vector3, tint: Color) -> void:
	var flash := MeshInstance3D.new()
	var star := BoxMesh.new()
	star.size = Vector3(0.22, 0.22, 0.48)
	flash.mesh = star
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = tint
	material.emission_enabled = true
	material.emission = tint
	material.emission_energy_multiplier = 5.0
	flash.material_override = material
	parent.add_child(flash)
	flash.global_position = pos
	flash.rotation = Vector3(randf(), randf(), randf())
	var light := OmniLight3D.new()
	light.light_color = tint
	light.light_energy = 2.0
	light.omni_range = 4.0
	light.shadow_enabled = false
	flash.add_child(light)
	_free_after(flash, 0.085)

static func spawn_burning_wreck(parent: Node, pos: Vector3) -> void:
	var root := Node3D.new()
	parent.add_child(root)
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
	root.add_child(fire)
	var glow := OmniLight3D.new()
	glow.light_color = Color(1.0, 0.25, 0.06)
	glow.light_energy = 2.4
	glow.omni_range = 7.0
	glow.shadow_enabled = false
	root.add_child(glow)
	_free_after(root, 5.2)

static func spawn_smoke_puff(parent: Node, pos: Vector3) -> void:
	var root := Node3D.new()
	root.position = pos
	parent.add_child(root)
	_add_particle_layer(root, 8, 0.8, Color(0.68, 0.69, 0.66, 0.42), 0.5, 2.4, 0.12, 0.26, 0.08, 8.0)
	_free_after(root, 1.1)

static func spawn_muzzle_smoke(parent: Node, pos: Vector3) -> void:
	var root := Node3D.new()
	root.position = pos
	parent.add_child(root)
	_add_particle_layer(root, 5, 0.55, Color(0.55, 0.57, 0.54, 0.34), 0.25, 1.2, 0.06, 0.13, 0.04, 12.0)
	_free_after(root, 0.8)

static func _add_particle_layer(parent: Node3D, count: int, life: float, tint: Color, velocity_min: float, velocity_max: float, scale_min: float, scale_max: float, sphere_radius: float, spread_degrees: float) -> void:
	var particles := GPUParticles3D.new()
	particles.amount = GraphicsSettings.scale_particle_count(count)
	particles.set_meta("base_amount", count)
	particles.add_to_group("performance_particles")
	particles.lifetime = life
	particles.one_shot = true
	particles.explosiveness = 0.92
	particles.emitting = true
	particles.draw_order = GPUParticles3D.DRAW_ORDER_LIFETIME
	var process := ParticleProcessMaterial.new()
	process.direction = Vector3.UP
	process.spread = spread_degrees
	process.initial_velocity_min = velocity_min
	process.initial_velocity_max = velocity_max
	process.gravity = Vector3(0.0, -9.8, 0.0)
	process.scale_min = scale_min
	process.scale_max = scale_max
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	process.emission_sphere_radius = sphere_radius
	process.color = tint
	var fade_gradient := Gradient.new()
	fade_gradient.set_color(0, Color(1.0, 1.0, 1.0, tint.a))
	fade_gradient.set_color(1, Color(1.0, 1.0, 1.0, 0.0))
	var fade_texture := GradientTexture1D.new()
	fade_texture.gradient = fade_gradient
	process.color_ramp = fade_texture
	particles.process_material = process
	var particle_mesh := SphereMesh.new()
	particle_mesh.radius = 0.13
	particle_mesh.height = 0.26
	particle_mesh.radial_segments = 6
	particle_mesh.rings = 3
	var particle_material := StandardMaterial3D.new()
	particle_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	particle_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	particle_material.albedo_color = Color.WHITE
	particle_mesh.material = particle_material
	particles.draw_pass_1 = particle_mesh
	parent.add_child(particles)

static func _add_scorch_decal(parent: Node, pos: Vector3, radius: float) -> void:
	if not parent is Node3D:
		return
	if _scorch_texture == null:
		var gradient := Gradient.new()
		gradient.set_color(0, Color(0.035, 0.03, 0.025, 0.82))
		gradient.set_color(1, Color(0.035, 0.03, 0.025, 0.0))
		var texture := GradientTexture2D.new()
		texture.width = 128
		texture.height = 128
		texture.fill = GradientTexture2D.FILL_RADIAL
		texture.fill_from = Vector2(0.5, 0.5)
		texture.fill_to = Vector2(0.5, 0.0)
		texture.gradient = gradient
		_scorch_texture = texture
	var scorch_node: Node3D
	if GraphicsSettings.use_scorch_quad():
		var quad := MeshInstance3D.new()
		var plane := PlaneMesh.new()
		plane.size = Vector2(radius * 2.0, radius * 2.0)
		quad.mesh = plane
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
		material.albedo_texture = _scorch_texture
		material.albedo_color = Color(0.58, 0.55, 0.50, 0.86)
		quad.material_override = material
		parent.add_child(quad)
		quad.global_position = pos + Vector3(0.0, 0.04, 0.0)
		scorch_node = quad
	else:
		var decal := Decal.new()
		decal.size = Vector3(radius * 2.0, 3.0, radius * 2.0)
		decal.texture_albedo = _scorch_texture
		decal.modulate = Color(0.6, 0.58, 0.54, 0.82)
		parent.add_child(decal)
		decal.global_position = pos + Vector3(0.0, 1.2, 0.0)
		scorch_node = decal
	# WeakRef prevents the static cache from retaining freed scene nodes.
	_scorch_nodes.append(weakref(scorch_node))
	var max_scorches := 8 if GraphicsSettings.current_preset == "LOW" else (12 if GraphicsSettings.current_preset == "MEDIUM" else 40)
	# Remove expired references first; their targets may already be freed with the parent scene.
	for i in range(_scorch_nodes.size() - 1, -1, -1):
		var scorch_ref: WeakRef = _scorch_nodes[i]
		if scorch_ref.get_ref() == null:
			_scorch_nodes.remove_at(i)
	while _scorch_nodes.size() > max_scorches:
		var old_ref: WeakRef = _scorch_nodes.pop_front()
		var old_node: Object = old_ref.get_ref()
		if is_instance_valid(old_node) and old_node is Node:
			(old_node as Node).queue_free()

static func _free_after(node: Node, seconds: float) -> void:
	if node == null or not node.is_inside_tree():
		return
	node.get_tree().create_timer(seconds).timeout.connect(func():
		if is_instance_valid(node):
			node.queue_free()
	)
