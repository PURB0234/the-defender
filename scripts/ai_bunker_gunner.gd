extends Node3D
class_name AIBunkerGunner

const EnemyRegistry = preload("res://scripts/enemy.gd")
const HelicopterControllerScript = preload("res://scripts/enemies/heli_controller.gd")
const WeaponMeshes = preload("res://scripts/weapon_meshes.gd")
const WeaponData = preload("res://scripts/weapon_data.gd")
const AssetLoader = preload("res://scripts/asset_loader.gd")
const ModelCalibration = preload("res://scripts/model_calibration.gd")
const ProjectileScript = preload("res://scripts/projectile.gd")
const VFX = preload("res://scripts/vfx.gd")

@export_enum("main_bunker", "dual_aa") var role: String = "main_bunker"
@export var initial_yaw: float = 0.0
var _idle_scan_center_yaw: float = 0.0
@export var projectile_speed: float = 375.0
@export_range(0.1, 1.0, 0.05) var damage_scale: float = 0.5

var active_ai: bool = false
var turret_visible: bool = true
var sfx: Node
var _yaw_pivot: Node3D
var _pitch_pivot: Node3D
var _weapon_root: Node3D
var _flak_elevation_pivot: Node3D
var _muzzle_left: Marker3D
var _muzzle_right: Marker3D
var _muzzle_main: Node3D
var _dual_barrel_left: Node3D
var _dual_barrel_right: Node3D
var _dual_barrel_left_base: Vector3 = Vector3.ZERO
var _dual_barrel_right_base: Vector3 = Vector3.ZERO
var _dual_left_recoil: float = 0.0
var _dual_right_recoil: float = 0.0
var _minigun_barrel: Node3D
var _flak_barrels: Array[Node3D] = []
var _flak_muzzles: Array[Node3D] = []
var _flak_barrel_base_positions: Array[Vector3] = []
var _flak_recoil_offsets: Array[float] = []
var _flak_next_barrel: int = 0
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
var _weapon_config: Dictionary = {}

