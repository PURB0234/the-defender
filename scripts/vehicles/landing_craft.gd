extends AnimatableBody3D

enum MotionState { APPROACHING, BEACHING, RAMP_OPENING, BEACHED_OPEN }

const MODEL_PATH := "res://assets/models/vehicles/lcvp_24.glb"
const MODEL_SCALE := 1.2
const BOW_FORWARD_OFFSET := 6.2
const APPROACH_SPEED := 8.5
const RAMP_OPEN_DURATION := 1.1

var _terrain: Node3D
var _water_y: float = 0.0
var _shore_z: float = 0.0
var _stop_z: float = 0.0
var _time: float = 0.0
var _ramp_time: float = 0.0
var _state: MotionState = MotionState.APPROACHING
var _model: Node3D
var _ramp: Node3D
var _pulley_left: Node3D
var _pulley_right: Node3D
var _lug_left: Node3D
var _lug_right: Node3D
var _cable_left: MeshInstance3D
var _cable_right: MeshInstance3D

func _ready() -> void:
	sync_to_physics = true
	collision_layer = 0
	collision_mask = 0
	add_to_group("stage1_test_landing")

func launch_test_landing(terrain_ref: Node3D, lane_x: float, water_y: float) -> void:
	_terrain = terrain_ref
	_water_y = water_y
	_shore_z = float(_terrain.call("get_beachhead_shoreline_z", lane_x)) if is_instance_valid(_terrain) and _terrain.has_method("get_beachhead_shoreline_z") else 52.0
	_stop_z = _shore_z + BOW_FORWARD_OFFSET

	global_position = Vector3(lane_x, _water_y - 0.32, 130.0)
	rotation = Vector3.ZERO
	sync_to_physics = true

	var packed_model := load(MODEL_PATH) as PackedScene
	if packed_model == null:
		push_error("[Stage1_LCVP] Failed to load " + MODEL_PATH)
		return
	_model = packed_model.instantiate() as Node3D
	if not is_instance_valid(_model):
		push_error("[Stage1_LCVP] GLB did not instantiate as Node3D.")
		return
	_model.name = "LCVP24_Model"
	_model.scale = Vector3.ONE * MODEL_SCALE
	add_child(_model)

	_ramp = _model.find_child("Bow_Ramp_Pivot", true, false) as Node3D
	_pulley_left = _model.find_child("Cable_Pulley_L", true, false) as Node3D
	_pulley_right = _model.find_child("Cable_Pulley_R", true, false) as Node3D
	_lug_left = _model.find_child("Cable_Lug_L", true, false) as Node3D
	_lug_right = _model.find_child("Cable_Lug_R", true, false) as Node3D
	if is_instance_valid(_ramp):
		_ramp.rotation_degrees.x = 0.0
	if is_instance_valid(_pulley_left) and is_instance_valid(_lug_left):
		_cable_left = _create_cable("Winch_Cable_L")
	if is_instance_valid(_pulley_right) and is_instance_valid(_lug_right):
		_cable_right = _create_cable("Winch_Cable_R")

	print("[Stage1_LCVP] in_tree=%s pos=%s shore_z=%.1f stop_z=%.1f ramp_found=%s meshes=%d" % [
		str(is_inside_tree()), str(global_position), _shore_z, _stop_z,
		str(is_instance_valid(_ramp)), _count_meshes(_model)
	])

func _physics_process(delta: float) -> void:
	_time += delta
	match _state:
		MotionState.APPROACHING:
			global_position.z -= APPROACH_SPEED * delta
			global_position.y = _water_y - 0.32 + sin(_time * 2.2) * 0.08
			rotation.z = sin(_time * 1.7) * 0.03
			if global_position.z <= _stop_z:
				global_position.z = _stop_z
				_state = MotionState.BEACHING
		MotionState.BEACHING:
			global_position.z = _stop_z
			rotation.z = move_toward(rotation.z, 0.0, delta * 0.08)
			rotation.x = deg_to_rad(3.5)
			var bow_sand_y := _water_y
			if is_instance_valid(_terrain) and _terrain.has_method("get_terrain_height"):
				bow_sand_y = float(_terrain.call("get_terrain_height", global_position.x, _shore_z))
			global_position.y = maxf(_water_y - 0.25, bow_sand_y - 0.20)
			_state = MotionState.RAMP_OPENING
			_ramp_time = 0.0
		MotionState.RAMP_OPENING:
			_ramp_time = minf(RAMP_OPEN_DURATION, _ramp_time + delta)
			var ramp_weight := clampf(_ramp_time / RAMP_OPEN_DURATION, 0.0, 1.0)
			if is_instance_valid(_ramp):
				_ramp.rotation_degrees.x = lerpf(0.0, -92.5, ramp_weight)
			_update_cables()
			if ramp_weight >= 1.0:
				_state = MotionState.BEACHED_OPEN
		MotionState.BEACHED_OPEN:
			_update_cables()
	return

func _create_cable(cable_name: String) -> MeshInstance3D:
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
	add_child(cable)
	return cable

func _update_cables() -> void:
	_update_cable(_cable_left, _pulley_left, _lug_left)
	_update_cable(_cable_right, _pulley_right, _lug_right)

func _update_cable(cable: MeshInstance3D, start: Node3D, finish: Node3D) -> void:
	if not is_instance_valid(cable) or not is_instance_valid(start) or not is_instance_valid(finish):
		return
	var start_pos := start.global_position
	var end_pos := finish.global_position
	var cable_delta := end_pos - start_pos
	var cable_length := cable_delta.length()
	if cable_length <= 0.01:
		cable.visible = false
		return
	cable.visible = true
	cable.global_position = (start_pos + end_pos) * 0.5
	cable.look_at(end_pos, Vector3.UP)
	cable.rotate_object_local(Vector3.RIGHT, -PI * 0.5)
	cable.scale = Vector3(1.0, cable_length, 1.0)

func _count_meshes(root: Node) -> int:
	var count := 1 if root is MeshInstance3D and (root as MeshInstance3D).mesh != null else 0
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var mesh_node := node as MeshInstance3D
		if is_instance_valid(mesh_node) and mesh_node.mesh != null:
			count += 1
	return count
