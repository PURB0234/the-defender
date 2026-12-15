extends Node

signal crash_impact(impact_pos: Vector3, hit_water: bool)

const FlightLanes = preload("res://scripts/helicopter_flight_lanes.gd")
const MAX_YAW_RATE: float = deg_to_rad(52.0)
const MAP_LIMIT: float = 220.0
const MIN_GROUND_CLEARANCE: float = 14.0
const LEG_DURATION_MIN: float = 6.0
const LEG_DURATION_MAX: float = 11.0

var lane_index: int = -1
var progress: float = 0.0
var flight_speed: float = 24.0
var approach_speed: float = 30.0
var flight_mode: int = 0
var is_crashing: bool = false
var _root: Node3D
var _tilt_pivot: Node3D
var _main_rotor: Node3D
var _tail_rotor: Node3D
var _terrain: Node3D
var _bunker_pos: Vector3 = Vector3.ZERO
var _forward: Vector3 = Vector3(0.0, 0.0, -1.0)
var _velocity: Vector3 = Vector3.ZERO
var _acceleration: Vector3 = Vector3.ZERO
var _desired_velocity: Vector3 = Vector3.ZERO
var _target_speed: float = 24.0
var _flight_curve: Curve3D
var _curve_progress: float = 0.0
var _curve_length: float = 0.0
var _hover_anchor: Vector3 = Vector3.ZERO
var _hover_anchor_set: bool = false
var _leg_timer: float = 0.0
var _leg_duration: float = 8.0
var _last_requested_mode: int = 0
var _leg_arrived: bool = false
var _unstable_modifier: bool = false
var _time: float = 0.0
var _crash_velocity: Vector3 = Vector3.ZERO
var _crash_elapsed: float = 0.0
var _crash_impact_sent: bool = false
var _last_yaw_rate: float = 0.0

func configure(root: Node3D, tilt_pivot: Node3D, main_rotor: Node3D, tail_rotor: Node3D, terrain: Node3D, spawn_pos: Vector3) -> void:
	_root = root
	_tilt_pivot = tilt_pivot
	_main_rotor = main_rotor
	_tail_rotor = tail_rotor
	_terrain = terrain
	var bunker_ground := _ground_height(0.0, 0.0)
	_bunker_pos = Vector3(0.0, bunker_ground + 1.85, 0.0)
	_forward = Vector3(0.0, 0.0, 1.0) if is_instance_valid(_terrain) and bool(_terrain.get("_has_ocean")) else Vector3(0.0, 0.0, -1.0)
	var booking := FlightLanes.acquire(root, _bunker_pos)
	lane_index = int(booking.get("lane", -1))
	progress = float(booking.get("progress", 0.0))
	_root.set("_heli_lane_progress", progress)
	_root.global_position = spawn_pos if Vector2(spawn_pos.x, spawn_pos.z).length() > 1.0 else FlightLanes.generate_spawn(_bunker_pos, _terrain, _forward)
	_velocity = Vector3.ZERO
	_acceleration = Vector3.ZERO
	_previous_target(0)

func _previous_target(mode: int) -> void:
	if not is_instance_valid(_root):
		return
	_hover_anchor_set = false
	_hover_anchor = Vector3.ZERO
	_last_requested_mode = clampi(mode, 0, 4)
	_leg_timer = 0.0
	_leg_arrived = false
	_leg_duration = randf_range(11.0, 15.0) if _last_requested_mode == 2 else randf_range(LEG_DURATION_MIN, LEG_DURATION_MAX)
	var points := FlightLanes.generate_path(_root, _bunker_pos, _terrain, _forward, _last_requested_mode)
	_flight_curve = Curve3D.new()
	_flight_curve.bake_interval = 0.55
	for i in range(points.size()):
		var previous := points[maxi(0, i - 1)]
		var next := points[mini(points.size() - 1, i + 1)]
		var tangent := (next - previous) * 0.16
		_flight_curve.add_point(points[i], -tangent, tangent)
	_curve_progress = 0.0
	_curve_length = _flight_curve.get_baked_length()
	_hover_anchor_set = mode == 2 and not points.is_empty()
	if _hover_anchor_set:
		_hover_anchor = points[points.size() - 1]

func has_reached_maneuver_target() -> bool:
	return _leg_arrived

func request_new_maneuver(mode: int) -> void:
	if is_crashing or not is_instance_valid(_root):
		return
	_previous_target(mode)

func set_flight_mode(mode: int, target_speed: float) -> void:
	flight_mode = clampi(mode, 0, 4)
	_target_speed = maxf(0.0, target_speed)
	flight_speed = _target_speed