func setup(p_role: String, p_yaw: float, p_sfx: Node = null) -> void:
	role = p_role
	initial_yaw = p_yaw
	_idle_scan_center_yaw = p_yaw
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
	var weapon_id := "dual_autocannon" if role == "dual_aa" else "flakvierling_38"
	if role == "dual_aa":
		_pitch_pivot.add_child(_weapon_root)
	else:
		_yaw_pivot.add_child(_weapon_root)
	_weapon_config.clear()
	for weapon_entry in WeaponData.get_weapons():
		if str(weapon_entry.get("id", "")) == weapon_id:
			_weapon_config = weapon_entry.duplicate(true)
			break
	if _weapon_config.is_empty():
		push_error("[AIBunkerGunner] Missing weapon_data entry: " + weapon_id)
	var parts: Dictionary = {}
	var external_model_loaded := AssetLoader.try_add_model(_weapon_root, "weapons", weapon_id, 1.0)
	if external_model_loaded:
		if role == "main_bunker":
			AssetLoader.set_flakvierling_first_person_mode(_weapon_root, false)
			_flak_elevation_pivot = _weapon_root.find_child("Elevation_Pivot", true, false) as Node3D
		_dual_barrel_left = _weapon_root.find_child("DualBarrelLeft", true, false) as Node3D
		_dual_barrel_right = _weapon_root.find_child("DualBarrelRight", true, false) as Node3D
		_minigun_barrel = _weapon_root.find_child("MinigunBarrel", true, false) as Node3D
	else:
		parts = WeaponMeshes.build_weapon(_weapon_root, weapon_id)
		_dual_barrel_left = parts.get("dual_barrel_left") as Node3D
		_dual_barrel_right = parts.get("dual_barrel_right") as Node3D
		_minigun_barrel = parts.get("minigun_barrel") as Node3D
	if role == "main_bunker" and not is_instance_valid(_flak_elevation_pivot):
		_weapon_root.reparent(_pitch_pivot, true)
	if is_instance_valid(_dual_barrel_left):
		_dual_barrel_left_base = _dual_barrel_left.position
	if is_instance_valid(_dual_barrel_right):
		_dual_barrel_right_base = _dual_barrel_right.position
	if role == "dual_aa":
		_muzzle_main = _weapon_root.find_child("MuzzlePoint", true, false) as Node3D
		if not is_instance_valid(_muzzle_main):
			_muzzle_main = Marker3D.new()
			_muzzle_main.name = "AIMuzzle"
			_muzzle_main.position = parts.get("muzzle_pos", Vector3(0.0, 0.04, -1.3))
			_weapon_root.add_child(_muzzle_main)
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
		# Keep all four quad barrels addressable even when an imported GLB omits
		# one or more authored muzzle markers. Offsets match WeaponMeshes' Flak38.
		var flak_suffixes: Array[String] = ["TL", "BR", "TR", "BL"]
		for barrel_index in range(flak_suffixes.size()):
			var suffix := flak_suffixes[barrel_index]
			var side_x := -0.12 if barrel_index in [0, 3] else 0.12
			var row_y := 0.11 if barrel_index in [0, 2] else -0.11
			var barrel := _weapon_root.find_child("Barrel_" + suffix, true, false) as Node3D
			var muzzle := _weapon_root.find_child("Muzzle_" + suffix, true, false) as Node3D
			if not is_instance_valid(muzzle):
				muzzle = Marker3D.new()
				muzzle.name = "AIFallbackMuzzle_" + suffix
				muzzle.position = Vector3(side_x, row_y, -1.36)
				_weapon_root.add_child(muzzle)
			_flak_barrels.append(barrel)
			_flak_muzzles.append(muzzle)
			_flak_barrel_base_positions.append(barrel.position if is_instance_valid(barrel) else Vector3.ZERO)
			_flak_recoil_offsets.append(0.0)
		_muzzle_main = _flak_muzzles[0]
		if _flak_muzzles.size() != 4:
			push_error("[AIBunkerGunner] Flakvierling must expose four muzzle points.")

	# Imported Flakvierling GLB keeps its authored origin/transform, matching the 3D preview.
	# Only procedural fallback geometry needs runtime AABB grounding.
	if not external_model_loaded:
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
	_idle_scan_center_yaw = yaw
	# Station-change callbacks may be repeated during camera transitions. Do not
	# restart grace/burst/cooldown state when the requested state is unchanged.
	if active_ai == enabled:
		return
	active_ai = enabled
	if is_instance_valid(_yaw_pivot):
		_yaw_pivot.rotation.y = yaw
	if role == "dual_aa" and is_instance_valid(_pitch_pivot):
		_pitch_pivot.rotation.x = pitch
	elif is_instance_valid(_flak_elevation_pivot):
		_flak_elevation_pivot.rotation.x = pitch
	elif is_instance_valid(_pitch_pivot):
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
	if is_instance_valid(_flak_elevation_pivot):
		return _flak_elevation_pivot.rotation.x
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
	for i in range(mini(_flak_barrels.size(), _flak_barrel_base_positions.size())):
		var flak_barrel := _flak_barrels[i]
		if is_instance_valid(flak_barrel):
			_flak_recoil_offsets[i] = move_toward(_flak_recoil_offsets[i], 0.0, delta * 1.8)
			flak_barrel.position = _flak_barrel_base_positions[i] + Vector3(0.0, 0.0, _flak_recoil_offsets[i])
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
	if role == "dual_aa":
		if _is_valid_dual_aa_ai_target(_target) and _target_in_role_range(_target) and _target_in_role_arc(_target):
			_target_lock_time -= delta
			if _target_lock_time > 0.0:
				return
		_target = _choose_target()
		if is_instance_valid(_target):
			_target_lock_time = randf_range(1.5, 2.5)
			_last_target_position = _target.global_position
		else:
			# No hostile helicopter: cancel any pending burst so the turret never fires at the ground.
			_target_lock_time = 0.0
			_burst_left = 0.0
			_pause_left = 0.0
			_fire_clock = 0.0
		return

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
		if role == "dual_aa":
			if not _is_valid_dual_aa_ai_target(enemy):
				continue
			if _target_in_role_range(enemy) and _target_in_role_arc(enemy):
				air.append(enemy)
			continue
		if not _is_valid_target(enemy):
			continue
		var d := global_position.distance_to(enemy.global_position)
		var et: Variant = enemy.get("enemy_type")
		var is_air := enemy.is_in_group("helicopters") or (et != null and int(et) == 6)
		if not is_air and d >= 10.0 and d <= 220.0 and _within_main_weapon_arc(enemy):
			ground.append(enemy)
		elif is_air and d >= 18.0 and d <= 220.0 and _within_main_weapon_arc(enemy):
			air.append(enemy)
	return _closest(air) if role == "dual_aa" else (_closest(ground) if not ground.is_empty() else _closest(air))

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

