extends CharacterBody3D

const VFX = preload("res://scripts/vfx.gd")
static var _pool: Array[Node3D] = []
const MAX_POOL_SIZE: int = 8

signal detonated(pos: Vector3, damage: float, intercepted: bool)

var hp: float = 32.0
var damage: float = 56.0
var target_position: Vector3 = Vector3.ZERO
var flight_speed: float = 35.0
var launch_delay: float = 0.15
var age: float = 0.0
var _active: bool = false
var _visual_ready: bool = false
var _body_mesh: MeshInstance3D = null
var _flame_mesh: MeshInstance3D = null
var _trail: GPUParticles3D = null

static func acquire(parent: Node) -> Node3D:
	if not is_instance_valid(parent):
		return null
	var missile: Node3D = null
	while not _pool.is_empty():
		var candidate: Variant = _pool.pop_back()
		if is_instance_valid(candidate) and (candidate as Node).get_parent() == parent:
			missile = candidate as Node3D
			break
	if missile == null:
		missile = (load("res://scripts/enemies/helicopter/helicopter_atgm.gd") as Script).new() as Node3D
		parent.add_child(missile)
	if not missile.is_in_group("enemies"):
		missile.add_to_group("enemies")
	return missile

func setup(start_pos: Vector3, target_pos: Vector3, speed_value: float, damage_value: float, _splash_radius: float) -> void:
	if not _visual_ready:
		_build_visual()
	_active = true
	hp = 32.0
	damage = damage_value
	flight_speed = clampf(speed_value, 32.0, 38.0)
	target_position = target_pos
	launch_delay = 0.15
	age = 0.0
	global_position = start_pos
	velocity = (target_pos - start_pos).normalized() * flight_speed + Vector3.DOWN * 1.8
	collision_layer = 2
	collision_mask = 1
	visible = true
	set_physics_process(true)
	if is_instance_valid(_trail):
		_trail.restart()
		_trail.emitting = true

func _build_visual() -> void:
	var collision := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 0.34
	collision.shape = sphere
	add_child(collision)
	_body_mesh = MeshInstance3D.new()
	var body := CylinderMesh.new()
	body.top_radius = 0.075
	body.bottom_radius = 0.11
	body.height = 0.82
	body.radial_segments = 8
	_body_mesh.rotation_degrees.x = 90.0
	_body_mesh.mesh = body
	var body_mat := StandardMaterial3D.new()
	body_mat.albedo_color = Color(0.26, 0.28, 0.25)
	body_mat.metallic = 0.72
	body_mat.roughness = 0.42
	_body_mesh.material_override = body_mat
	add_child(_body_mesh)
	_flame_mesh = MeshInstance3D.new()
	var flame := SphereMesh.new()
	flame.radius = 0.15
	flame.height = 0.42
	_flame_mesh.mesh = flame
	var flame_mat := StandardMaterial3D.new()
	flame_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flame_mat.albedo_color = Color(1.0, 0.32, 0.06)
	flame_mat.emission_enabled = true
	flame_mat.emission = Color(1.0, 0.22, 0.025)
	flame_mat.emission_energy_multiplier = 5.0
	_flame_mesh.material_override = flame_mat
	_flame_mesh.position.z = 0.48
	add_child(_flame_mesh)
	_trail = GPUParticles3D.new()
	_trail.amount = 20
	_trail.lifetime = 0.72
	_trail.explosiveness = 0.0
	_trail.emitting = false
	var process_mat := ParticleProcessMaterial.new()
	process_mat.direction = Vector3(0.0, 0.0, 1.0)
	process_mat.spread = 9.0
	process_mat.initial_velocity_min = 1.2
	process_mat.initial_velocity_max = 3.8
	process_mat.gravity = Vector3(0.0, 0.5, 0.0)
	process_mat.scale_min = 0.08
	process_mat.scale_max = 0.18
	process_mat.color = Color(0.66, 0.67, 0.66, 0.62)
	_trail.process_material = process_mat
	add_child(_trail)
	_visual_ready = true

func _physics_process(delta: float) -> void:
	if not _active:
		return
	age += delta
	launch_delay = maxf(0.0, launch_delay - delta)
	if launch_delay > 0.0:
		velocity.y -= 2.0 * delta
	else:
		var desired := (target_position - global_position).normalized()
		var current := velocity.normalized()
		velocity = current.lerp(desired, clampf(1.15 * delta, 0.0, 1.0)).normalized() * flight_speed
	var collision := move_and_collide(velocity * delta)
	if collision != null:
		_detonate(collision.get_position(), false)
		return
	if global_position.distance_to(target_position) <= 1.15 or age >= 7.0:
		_detonate(target_position, false)
		return
	if velocity.length_squared() > 0.01:
		look_at(global_position + velocity, Vector3.UP)

func take_damage(raw_damage: float, _armor_pen: float = 1.0, hit_position: Vector3 = Vector3.ZERO) -> bool:
	if not _active:
		return false
	hp -= maxf(0.0, raw_damage)
	if hp <= 0.0:
		_detonate(hit_position if hit_position != Vector3.ZERO else global_position, true)
		return true
	return false

func _detonate(pos: Vector3, intercepted: bool) -> void:
	if not _active:
		return
	_active = false
	set_physics_process(false)
	collision_layer = 0
	collision_mask = 0
	visible = false
	if is_in_group("enemies"):
		remove_from_group("enemies")
	if is_instance_valid(_trail):
		_trail.emitting = false
	VFX.spawn_explosion(get_parent(), pos, 4.5 if intercepted else 7.0)
	detonated.emit(pos, damage, intercepted)
	if _pool.size() < MAX_POOL_SIZE and is_instance_valid(get_parent()):
		_pool.append(self)
	else:
		queue_free()
