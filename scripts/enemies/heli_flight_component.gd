extends Node

signal crash_impact(impact_pos: Vector3, hit_water: bool)

const FlightLanes = preload("res://scripts/helicopter_flight_lanes.gd")
const MIN_GROUND_CLEARANCE: float = 14.0
const BRAKE_DECELERATION: float = 11.5

enum FlightPhase { TRANSIT, BRAKE_TO_HOVER, ALIGN_TO_BUNKER, ATTACK_HOLD, DISENGAGE, EVADE_BREAK }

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

func configure(root: Node3D, tilt_pivot: Node3D, main_rotor: Node3D, tail_rotor: Node3D, terrain: Node3D, spawn_pos: Vector3) -> void:
	_root = root
	_tilt_pivot = tilt_pivot
	_main_rotor = main_rotor
	_tail_rotor = tail_rotor
	_terrain = terrain
	var bunker_ground: float = _ground_height(0.0, 0.0)
	_bunker_pos = Vector3(0.0, bunker_ground + 1.85, 0.0)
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
	request_new_maneuver(0)
	var initial_direction: Vector3 = _target_pos - _root.global_position
	initial_direction.y = 0.0
	if initial_direction.length_squared() > 0.01:
		_root.rotation.y = _yaw_for_direction(initial_direction.normalized())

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
	if desired_direction.length_squared() > 0.001:
		var direction: Vector3 = desired_direction.normalized()
		var target_yaw: float = _yaw_for_direction(direction)
		var yaw_error: float = wrapf(target_yaw - _root.rotation.y, -PI, PI)
		_update_yaw(target_yaw, delta, _max_transit_yaw_speed)
		var abs_heading_error: float = absf(yaw_error)
		var forward: Vector3 = -_root.global_transform.basis.z
		forward.y = 0.0
		forward = forward.normalized()
		var throttle_target: float = _cruise_speed * (1.08 if evasive else 1.0)
		var acceleration_rate: float = 5.5 if abs_heading_error < deg_to_rad(15.0) else 3.8
		_forward_speed = move_toward(_forward_speed, throttle_target, acceleration_rate * delta)
		_velocity.x = forward.x * _forward_speed
		_velocity.z = forward.z * _forward_speed
		var desired_vertical_speed: float = clampf((_target_pos.y - _root.global_position.y) * 0.24, -5.5, 5.5)
		_velocity.y = move_toward(_velocity.y, desired_vertical_speed, 2.8 * delta)
		_acceleration = (_velocity - Vector3(_last_speed * forward.x, 0.0, _last_speed * forward.z)) / maxf(delta, 0.0001)
		_apply_attitude(delta, damage_stage, false, evasive)
		_last_speed = _forward_speed
		_advance_position(delta)
		_curve_progress = minf(_curve_length, _curve_progress + _forward_speed * delta)
		var remaining: float = Vector2(_target_pos.x - _root.global_position.x, _target_pos.z - _root.global_position.z).length()
		var dynamic_brake_distance: float = clampf((_forward_speed * _forward_speed) / (2.0 * BRAKE_DECELERATION) + 4.0, 22.0, 42.0)
		progress += _forward_speed * delta
		_root.set("_heli_lane_progress", progress)
		_update_rotors(delta, 1.0)
		return remaining <= dynamic_brake_distance
	_apply_attitude(delta, damage_stage, false, evasive)
	_advance_position(delta)
	_update_rotors(delta, 1.0)
	return false

func update_brake_to_hover(delta: float, damage_stage: int = 0) -> bool:
	if is_crashing or not is_instance_valid(_root):
		return false
	_time += delta
	var old_speed: float = _forward_speed
	_forward_speed = move_toward(_forward_speed, 0.0, BRAKE_DECELERATION * delta)
	var forward: Vector3 = -_root.global_transform.basis.z
	forward.y = 0.0
	forward = forward.normalized()
	_velocity.x = forward.x * _forward_speed
	_velocity.z = forward.z * _forward_speed
	_velocity.y = move_toward(_velocity.y, 0.0, 3.4 * delta)
	var deceleration: float = maxf(0.0, old_speed - _forward_speed) / maxf(delta, 0.0001)
	_yaw_velocity = move_toward(_yaw_velocity, 0.0, _yaw_acceleration * delta)
	_last_yaw_rate = _yaw_velocity
	_acceleration = -forward * deceleration
	_advance_position(delta)
	if _forward_speed <= 4.5:
		_hover_anchor = _root.global_position
	var flare_ratio: float = clampf(deceleration / BRAKE_DECELERATION, 0.0, 1.0)
	_apply_attitude(delta, damage_stage, true, false, flare_ratio)
	_last_speed = _forward_speed
	_update_rotors(delta, 1.0)
	return _forward_speed <= 4.5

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
	_flight_phase = clampi(phase, FlightPhase.TRANSIT, FlightPhase.EVADE_BREAK)

func get_forward_speed() -> float:
	return _forward_speed

func get_yaw_velocity() -> float:
	return _yaw_velocity