func _is_valid_dual_aa_ai_target(candidate: Variant) -> bool:
	# Accept Variant so a freed Object reference can be rejected here instead of
	# failing GDScript's Node3D argument type check before this function runs.
	if not is_instance_valid(candidate) or not candidate is Node3D:
		return false
	if not candidate.is_inside_tree() or candidate.is_queued_for_deletion():
		return false
	# The helicopter controller is the only accepted runtime class; group and enum checks
	# provide an explicit hostile-aircraft contract and reject jets/ground Enemy nodes.
	if candidate.get_script() != HelicopterControllerScript:
		return false
	if not candidate.is_in_group("enemies") or not candidate.is_in_group("helicopters"):
		return false
	var enemy_type_value: Variant = candidate.get("enemy_type")
	if enemy_type_value == null or int(enemy_type_value) != 3:
		return false
	if bool(candidate.get("_is_dead")):
		return false
	var hp_value: Variant = candidate.get("hp")
	return hp_value != null and float(hp_value) > 0.0

func _target_in_role_arc(target: Node3D) -> bool:
	if role == "dual_aa":
		return _is_valid_dual_aa_ai_target(target) and _within_dual_aa_helicopter_arc(target)
	return _within_main_weapon_arc(target)

func _target_in_role_range(target: Node3D) -> bool:
	var d := global_position.distance_to(target.global_position)
	var is_air := target.is_in_group("helicopters") or int(target.get("enemy_type")) == 6
	if role == "dual_aa":
		return _is_valid_dual_aa_ai_target(target) and d >= 25.0 and d <= 360.0
	return d >= (18.0 if is_air else 10.0) and d <= 220.0

func _within_dual_aa_helicopter_arc(target: Node3D) -> bool:
	var delta := target.global_position - global_position
	var elevation := rad_to_deg(atan2(delta.y, Vector2(delta.x, delta.z).length()))
	return elevation >= -14.0 and elevation <= 78.0

func _within_main_weapon_arc(target: Node3D) -> bool:
	var delta := target.global_position - global_position
	var elevation := rad_to_deg(atan2(delta.y, Vector2(delta.x, delta.z).length()))
	return elevation >= -16.0 and elevation <= 68.0

