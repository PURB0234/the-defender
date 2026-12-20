extends Node

const DEBUG_LOGS: bool = false

signal attack_salvo_finished()

const ProjectileScript = preload("res://scripts/projectile.gd")
const VFX = preload("res://scripts/vfx.gd")
const ATGMScript = preload("res://scripts/enemies/helicopter/helicopter_atgm.gd")

var _heli: Node3D = null
var _flight_component: Node = null
var _model: Node3D = null
var _sfx: Node = null
var _hardpoints: Dictionary = {}
var _active: bool = false
var _gun_timer: float = 0.0
var _gun_shots_left: int = 0
var _gun_burst_cooldown: float = 0.0
var _bursts_left: int = 0
var _rocket_timer: float = 0.0
var _rocket_cooldown: float = 0.0
var _rockets_left: int = 0
var _rocket_side: int = 0
var _atgm_lock_timer: float = 0.0
var _atgm_cooldown: float = 0.0
var _atgm_active: bool = false
var _atgm_side: int = 0
var _lock_beep_timer: float = 0.0
var _attack_elapsed: float = 0.0
var _lock_indicator: MeshInstance3D = null
var _chin_gun_pivot: Node3D = null
var _chin_gun_base_rotation: Vector3 = Vector3.ZERO
var _salvo_finished_emitted: bool = true

func setup(heli: Node3D, _pivot_node: Node3D, model: Node3D, sfx_node: Node = null) -> void:
	_heli = heli
	_model = model
	_sfx = sfx_node
	_build_hardpoints()

func set_flight_component(component: Node) -> void:
	_flight_component = component

func _flight_authorizes_fire() -> bool:
	return is_instance_valid(_flight_component) and bool(_flight_component.call("is_combat_firing_allowed"))

func _build_hardpoints() -> void:
	if not is_instance_valid(_model):
		return
	var fuselage := _model.find_child("Object_5", true, false) as MeshInstance3D
	if not is_instance_valid(fuselage) or fuselage.mesh == null:
		push_warning("[ApacheCombat] Fuselage mesh Object_5 not found; weapon sockets were not guessed from rotor bounds.")
		return
	# Verified GLB vertex anchors after the VisualModel 180-degree Y calibration.
	# Pilot-left remains -X and pilot-right remains +X in the calibrated model space.
	# Convert through the live mesh transform so model calibration/scale stays exact.
	var sockets: Dictionary = {
		"Socket_ChinGun": Vector3(5.48, 378.72, 265.89),
		"Socket_RocketPod_L": Vector3(229.73, 105.22, 191.45),
		"Socket_RocketPod_R": Vector3(-229.63, 105.22, 191.45),
		"Socket_ATGM_L": Vector3(140.32, 125.53, 204.44),
		"Socket_ATGM_R": Vector3(-136.51, 125.54, 203.98),
		"Socket_Exhaust_L": Vector3(78.35, -216.86, 62.22),
		"Socket_Exhaust_R": Vector3(-75.22, -217.59, 60.73)
	}
	var model_inverse := _model.global_transform.affine_inverse()
	var socket_report: Array[String] = []
	var maximum_anchor_error := 0.0
	for socket_name in sockets:
		var source_position: Vector3 = sockets[socket_name]
		var expected_world: Vector3 = fuselage.global_transform * source_position
		var model_position: Vector3 = model_inverse * expected_world
		var marker := Marker3D.new()
		marker.name = str(socket_name)
		marker.position = model_position
		_model.add_child(marker)
		_hardpoints[socket_name] = marker
		var anchor_error := marker.global_position.distance_to(expected_world)
		maximum_anchor_error = maxf(maximum_anchor_error, anchor_error)
		socket_report.append("%s=%s" % [str(socket_name), str(model_position)])
	if DEBUG_LOGS:
		print("[ApacheCombat] %d calibrated hardpoints at model scale %s; max anchor error=%.6f m. %s" % [sockets.size(), str(_model.scale), maximum_anchor_error, "; ".join(socket_report)])
	var indicator_mesh := SphereMesh.new()
	indicator_mesh.radius = 0.075
	indicator_mesh.height = 0.15
	_lock_indicator = MeshInstance3D.new()
	_lock_indicator.name = "ATGM_Lock_Indicator"
	_lock_indicator.mesh = indicator_mesh
	var indicator_material := StandardMaterial3D.new()
	indicator_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	indicator_material.albedo_color = Color(1.0, 0.12, 0.035, 1.0)
	indicator_material.emission_enabled = true
	indicator_material.emission = Color(1.0, 0.045, 0.008)
	indicator_material.emission_energy_multiplier = 2.8
	_lock_indicator.material_override = indicator_material
	var right_socket := _hardpoints.get("Socket_ATGM_R") as Marker3D
	if is_instance_valid(right_socket):
		_lock_indicator.position = right_socket.position
	_lock_indicator.visible = false
	_model.add_child(_lock_indicator)
	var object_8 := _model.find_child("Object_8", true, false) as MeshInstance3D
	if is_instance_valid(object_8):
		_chin_gun_pivot = object_8.get_parent() as Node3D
	if not is_instance_valid(_chin_gun_pivot):
		_chin_gun_pivot = _model.find_child("AH64_APACHE_001_0", true, false) as Node3D
	if is_instance_valid(_chin_gun_pivot):
		_chin_gun_base_rotation = _chin_gun_pivot.rotation
	else:
		push_warning("[ApacheCombat] AH64_APACHE.001_0 chin-gun gimbal parent not found.")

