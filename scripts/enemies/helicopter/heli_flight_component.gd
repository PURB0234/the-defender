extends Node

signal crash_impact(impact_pos: Vector3, hit_water: bool)

const FlightLanes = preload("res://scripts/enemies/helicopter/helicopter_flight_lanes.gd")
const MIN_GROUND_CLEARANCE: float = 14.0
const BRAKE_DECELERATION: float = 11.5
const MAX_JERK: float = 13.0
const MAX_FORWARD_ACCEL: float = 6.2
const MAX_VERTICAL_ACCEL: float = 7.5
const MAX_CLIMB_RATE: float = 8.5
const MAX_DESCENT_RATE: float = 6.5
const ATTITUDE_OMEGA: float = 5.5
const ATTITUDE_DAMPING: float = 1.0

enum FlightPhase { INGRESS, TRANSIT, BRAKE_TO_HOVER, ALIGN_TO_BUNKER, ATTACK_HOLD, DISENGAGE, EVADE_BREAK }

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
var _target_pos: Vector3 = Vector3.ZERO
var _hover_anchor: Vector3 = Vector3.ZERO
var _flight_curve: Curve3D
var _curve_progress: float = 0.0
var _curve_length: float = 0.0
var _forward_speed: float = 0.0
var _vertical_speed: float = 0.0
var _pitch_rad: float = 0.0
var _pitch_vel: float = 0.0
var _roll_rad: float = 0.0
var _roll_vel: float = 0.0
var _forward_accel: float = 0.0
var _lateral_slip: float = 0.0
var _accel_ramp: float = 0.0
var _flinch_impulse: float = 0.0
var _separation_altitude: float = 0.0
var _yaw_velocity: float = 0.0
var _max_transit_yaw_speed: float = 0.9
var _max_hover_yaw_speed: float = 0.82
var _yaw_acceleration: float = 1.8
var _cruise_speed: float = 26.0
var _pivot_speed_mult: float = 1.0
var _bank_aggressiveness: float = 1.0
var _preferred_altitude_bias: float = 0.0
var _attack_dwell_min: float = 2.8
var _attack_dwell_max: float = 5.0
var _preferred_weapon_style: int = 0
var _slow_creep_attack: bool = false
var _creep_speed: float = 2.4
var _creep_sign: float = 1.0
var _aim_error: float = PI
var _unstable_modifier: bool = false
var _time: float = 0.0
var _last_yaw_rate: float = 0.0
var _last_speed: float = 0.0
var _crash_velocity: Vector3 = Vector3.ZERO
var _crash_elapsed: float = 0.0
var _crash_impact_sent: bool = false
var _random_phase: float = 0.0

