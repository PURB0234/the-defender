extends RefCounted

# ==============================================================================
# ENEMIES / LCVP — HP BAR, DAMAGE PARTICLES, WINCH CABLES, JOLT DEBRIS & LEGACY
# ==============================================================================

const EnemyMeshes = preload("res://scripts/enemies/shared/enemy_meshes.gd")

const HP_BAR_WIDTH: float = 4.8
const HP_BAR_HEIGHT: float = 0.16
const HP_BAR_OFFSET: Vector3 = Vector3(0.0, 4.7, 0.0)
const HP_BAR_BACKGROUND_DEPTH: float = 0.055
const HP_BAR_FILL_DEPTH: float = 0.07
const DAMAGE_PARTICLE_OFFSET: Vector3 = Vector3(0.0, 2.2, 0.0)
const DAMAGE_PARTICLE_EMISSION_RADIUS: float = 0.85
const DAMAGE_PARTICLE_SPREAD: float = 32.0
const DAMAGE_PARTICLE_UPWARD_GRAVITY: float = 1.5
const SMOKE_PARTICLE_AMOUNT: int = 10
const SMOKE_PARTICLE_LIFETIME: float = 2.8
const SMOKE_VELOCITY_MIN: float = 0.7
const SMOKE_VELOCITY_MAX: float = 1.4
const SMOKE_SCALE_MIN: float = 0.55
const SMOKE_SCALE_MAX: float = 1.25
const FIRE_PARTICLE_AMOUNT: int = 16
const FIRE_PARTICLE_LIFETIME: float = 1.1
const FIRE_VELOCITY_MIN: float = 1.5
const FIRE_VELOCITY_MAX: float = 3.0
const FIRE_SCALE_MIN: float = 0.22
const FIRE_SCALE_MAX: float = 0.72
const DAMAGE_PARTICLE_QUAD_SIZE: float = 0.8

static func build_hp_bar(parent: Node3D) -> MeshInstance3D:
	var bar_root := Node3D.new()
	bar_root.name = "HullHPBar"
	bar_root.position = HP_BAR_OFFSET
	parent.add_child(bar_root)

	var background := MeshInstance3D.new()
	background.name = "Background"
	var background_mesh := BoxMesh.new()
	background_mesh.size = Vector3(HP_BAR_WIDTH, HP_BAR_HEIGHT, HP_BAR_BACKGROUND_DEPTH)
	background.mesh = background_mesh
	var background_material := StandardMaterial3D.new()
	background_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	background_material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	background_material.albedo_color = Color(0.035, 0.045, 0.04, 0.88)
	background_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	background.material_override = background_material
	bar_root.add_child(background)

	var fill := MeshInstance3D.new()
	fill.name = "Fill"
	var fill_mesh := BoxMesh.new()
	fill_mesh.size = Vector3(HP_BAR_WIDTH, HP_BAR_HEIGHT * 0.72, HP_BAR_FILL_DEPTH)
	fill.mesh = fill_mesh
	var fill_material := StandardMaterial3D.new()
	fill_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fill_material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	fill_material.albedo_color = Color(0.18, 0.88, 0.30, 0.96)
	fill_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fill.material_override = fill_material
	bar_root.add_child(fill)
	return fill

static func update_hp_bar(fill: MeshInstance3D, hp: float, max_hp: float) -> void:
	if not is_instance_valid(fill):
		return
	var ratio: float = clampf(hp / maxf(max_hp, 1.0), 0.0, 1.0)
	fill.scale.x = maxf(ratio, 0.001)
	fill.position.x = -HP_BAR_WIDTH * (1.0 - ratio) * 0.5
	fill.visible = true

static func create_smoke_particles(parent: Node3D) -> GPUParticles3D:
	return _create_damage_particles(
		parent,
		"Hull_Damage_Smoke",
		Color(0.20, 0.22, 0.21, 0.72),
		SMOKE_PARTICLE_AMOUNT,
		SMOKE_PARTICLE_LIFETIME,
		SMOKE_VELOCITY_MIN,
		SMOKE_VELOCITY_MAX,
		SMOKE_SCALE_MIN,
		SMOKE_SCALE_MAX
	)

static func create_fire_particles(parent: Node3D) -> GPUParticles3D:
	return _create_damage_particles(
		parent,
		"Hull_Damage_Fire",
		Color(1.0, 0.31, 0.055, 0.95),
		FIRE_PARTICLE_AMOUNT,
		FIRE_PARTICLE_LIFETIME,
		FIRE_VELOCITY_MIN,
		FIRE_VELOCITY_MAX,
		FIRE_SCALE_MIN,
		FIRE_SCALE_MAX
	)

