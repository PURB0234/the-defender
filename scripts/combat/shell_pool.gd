extends Node3D

# Small fixed pool for brass shell casings. Reuses nodes to avoid per-shot allocations.
const POOL_SIZE := 28
var _shells: Array[MeshInstance3D] = []
var _velocities: Array[Vector3] = []
var _rotations: Array[Vector3] = []
var _lifetimes: Array[float] = []
var _bounced: Array[bool] = []
var _cursor: int = 0

func _ready() -> void:
	var brass := StandardMaterial3D.new()
	brass.albedo_color = Color(0.72, 0.48, 0.16)
	brass.metallic = 0.82
	brass.roughness = 0.28
	for i in range(POOL_SIZE):
		var shell := MeshInstance3D.new()
		var mesh := CylinderMesh.new()
		mesh.top_radius = 0.035
		mesh.bottom_radius = 0.045
		mesh.height = 0.24
		mesh.radial_segments = 8
		shell.mesh = mesh
		shell.material_override = brass
		shell.visible = false
		add_child(shell)
		_shells.append(shell)
		_velocities.append(Vector3.ZERO)
		_rotations.append(Vector3.ZERO)
		_lifetimes.append(0.0)
		_bounced.append(false)

func eject(world_position: Vector3, direction: Vector3, large: bool = false) -> void:
	var index := _cursor
	_cursor = (_cursor + 1) % POOL_SIZE
	var shell := _shells[index]
	shell.visible = true
	shell.global_position = world_position
	shell.scale = Vector3.ONE * (2.4 if large else 1.0)
	shell.rotation = Vector3(randf_range(0.0, TAU), randf_range(0.0, TAU), randf_range(0.0, TAU))
	var side := direction.normalized()
	_velocities[index] = side * randf_range(2.0, 4.2) + Vector3.UP * randf_range(2.4, 4.0) + Vector3(randf_range(-0.5, 0.5), 0.0, randf_range(-0.5, 0.5))
	_rotations[index] = Vector3(randf_range(-16.0, 16.0), randf_range(-16.0, 16.0), randf_range(-16.0, 16.0))
	_lifetimes[index] = 2.2
	_bounced[index] = false

func clear_all() -> void:
	for i in range(_shells.size()):
		if is_instance_valid(_shells[i]):
			_shells[i].visible = false
		_velocities[i] = Vector3.ZERO
		_rotations[i] = Vector3.ZERO
		_lifetimes[i] = 0.0
		_bounced[i] = false
	_cursor = 0


func _process(delta: float) -> void:
	for i in range(POOL_SIZE):
		if _lifetimes[i] <= 0.0:
			continue
		var shell := _shells[i]
		_lifetimes[i] -= delta
		var velocity: Vector3 = _velocities[i]
		velocity.y -= 9.8 * delta
		_velocities[i] = velocity
		shell.global_position += velocity * delta
		shell.rotation += _rotations[i] * delta
		if shell.global_position.y <= 0.06:
			shell.global_position.y = 0.06
			if not _bounced[i]:
				velocity = _velocities[i]
				velocity.y = absf(velocity.y) * 0.28
				velocity.x *= 0.48
				velocity.z *= 0.48
				_velocities[i] = velocity
				_bounced[i] = true
			else:
				_velocities[i] = Vector3.ZERO
				_rotations[i] = _rotations[i] * 0.2
		if _lifetimes[i] <= 0.0:
			shell.visible = false