func configure(root: Node3D, tilt_pivot: Node3D, main_rotor: Node3D, tail_rotor: Node3D, terrain: Node3D, spawn_pos: Vector3, bunker_position: Vector3 = Vector3.ZERO) -> void:
	_root = root
	_tilt_pivot = tilt_pivot
	_main_rotor = main_rotor
	_tail_rotor = tail_rotor
	_terrain = terrain
	var bunker_ground: float = _ground_height(bunker_position.x, bunker_position.z)
	_bunker_pos = bunker_position if bunker_position != Vector3.ZERO else Vector3(0.0, bunker_ground + 1.85, 0.0)
	_forward = Vector3(0.0, 0.0, 1.0) if is_instance_valid(_terrain) and bool(_terrain.get("_has_ocean")) else Vector3(0.0, 0.0, -1.0)
	var booking: Dictionary = FlightLanes.acquire(root, _bunker_pos)
	lane_index = int(booking.get("lane", -1))
	progress = float(booking.get("progress", 0.0))
	_root.set("_heli_lane_progress", progress)
	_root.global_position = spawn_pos if Vector2(spawn_pos.x, spawn_pos.z).length() > 1.0 else FlightLanes.generate_spawn(_bunker_pos, _terrain, _forward)
	_randomize_pilot_personality()
	_velocity = Vector3.ZERO
	_acceleration = Vector3.ZERO
	_forward_speed = 0.0
	_random_phase = randf_range(0.0, TAU)
	if is_instance_valid(_tilt_pivot):
		_pitch_rad = _tilt_pivot.rotation.x
		_roll_rad = _tilt_pivot.rotation.z
	request_new_maneuver(0)
	var initial_direction: Vector3 = _current_path_target() - _root.global_position
	initial_direction.y = 0.0
	if initial_direction.length_squared() > 0.01:
		_root.rotation.y = _yaw_for_direction(initial_direction.normalized())
	_forward_speed = randf_range(26.0, 34.0)
	var initial_forward: Vector3 = -_root.global_transform.basis.z
	initial_forward.y = 0.0
	initial_forward = initial_forward.normalized()
	_velocity = initial_forward * _forward_speed
	_velocity.y = 0.0
	_acceleration = Vector3.ZERO
	_forward_accel = 0.0
	_accel_ramp = 1.0
	_vertical_speed = 0.0
	_last_speed = _forward_speed
	_pitch_rad = deg_to_rad(-3.0)
	_pitch_vel = 0.0
	_roll_rad = 0.0
	_roll_vel = 0.0
	if is_instance_valid(_tilt_pivot):
		_tilt_pivot.rotation = Vector3(_pitch_rad, 0.0, _roll_rad)
	if _root is CharacterBody3D:
		(_root as CharacterBody3D).velocity = _velocity

func _randomize_pilot_personality() -> void:
	_cruise_speed = randf_range(22.0, 31.0)
	_pivot_speed_mult = randf_range(0.85, 1.18)
	_bank_aggressiveness = randf_range(0.85, 1.15)
	_max_hover_yaw_speed = clampf(randf_range(0.65, 1.05) * _pivot_speed_mult, 0.65, 1.05)
	_max_transit_yaw_speed = randf_range(0.75, 1.15)
	_yaw_acceleration = randf_range(1.4, 2.2)
	_preferred_altitude_bias = randf_range(-4.0, 4.0)
	_attack_dwell_min = randf_range(2.6, 3.4)
	_attack_dwell_max = randf_range(4.5, 5.2)
	_preferred_weapon_style = randi_range(0, 1)
	_slow_creep_attack = randf() < 0.20
	_creep_speed = randf_range(1.5, 3.5)
	_creep_sign = -1.0 if randf() < 0.5 else 1.0

func get_personality_profile() -> Dictionary:
	return {
		"cruise_speed": _cruise_speed,
		"pivot_speed_mult": _pivot_speed_mult,
		"bank_aggressiveness": _bank_aggressiveness,
		"preferred_altitude_bias": _preferred_altitude_bias,
		"attack_dwell_min": _attack_dwell_min,
		"attack_dwell_max": _attack_dwell_max,
		"preferred_weapon_style": _preferred_weapon_style,
		"slow_creep_attack": _slow_creep_attack,
		"creep_speed": _creep_speed,
		"creep_sign": _creep_sign
	}

func request_new_maneuver(mode: int = 0) -> void:
	if is_crashing or not is_instance_valid(_root):
		return
	flight_mode = clampi(mode, 0, 4)
	var points: Array[Vector3] = FlightLanes.generate_path(_root, _bunker_pos, _terrain, _forward, flight_mode)
	if points.size() < 2:
		return
	_accel_ramp = 0.0
	_flight_curve = Curve3D.new()
	_flight_curve.bake_interval = 0.65
	for i: int in range(points.size()):
		var previous: Vector3 = points[maxi(0, i - 1)]
		var next: Vector3 = points[mini(points.size() - 1, i + 1)]
		var tangent: Vector3 = (next - previous) * 0.13
		_flight_curve.add_point(points[i], -tangent, tangent)
	_curve_progress = 0.0
	_curve_length = _flight_curve.get_baked_length()
	_target_pos = points[points.size() - 1]
	_target_pos.y += _preferred_altitude_bias
	_target_pos.y = maxf(_target_pos.y, _ground_height(_target_pos.x, _target_pos.z) + MIN_GROUND_CLEARANCE)
	_hover_anchor = _target_pos
	_slow_creep_attack = randf() < 0.20
	_creep_speed = randf_range(1.5, 3.5)
	_creep_sign = -1.0 if randf() < 0.5 else 1.0