func has_hardpoint(point_name: String) -> bool:
	return is_instance_valid(_hardpoints.get(point_name) as Marker3D)

func get_hardpoint_position(point_name: String) -> Vector3:
	var marker := _hardpoints.get(point_name) as Marker3D
	if is_instance_valid(marker):
		return marker.global_position
	return _heli.global_position if is_instance_valid(_heli) else Vector3.ZERO

func get_damage_origin(critical: bool) -> Vector3:
	var left := get_hardpoint_position("Socket_Exhaust_L")
	var right := get_hardpoint_position("Socket_Exhaust_R")
	if critical:
		return left if randf() < 0.5 else right
	return left.lerp(right, 0.5)

func update_cooldowns(delta: float) -> void:
	if _atgm_cooldown > 0.0:
		_atgm_cooldown = maxf(0.0, _atgm_cooldown - delta)
	if _rocket_cooldown > 0.0:
		_rocket_cooldown = maxf(0.0, _rocket_cooldown - delta)

func begin_attack(pattern: int) -> void:
	if not _flight_authorizes_fire():
		return
	_active = true
	_salvo_finished_emitted = false
	_attack_elapsed = 0.0
	_gun_shots_left = 0
	_gun_timer = 0.0
	_gun_burst_cooldown = 0.85 if pattern == 1 else 0.15
	_bursts_left = 2
	_rocket_timer = 0.45
	_rockets_left = randi_range(2, 4) if pattern == 0 and _rocket_cooldown <= 0.0 else 0
	if _rockets_left > 0:
		_rocket_cooldown = randf_range(8.0, 12.0)
	_atgm_lock_timer = 1.3 if pattern == 1 and _atgm_cooldown <= 0.0 else 0.0
	_lock_beep_timer = 0.0
	if _atgm_lock_timer > 0.0:
		_play_sfx("lock_beep", -7.0, 0.04)
		_lock_beep_timer = 0.42

func end_attack() -> void:
	_active = false
	_gun_shots_left = 0
	_rockets_left = 0
	_atgm_lock_timer = 0.0
	_lock_beep_timer = 0.0
	if is_instance_valid(_lock_indicator):
		_lock_indicator.visible = false

func cancel_atgm_lock() -> void:
	if _atgm_lock_timer > 0.0:
		_atgm_lock_timer = 0.0
		_finish_attack()
		if is_instance_valid(_lock_indicator):
			_lock_indicator.visible = false
		_play_sfx("enemy_fire", -13.0, 0.04)

func is_attack_complete() -> bool:
	return not _active or (_gun_shots_left <= 0 and _bursts_left <= 0 and _rockets_left <= 0 and _atgm_lock_timer <= 0.0)

