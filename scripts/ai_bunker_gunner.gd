extends Node3D
class_name AIBunkerGunner

const EnemyRegistry = preload("res://scripts/enemy.gd")
const WeaponMeshes = preload("res://scripts/weapon_meshes.gd")
const AssetLoader = preload("res://scripts/asset_loader.gd")
const ModelCalibration = preload("res://scripts/model_calibration.gd")
const ProjectileScript = preload("res://scripts/projectile.gd")
const VFX = preload("res://scripts/vfx.gd")

@export_enum("main_bunker", "dual_aa") var role: String = "main_bunker"
@export var initial_yaw: float = 0.0
@export var projectile_speed: float = 375.0
@export_range(0.1, 1.0, 0.05) var damage_scale: float = 0.5

var active_ai: bool = false
var turret_visible: bool = true
var sfx: Node
var _yaw_pivot: Node3D
var _pitch_pivot: Node3D
var _weapon_root: Node3D
var _muzzle_left: Marker3D
var _muzzle_right: Marker3D
var _muzzle_main: Marker3D
var _dual_barrel_left: Node3D
var _dual_barrel_right: Node3D
var _dual_barrel_left_base: Vector3 = Vector3.ZERO
var _dual_barrel_right_base: Vector3 = Vector3.ZERO
var _dual_left_recoil: float = 0.0
var _dual_right_recoil: float = 0.0
var _minigun_barrel: Node3D
var _target: Node3D
var _target_lock_time: float = 0.0
var _burst_left: float = 0.0
var _pause_left: float = 0.0
var _activation_grace_left: float = 0.0
var _fire_clock: float = 0.0
var _ai_audio_player: AudioStreamPlayer3D
var _next_left: bool = true
var _scan_time: float = 0.0
var _last_target_position: Vector3 = Vector3.ZERO
var _recoil: float = 0.0
var _predicted_aim: Vector3 = Vector3.ZERO

func setup(p_role: String, p_yaw: float, p_sfx: Node = null) -> void:
	role = p_role
	initial_yaw = p_yaw
	sfx = p_sfx
	_build_turret()
	set_process(true)
	set_physics_process(true)

func _ready() -> void:
	if _weapon_root == null:
		_build_turret()

func _build_turret() -> void:
	for child in get_children():
		child.queue_free()
	_yaw_pivot = Node3D.new()
	_yaw_pivot.name = "TurretYaw"
	_yaw_pivot.rotation.y = initial_yaw
	add_child(_yaw_pivot)
	_pitch_pivot = Node3D.new()
	_pitch_pivot.name = "TurretPitch"
	_yaw_pivot.add_child(_pitch_pivot)
	_weapon_root = Node3D.new()
	_weapon_root.name = "AIGunnerWeapon"
	_pitch_pivot.add_child(_weapon_root)

	var weapon_id := "dual_autocannon" if role == "dual_aa" else "minigun"
	var parts: Dictionary = {}
	var external_dual_loaded := role == "dual_aa" and AssetLoader.try_add_model(_weapon_root, "weapons", weapon_id, 1.0)
	if external_dual_loaded:
		_dual_barrel_left = _weapon_root.find_child("DualBarrelLeft", true, false) as Node3D
		_dual_barrel_right = _weapon_root.find_child("DualBarrelRight", true, false) as Node3D
		_muzzle_main = _weapon_root.find_child("MuzzlePoint", true, false) as Marker3D
	else:
		parts = WeaponMeshes.build_weapon(_weapon_root, weapon_id)
		_dual_barrel_left = parts.get("dual_barrel_left") as Node3D
		_dual_barrel_right = parts.get("dual_barrel_right") as Node3D
		_minigun_barrel = parts.get("minigun_barrel") as Node3D
		_muzzle_main = Marker3D.new()
		_muzzle_main.name = "AIMuzzle"
		_muzzle_main.position = parts.get("muzzle_pos", Vector3(0.0, 0.04, -1.3))
		_weapon_root.add_child(_muzzle_main)

	if is_instance_valid(_dual_barrel_left):
		_dual_barrel_left_base = _dual_barrel_left.position
	if is_instance_valid(_dual_barrel_right):
		_dual_barrel_right_base = _dual_barrel_right.position

	if external_dual_loaded and is_instance_valid(_muzzle_main):
		var muzzle_local := _get_local_position_in_root(_weapon_root, _muzzle_main)
		_muzzle_left = Marker3D.new()
		_muzzle_left.name = "AIMuzzleLeft"
		_muzzle_left.position = muzzle_local + Vector3(-0.132, 0.0, 0.0)
		_weapon_root.add_child(_muzzle_left)
		_muzzle_right = Marker3D.new()
		_muzzle_right.name = "AIMuzzleRight"
		_muzzle_right.position = muzzle_local + Vector3(0.132, 0.0, 0.0)
		_weapon_root.add_child(_muzzle_right)
	else:
		_muzzle_left = Marker3D.new()
		_muzzle_left.name = "AIMuzzleLeft"
		var left_muzzle_pos: Vector3 = parts.get("muzzle_left_pos", Vector3(-0.145, 0.03, -1.60))
		if is_instance_valid(_dual_barrel_left):
			left_muzzle_pos = Vector3(0.0, 0.0, -1.60)
			_dual_barrel_left.add_child(_muzzle_left)
		else:
			_weapon_root.add_child(_muzzle_left)
		_muzzle_left.position = left_muzzle_pos

		_muzzle_right = Marker3D.new()
		_muzzle_right.name = "AIMuzzleRight"
		_muzzle_right.position = parts.get("muzzle_right_pos", Vector3(0.145, 0.03, -1.60))
		if is_instance_valid(_dual_barrel_right):
			_dual_barrel_right.add_child(_muzzle_right)
		else:
			_weapon_root.add_child(_muzzle_right)

	# The imported GLB and procedural fallback both use their measured lower AABB as mount origin.
	var weapon_bounds := ModelCalibration.measure_bounds(_weapon_root)
	if weapon_bounds.size.length() > 0.001:
		_weapon_root.position.y = -weapon_bounds.position.y

	_ai_audio_player = AudioStreamPlayer3D.new()
	_ai_audio_player.name = "AIGunnerReusableGunfire3D"
	_ai_audio_player.bus = "CombatSFX"
	_ai_audio_player.max_polyphony = 1
	_ai_audio_player.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	_ai_audio_player.unit_size = 8.0
	_ai_audio_player.max_distance = 90.0
	_ai_audio_player.volume_db = -12.0
	_ai_audio_player.add_to_group("ai_gunner_audio")
	add_child(_ai_audio_player)
	_weapon_root.visible = turret_visible