func get_attack_profile() -> Dictionary:
	return {
		"weapon_style": _preferred_weapon_style,
		"dwell_min": _attack_dwell_min,
		"dwell_max": _attack_dwell_max,
		"slow_creep": _slow_creep_attack,
		"creep_speed": _creep_speed,
		"creep_sign": _creep_sign
	}

func update_transit(delta: float, damage_stage: int = 0, evasive: bool = false) -> bool:
	if is_crashing or not is_instance_valid(_root):
		return false
	_time += delta
	var target: Vector3 = _current_path_target()
	var desired_direction: Vector3 = target - _root.global_position
	desired_direction.y = 0.0
	if desired_direction.length_squared() < 0.01:
		desired_direction = _target_pos - _root.global_position
		desired_direction.y = 0.0
	if desired_direction.length_squared() < 0.001:
		return false

	var direction: Vector3 = desired_direction.normalized()
	var target_yaw: float = _yaw_for_direction(direction)
	var yaw_error: float = wrapf(target_yaw - _root.rotation.y, -PI, PI)
	var abs_heading_error: float = absf(yaw_error)
	_update_yaw(target_yaw, delta, _max_transit_yaw_speed)

	# Tight turns bleed cruise speed smoothly; the nose remains the primary
	# propulsion axis, with only a small damped inertial sideslip.
	var turn_ratio: float = clampf(abs_heading_error / deg_to_rad(85.0), 0.0, 1.0)
	var turn_speed_factor: float = lerpf(1.0, 0.58, smoothstep(0.0, 1.0, turn_ratio))
	var throttle_target: float = _cruise_speed * (1.08 if evasive else 1.0) * turn_speed_factor
	_accel_ramp = move_toward(_accel_ramp, 1.0, delta / 0.52)
	var speed_error: float = throttle_target - _forward_speed
	var drag_accel: float = 0.00072 * _forward_speed * _forward_speed
	var desired_accel: float = clampf(speed_error * 1.35, -4.5, MAX_FORWARD_ACCEL) * _accel_ramp - drag_accel
	_forward_accel = move_toward(_forward_accel, desired_accel, MAX_JERK * delta)
	_forward_speed = maxf(0.0, _forward_speed + _forward_accel * delta)

	var forward: Vector3 = -_root.global_transform.basis.z
	forward.y = 0.0
	forward = forward.normalized()
	var right: Vector3 = _root.global_transform.basis.x
	right.y = 0.0
	right = right.normalized()
	_lateral_slip = move_toward(_lateral_slip, 0.0, (5.5 + _forward_speed * 0.08) * delta)
	var yaw_slip: float = clampf(_yaw_velocity * _forward_speed * 0.035, -1.1, 1.1)
	var horizontal_velocity: Vector3 = forward * _forward_speed + right * (_lateral_slip + yaw_slip)
	var previous_velocity: Vector3 = _velocity
	_velocity.x = horizontal_velocity.x
	_velocity.z = horizontal_velocity.z

	_update_separation_altitude(delta)
	var desired_altitude: float = _safe_altitude(target.y + _separation_altitude)
	_update_vertical_motion(delta, desired_altitude, false)
	_acceleration = (_velocity - previous_velocity) / maxf(delta, 0.0001)
	_apply_attitude(delta, damage_stage, false, evasive)
	_last_speed = _forward_speed
	_advance_position(delta)
	_curve_progress = minf(_curve_length, _curve_progress + _forward_speed * delta)
	var remaining: float = Vector2(_target_pos.x - _root.global_position.x, _target_pos.z - _root.global_position.z).length()
	var stopping_dist: float = (_forward_speed * _forward_speed) / maxf(2.0 * BRAKE_DECELERATION, 0.1)
	progress += _forward_speed * delta
	_root.set("_heli_lane_progress", progress)
	_update_rotors(delta, 1.0)
	var anti_orbit: bool = remaining <= 38.0 and abs_heading_error > deg_to_rad(70.0)
	return remaining <= stopping_dist + 8.0 or anti_orbit