func update_combat(delta: float, firing_window: bool, target_pos: Vector3, _tactical_profile: int = -1) -> void:
	if not firing_window or not is_instance_valid(_heli) or not _flight_authorizes_fire():
		return
	var forward := -_heli.global_transform.basis.z
	forward.y = 0.0
	forward = forward.normalized()
	var to_target := target_pos - _heli.global_position
	to_target.y = 0.0
	to_target = to_target.normalized()
	var nose_dot := forward.dot(to_target)
	var chin_aligned := nose_dot >= cos(deg_to_rad(85.0))
	var wing_aligned := nose_dot >= cos(deg_to_rad(52.0))
	if not _active:
		return
	_attack_elapsed += delta
	if chin_aligned:
		_update_chin_gun(target_pos, delta)
	if is_instance_valid(_lock_indicator):
		var lock_active := _atgm_lock_timer > 0.0
		_lock_indicator.visible = lock_active and int(_attack_elapsed * 8.0) % 2 == 0
		if lock_active:
			var lock_socket_name := "Socket_ATGM_L" if _atgm_side == 0 else "Socket_ATGM_R"
			var lock_socket := _hardpoints.get(lock_socket_name) as Marker3D
			if is_instance_valid(lock_socket):
				_lock_indicator.global_position = lock_socket.global_position
	if _atgm_lock_timer > 0.0:
		_lock_beep_timer -= delta
		if _lock_beep_timer <= 0.0:
			_play_sfx("lock_beep", -7.0, 0.04)
			_lock_beep_timer = 0.42
	if _atgm_lock_timer > 0.0 and wing_aligned:
		_atgm_lock_timer -= delta
		if _atgm_lock_timer <= 0.0 and not _atgm_active:
			_fire_atgm(target_pos)
	if _gun_shots_left > 0 and chin_aligned:
		_gun_timer -= delta
		if _gun_timer <= 0.0:
			_fire_chin_round(target_pos)
			_gun_shots_left -= 1
			_gun_timer = 0.14
	elif _bursts_left > 0 and chin_aligned:
		_gun_burst_cooldown -= delta
		if _gun_burst_cooldown <= 0.0:
			_gun_shots_left = randi_range(5, 9)
			_bursts_left -= 1
			_gun_timer = 0.0
			_gun_burst_cooldown = randf_range(1.2, 1.8)
	if _rockets_left > 0 and _gun_shots_left <= 0 and _bursts_left <= 0 and wing_aligned:
		_rocket_timer -= delta
		if _rocket_timer <= 0.0:
			_fire_hydra_rocket(target_pos)
			_rockets_left -= 1
			_rocket_timer = 0.18
	if _attack_elapsed > 6.4:
		_finish_attack()
	elif _gun_shots_left <= 0 and _bursts_left <= 0 and _rockets_left <= 0 and _atgm_lock_timer <= 0.0 and not _atgm_active:
		_finish_attack()


func _finish_attack() -> void:
	_active = false
	_gun_shots_left = 0
	_rockets_left = 0
	_atgm_lock_timer = 0.0
	if is_instance_valid(_lock_indicator):
		_lock_indicator.visible = false
	if not _salvo_finished_emitted:
		_salvo_finished_emitted = true
		attack_salvo_finished.emit()

func _update_chin_gun(target_pos: Vector3, delta: float) -> void:
	if not is_instance_valid(_chin_gun_pivot):
		return
	var local_direction := _chin_gun_pivot.global_transform.basis.inverse() * (target_pos - _chin_gun_pivot.global_position).normalized()
	var yaw := clampf(atan2(-local_direction.x, -local_direction.z), deg_to_rad(-45.0), deg_to_rad(45.0))
	var pitch := clampf(atan2(local_direction.y, Vector2(local_direction.x, local_direction.z).length()), deg_to_rad(-40.0), deg_to_rad(5.0))
	var desired := _chin_gun_base_rotation + Vector3(pitch, yaw, 0.0)
	_chin_gun_pivot.rotation = _chin_gun_pivot.rotation.lerp(desired, 1.0 - exp(-5.0 * delta))

func _fire_chin_round(target_pos: Vector3) -> void:
	if not _flight_authorizes_fire() or not has_hardpoint("Socket_ChinGun"):
		return
	var muzzle := get_hardpoint_position("Socket_ChinGun")
	var aim_point := target_pos + Vector3(randf_range(-2.8, 2.8), randf_range(-1.0, 1.4), randf_range(-2.8, 2.8))
	var direction := (aim_point - muzzle).normalized()
	var projectile := ProjectileScript.acquire(_heli.get_parent(), false, false, true)
	if projectile == null:
		return
	projectile.call("setup", muzzle, direction, 125.0, 5.5, 0.0, 0.92, 0.015, null, Color(1.0, 0.78, 0.28), false, 0.0, false, true)
	projectile.set("lifetime", 2.4)
	projectile.set("suppress_explosion_shake", true)
	projectile.set("ray_collision_mask", 1)
	projectile.set("owner_exclude", _heli.get_rid())
	_connect_owned_signal(projectile, "exploded", "_on_projectile_exploded")
	VFX.spawn_muzzle_sparks(_heli.get_parent(), muzzle, direction, "cannon")
	_play_sfx("cannon", -13.0, 0.10)