static func _create_damage_particles(
	parent: Node3D,
	particle_name: String,
	particle_color: Color,
	particle_amount: int,
	particle_lifetime: float,
	velocity_min: float,
	velocity_max: float,
	scale_min: float,
	scale_max: float
) -> GPUParticles3D:
	var particles := GPUParticles3D.new()
	particles.name = particle_name
	particles.amount = particle_amount
	particles.lifetime = particle_lifetime
	particles.position = DAMAGE_PARTICLE_OFFSET
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var process_material := ParticleProcessMaterial.new()
	process_material.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	process_material.emission_sphere_radius = DAMAGE_PARTICLE_EMISSION_RADIUS
	process_material.direction = Vector3.UP
	process_material.spread = DAMAGE_PARTICLE_SPREAD
	process_material.initial_velocity_min = velocity_min
	process_material.initial_velocity_max = velocity_max
	process_material.gravity = Vector3(0.0, DAMAGE_PARTICLE_UPWARD_GRAVITY, 0.0)
	process_material.scale_min = scale_min
	process_material.scale_max = scale_max
	process_material.color = particle_color
	particles.process_material = process_material
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * DAMAGE_PARTICLE_QUAD_SIZE
	var particle_material := StandardMaterial3D.new()
	particle_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	particle_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	particle_material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	particle_material.albedo_color = Color.WHITE
	quad.material = particle_material
	particles.draw_pass_1 = quad
	parent.add_child(particles)
	particles.emitting = true
	return particles

static func create_cable(parent: Node3D, cable_name: String) -> MeshInstance3D:
	var cable := MeshInstance3D.new()
	cable.name = cable_name
	var cylinder := CylinderMesh.new()
	cylinder.top_radius = 0.018
	cylinder.bottom_radius = 0.018
	cylinder.height = 1.0
	cylinder.radial_segments = 6
	cable.mesh = cylinder
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.12, 0.13, 0.13)
	material.metallic = 0.78
	material.roughness = 0.72
	cable.material_override = material
	cable.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(cable)
	return cable

static func update_cable(cable: MeshInstance3D, start: Node3D, finish: Node3D) -> void:
	if not is_instance_valid(cable) or not is_instance_valid(start) or not is_instance_valid(finish):
		return
	var start_pos: Vector3 = start.global_position
	var end_pos: Vector3 = finish.global_position
	var delta_pos: Vector3 = end_pos - start_pos
	var cable_length: float = delta_pos.length()
	if cable_length <= 0.01:
		cable.visible = false
		return
	cable.visible = true
	cable.global_position = (start_pos + end_pos) * 0.5
	cable.look_at(end_pos, Vector3.UP)
	cable.rotate_object_local(Vector3.RIGHT, -PI * 0.5)
	cable.scale = Vector3(1.0, cable_length, 1.0)

static func spawn_jolt_debris(parent_world: Node, tree: SceneTree, origin_pos: Vector3) -> void:
	if not is_instance_valid(parent_world) or tree == null:
		return
	var debris_material := StandardMaterial3D.new()
	debris_material.albedo_color = Color(0.20, 0.23, 0.21)
	debris_material.metallic = 0.52
	debris_material.roughness = 0.78
	for i in range(9):
		var chunk := RigidBody3D.new()
		chunk.name = "LCVP_Debris_%02d" % i
		chunk.collision_layer = 0
		chunk.collision_mask = 1
		chunk.mass = 0.8
		var sx: float = randf_range(0.35, 0.85)
		var sy: float = randf_range(0.18, 0.48)
		var sz: float = randf_range(0.35, 0.95)
		var shape := BoxShape3D.new()
		shape.size = Vector3(sx, sy, sz)
		var collider := CollisionShape3D.new()
		collider.shape = shape
		chunk.add_child(collider)
		var mesh_node := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = shape.size
		mesh.material = debris_material
		mesh_node.mesh = mesh
		chunk.add_child(mesh_node)
		parent_world.add_child(chunk)
		chunk.global_position = origin_pos + Vector3(randf_range(-3.5, 3.5), randf_range(0.5, 2.6), randf_range(-5.0, 5.0))
		var impulse: Vector3 = Vector3(randf_range(-1.0, 1.0), randf_range(0.45, 1.5), randf_range(-1.0, 1.0)).normalized() * randf_range(3.0, 7.0)
		chunk.apply_central_impulse(impulse)
		var cleanup_timer: SceneTreeTimer = tree.create_timer(4.5)
		cleanup_timer.timeout.connect(chunk.queue_free)

# Fallback builder untuk EnemyType.LANDING_CRAFT legacy pada enemy.gd
static func build_legacy_procedural(visual_root: Node3D, col: CollisionShape3D) -> Dictionary:
	var box := BoxShape3D.new()
	box.size = Vector3(9.8, 4.8, 18.5)
	col.shape = box
	col.position = Vector3(0.0, 1.75, 0.0)
	var parts: Dictionary = EnemyMeshes.build_landing_craft(visual_root)
	return {
		"ramp": parts.get("ramp") as Node3D,
		"gun": parts.get("gun") as Node3D,
	}