func update_brake_to_hover(delta: float, damage_stage: int = 0) -> bool:
	if is_crashing or not is_instance_valid(_root):
		return false
	_time += delta
	var remaining: float = Vector2(_target_pos.x - _root.global_position.x, _target_pos.z - _root.global_position.z).length()
	var desired_speed: float = sqrt(2.0 * BRAKE_DECELERATION * maxf(remaining - 10.0, 0.0))
	desired_speed = minf(desired_speed, _forward_speed)
	var desired_accel: float = clampf((desired_speed - _forward_speed) * 2.2, -BRAKE_DECELERATION, 0.0)
	_forward_accel = move_toward(_forward_accel, desired_accel, MAX_JERK * delta)
	_forward_speed = maxf(0.0, _forward_speed + _forward_accel * delta)
	if _forward_speed < 0.08:
		_forward_speed = 0.0
		_forward_accel = 0.0

	var forward: Vector3 = -_root.global_transform.basis.z
	forward.y = 0.0
	forward = forward.normalized()
	var right: Vector3 = _root.global_transform.basis.x
	right.y = 0.0
	right = right.normalized()
	_lateral_slip = move_toward(_lateral_slip, 0.0, 7.0 * delta)
	var previous_velocity: Vector3 = _velocity
	_velocity.x = forward.x * _forward_speed + right.x * _lateral_slip
	_velocity.z = forward.z * _forward_speed + right.z * _lateral_slip
	_yaw_velocity = move_toward(_yaw_velocity, 0.0, _yaw_acceleration * delta)
	_last_yaw_rate = _yaw_velocity
	_update_vertical_motion(delta, _safe_altitude(_target_pos.y + _separation_altitude), false)
	_acceleration = (_velocity - previous_velocity) / maxf(delta, 0.0001)
	var local_forward_accel: float = _acceleration.dot(forward)
	var flare_ratio: float = clampf(maxf(0.0, -local_forward_accel) / BRAKE_DECELERATION, 0.0, 1.0)
	_apply_attitude(delta, damage_stage, true, false, flare_ratio)
	_last_speed = _forward_speed
	_advance_position(delta)
	_update_rotors(delta, 1.0)
	if _forward_speed <= 0.35:
		_hover_anchor = _root.global_position
		_forward_speed = 0.0
		_forward_accel = 0.0
		return true
	return false

func update_align_to_bunker(delta: float, damage_stage: int = 0) -> void:
	if is_crashing or not is_instance_valid(_root):
		return
	_time += delta
	_update_hover_position(delta, 0.0)
	var to_bunker: Vector3 = _bunker_pos - _root.global_position
	to_bunker.y = 0.0
	if to_bunker.length_squared() > 0.001:
		var target_yaw: float = _yaw_for_direction(to_bunker.normalized())
		_update_yaw(target_yaw, delta, _max_hover_yaw_speed)
		_aim_error = absf(wrapf(target_yaw - _root.rotation.y, -PI, PI))
	_apply_attitude(delta, damage_stage, false, false)
	_update_rotors(delta, 1.0)

func update_attack_hold(delta: float, damage_stage: int = 0) -> void:
	if is_crashing or not is_instance_valid(_root):
		return
	_time += delta
	var creep: float = _creep_speed * _creep_sign if _slow_creep_attack else 0.0
	_update_hover_position(delta, creep)
	var to_bunker: Vector3 = _bunker_pos - _root.global_position
	to_bunker.y = 0.0
	if to_bunker.length_squared() > 0.001:
		var target_yaw: float = _yaw_for_direction(to_bunker.normalized())
		_update_yaw(target_yaw, delta, _max_hover_yaw_speed * 0.62)
		_aim_error = absf(wrapf(target_yaw - _root.rotation.y, -PI, PI))
	_apply_attitude(delta, damage_stage, false, false)
	_update_rotors(delta, 1.0)

