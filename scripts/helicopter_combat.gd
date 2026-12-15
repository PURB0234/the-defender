extends Node

const ProjectileScript = preload("res://scripts/projectile.gd")
const VFX = preload("res://scripts/vfx.gd")
const Calibration = preload("res://scripts/model_calibration.gd")
const ATGMScript = preload("res://scripts/helicopter_atgm.gd")

var _heli: Node3D = null
var _pivot: Node3D = null
var _model: Node3D = null
var _sfx: Node = null
var _hardpoints: Dictionary = {}
var _pattern: int = 0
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
var _attack_elapsed: float = 0.0
var _lock_indicator: MeshInstance3D = null
var _chin_gun_pivot: Node3D = null
var _chin_gun_base_rotation: Vector3 = Vector3.ZERO

func setup(heli: Node3D, pivot: Node3D, model: Node3D, sfx_node: Node = null) -> void:
	_heli = heli
	_pivot = pivot
	_model = model
	_sfx = sfx_node
	_build_hardpoints()

func _build_hardpoints() -> void:
	if not is_instance_valid(_pivot) or not is_instance_valid(_model):
		return
	var bounds := Calibration.measure_bounds(_model)
	if bounds.size.length() <= 0.001:
		return
	var min_v := bounds.position
	var size_v := bounds.size
	var mid_z := min_v.z + size_v.z * 0.50
	var points: Dictionary = {
		"ChinGun_Muzzle": Vector3(0.0, min_v.y + size_v.y * 0.31, min_v.z + size_v.z * 0.18),
		"RocketPod_L": Vector3(-size_v.x * 0.43, min_v.y + size_v.y * 0.43, min_v.z + size_v.z * 0.52),
		"RocketPod_R": Vector3(size_v.x * 0.43, min_v.y + size_v.y * 0.43, min_v.z + size_v.z * 0.52),
		"ATGM_L": Vector3(-size_v.x * 0.245, min_v.y + size_v.y * 0.46, mid_z + size_v.z * 0.035),
		"ATGM_R": Vector3(size_v.x * 0.245, min_v.y + size_v.y * 0.46, mid_z + size_v.z * 0.035),
		"Turbine_Exhaust_L": Vector3(-size_v.x * 0.18, min_v.y + size_v.y * 0.77, min_v.z + size_v.z * 0.76),
		"Turbine_Exhaust_R": Vector3(size_v.x * 0.18, min_v.y + size_v.y * 0.77, min_v.z + size_v.z * 0.76)
	}
	for point_name in points:
		var marker := Marker3D.new()
		marker.name = str(point_name)
		var local_position: Vector3 = points[point_name]
		marker.position = _model.transform * local_position
		_pivot.add_child(marker)
		_hardpoints[point_name] = marker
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
	var indicator_position: Vector3 = points["ATGM_R"]
	_lock_indicator.position = _model.transform * indicator_position
	_lock_indicator.visible = false
	_pivot.add_child(_lock_indicator)
	for candidate in _model.find_children("*", "Node3D", true, false):
		var node_name := str(candidate.name).to_lower()
		if node_name.contains("chin") or node_name.contains("m230"):
			_chin_gun_pivot = candidate as Node3D
			_chin_gun_base_rotation = _chin_gun_pivot.rotation
			break

func get_hardpoint_position(point_name: String) -> Vector3:
	var marker := _hardpoints.get(point_name) as Marker3D
	if is_instance_valid(marker):
		return marker.global_position
	return _heli.global_position if is_instance_valid(_heli) else Vector3.ZERO

func get_damage_origin(critical: bool) -> Vector3:
	var left := get_hardpoint_position("Turbine_Exhaust_L")
	var right := get_hardpoint_position("Turbine_Exhaust_R")
	if critical:
		return left if randf() < 0.5 else right
	return left.lerp(right, 0.5)

func begin_attack(pattern: int) -> void:
	_pattern = pattern
	_active = true
	_attack_elapsed = 0.0
	_gun_shots_left = 0
	_gun_timer = 0.0
	_gun_burst_cooldown = 0.25
	_bursts_left = 2 if pattern == 1 else 1
	_rocket_timer = 0.45
	_rockets_left = randi_range(2, 4) if pattern == 0 and _rocket_cooldown <= 0.0 else 0
	if _rockets_left > 0:
		_rocket_cooldown = randf_range(8.0, 12.0)
	_atgm_lock_timer = 1.4 if pattern == 1 and _atgm_cooldown <= 0.0 else 0.0
	if _atgm_lock_timer > 0.0:
		_play_sfx("lock_beep", -9.0, 0.05)

func end_attack() -> void:
	_active = false
	_gun_shots_left = 0
	_rockets_left = 0
	_atgm_lock_timer = 0.0
	if is_instance_valid(_lock_indicator):
		_lock_indicator.visible = false

func cancel_atgm_lock() -> void:
	if _atgm_lock_timer > 0.0:
		_atgm_lock_timer = 0.0
		_active = false
		if is_instance_valid(_lock_indicator):
			_lock_indicator.visible = false
		_play_sfx("enemy_fire", -13.0, 0.04)