func _update_aim(delta: float) -> void:
	if not is_instance_valid(_target):
		_scan_time += delta
		if role == "dual_aa":
			if is_instance_valid(_yaw_pivot):
				var idle_yaw := _idle_scan_center_yaw + sin(_scan_time * 0.32) * deg_to_rad(24.0)
				_yaw_pivot.rotation.y = rotate_toward(_yaw_pivot.rotation.y, idle_yaw, deg_to_rad(115.0) * delta)
			if is_instance_valid(_pitch_pivot):
				var sky_watch_pitch := deg_to_rad(15.0 + sin(_scan_time * 0.48) * 3.0)
				_pitch_pivot.rotation.x = move_toward(_pitch_pivot.rotation.x, sky_watch_pitch, deg_to_rad(115.0) * delta)
		else:
			if is_instance_valid(_yaw_pivot):
				_yaw_pivot.rotation.y = initial_yaw + sin(_scan_time * 0.32) * deg_to_rad(24.0)
			if is_instance_valid(_flak_elevation_pivot):
				_flak_elevation_pivot.rotation.x = sin(_scan_time * 0.48) * deg_to_rad(4.0)
			elif is_instance_valid(_pitch_pivot):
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
	var effective_projectile_speed := projectile_speed if role == "dual_aa" else float(_weapon_config.get("projectile_speed", 310.0))
	var aim_pos := target_pos + velocity * clampf(dist / maxf(effective_projectile_speed, 1.0), 0.0, 1.4)
	var direction := aim_pos - global_position
	var horizontal_distance := Vector2(direction.x, direction.z).length()
	var desired_yaw := atan2(-direction.x, -direction.z)
	var desired_pitch := atan2(direction.y, horizontal_distance)
	var max_pitch := 78.0 if role == "dual_aa" else 68.0
	var min_pitch := -14.0 if role == "dual_aa" else -16.0
	desired_pitch = clampf(desired_pitch, deg_to_rad(min_pitch), deg_to_rad(max_pitch))
	# Clamp the predicted aim point too, so the fire gate compares against the
	# same reachable direction that the turret is tracking.
	if role != "dual_aa":
		var horizontal_direction := Vector3(direction.x, 0.0, direction.z).normalized()
		var clamped_horizontal := maxf(horizontal_distance, 1.0)
		aim_pos = global_position + horizontal_direction * (cos(desired_pitch) * clamped_horizontal) + Vector3.UP * (sin(desired_pitch) * clamped_horizontal)
	var turn_speed := 115.0 if role == "dual_aa" else 135.0
	var yaw_step := deg_to_rad(turn_speed) * delta
	_yaw_pivot.rotation.y = rotate_toward(_yaw_pivot.rotation.y, desired_yaw, yaw_step)
	if role == "main_bunker" and is_instance_valid(_flak_elevation_pivot):
		_flak_elevation_pivot.rotation.x = move_toward(_flak_elevation_pivot.rotation.x, desired_pitch, yaw_step)
	else:
		_pitch_pivot.rotation.x = move_toward(_pitch_pivot.rotation.x, desired_pitch, yaw_step)
	_predicted_aim = aim_pos

func _update_burst(delta: float) -> void:
	if role == "dual_aa" and not _is_valid_dual_aa_ai_target(_target):
		_burst_left = 0.0
		_pause_left = 0.0
		_fire_clock = 0.0
		return
	if _burst_left > 0.0:
		_burst_left -= delta
		_fire_clock -= delta
		if _fire_clock <= 0.0 and is_instance_valid(_target):
			var aim_pos: Vector3 = _predicted_aim if _predicted_aim != Vector3.ZERO else _target.global_position
			var aim_basis := _flak_elevation_pivot.global_transform.basis if role == "main_bunker" and is_instance_valid(_flak_elevation_pivot) else _pitch_pivot.global_transform.basis
			var forward := -aim_basis.z
			var aim_origin := _muzzle_main.global_position if role == "dual_aa" else (_weapon_root.global_position if is_instance_valid(_weapon_root) else _pitch_pivot.global_position)
			var desired := (aim_pos - aim_origin).normalized()
			var error := rad_to_deg(acos(clampf(forward.normalized().dot(desired), -1.0, 1.0)))
			var fire_tolerance := 7.0 if role == "dual_aa" else 9.5
			if error <= fire_tolerance and _target_in_role_range(_target) and _target_in_role_arc(_target):
				_fire_round(aim_pos)
			_fire_clock = 0.21 if role == "dual_aa" else float(_weapon_config.get("fire_rate", 0.105))
		if _burst_left <= 0.0:
			_pause_left = randf_range(0.6, 1.3) if role == "dual_aa" else randf_range(0.5, 1.1)
	elif _pause_left > 0.0:
		_pause_left -= delta
	else:
		_burst_left = randf_range(0.9, 1.8) if role == "dual_aa" else randf_range(1.0, 2.0)
		_fire_clock = 0.0