func is_aim_ready() -> bool:
	return _forward_speed < 3.5 and _aim_error <= deg_to_rad(8.0) and absf(_yaw_velocity) < 0.25

func is_combat_firing_allowed() -> bool:
	return _flight_phase == FlightPhase.ATTACK_HOLD and is_aim_ready()

var _flight_phase: int = FlightPhase.TRANSIT

func set_flight_phase(phase: int) -> void:
	_flight_phase = clampi(phase, FlightPhase.INGRESS, FlightPhase.EVADE_BREAK)

func get_forward_speed() -> float:
	return _forward_speed

func get_yaw_velocity() -> float:
	return _yaw_velocity

func _current_path_target() -> Vector3:
	if _flight_curve == null or _curve_length <= 0.1:
		return _target_pos
	var sample_distance: float = minf(_curve_length, _curve_progress + clampf(25.0 + _forward_speed * 0.35, 25.0, 40.0))
	return FlightLanes.constrain_point(_flight_curve.sample_baked(sample_distance), _bunker_pos, _forward)

func _update_hover_position(delta: float, creep_speed: float) -> void:
	var forward: Vector3 = -_root.global_transform.basis.z
	forward.y = 0.0
	forward = forward.normalized()
	var offset: Vector3 = _hover_anchor - _root.global_position
	offset.y = 0.0
	var correction: Vector3 = offset * 0.42
	if creep_speed != 0.0:
		correction += forward * creep_speed
	var desired_horizontal_velocity: Vector3 = correction.limit_length(3.4)
	var previous_velocity: Vector3 = _velocity
	_velocity.x = move_toward(_velocity.x, desired_horizontal_velocity.x, 2.8 * delta)
	_velocity.z = move_toward(_velocity.z, desired_horizontal_velocity.z, 2.8 * delta)
	_forward_speed = Vector2(_velocity.x, _velocity.z).length()
	_forward_accel = move_toward(_forward_accel, 0.0, MAX_JERK * delta)
	var bob: float = sin(_time * 0.72 + _random_phase) * 0.42
	var desired_y: float = _hover_anchor.y + bob
	_update_vertical_motion(delta, _safe_altitude(desired_y), true)
	_acceleration = (_velocity - previous_velocity) / maxf(delta, 0.0001)
	_advance_position(delta)

func _update_yaw(target_yaw: float, delta: float, max_speed: float) -> void:
	var current_yaw: float = _root.rotation.y
	var yaw_error: float = wrapf(target_yaw - current_yaw, -PI, PI)
	var abs_error: float = absf(yaw_error)
	var deadband: float = deg_to_rad(10.0)
	if abs_error < deadband:
		yaw_error *= smoothstep(0.0, deadband, abs_error)
	var stopping_speed: float = sqrt(maxf(0.0, 2.0 * 1.8 * absf(yaw_error)))
	var desired_speed: float = signf(yaw_error) * minf(max_speed, stopping_speed)
	var bank_establishment: float = clampf(absf(_roll_rad) / deg_to_rad(30.0), 0.0, 1.0)
	var turn_authority: float = lerpf(0.82, 1.0, bank_establishment)
	desired_speed *= turn_authority
	_yaw_velocity = move_toward(_yaw_velocity, desired_speed, _yaw_acceleration * delta)
	var previous_yaw: float = current_yaw
	_root.rotation.y = wrapf(current_yaw + _yaw_velocity * delta, -PI, PI)
	_last_yaw_rate = wrapf(_root.rotation.y - previous_yaw, -PI, PI) / maxf(delta, 0.0001)

