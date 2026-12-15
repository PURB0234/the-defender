extends Node

signal crash_impact(impact_pos: Vector3, hit_water: bool)

const FlightLanes = preload("res://scripts/helicopter_flight_lanes.gd")
const MAX_YAW_RATE: float = deg_to_rad(55.0)
const TILT_SMOOTHING: float = 4.5

var lane_index: int = -1
var progress: float = 0.0
var flight_speed: float = 20.0
var _target_speed: float = 20.0
var flight_mode: int = 0
var is_crashing: bool = false
var _root: Node3D
var _tilt_pivot: Node3D
var _main_rotor: Node3D
var _tail_rotor: Node3D
var _terrain: Node3D
var _previous_position: Vector3 = Vector3.ZERO
var _last_velocity: Vector3 = Vector3.ZERO
var _crash_velocity: Vector3 = Vector3.ZERO
var _crash_spin: Vector3 = Vector3.ZERO
var _crash_elapsed: float = 0.0
var _crash_impact_sent: bool = false
var _last_yaw_rate: float = 0.0

func configure(root: Node3D, tilt_pivot: Node3D, main_rotor: Node3D, tail_rotor: Node3D, terrain: Node3D) -> void:
	_root = root
	_tilt_pivot = tilt_pivot
	_main_rotor = main_rotor
	_tail_rotor = tail_rotor
	_terrain = terrain
	var bunker_pos := Vector3(0.0, _ground_height(0.0, 0.0) + 1.85, 0.0)
	var booking := FlightLanes.acquire(root, bunker_pos)
	lane_index = int(booking.get("lane", -1))
	progress = float(booking.get("progress", 0.0))
	_root.set("_heli_lane_progress", progress)
	if lane_index >= 0:
		var lane_point := FlightLanes.sample(lane_index, progress)
		_root.global_position = Vector3(lane_point.x, lane_point.y, lane_point.z)
		var ahead := FlightLanes.sample_ahead(lane_index, progress, 6.0)
		_root.rotation.y = atan2(-(ahead.x - lane_point.x), -(ahead.z - lane_point.z))
	_previous_position = _root.global_position

func set_flight_mode(mode: int, target_speed: float) -> void:
	flight_mode = mode
	_target_speed = maxf(0.0, target_speed)

func update_flight(delta: float, damage_stage: int = 0, target_pos: Vector3 = Vector3.ZERO) -> void:
	if is_crashing or lane_index < 0 or not is_instance_valid(_root):
		return
	flight_speed = lerpf(flight_speed, _target_speed, 1.0 - exp(-3.0 * delta))
	var curve_length := FlightLanes.length(lane_index)
	progress = fposmod(progress + flight_speed * delta, curve_length)
	_root.set("_heli_lane_progress", progress)
	var lane_point := FlightLanes.sample(lane_index, progress)
	var target_position := Vector3(lane_point.x, _ground_height(lane_point.x, lane_point.z) + lane_point.y, lane_point.z)
	_previous_position = _root.global_position
	_last_velocity = (target_position - _previous_position) / maxf(delta, 0.0001)
	_root.global_position = target_position

	var ahead := FlightLanes.sample_ahead(lane_index, progress, 6.0)
	var tangent := Vector3(ahead.x - lane_point.x, 0.0, ahead.z - lane_point.z).normalized()
	var desired_yaw := atan2(-tangent.x, -tangent.z)
	if target_pos != Vector3.ZERO:
		var to_target := target_pos - _root.global_position
		to_target.y = 0.0
		if to_target.length_squared() > 0.01:
			desired_yaw = atan2(-to_target.normalized().x, -to_target.normalized().z)
	var previous_yaw := _root.rotation.y
	_root.rotation.y = rotate_toward(previous_yaw, desired_yaw, MAX_YAW_RATE * delta)
	_root.rotation.x = 0.0
	_root.rotation.z = 0.0
	_last_yaw_rate = wrapf(_root.rotation.y - previous_yaw, -PI, PI) / maxf(delta, 0.0001)

	if is_instance_valid(_tilt_pivot):
		var pitch_target := deg_to_rad(-12.0)
		if flight_mode == 1:
			pitch_target = deg_to_rad(-13.0)
		elif flight_mode == 2:
			pitch_target = deg_to_rad(7.5)
		elif flight_mode == 4:
			pitch_target = deg_to_rad(-3.0)
		elif flight_mode == 3:
			pitch_target = deg_to_rad(-12.0)
		elif flight_speed < 4.0:
			pitch_target = deg_to_rad(-3.0)
		var bank_target := clampf(-_last_yaw_rate * (flight_speed / 18.0) * 0.45, deg_to_rad(-30.0), deg_to_rad(30.0))
		if damage_stage >= 2:
			pitch_target += sin(Time.get_ticks_msec() * 0.004) * deg_to_rad(1.1)
			bank_target += sin(Time.get_ticks_msec() * 0.003) * deg_to_rad(1.4)
		var blend := 1.0 - exp(-TILT_SMOOTHING * delta)
		_tilt_pivot.rotation.x = lerpf(_tilt_pivot.rotation.x, pitch_target, blend)
		_tilt_pivot.rotation.y = 0.0
		_tilt_pivot.rotation.z = lerpf(_tilt_pivot.rotation.z, bank_target, blend)
	_update_rotors(delta, 1.0)