func _fire_round(aim_pos: Vector3) -> void:
	if not is_instance_valid(_target):
		return
	if role == "dual_aa":
		if not _is_valid_dual_aa_ai_target(_target) or not _target_in_role_range(_target) or not _target_in_role_arc(_target):
			return
	elif not _is_valid_target(_target) or not _target_in_role_range(_target) or not _target_in_role_arc(_target):
		return
	var muzzle: Node3D = _muzzle_main
	if role == "dual_aa":
		muzzle = _muzzle_left if _next_left else _muzzle_right
		if _next_left:
			_dual_left_recoil = 0.17
		else:
			_dual_right_recoil = 0.17
		_next_left = not _next_left
	elif not _flak_muzzles.is_empty():
		var barrel_index := _flak_next_barrel % _flak_muzzles.size()
		muzzle = _flak_muzzles[barrel_index]
		_flak_next_barrel = (_flak_next_barrel + 1) % _flak_muzzles.size()
		_flak_recoil_offsets[barrel_index] = 0.075
	var muzzle_origin := muzzle.global_position
	var direction := (aim_pos - muzzle_origin).normalized()
	var spread := deg_to_rad(1.0)
	direction = (direction + _yaw_pivot.global_transform.basis.x * randf_range(-spread, spread) + ( _flak_elevation_pivot.global_transform.basis.y if role == "main_bunker" and is_instance_valid(_flak_elevation_pivot) else _pitch_pivot.global_transform.basis.y) * randf_range(-spread, spread)).normalized()
	var is_dual := role == "dual_aa"
	var damage_value := float(_weapon_config.get("damage", 165.0 if is_dual else 260.0)) * damage_scale
	var projectile_origin := muzzle_origin
	var projectile: Node3D
	var projectile_parent := get_parent()
	if not is_instance_valid(projectile_parent):
		push_error("[AIBunkerGunner] Cannot fire: projectile parent is invalid.")
		return
	if is_dual:
		# Match Player dual_autocannon: 375 m/s flak shell, 5.5 m fuse,
		# 12 m splash, and the same projectile-owned tracer/airburst VFX.
		projectile = ProjectileScript.acquire(projectile_parent, true, false)
		if is_instance_valid(projectile):
			projectile.call(
				"setup", projectile_origin, direction, projectile_speed,
				damage_value, 12.0, 1.25, 0.015, null,
				Color(0.30, 0.36, 0.34), true, 5.5, false, false, true
			)
	else:
		# Match Player flakvierling_38: heavy 20 mm kinetic shot, not a flak shell.
		# Player uses acquire(false, true), p_is_flak=false, fuse=0 and heavy=true.
		projectile = ProjectileScript.acquire(projectile_parent, false, true)
		if is_instance_valid(projectile):
			projectile.call(
				"setup", projectile_origin, direction, float(_weapon_config.get("projectile_speed", 310.0)),
				damage_value, 0.0, float(_weapon_config.get("armor_pen", 2.0)), 0.0, null,
				Color(0.34, 0.39, 0.32), false, 0.0, true, false, true, true
			)
	if not is_instance_valid(projectile):
		push_error("[AIBunkerGunner] Projectile pool failed to provide a shot for " + ("dual_autocannon" if is_dual else "flakvierling_38"))
		return
	# Both stations exclude their own tower collider and retain the normal
	# enemy damage/death/wave callback; supply drops are ignored by setup.
	var tower_collision := projectile_parent.find_child("TowerCollision", true, false) as StaticBody3D
	if is_instance_valid(tower_collision):
		projectile.set("owner_exclude", tower_collision.get_rid())
	projectile.connect("exploded", Callable(self, "_on_ai_projectile_exploded"))
	VFX.spawn_enemy_muzzle(get_parent(), muzzle_origin, Color(1.0, 0.52, 0.18) if is_dual else Color(1.0, 0.62, 0.24))
	VFX.spawn_muzzle_sparks(get_parent(), muzzle_origin, direction, "dual_autocannon" if is_dual else "flakvierling_38")
	_recoil = 0.035 if is_dual else 0.06
	if is_instance_valid(sfx) and sfx.has_method("play_3d") and is_instance_valid(_ai_audio_player):
		var sound_id := "autocannon" if is_dual else "flakvierling"
		sfx.call("play_3d", self, sound_id, muzzle_origin, -12.0, 0.025, _ai_audio_player)