func set_unstable_modifier(enabled: bool) -> void:
	_unstable_modifier = enabled

func update_approach(delta: float, damage_stage: int = 0) -> bool:
	if is_crashing or not is_instance_valid(_root):
		return false
	_integrate_flight(delta, damage_stage, Vector3.ZERO, true)
	return _curve_progress >= _curve_length - 12.0

func update_flight(delta: float, damage_stage: int = 0, target_pos: Vector3 = Vector3.ZERO) -> void:
	if is_crashing or not is_instance_valid(_root):
		return
	_integrate_flight(delta, damage_stage, target_pos, false)

func _integrate_flight(delta: float, damage_stage: int, target_pos: Vector3, approaching: bool) -> void:
	if _flight_curve == null or _curve_length <= 0.1:
		_previous_target(0)
	_time += delta
	_leg_timer += delta
	var target: Vector3 = _current_target()
	var to_waypoint: Vector3 = target - _root.global_position
	var distance: float = to_waypoint.length()

	var direction: Vector3 = to_waypoint.normalized() if distance > 0.01 else Vector3.ZERO
	var remaining_leg_distance := maxf(0.0, _curve_length - _curve_progress)
	var speed_limit := approach_speed if approaching else _target_speed
	if flight_mode == 2 and not approaching:
		speed_limit = 23.0 if remaining_leg_distance > 22.0 else 4.0
	var braking_distance := remaining_leg_distance
	var braking_speed := sqrt(maxf(0.0, 2.0 * 7.0 * braking_distance))
	var desired_speed := minf(speed_limit, braking_speed)
	_desired_velocity = direction * desired_speed
	if flight_mode == 2 and not approaching and remaining_leg_distance < 20.0:
		_desired_velocity += Vector3(sin(_time * 0.72) * 0.38, sin(_time * 1.18) * 0.16, cos(_time * 0.63) * 0.34)
	_desired_velocity.y = clampf(_desired_velocity.y, -7.0, 7.0)

	# Soft 3D separation against all other active helicopters.
	_desired_velocity += _separation_steering() * 0.72
	var horizontal_accel := Vector3(_desired_velocity.x - _velocity.x, 0.0, _desired_velocity.z - _velocity.z) * 1.75
	var vertical_accel := (_desired_velocity.y - _velocity.y) * 1.55
	horizontal_accel = horizontal_accel.limit_length(15.0)
	vertical_accel = clampf(vertical_accel, -8.5, 8.5)
	_acceleration = horizontal_accel + Vector3.UP * vertical_accel
	_acceleration -= _velocity * 0.10
	_velocity += _acceleration * delta
	_velocity.x = clampf(_velocity.x, -42.0, 42.0)
	_velocity.z = clampf(_velocity.z, -42.0, 42.0)
	_velocity.y = clampf(_velocity.y, -12.0, 12.0)
	_root.global_position += _velocity * delta

	# Keep both the aircraft and its near-future trajectory clear of terrain.
	var pos := FlightLanes.constrain_point(_root.global_position, _bunker_pos, _forward)
	var clearance := MIN_GROUND_CLEARANCE
	var ground_now := _ground_height(pos.x, pos.z)
	var lookahead := FlightLanes.constrain_point(pos + _velocity * 1.25, _bunker_pos, _forward)
	var lookahead_floor := _ground_height(lookahead.x, lookahead.z) + clearance
	var required_y := maxf(ground_now + clearance, lookahead_floor)
	if pos.y < required_y:
		pos.y = required_y
		_velocity.y = maxf(_velocity.y, 0.0)
	_root.global_position = pos
	if _root is CharacterBody3D:
		var body := _root as CharacterBody3D
		body.velocity = _velocity
	_curve_progress = minf(_curve_length, _curve_progress + maxf(4.0, _velocity.length()) * delta)
	if not approaching:
		var leg_complete := _curve_progress >= _curve_length - 6.0
		var timed_relocation := _leg_timer >= _leg_duration
		if flight_mode == 2:
			if leg_complete:
				_leg_arrived = true
			elif timed_relocation and not _leg_arrived:
				_previous_target(2)
		elif leg_complete or timed_relocation:
			_previous_target(flight_mode if flight_mode != 0 else 0)
	progress += _velocity.length() * delta
	_root.set("_heli_lane_progress", progress)

	_update_heading_and_attitude(delta, target_pos, damage_stage)
	_update_rotors(delta, 1.0)