func _update_vertical_motion(delta: float, desired_altitude: float, hovering: bool) -> void:
	var altitude_error: float = desired_altitude - _root.global_position.y
	var desired_vertical_speed: float = clampf(altitude_error * 0.85, -MAX_DESCENT_RATE, MAX_CLIMB_RATE)
	if hovering:
		desired_vertical_speed = clampf(altitude_error * 0.95, -1.1, 1.1)
	var desired_vertical_accel: float = clampf((desired_vertical_speed - _vertical_speed) * 2.0, -MAX_VERTICAL_ACCEL, MAX_VERTICAL_ACCEL)
	_vertical_speed = move_toward(_vertical_speed, _vertical_speed + desired_vertical_accel * delta, MAX_VERTICAL_ACCEL * delta)
	_vertical_speed = clampf(_vertical_speed, -MAX_DESCENT_RATE, MAX_CLIMB_RATE)
	_velocity.y = _vertical_speed

func _safe_altitude(base_altitude: float) -> float:
	var current: Vector3 = _root.global_position
	var ground_now: float = _ground_height_for_clearance(current.x, current.z)
	var lookahead_x: float = current.x + _velocity.x * 1.5
	var lookahead_z: float = current.z + _velocity.z * 1.5
	var ground_ahead: float = _ground_height_for_clearance(lookahead_x, lookahead_z)
	var clearance_altitude: float = maxf(ground_now, ground_ahead) + MIN_GROUND_CLEARANCE
	return maxf(base_altitude, clearance_altitude)

func _update_separation_altitude(delta: float) -> void:
	var desired_offset: float = 0.0
	if is_instance_valid(_root) and _root.is_inside_tree():
		var nearest_distance: float = 44.0
		var nearest_instance_id: int = -1
		for candidate: Node in _root.get_tree().get_nodes_in_group("helicopters"):
			if candidate == _root or not is_instance_valid(candidate) or not (candidate is Node3D):
				continue
			var other: Node3D = candidate as Node3D
			var distance: float = Vector2(other.global_position.x - _root.global_position.x, other.global_position.z - _root.global_position.z).length()
			if distance < nearest_distance:
				nearest_distance = distance
				nearest_instance_id = other.get_instance_id()
		if nearest_distance < 44.0 and nearest_instance_id >= 0:
			var separation_sign: float = 1.0 if _root.get_instance_id() < nearest_instance_id else -1.0
			desired_offset = separation_sign * lerpf(8.0, 14.0, 1.0 - nearest_distance / 44.0)
	_separation_altitude = move_toward(_separation_altitude, desired_offset, 2.0 * delta)

func add_flinch_impulse(amount: float) -> void:
	_flinch_impulse = clampf(_flinch_impulse + amount, -deg_to_rad(3.0), deg_to_rad(3.0))