func set_active_ai(enabled: bool, yaw: float, pitch: float) -> void:
	active_ai = enabled
	if is_instance_valid(_yaw_pivot):
		_yaw_pivot.rotation.y = yaw
	if is_instance_valid(_pitch_pivot):
		_pitch_pivot.rotation.x = pitch
	if enabled:
		_burst_left = 0.0
		_pause_left = 0.0
		_activation_grace_left = 0.55
		_fire_clock = 0.55
		_target = null
		_target_lock_time = 0.0
	else:
		_activation_grace_left = 0.0
		_burst_left = 0.0
		_pause_left = 0.0
		if is_instance_valid(_ai_audio_player):
			_ai_audio_player.stop()

func set_turret_visible(visible: bool) -> void:
	turret_visible = visible
	if is_instance_valid(_weapon_root):
		_weapon_root.visible = visible

func get_turret_yaw() -> float:
	return _yaw_pivot.rotation.y if is_instance_valid(_yaw_pivot) else initial_yaw

func get_turret_pitch() -> float:
	return _pitch_pivot.rotation.x if is_instance_valid(_pitch_pivot) else 0.0

func _process(delta: float) -> void:
	_recoil = move_toward(_recoil, 0.0, delta * 1.8)
	_dual_left_recoil = move_toward(_dual_left_recoil, 0.0, delta * 2.4)
	_dual_right_recoil = move_toward(_dual_right_recoil, 0.0, delta * 2.4)
	if is_instance_valid(_weapon_root):
		_weapon_root.position.z = _recoil
	if is_instance_valid(_dual_barrel_left):
		_dual_barrel_left.position = _dual_barrel_left_base + Vector3(0.0, 0.0, _dual_left_recoil)
	if is_instance_valid(_dual_barrel_right):
		_dual_barrel_right.position = _dual_barrel_right_base + Vector3(0.0, 0.0, _dual_right_recoil)
	if active_ai and _burst_left > 0.0 and is_instance_valid(_minigun_barrel):
		_minigun_barrel.rotation.z += delta * 24.0

func _physics_process(delta: float) -> void:
	if not active_ai or not is_inside_tree():
		return
	_update_target(delta)
	_update_aim(delta)
	if _activation_grace_left > 0.0:
		_activation_grace_left = maxf(0.0, _activation_grace_left - delta)
		_burst_left = 0.0
		_fire_clock = maxf(_fire_clock, _activation_grace_left)
		return
	_update_burst(delta)

func _update_target(delta: float) -> void:
	if is_instance_valid(_target) and _is_valid_target(_target):
		_target_lock_time -= delta
		if _target_lock_time > 0.0 and _target_in_role_range(_target) and _target_in_role_arc(_target):
			return
	_target = _choose_target()
	if is_instance_valid(_target):
		_target_lock_time = randf_range(1.5, 2.5)
		_last_target_position = _target.global_position