func _fire_hydra_rocket(target_pos: Vector3) -> void:
	if not _flight_authorizes_fire():
		return
	var side_name := "Socket_RocketPod_L" if _rocket_side == 0 else "Socket_RocketPod_R"
	_rocket_side = 1 - _rocket_side
	if not has_hardpoint(side_name):
		return
	var muzzle := get_hardpoint_position(side_name)
	var aim_point := target_pos + Vector3(randf_range(-4.0, 4.0), 0.0, randf_range(-4.0, 4.0))
	var direction := (aim_point - muzzle).normalized()
	var projectile := ProjectileScript.acquire(_heli.get_parent(), false, false)
	if projectile == null:
		return
	projectile.call("setup", muzzle, direction, 52.0, 19.0, 5.5, 0.86, 0.12, null, Color(1.0, 0.48, 0.16), false, 0.0, false)
	projectile.set("lifetime", 4.2)
	projectile.set("ray_collision_mask", 1)
	projectile.set("owner_exclude", _heli.get_rid())
	_connect_owned_signal(projectile, "exploded", "_on_projectile_exploded")
	VFX.spawn_muzzle_smoke(_heli.get_parent(), muzzle)
	VFX.spawn_muzzle_sparks(_heli.get_parent(), muzzle, direction, "missile")
	_play_sfx("missile", -10.0, 0.08)

func _fire_atgm(target_pos: Vector3) -> void:
	if _atgm_active or not _flight_authorizes_fire():
		return
	_atgm_active = true
	_atgm_cooldown = randf_range(14.0, 20.0)
	var side_name := "Socket_ATGM_L" if _atgm_side == 0 else "Socket_ATGM_R"
	_atgm_side = 1 - _atgm_side
	if not has_hardpoint(side_name):
		_atgm_active = false
		return
	var missile := ATGMScript.acquire(_heli.get_parent())
	if missile == null:
		_atgm_active = false
		return
	missile.call("setup", get_hardpoint_position(side_name), target_pos, 35.0, 56.0, 7.0)
	_connect_owned_signal(missile, "detonated", "_on_atgm_detonated")
	VFX.spawn_muzzle_sparks(_heli.get_parent(), get_hardpoint_position(side_name), (target_pos - get_hardpoint_position(side_name)).normalized(), "missile")
	_play_sfx("missile", -8.0, 0.12)

func _connect_owned_signal(source: Object, signal_name: String, method_name: String) -> void:
	var old_connections := source.get_signal_connection_list(signal_name)
	for connection in old_connections:
		var old_callback: Callable = connection.get("callable")
		if old_callback.get_method() == StringName(method_name):
			source.disconnect(signal_name, old_callback)
	var callback := Callable(self, method_name)
	if not source.is_connected(signal_name, callback):
		source.connect(signal_name, callback)

func _on_projectile_exploded(pos: Vector3, radius: float, damage_value: float, _armor_pen_value: float, _airburst: bool, _direct_target: Node, _proximity_trigger: bool) -> void:
	if not is_instance_valid(_heli):
		return
	var bunker_pos: Vector3 = Vector3.ZERO
	if _heli.has_method("get_bunker_position"):
		bunker_pos = _heli.call("get_bunker_position")
	var bunker_delta := Vector2(pos.x - bunker_pos.x, pos.z - bunker_pos.z)
	if bunker_delta.length() <= 10.0 + radius:
		_heli.emit_signal("attacked_bunker", damage_value, pos)

func _on_atgm_detonated(pos: Vector3, damage_value: float, intercepted: bool) -> void:
	_atgm_active = false
	var bunker_pos: Vector3 = Vector3.ZERO
	if is_instance_valid(_heli) and _heli.has_method("get_bunker_position"):
		bunker_pos = _heli.call("get_bunker_position")
	if not intercepted and is_instance_valid(_heli) and Vector2(pos.x - bunker_pos.x, pos.z - bunker_pos.z).length() <= 10.0:
		_heli.emit_signal("attacked_bunker", damage_value, pos)

func _play_sfx(sound_id: String, volume_db: float, pitch: float) -> void:
	if is_instance_valid(_sfx) and _sfx.has_method("play"):
		_sfx.call("play", sound_id, volume_db, pitch)