func _apply_attitude(delta: float, damage_stage: int, braking: bool, evasive: bool, flare_ratio: float = 0.0) -> void:
	if not is_instance_valid(_tilt_pivot):
		return
	var forward: Vector3 = -_root.global_transform.basis.z
	var forward_accel: float = _acceleration.dot(forward)
	var pitch_target: float = clampf(-forward_accel * 0.010, deg_to_rad(-12.0), deg_to_rad(9.0))
	if braking:
		pitch_target = deg_to_rad(15.0) * clampf(flare_ratio, 0.0, 1.0)
	elif _forward_speed < 10.0 and _flight_phase in [FlightPhase.INGRESS, FlightPhase.TRANSIT, FlightPhase.DISENGAGE, FlightPhase.EVADE_BREAK]:
		var pitch_lead: float = deg_to_rad(7.0) * (1.0 - _accel_ramp)
		pitch_target = minf(pitch_target, -pitch_lead)
	elif _forward_speed > 4.0:
		pitch_target -= clampf(_forward_speed / maxf(_cruise_speed, 1.0), 0.0, 1.0) * deg_to_rad(3.5)

	# Positive yaw is a left turn in this -Z-forward coordinate system.
	# Positive TiltPivot Z lowers the left wing, so coordinated bank is positive.
	var bank_limit: float = deg_to_rad(36.0)
	var bank_target: float = atan2(_forward_speed * _last_yaw_rate, 9.81) * _bank_aggressiveness
	var speed_blend: float = smoothstep(2.0, 12.0, _forward_speed)
	bank_target = clampf(bank_target, -bank_limit, bank_limit) * speed_blend
	if _flight_phase in [FlightPhase.ALIGN_TO_BUNKER, FlightPhase.ATTACK_HOLD]:
		bank_target *= 0.12
	if evasive:
		bank_target = clampf(bank_target + signf(_yaw_velocity) * deg_to_rad(4.0), -deg_to_rad(36.0), deg_to_rad(36.0))
	if damage_stage >= 2 or _unstable_modifier:
		pitch_target += sin(_time * 6.7) * deg_to_rad(0.65)
		bank_target += sin(_time * 4.9) * deg_to_rad(0.85)
	_flinch_impulse = move_toward(_flinch_impulse, 0.0, deg_to_rad(10.0) * delta)
	pitch_target += _flinch_impulse * 0.25
	bank_target += _flinch_impulse

	var omega: float = ATTITUDE_OMEGA
	var pitch_accel: float = omega * omega * (pitch_target - _pitch_rad) - 2.0 * ATTITUDE_DAMPING * omega * _pitch_vel
	var roll_accel: float = omega * omega * (bank_target - _roll_rad) - 2.0 * ATTITUDE_DAMPING * omega * _roll_vel
	_pitch_vel += pitch_accel * delta
	_roll_vel += roll_accel * delta
	_pitch_rad += _pitch_vel * delta
	_roll_rad += _roll_vel * delta
	_tilt_pivot.rotation.x = _pitch_rad
	_tilt_pivot.rotation.z = _roll_rad
	_tilt_pivot.rotation.y = move_toward(_tilt_pivot.rotation.y, 0.0, omega * delta)

func _advance_position(delta: float) -> void:
	_root.global_position += _velocity * delta
	var position_now: Vector3 = FlightLanes.constrain_point(_root.global_position, _bunker_pos, _forward)
	# Terrain clearance is handled by the predictive collective controller.
	# Do not hard-clamp Y here: that caused visible hill-following pops.
	_root.global_position = position_now
	if _root is CharacterBody3D:
		(_root as CharacterBody3D).velocity = _velocity

func _yaw_for_direction(direction: Vector3) -> float:
	return atan2(-direction.x, -direction.z)

func set_unstable_modifier(enabled: bool) -> void:
	_unstable_modifier = enabled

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
		var crash_blend: float = 1.0 - exp(-2.2 * delta)
		_tilt_pivot.rotation.x = lerpf(_tilt_pivot.rotation.x, deg_to_rad(-34.0), crash_blend)
		_tilt_pivot.rotation.z = lerpf(_tilt_pivot.rotation.z, deg_to_rad(28.0), crash_blend)
	_update_rotors(delta, lerpf(1.0, 0.12, clampf(_crash_elapsed / 4.5, 0.0, 1.0)))
	var surface_y: float = _ground_height(_root.global_position.x, _root.global_position.z)
	var hit_water: bool = false
	if is_instance_valid(_terrain) and bool(_terrain.get("_has_ocean")) and _root.global_position.z > 44.0:
		surface_y = float(_terrain.get("_water_level"))
		hit_water = true
	var touched_surface: bool = _root.global_position.y <= surface_y + 1.0
	var outside_map_timeout: bool = _crash_elapsed >= 4.5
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
		var ground: float = float(_terrain.call("get_terrain_height", x, z))
		if bool(_terrain.get("_has_ocean")) and z > 38.0:
			ground = maxf(ground, float(_terrain.get("_water_level")))
		return ground
	return 0.0

func _ground_height_for_clearance(x: float, z: float) -> float:
	var sample_x: float = clampf(x, -235.0, 235.0)
	var sample_z: float = clampf(z, -235.0, 235.0)
	return _ground_height(sample_x, sample_z)

func _exit_tree() -> void:
	release_lane()