func _choose_target() -> Node3D:
	var air: Array[Node3D] = []
	var ground: Array[Node3D] = []
	for enemy in EnemyRegistry.get_active_enemies():
		if not _is_valid_target(enemy):
			continue
		var d := global_position.distance_to(enemy.global_position)
		var et: Variant = enemy.get("enemy_type")
		var is_air := enemy.is_in_group("helicopters") or (et != null and int(et) == 6)
		if role == "dual_aa":
			if is_air and d >= 25.0 and d <= 360.0:
				air.append(enemy)
			elif not is_air and d >= 18.0 and d <= 220.0 and _within_safe_ground_depression(enemy):
				ground.append(enemy)
		else:
			if not is_air and d >= 10.0 and d <= 220.0:
				ground.append(enemy)
			elif is_air and d >= 18.0 and d <= 220.0 and _within_main_air_arc(enemy):
				air.append(enemy)
	if role == "dual_aa":
		return _closest(air) if not air.is_empty() else _closest(ground)
	return _closest(ground) if not ground.is_empty() else _closest(air)

func _closest(candidates: Array[Node3D]) -> Node3D:
	var best: Node3D = null
	var best_score := INF
	for candidate in candidates:
		var d := global_position.distance_to(candidate.global_position)
		var score := d
		if (candidate.is_in_group("helicopters") or int(candidate.get("enemy_type")) == 6) and bool(candidate.get("_has_attack_token")):
			score *= 0.82
		if score < best_score:
			best_score = score
			best = candidate
	return best

func _is_valid_target(target: Node3D) -> bool:
	if not is_instance_valid(target) or not target.is_inside_tree() or target.is_queued_for_deletion():
		return false
	if target.is_in_group("airdrops") or target.is_in_group("supply_airdrop"):
		return false
	if not target.is_in_group("enemies"):
		return false
	if bool(target.get("_is_dead")):
		return false
	var hp_value: Variant = target.get("hp")
	return hp_value == null or float(hp_value) > 0.0

func _target_in_role_arc(target: Node3D) -> bool:
	if role == "dual_aa":
		return _within_safe_ground_depression(target) if not target.is_in_group("helicopters") and int(target.get("enemy_type")) != 6 else true
	return _within_main_air_arc(target) if target.is_in_group("helicopters") or int(target.get("enemy_type")) == 6 else true

func _target_in_role_range(target: Node3D) -> bool:
	var d := global_position.distance_to(target.global_position)
	var is_air := target.is_in_group("helicopters") or int(target.get("enemy_type")) == 6
	if role == "dual_aa":
		return d >= (25.0 if is_air else 18.0) and d <= 360.0
	return d >= (18.0 if is_air else 10.0) and d <= 220.0

func _within_safe_ground_depression(target: Node3D) -> bool:
	var delta := target.global_position - global_position
	var elevation := rad_to_deg(atan2(delta.y, Vector2(delta.x, delta.z).length()))
	return elevation >= -14.0

func _within_main_air_arc(target: Node3D) -> bool:
	var delta := target.global_position - global_position
	var elevation := rad_to_deg(atan2(delta.y, Vector2(delta.x, delta.z).length()))
	return elevation <= 52.0

func _update_aim(delta: float) -> void:
	if not is_instance_valid(_target):
		_scan_time += delta
		if is_instance_valid(_yaw_pivot):
			_yaw_pivot.rotation.y = initial_yaw + sin(_scan_time * 0.32) * deg_to_rad(24.0)
		if is_instance_valid(_pitch_pivot):
			_pitch_pivot.rotation.x = sin(_scan_time * 0.48) * deg_to_rad(4.0)
		return
	var target_pos := _target.global_position + Vector3(0.0, 0.8, 0.0)
	var dist := global_position.distance_to(target_pos)
	var velocity := Vector3.ZERO
	var velocity_value: Variant = _target.get("velocity")
	if velocity_value is Vector3:
		velocity = velocity_value
	else:
		velocity = (target_pos - _last_target_position) / maxf(delta, 0.001)
	_last_target_position = target_pos
	var aim_pos := target_pos + velocity * clampf(dist / projectile_speed, 0.0, 1.4)
	var direction := aim_pos - global_position
	var desired_yaw := atan2(-direction.x, -direction.z)
	var desired_pitch := atan2(direction.y, Vector2(direction.x, direction.z).length())
	var max_pitch := 78.0 if role == "dual_aa" else 52.0
	var min_pitch := -14.0 if role == "dual_aa" else -10.0
	desired_pitch = clampf(desired_pitch, deg_to_rad(min_pitch), deg_to_rad(max_pitch))
	var turn_speed := 115.0 if role == "dual_aa" else 135.0
	var yaw_step := deg_to_rad(turn_speed) * delta
	_yaw_pivot.rotation.y = rotate_toward(_yaw_pivot.rotation.y, desired_yaw, yaw_step)
	_pitch_pivot.rotation.x = move_toward(_pitch_pivot.rotation.x, desired_pitch, yaw_step)
	_predicted_aim = aim_pos

