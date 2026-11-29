extends Node3D

# Proyektil 3D untuk Meriam (Cannon), Rudal Pencari Target (Homing Missile), dan Mortir (Arc).

const VFX = preload("res://scripts/vfx.gd")

signal exploded(pos: Vector3, radius: float, damage: float, armor_pen: float)

var velocity: Vector3 = Vector3.ZERO
var gravity_scale: float = 0.0
var damage: float = 100.0
var splash_radius: float = 8.0
var armor_pen: float = 1.0
var homing_target: Node3D = null
var homing_turn_rate: float = 6.5
var speed: float = 60.0
var lifetime: float = 6.0
var _smoke_timer: float = 0.0
var _exploded: bool = false

func setup(
	start_pos: Vector3,
	dir: Vector3,
	p_speed: float,
	p_damage: float,
	p_splash: float,
	p_armor_pen: float,
	p_gravity: float = 0.0,
	p_homing_target: Node3D = null,
	p_color: Color = Color(1.0, 0.65, 0.15)
) -> void:
	global_position = start_pos
	speed = p_speed
	velocity = dir.normalized() * speed
	damage = p_damage
	splash_radius = p_splash
	armor_pen = p_armor_pen
	gravity_scale = p_gravity
	homing_target = p_homing_target
	_build_visual(p_color)

func _build_visual(color: Color) -> void:
	var body := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.12
	cyl.bottom_radius = 0.18
	cyl.height = 1.15
	body.mesh = cyl
	body.rotation_degrees.x = 90.0
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.28, 0.30, 0.24)
	body.material_override = mat
	add_child(body)

	var glow := MeshInstance3D.new()
	var sp := SphereMesh.new()
	sp.radius = 0.22
	sp.height = 0.44
	glow.mesh = sp
	glow.position = Vector3(0.0, 0.0, 0.62)
	var gmat := StandardMaterial3D.new()
	gmat.albedo_color = color
	gmat.emission_enabled = true
	gmat.emission = color
	gmat.emission_energy_multiplier = 3.0
	gmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.material_override = gmat
	add_child(glow)

func _physics_process(delta: float) -> void:
	if _exploded:
		return
	lifetime -= delta
	if lifetime <= 0.0:
		_detonate(global_position)
		return

	# Homing tracking untuk Rudal
	if homing_target != null and is_instance_valid(homing_target):
		var target_pos: Vector3 = homing_target.global_position + Vector3(0.0, 1.2, 0.0)
		var desired_dir := (target_pos - global_position).normalized()
		var cur_dir := velocity.normalized()
		var new_dir := cur_dir.lerp(desired_dir, clampf(homing_turn_rate * delta, 0.0, 1.0)).normalized()
		velocity = new_dir * speed
		if global_position.distance_to(target_pos) < 2.4:
			_detonate(target_pos)
			return

	if gravity_scale > 0.0:
		velocity.y -= 26.0 * gravity_scale * delta

	var next_pos := global_position + velocity * delta

	# Cek tabrakan sepanjang lintasan frame ini (Layer 1 = World, Layer 2 = Enemies)
	var query := PhysicsRayQueryParameters3D.create(global_position, next_pos, 3)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		_detonate(hit.position)
		return

	if next_pos.y <= 0.05:
		_detonate(Vector3(next_pos.x, 0.1, next_pos.z))
		return

	global_position = next_pos
	if velocity.length_squared() > 0.1:
		var look_target := global_position + velocity
		if absf(velocity.normalized().dot(Vector3.UP)) < 0.99:
			look_at(look_target, Vector3.UP)

	_smoke_timer -= delta
	if _smoke_timer <= 0.0:
		_smoke_timer = 0.045
		VFX.spawn_smoke_puff(get_parent(), global_position)

func _detonate(pos: Vector3) -> void:
	if _exploded:
		return
	_exploded = true
	VFX.spawn_explosion(get_parent(), pos, splash_radius)
	exploded.emit(pos, splash_radius, damage, armor_pen)
	queue_free()