func update_combat(delta: float, firing_window: bool, target_pos: Vector3) -> void:
	if _atgm_cooldown > 0.0:
		_atgm_cooldown = maxf(0.0, _atgm_cooldown - delta)
	if _rocket_cooldown > 0.0:
		_rocket_cooldown = maxf(0.0, _rocket_cooldown - delta)
	if not _active or not firing_window:
		return
	_attack_elapsed += delta
	_update_chin_gun(target_pos, delta)
	if is_instance_valid(_lock_indicator):
		_lock_indicator.visible = _atgm_lock_timer > 0.0 and int(_attack_elapsed * 8.0) % 2 == 0
	if _atgm_lock_timer > 0.0:
		_atgm_lock_timer -= delta
		if _atgm_lock_timer <= 0.0 and not _atgm_active:
			_fire_atgm(target_pos)
	if _gun_shots_left > 0:
		_gun_timer -= delta
		if _gun_timer <= 0.0:
			_fire_chin_round(target_pos)
			_gun_shots_left -= 1
			_gun_timer = 0.14
	elif _bursts_left > 0:
		_gun_burst_cooldown -= delta
		if _gun_burst_cooldown <= 0.0:
			_gun_shots_left = randi_range(5, 9)
			_bursts_left -= 1
			_gun_timer = 0.0
			_gun_burst_cooldown = randf_range(1.2, 1.8)
	if _rockets_left > 0 and _gun_shots_left <= 0 and _bursts_left <= 0:
		_rocket_timer -= delta
		if _rocket_timer <= 0.0:
			_fire_hydra_rocket(target_pos)
			_rockets_left -= 1
			_rocket_timer = 0.18
	if _attack_elapsed > 6.4:
		_active = false

func _update_chin_gun(target_pos: Vector3, delta: float) -> void:
	if not is_instance_valid(_chin_gun_pivot):
		return
	var local_direction := _chin_gun_pivot.global_transform.basis.inverse() * (target_pos - _chin_gun_pivot.global_position).normalized()
	var yaw := clampf(atan2(-local_direction.x, -local_direction.z), deg_to_rad(-45.0), deg_to_rad(45.0))
	var pitch := clampf(atan2(local_direction.y, Vector2(local_direction.x, local_direction.z).length()), deg_to_rad(-40.0), deg_to_rad(5.0))
	var desired := _chin_gun_base_rotation + Vector3(pitch, yaw, 0.0)
	_chin_gun_pivot.rotation = _chin_gun_pivot.rotation.lerp(desired, 1.0 - exp(-5.0 * delta))

func _fire_chin_round(target_pos: Vector3) -> void:
	var muzzle := get_hardpoint_position("ChinGun_Muzzle")
	var aim_point := target_pos + Vector3(randf_range(-2.8, 2.8), randf_range(-1.0, 1.4), randf_range(-2.8, 2.8))
	var direction := (aim_point - muzzle).normalized()
	var projectile := ProjectileScript.acquire(_heli.get_parent(), false, false)
	if projectile == null:
		return
	projectile.call("setup", muzzle, direction, 125.0, 5.5, 0.0, 0.92, 0.015, null, Color(1.0, 0.66, 0.24), false, 0.0, false)
	projectile.set("lifetime", 2.4)
	projectile.set("suppress_explosion_shake", true)
	projectile.set("ray_collision_mask", 1)
	projectile.set("owner_exclude", _heli.get_rid())
	projectile.connect("exploded", Callable(self, "_on_projectile_exploded"))
	VFX.spawn_muzzle_sparks(_heli.get_parent(), muzzle, direction, "cannon")
	_play_sfx("cannon", -13.0, 0.10)

func _fire_hydra_rocket(target_pos: Vector3) -> void:
	var side_name := "RocketPod_L" if _rocket_side == 0 else "RocketPod_R"
	_rocket_side = 1 - _rocket_side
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
	projectile.connect("exploded", Callable(self, "_on_projectile_exploded"))
	VFX.spawn_muzzle_smoke(_heli.get_parent(), muzzle)
	VFX.spawn_muzzle_sparks(_heli.get_parent(), muzzle, direction, "missile")
	_play_sfx("missile", -10.0, 0.08)

func _fire_atgm(target_pos: Vector3) -> void:
	if _atgm_active:
		return
	_atgm_active = true
	_atgm_cooldown = randf_range(14.0, 20.0)
	var side_name := "ATGM_L" if _atgm_side == 0 else "ATGM_R"
	_atgm_side = 1 - _atgm_side
	var missile := ATGMScript.acquire(_heli.get_parent())
	if missile == null:
		_atgm_active = false
		return
	missile.call("setup", get_hardpoint_position(side_name), target_pos, 35.0, 56.0, 7.0)
	missile.connect("detonated", Callable(self, "_on_atgm_detonated"))
	VFX.spawn_muzzle_sparks(_heli.get_parent(), get_hardpoint_position(side_name), (target_pos - get_hardpoint_position(side_name)).normalized(), "missile")
	_play_sfx("missile", -8.0, 0.12)

func _on_projectile_exploded(pos: Vector3, radius: float, damage_value: float, _armor_pen_value: float, _airburst: bool, _direct_target: Node, _proximity_trigger: bool) -> void:
	if not is_instance_valid(_heli):
		return
	var bunker_delta := Vector2(pos.x, pos.z)
	if bunker_delta.length() <= 10.0 + radius:
		_heli.emit_signal("attacked_bunker", damage_value, pos)

func _on_atgm_detonated(pos: Vector3, damage_value: float, intercepted: bool) -> void:
	_atgm_active = false
	if not intercepted and is_instance_valid(_heli) and Vector2(pos.x, pos.z).length() <= 10.0:
		_heli.emit_signal("attacked_bunker", damage_value, pos)

func _play_sfx(sound_id: String, volume_db: float, pitch: float) -> void:
	if is_instance_valid(_sfx) and _sfx.has_method("play"):
		_sfx.call("play", sound_id, volume_db, pitch)