func _get_local_position_in_root(root: Node3D, node: Node3D) -> Vector3:
	var relative := Transform3D.IDENTITY
	var cursor: Node = node
	while cursor != null and cursor != root:
		if cursor is Node3D:
			relative = (cursor as Node3D).transform * relative
		cursor = cursor.get_parent()
	return relative.origin


func _on_ai_projectile_exploded(pos: Vector3, radius: float, damage: float, armor_pen: float, airburst: bool, direct_target: Node, proximity_trigger: bool) -> void:
	var direct_enemy: Node = direct_target if is_instance_valid(direct_target) and direct_target.is_in_group("enemies") else null
	if role == "dual_aa" and is_instance_valid(direct_enemy) and direct_enemy.is_in_group("landing_craft"):
		direct_enemy = null
	if role == "dual_aa" and is_instance_valid(direct_enemy) and not _is_valid_dual_aa_ai_target(direct_enemy as Node3D):
		direct_enemy = null
	if is_instance_valid(direct_enemy) and _is_valid_target(direct_enemy as Node3D) and direct_enemy.has_method("take_damage"):
		var direct_multiplier := 0.90 if proximity_trigger else 1.0
		var direct_type: Variant = direct_enemy.get("enemy_type")
		if airburst and direct_type != null and int(direct_type) in [3, 6]:
			direct_multiplier *= 1.35
		direct_enemy.call("take_damage", damage * direct_multiplier, armor_pen, pos)
	if radius <= 0.01:
		return
	var safe_radius := maxf(radius, 0.001)
	for enemy in EnemyRegistry.get_active_enemies():
		if not is_instance_valid(enemy) or enemy == direct_enemy or not _is_valid_target(enemy):
			continue
		if role == "dual_aa" and enemy.is_in_group("landing_craft"):
			continue
		if role == "dual_aa" and not _is_valid_dual_aa_ai_target(enemy):
			continue
		if enemy.is_in_group("airdrops") or enemy.is_in_group("supply_airdrop"):
			continue
		var enemy_type_value: Variant = enemy.get("enemy_type")
		var is_air_target := enemy.is_in_group("helicopters") or (enemy_type_value != null and int(enemy_type_value) in [3, 6])
		var target_center := enemy.global_position if is_air_target else enemy.global_position + Vector3(0.0, 1.2, 0.0)
		var body_pad := 2.5 if is_air_target else 0.6
		if enemy.has_method("is_vehicle") and bool(enemy.call("is_vehicle")):
			body_pad = 4.5
		var effective_distance := maxf(0.0, pos.distance_to(target_center) - body_pad)
		if effective_distance > radius:
			continue
		var falloff := 1.0 - (effective_distance / safe_radius) * 0.55
		var air_multiplier := 1.35 if airburst and is_air_target else 1.0
		enemy.call("take_damage", damage * falloff * air_multiplier, armor_pen, pos)