func _update_burst(delta: float) -> void:
	if _burst_left > 0.0:
		_burst_left -= delta
		_fire_clock -= delta
		if _fire_clock <= 0.0 and is_instance_valid(_target):
			var aim_pos: Vector3 = _predicted_aim if _predicted_aim != Vector3.ZERO else _target.global_position
			var forward := -_pitch_pivot.global_transform.basis.z
			var desired := (aim_pos - _muzzle_main.global_position).normalized()
			var error := rad_to_deg(acos(clampf(forward.normalized().dot(desired), -1.0, 1.0)))
			if error <= 7.0:
				_fire_round(aim_pos)
			_fire_clock = 0.25 if role == "dual_aa" else 0.085
		if _burst_left <= 0.0:
			_pause_left = randf_range(0.6, 1.3) if role == "dual_aa" else randf_range(0.5, 1.1)
	elif _pause_left > 0.0:
		_pause_left -= delta
	else:
		_burst_left = randf_range(0.9, 1.8) if role == "dual_aa" else randf_range(1.0, 2.0)
		_fire_clock = 0.0

func _fire_round(aim_pos: Vector3) -> void:
	if not is_instance_valid(_target) or not _is_valid_target(_target):
		return
	var muzzle := _muzzle_main
	if role == "dual_aa":
		muzzle = _muzzle_left if _next_left else _muzzle_right
		if _next_left:
			_dual_left_recoil = 0.17
		else:
			_dual_right_recoil = 0.17
		_next_left = not _next_left
	var origin := muzzle.global_position
	var direction := (aim_pos - origin).normalized()
	var spread := deg_to_rad(randf_range(1.8, 3.0))
	direction = (direction + _yaw_pivot.global_transform.basis.x * randf_range(-spread, spread) + _pitch_pivot.global_transform.basis.y * randf_range(-spread, spread)).normalized()
	var raw_damage := 150.0 if role == "dual_aa" else 30.0
	var damage_value := raw_damage * damage_scale
	var tracer_end := aim_pos
	if role == "dual_aa":
		var projectile := ProjectileScript.acquire(get_parent(), false, true)
		if is_instance_valid(projectile):
			projectile.call("setup", origin, direction, projectile_speed, damage_value, 0.0, 1.0, 0.0, null, Color(1.0, 0.78, 0.32), false, 0.0, true, false, true)
			projectile.connect("exploded", Callable(self, "_on_ai_projectile_exploded"))
	else:
		var query := PhysicsRayQueryParameters3D.create(origin, origin + direction * 240.0, 2)
		var hit := get_world_3d().direct_space_state.intersect_ray(query)
		if not hit.is_empty():
			tracer_end = hit.position
			VFX.spawn_impact(get_parent(), hit.position, hit.normal, true)
			var collider: Object = hit.collider
			var node := collider as Node
			var depth := 0
			while node != null and depth < 6 and not node.is_in_group("enemies"):
				node = node.get_parent()
				depth += 1
			if is_instance_valid(node) and node.is_in_group("enemies") and node.has_method("take_damage"):
				node.call("take_damage", damage_value, 0.72, hit.position)
	VFX.spawn_tracer(get_parent(), origin, tracer_end, Color(1.0, 0.78, 0.38) if role == "dual_aa" else Color(1.0, 0.58, 0.22))
	VFX.spawn_enemy_muzzle(get_parent(), origin, Color(1.0, 0.52, 0.18) if role == "dual_aa" else Color(1.0, 0.32, 0.12))
	VFX.spawn_muzzle_sparks(get_parent(), origin, direction, "dual_autocannon" if role == "dual_aa" else "minigun")
	_recoil = 0.035 if role == "dual_aa" else 0.12
	if is_instance_valid(sfx) and sfx.has_method("play_3d") and is_instance_valid(_ai_audio_player):
		sfx.call("play_3d", self, "autocannon" if role == "dual_aa" else "minigun", origin, -8.0, 0.035, _ai_audio_player)

func _get_local_position_in_root(root: Node3D, node: Node3D) -> Vector3:
	var relative := Transform3D.IDENTITY
	var cursor: Node = node
	while cursor != null and cursor != root:
		if cursor is Node3D:
			relative = (cursor as Node3D).transform * relative
		cursor = cursor.get_parent()
	return relative.origin


func _on_ai_projectile_exploded(pos: Vector3, _radius: float, damage: float, armor_pen: float, _airburst: bool, direct_target: Node, _proximity_trigger: bool) -> void:
	if not is_instance_valid(direct_target) or not direct_target.is_in_group("enemies"):
		return
	if direct_target.has_method("take_damage"):
		direct_target.call("take_damage", damage, armor_pen, pos)