func _current_target() -> Vector3:
	if _flight_curve == null or _curve_length <= 0.1:
		return _bunker_pos + _forward * 110.0 + Vector3.UP * 32.0
	var sample_distance := minf(_curve_length, _curve_progress + 8.0)
	var target := _flight_curve.sample_baked(sample_distance)
	target.x = clampf(target.x, -MAP_LIMIT, MAP_LIMIT)
	target.z = clampf(target.z, -MAP_LIMIT, MAP_LIMIT)
	return target

func _separation_steering() -> Vector3:
	var steering := Vector3.ZERO
	if not is_inside_tree():
		return steering
	for candidate in get_tree().get_nodes_in_group("helicopters"):
		if candidate == _root or not is_instance_valid(candidate) or not (candidate is Node3D):
			continue
		var offset: Vector3 = _root.global_position - (candidate as Node3D).global_position
		var distance := offset.length()
		if distance > 0.01 and distance < 24.0:
			var weight := (24.0 - distance) / 24.0
			steering += offset.normalized() * weight * 11.0
	return steering.limit_length(12.0)

func _update_heading_and_attitude(delta: float, target_pos: Vector3, damage_stage: int) -> void:
	var heading_direction := _velocity
	if flight_mode in [0, 1, 2] and target_pos != Vector3.ZERO:
		heading_direction = target_pos - _root.global_position
	elif heading_direction.length_squared() < 0.25:
		heading_direction = _current_target() - _root.global_position
	heading_direction.y = 0.0
	if heading_direction.length_squared() > 0.001:
		var desired_yaw := atan2(-heading_direction.normalized().x, -heading_direction.normalized().z)
		if _unstable_modifier and fposmod(_time, 4.8) < 0.28:
			desired_yaw += sin(_time * 34.0) * deg_to_rad(1.0)
		var previous_yaw := _root.rotation.y
		var yaw_rate := MAX_YAW_RATE * (0.78 if _unstable_modifier else 1.0)
		_root.rotation.y = rotate_toward(previous_yaw, desired_yaw, yaw_rate * delta)
		_last_yaw_rate = wrapf(_root.rotation.y - previous_yaw, -PI, PI) / maxf(delta, 0.0001)

	if not is_instance_valid(_tilt_pivot):
		return
	var local_accel := _root.global_transform.basis.inverse() * _acceleration
	var pitch_target := clampf(local_accel.z * 0.030, deg_to_rad(-28.0), deg_to_rad(21.0))
	var bank_target := clampf(-local_accel.x * 0.044 - _last_yaw_rate * 0.18, deg_to_rad(-42.0), deg_to_rad(42.0))
	if flight_mode == 1:
		pitch_target -= deg_to_rad(5.0)
	elif flight_mode == 2 and _velocity.length() < 9.0:
		pitch_target = maxf(pitch_target, deg_to_rad(8.0))
	elif flight_mode in [3, 4]:
		bank_target = clampf(bank_target + signf(_last_yaw_rate if absf(_last_yaw_rate) > 0.05 else 1.0) * deg_to_rad(9.0), deg_to_rad(-42.0), deg_to_rad(42.0))
	if _unstable_modifier or damage_stage >= 2:
		pitch_target += sin(_time * 7.1) * deg_to_rad(1.6)
		bank_target += sin(_time * 5.3) * deg_to_rad(2.2)
	var turbulence_pitch := sin(_time * 1.7) * deg_to_rad(0.65) + sin(_time * 4.3) * deg_to_rad(0.22)
	var turbulence_roll := cos(_time * 1.35) * deg_to_rad(0.55) + sin(_time * 3.8) * deg_to_rad(0.20)
	var spring := 1.0 - exp(- (4.2 if _unstable_modifier else 5.6) * delta)
	_tilt_pivot.rotation.x = lerpf(_tilt_pivot.rotation.x, pitch_target + turbulence_pitch, spring)
	_tilt_pivot.rotation.y = sin(_time * 0.72) * deg_to_rad(0.22)
	_tilt_pivot.rotation.z = lerpf(_tilt_pivot.rotation.z, bank_target + turbulence_roll, spring)

func begin_crash() -> void:
	if is_crashing or _crash_impact_sent:
		return
	is_crashing = true
	release_lane()
	_crash_elapsed = 0.0
	_crash_velocity = _velocity
	_crash_velocity.y = minf(_crash_velocity.y, -1.5)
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
		var ground := float(_terrain.call("get_terrain_height", x, z))
		if bool(_terrain.get("_has_ocean")) and z > 38.0:
			ground = maxf(ground, float(_terrain.get("_water_level")))
		return ground
	return 0.0

func _exit_tree() -> void:
	release_lane()
