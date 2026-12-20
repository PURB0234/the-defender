extends RefCounted

# ==============================================================================
# VFX COMMON — SHARED PARTICLE HELPERS, SCORCH DECALS & LIFETIME TRACKING
# ==============================================================================

static var _scorch_nodes: Array[WeakRef] = []
static var _scorch_texture: Texture2D

static func clear_scorch_refs() -> void:
	_scorch_nodes.clear()

static func track_limited_effect(node: Node, refs: Array[WeakRef], capacity: int) -> void:
	for i in range(refs.size() - 1, -1, -1):
		if refs[i].get_ref() == null:
			refs.remove_at(i)
	while refs.size() >= capacity:
		var old_ref: WeakRef = refs.pop_front()
		var old_node: Object = old_ref.get_ref()
		if is_instance_valid(old_node) and old_node is Node:
			(old_node as Node).queue_free()
	refs.append(weakref(node))


static func add_particle_layer(parent: Node3D, count: int, life: float, tint: Color, velocity_min: float, velocity_max: float, scale_min: float, scale_max: float, sphere_radius: float, spread_degrees: float) -> void:
	var particles := GPUParticles3D.new()
	particles.amount = GraphicsSettings.scale_particle_count(count)
	particles.set_meta("base_amount", count)
	particles.add_to_group("performance_particles")
	particles.lifetime = life
	particles.one_shot = true
	particles.explosiveness = 0.92
	particles.emitting = true
	particles.draw_order = GPUParticles3D.DRAW_ORDER_LIFETIME
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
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

static func is_valid_scorch_impact(parent: Node, impact_pos: Vector3) -> bool:
	if not is_instance_valid(parent):
		return false
	var terrain_node := parent.find_child("TerrainSystem", true, false)
	if not is_instance_valid(terrain_node) or not terrain_node.has_method("get_terrain_height"):
		return false
	var ground_y := float(terrain_node.call("get_terrain_height", impact_pos.x, impact_pos.z))
	var has_ocean := bool(terrain_node.get("_has_ocean"))
	var water_y := float(terrain_node.get("_water_level")) if has_ocean else -INF
	if has_ocean and impact_pos.z > 44.0 and impact_pos.y <= water_y + 1.5:
		return false
	return impact_pos.y > water_y and absf(impact_pos.y - ground_y) < 1.5

static func add_scorch_decal(parent: Node, pos: Vector3, radius: float) -> void:
	if not is_instance_valid(parent) or not parent is Node3D:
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
		quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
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

	scorch_node.add_to_group("transient_vfx")
	# Remove expired weak references before enforcing the strict world-wide cap.
	for i in range(_scorch_nodes.size() - 1, -1, -1):
		var scorch_ref: WeakRef = _scorch_nodes[i]
		if scorch_ref.get_ref() == null:
			_scorch_nodes.remove_at(i)
	while _scorch_nodes.size() >= 12:
		var old_ref: WeakRef = _scorch_nodes.pop_front()
		var old_node: Object = old_ref.get_ref()
		if is_instance_valid(old_node) and old_node is Node:
			(old_node as Node).queue_free()
	_scorch_nodes.append(weakref(scorch_node))

	# Keep the mark readable for 3.0 seconds, then fade only this instance.
	var fade_tween := scorch_node.create_tween()
	fade_tween.tween_interval(3.0)
	if scorch_node is MeshInstance3D:
		fade_tween.tween_property(scorch_node, "transparency", 1.0, 1.2)
		fade_tween.parallel().tween_property(scorch_node, "scale", Vector3.ONE * 0.92, 1.2)
	elif scorch_node is Decal:
		fade_tween.tween_property(scorch_node, "modulate:a", 0.0, 1.2)
	fade_tween.tween_callback(scorch_node.queue_free)



static func clear_scorch_decals() -> void:
	for scorch_ref in _scorch_nodes:
		var scorch_obj: Object = scorch_ref.get_ref()
		if is_instance_valid(scorch_obj) and scorch_obj is Node:
			(scorch_obj as Node).queue_free()
	_scorch_nodes.clear()

static func free_after(node: Node, seconds: float) -> void:
	if not is_instance_valid(node) or not node.is_inside_tree():
		return
	# A node-owned tween is cancelled automatically if the effect is cleared early.
	var lifetime_tween := node.create_tween()
	lifetime_tween.tween_interval(maxf(0.01, seconds))
	lifetime_tween.tween_callback(node.queue_free)