func begin_crash() -> void:
	if is_crashing or _crash_impact_sent:
		return
	is_crashing = true
	release_lane()
	_crash_elapsed = 0.0
	_crash_velocity = _last_velocity
	_crash_velocity.y = minf(_crash_velocity.y, -1.5)
	_crash_spin = Vector3(0.0, 3.8, 0.0)
	if is_instance_valid(_tilt_pivot):
		_tilt_pivot.rotation.x = deg_to_rad(-34.0)
		_tilt_pivot.rotation.z = deg_to_rad(28.0)

func update_crash(delta: float) -> void:
	if not is_crashing or _crash_impact_sent or not is_instance_valid(_root):
		return
	_crash_elapsed += delta
	_crash_velocity.y -= 9.8 * delta
	_crash_velocity.x = move_toward(_crash_velocity.x, 0.0, 1.2 * delta)
	_crash_velocity.z = move_toward(_crash_velocity.z, 0.0, 1.2 * delta)
	_root.global_position += _crash_velocity * delta
	_root.rotation.y += 3.8 * delta
	if is_instance_valid(_tilt_pivot):
		var crash_blend := 1.0 - exp(-2.2 * delta)
		_tilt_pivot.rotation.x = lerpf(_tilt_pivot.rotation.x, deg_to_rad(-34.0), crash_blend)
		_tilt_pivot.rotation.z = lerpf(_tilt_pivot.rotation.z, deg_to_rad(28.0), crash_blend)
	_update_rotors(delta, lerpf(1.0, 0.12, clampf(_crash_elapsed / 4.5, 0.0, 1.0)))

	var surface_y := _ground_height(_root.global_position.x, _root.global_position.z)
	var hit_water := false
	if is_instance_valid(_terrain) and bool(_terrain.get("_has_ocean")) and _root.global_position.z > 44.0:
		surface_y = float(_terrain.get("_water_level"))
		hit_water = true
	var touched_surface := _root.global_position.y <= surface_y + 1.0
	var outside_map_timeout := _crash_elapsed >= 4.5
	if touched_surface or outside_map_timeout:
		_crash_impact_sent = true
		if touched_surface:
			_root.global_position.y = surface_y + 0.2
		crash_impact.emit(_root.global_position, hit_water)

func release_lane() -> void:
	if lane_index >= 0 and is_instance_valid(_root):
		FlightLanes.release(_root, lane_index)
	lane_index = -1

func _update_rotors(delta: float, ratio: float) -> void:
	if is_instance_valid(_main_rotor):
		_main_rotor.rotate_y(26.0 * delta * ratio)
	if is_instance_valid(_tail_rotor):
		_tail_rotor.rotate_x(54.0 * delta * ratio)

func _ground_height(x: float, z: float) -> float:
	if is_instance_valid(_terrain) and _terrain.has_method("get_terrain_height"):
		return float(_terrain.call("get_terrain_height", x, z))
	return 0.0

func _exit_tree() -> void:
	release_lane()