func _current_path_target() -> Vector3:
	if _flight_curve == null or _curve_length <= 0.1:
		return _target_pos
	var sample_distance: float = minf(_curve_length, _curve_progress + 12.0)
	return FlightLanes.constrain_point(_flight_curve.sample_baked(sample_distance), _bunker_pos, _forward)

func _update_hover_position(delta: float, creep_speed: float) -> void:
	var forward: Vector3 = -_root.global_transform.basis.z
	forward.y = 0.0
	forward = forward.normalized()
	var offset: Vector3 = _hover_anchor - _root.global_position
	offset.y = 0.0
	var correction: Vector3 = offset * 0.48
	if creep_speed != 0.0:
		correction += forward * creep_speed
	var desired_horizontal_velocity: Vector3 = correction.limit_length(3.2)
	_velocity.x = move_toward(_velocity.x, desired_horizontal_velocity.x, 2.8 * delta)
	_velocity.z = move_toward(_velocity.z, desired_horizontal_velocity.z, 2.8 * delta)
	_forward_speed = Vector2(_velocity.x, _velocity.z).length()
	_acceleration = Vector3.ZERO
	var bob: float = sin(_time * 0.83 + _random_phase) * 0.10
	var desired_y: float = _hover_anchor.y + bob
	_velocity.y = move_toward(_velocity.y, clampf((desired_y - _root.global_position.y) * 0.8, -0.8, 0.8), 1.0 * delta)
	_advance_position(delta)

func _update_yaw(target_yaw: float, delta: float, max_speed: float) -> void:
	var current_yaw: float = _root.rotation.y
	var yaw_error: float = wrapf(target_yaw - current_yaw, -PI, PI)
	var stopping_speed: float = sqrt(maxf(0.0, 2.0 * 1.8 * absf(yaw_error)))
	var desired_speed: float = signf(yaw_error) * minf(max_speed, stopping_speed)
	_yaw_velocity = move_toward(_yaw_velocity, desired_speed, _yaw_acceleration * delta)
	var previous_yaw: float = current_yaw
	_root.rotation.y = wrapf(current_yaw + _yaw_velocity * delta, -PI, PI)
	_last_yaw_rate = wrapf(_root.rotation.y - previous_yaw, -PI, PI) / maxf(delta, 0.0001)

func _apply_attitude(delta: float, damage_stage: int, braking: bool, evasive: bool, flare_ratio: float = 0.0) -> void:
	if not is_instance_valid(_tilt_pivot):
		return
	var forward_accel: float = _acceleration.dot(-_root.global_transform.basis.z)
	var pitch_target: float = clampf(-forward_accel * 0.010, deg_to_rad(-12.0), deg_to_rad(9.0))
	if braking:
		pitch_target = deg_to_rad(18.0) * flare_ratio
	elif _forward_speed > 4.0:
		pitch_target -= clampf(_forward_speed / maxf(_cruise_speed, 1.0), 0.0, 1.0) * deg_to_rad(3.5)
	var bank_factor: float = 0.08 if _flight_phase in [FlightPhase.ALIGN_TO_BUNKER, FlightPhase.ATTACK_HOLD] else 0.48
	var bank_limit: float = deg_to_rad(5.0) if _flight_phase in [FlightPhase.ALIGN_TO_BUNKER, FlightPhase.ATTACK_HOLD] else deg_to_rad(28.0)
	var bank_target: float = clampf(-_last_yaw_rate * bank_factor * _bank_aggressiveness, -bank_limit, bank_limit)
	if evasive:
		bank_target = clampf(bank_target + signf(_yaw_velocity) * deg_to_rad(5.0), deg_to_rad(-32.0), deg_to_rad(32.0))
	if damage_stage >= 2 or _unstable_modifier:
		pitch_target += sin(_time * 6.7) * deg_to_rad(1.1)
		bank_target += sin(_time * 4.9) * deg_to_rad(1.5)
	var spring: float = 1.0 - exp(-4.8 * delta)
	var turbulence_pitch: float = sin(_time * 1.3 + _random_phase) * deg_to_rad(0.32)
	var turbulence_roll: float = cos(_time * 1.1 + _random_phase) * deg_to_rad(0.38)
	_tilt_pivot.rotation.x = lerpf(_tilt_pivot.rotation.x, pitch_target + turbulence_pitch, spring)
	_tilt_pivot.rotation.z = lerpf(_tilt_pivot.rotation.z, bank_target + turbulence_roll, spring)
	_tilt_pivot.rotation.y = lerpf(_tilt_pivot.rotation.y, 0.0, spring)

func _advance_position(delta: float) -> void:
	_root.global_position += _velocity * delta
	var position_now: Vector3 = FlightLanes.constrain_point(_root.global_position, _bunker_pos, _forward)
	var ground_now: float = _ground_height(position_now.x, position_now.z)
	var lookahead: Vector3 = FlightLanes.constrain_point(position_now + _velocity * 1.0, _bunker_pos, _forward)
	var required_height: float = maxf(ground_now, _ground_height(lookahead.x, lookahead.z)) + MIN_GROUND_CLEARANCE
	if position_now.y < required_height:
		position_now.y = required_height
		_velocity.y = maxf(_velocity.y, 0.0)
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

func _exit_tree() -> void:
	release_lane()
