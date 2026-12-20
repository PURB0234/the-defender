extends Node3D

# ==============================================================================
# PLAYER BUNKER CONTROLLER (CLEAN 3-STATION MODULAR ARCHITECTURE)
# [1] Flakvierling 38 (Bunker Utama) | [2] Dual AA-Cannon | [3] Flak 88 Station
# ==============================================================================

const WeaponData = preload("res://scripts/weapon_data.gd")
const ProjectileScript = preload("res://scripts/projectile.gd")
const VFX = preload("res://scripts/vfx.gd")
const Flak88AmmoData = preload("res://scripts/flak88_ammo_data.gd")
const PlayerBallistics = preload("res://scripts/player/combat/player_ballistics.gd")
const PlayerViewmodelBuilder = preload("res://scripts/player/viewmodel/player_viewmodel_builder.gd")

signal weapon_changed(weapon: Dictionary, index: int)
signal ammo_changed(weapon: Dictionary)
signal hit_confirmed(is_kill: bool)
signal zoom_changed(is_zoomed: bool)
signal ads_blend_changed(blend: float)
signal station_changed(is_dual_station: bool, transitioning: bool)

var camera: Camera3D
var yaw_pivot: Node3D
var pitch_pivot: Node3D
var weapon_mount: Node3D
var muzzle_point: Marker3D
var muzzle_light: OmniLight3D
var muzzle_flash: Node3D
var _heavy_aa_muzzle_flash: Node3D = null

var weapons: Array[Dictionary] = []
var current_index: int = 0
var _viewmodel_cache: Dictionary = {}
var _active_viewmodel_id: String = ""
var _weapons_warmed_up: bool = false
var sfx: Node = null
var shell_pool: Node = null
var world_root: Node3D = null
var bunker_origin_xz: Vector2 = Vector2.ZERO
var bunker_initial_yaw: float = 0.0
var bunker_anchor_y: float = 0.0
var auto_snap_bunker_to_terrain: bool = true
var dual_aa_station_position: Vector3 = Vector3.ZERO
var dual_aa_station_yaw: float = 0.0
var has_dual_aa_station: bool = false
var flak88_station_position: Vector3 = Vector3.ZERO
var flak88_station_yaw: float = 0.0
var has_flak88_station: bool = false
var _station_is_dual: bool = false
var _station_is_flak88: bool = false
var _station_target_id: String = "main"
var _station_transition_tween: Tween
var _station_transitioning: bool = false

var yaw_rad: float = 0.0
var pitch_rad: float = 0.0
var _aim_target_yaw: float = 0.0
var _aim_target_pitch: float = 0.0
var _aim_yaw_velocity: float = 0.0
var _aim_pitch_velocity: float = 0.0
var _visual_lag_yaw: float = 0.0
var _visual_lag_pitch: float = 0.0
var mouse_sensitivity: float = 0.0024
var damage_multiplier: float = 1.0
var is_zoomed: bool = false
var flak88_scoped: bool = false
var flak88_ammo_menu_open: bool = false
var flak88_ammo: Dictionary = Flak88AmmoData.create_default_stock()
var flak88_active_ammo: String = "BONUS_155"
var controls_enabled: bool = true:
	set(value):
		controls_enabled = value
		if not value:
			_fire_input_lock = true
			is_zoomed = false
			_dual_aa_ads_blend = 0.0
			ads_blend_changed.emit(0.0)
			if is_instance_valid(camera):
				camera.fov = 72.0
			if is_instance_valid(weapon_mount):
				weapon_mount.visible = true
			zoom_changed.emit(false)
			if is_instance_valid(sfx) and sfx.has_method("stop_weapon_audio"):
				sfx.call("stop_weapon_audio")
		elif is_inside_tree():
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

var _fire_cooldown: float = 0.0
var _fire_input_lock: bool = false
var _shake_strength: float = 0.0
var _external_shake_strength: float = 0.0
var _muzzle_flash_timer: float = 0.0
var _muzzle_flash_max_time: float = 0.055
var _muzzle_flash_base_scale: Vector3 = Vector3.ONE
var _heavy_aa_flash_base_scale: Vector3 = Vector3.ONE

var _base_mount_pos: Vector3 = Vector3(0.0, -0.43, -0.84)
var _dual_barrel_next_left: bool = true
var _dual_autocannon_external: bool = false
var _dual_aa_ads_blend: float = 0.0
var _dual_aa_sight_point: Node3D = null
var _dual_aa_sight_local_pos: Vector3 = Vector3.ZERO
var _muzzle_left_pos: Vector3 = Vector3(-0.145, 0.03, -1.60)
var _muzzle_right_pos: Vector3 = Vector3(0.145, 0.03, -1.60)
var _dual_barrel_left: Node3D = null
var _dual_barrel_right: Node3D = null
var _dual_barrel_left_base_pos: Vector3 = Vector3.ZERO
var _dual_barrel_right_base_pos: Vector3 = Vector3.ZERO
var _dual_barrel_recoil_axis: Vector3 = Vector3(0.0, 0.0, 1.0)
var _dual_barrel_kick_amount: float = 0.22
var _dual_left_recoil: float = 0.0
var _dual_right_recoil: float = 0.0

var _flak_barrels: Array[Node3D] = []
var _flak_muzzles: Array[Node3D] = []
var _flak_flash_rigs: Array[Node3D] = []
var _flak_last_fired_index: int = 0
var _flak_barrel_base_positions: Array[Vector3] = []
var _flak_recoil_offsets: Array[float] = []
var _flak_barrel_velocities: Array[float] = []
var _flak_vm_root: Node3D = null
var _flak_vm_base_position: Vector3 = Vector3.ZERO
var _flak_vm_base_rotation: Vector3 = Vector3.ZERO
var _flak_sway: Vector3 = Vector3.ZERO
var _flak_sway_target: Vector3 = Vector3.ZERO
var _flak_barrel_next_index: int = 0

var _dynamic_spread: float = 0.0

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		if is_instance_valid(sfx) and sfx.has_method("stop_weapon_audio"):
			sfx.call("stop_weapon_audio")

func set_bunker_anchor(origin_xz: Vector2, initial_yaw: float, anchor_y: float = 0.0, auto_snap: bool = true) -> void:
	bunker_origin_xz = origin_xz
	bunker_initial_yaw = initial_yaw
	bunker_anchor_y = anchor_y
	auto_snap_bunker_to_terrain = auto_snap
	yaw_rad = initial_yaw

func get_bunker_position() -> Vector3:
	return global_position

func is_dual_station_active() -> bool:
	return _station_is_dual

func get_current_weapon_id() -> String:
	if weapons.is_empty() or current_index < 0 or current_index >= weapons.size():
		return ""
	return str(weapons[current_index].get("id", ""))

func get_weapon_index_by_id(weapon_id: String) -> int:
	for i in range(weapons.size()):
		if str(weapons[i].get("id", "")) == weapon_id:
			return i
	return -1

func configure_dual_aa_station(world_position: Vector3, initial_yaw: float, enabled: bool = true) -> void:
	has_dual_aa_station = enabled
	dual_aa_station_position = world_position
	dual_aa_station_yaw = initial_yaw
	_station_is_dual = false
	_station_is_flak88 = false
	_station_target_id = "main"
	station_changed.emit(false, false)

func configure_flak88_station(world_position: Vector3, initial_yaw: float, enabled: bool = true) -> void:
	has_flak88_station = enabled
	flak88_station_position = world_position
	flak88_station_yaw = initial_yaw
	_station_is_flak88 = false

func _start_station_glide(target_id: String) -> void:
	if target_id == "dual" and not has_dual_aa_station:
		return
	if target_id == "flak88" and not has_flak88_station:
		return
	if _station_transitioning and _station_target_id == target_id:
		return
	if not _station_transitioning:
		if target_id == "dual" and _station_is_dual:
			return
		if target_id == "flak88" and _station_is_flak88:
			return
		if target_id == "main" and not _station_is_dual and not _station_is_flak88:
			return
	if is_instance_valid(_station_transition_tween):
		_station_transition_tween.kill()
	_station_target_id = target_id
	_station_transitioning = true
	_fire_input_lock = true
	_fire_cooldown = maxf(_fire_cooldown, 0.18)
	if is_instance_valid(sfx) and sfx.has_method("stop_weapon_audio"):
		sfx.call("stop_weapon_audio")
	station_changed.emit(_station_is_dual, true)
	var start_position := global_position
	var start_yaw := yaw_rad
	var destination := Vector3(bunker_origin_xz.x, bunker_anchor_y + 1.85, bunker_origin_xz.y)
	var destination_yaw := bunker_initial_yaw
	var terrain_ref := world_root.find_child("TerrainSystem", true, false) if is_instance_valid(world_root) else null
	if auto_snap_bunker_to_terrain and is_instance_valid(terrain_ref) and terrain_ref.has_method("get_terrain_height"):
		destination.y = float(terrain_ref.call("get_terrain_height", destination.x, destination.z)) + 1.85
	if target_id == "dual":
		destination = dual_aa_station_position
		destination_yaw = dual_aa_station_yaw
	elif target_id == "flak88":
		destination = flak88_station_position
		destination_yaw = flak88_station_yaw
	var distance := start_position.distance_to(destination)
	var arc_lift := 1.8 + clampf(distance * 0.025, 0.0, 0.9)
	_station_transition_tween = create_tween()
	_station_transition_tween.set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	_station_transition_tween.tween_method(Callable(self, "_apply_station_glide").bind(start_position, destination, arc_lift, start_yaw, destination_yaw), 0.0, 1.0, 0.55)
	_station_transition_tween.tween_callback(func() -> void:
		_station_is_dual = target_id == "dual"
		_station_is_flak88 = target_id == "flak88"
		_station_transitioning = false
		_station_transition_tween = null
		station_changed.emit(_station_is_dual, false)
	)

func _apply_station_glide(t: float, start_position: Vector3, destination: Vector3, arc_lift: float, start_yaw: float, destination_yaw: float) -> void:
	var eased := t * t * (3.0 - 2.0 * t)
	global_position = start_position.lerp(destination, eased)
	global_position.y += sin(t * PI) * arc_lift
	yaw_rad = lerp_angle(start_yaw, destination_yaw, eased)
	_aim_target_yaw = yaw_rad
	if is_instance_valid(yaw_pivot):
		yaw_pivot.rotation.y = yaw_rad

func _ready() -> void:
	var terrain_node := world_root.find_child("TerrainSystem", true, false) if is_instance_valid(world_root) else null
	var ground_height := 0.0
	if is_instance_valid(terrain_node) and terrain_node.has_method("get_terrain_height"):
		ground_height = float(terrain_node.call("get_terrain_height", bunker_origin_xz.x, bunker_origin_xz.y))
	var bunker_base_y := ground_height if auto_snap_bunker_to_terrain else bunker_anchor_y
	position = Vector3(bunker_origin_xz.x, bunker_base_y + 1.85, bunker_origin_xz.y)
	weapons = WeaponData.get_weapons()

	yaw_pivot = Node3D.new()
	yaw_pivot.rotation.y = bunker_initial_yaw
	add_child(yaw_pivot)

	pitch_pivot = Node3D.new()
	yaw_pivot.add_child(pitch_pivot)

	camera = Camera3D.new()
	camera.fov = 72.0
	camera.near = 0.18
	camera.far = 800.0
	pitch_pivot.add_child(camera)

	weapon_mount = Node3D.new()
	weapon_mount.position = _base_mount_pos
	camera.add_child(weapon_mount)

	muzzle_point = Marker3D.new()
	muzzle_point.position = Vector3(0.0, 0.05, -0.95)
	weapon_mount.add_child(muzzle_point)

	muzzle_light = OmniLight3D.new()
	muzzle_light.light_color = Color(1.0, 0.78, 0.35)
	muzzle_light.light_energy = 0.0
	muzzle_light.omni_range = 7.5
	muzzle_point.add_child(muzzle_light)

	muzzle_flash = VFX.build_player_muzzle_flash(muzzle_point)
	_heavy_aa_muzzle_flash = VFX.build_heavy_aa_muzzle_flash(muzzle_point)

	_sync_flak88_weapon_slot()
	select_weapon(0)

func add_external_shake(trauma: float) -> void:
	_external_shake_strength = maxf(_external_shake_strength, clampf(trauma, 0.0, 0.18))

func sync_aim_targets() -> void:
	_aim_target_yaw = yaw_rad
	_aim_target_pitch = pitch_rad
	_aim_yaw_velocity = 0.0
	_aim_pitch_velocity = 0.0

func sync_ground_height() -> void:
	var terrain_node := world_root.find_child("TerrainSystem", true, false) if is_instance_valid(world_root) else null
	var ground_height := 0.0
	if is_instance_valid(terrain_node) and terrain_node.has_method("get_terrain_height"):
		ground_height = float(terrain_node.call("get_terrain_height", bunker_origin_xz.x, bunker_origin_xz.y))
	var bunker_base_y := ground_height if auto_snap_bunker_to_terrain else bunker_anchor_y
	global_position = Vector3(bunker_origin_xz.x, bunker_base_y + 1.85, bunker_origin_xz.y)
	yaw_rad = bunker_initial_yaw
	if is_instance_valid(yaw_pivot):
		yaw_pivot.rotation.y = bunker_initial_yaw

func _input(event: InputEvent) -> void:
	if not controls_enabled or weapons.is_empty():
		return
	if get_current_weapon_id() != "flak88_station":
		return
	if event is InputEventMouseButton and event.pressed:
		if not flak88_scoped and not flak88_ammo_menu_open:
			if event.button_index == MOUSE_BUTTON_WHEEL_UP:
				select_weapon((current_index - 1 + weapons.size()) % weapons.size())
				get_viewport().set_input_as_handled()
			elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				select_weapon((current_index + 1) % weapons.size())
				get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed and not event.echo:
		var key_index := -1
		match event.keycode:
			KEY_1: key_index = 0
			KEY_2: key_index = 1
			KEY_3: key_index = 2
		if key_index >= 0 and key_index < weapons.size() and key_index != current_index:
			select_weapon(key_index)
			get_viewport().set_input_as_handled()

func _unhandled_input(event: InputEvent) -> void:
	if not controls_enabled:
		return
	var selected_weapon_id := get_current_weapon_id()
	if selected_weapon_id == "flak88_station":
		return

	if event is InputEventMouseButton:
		var release_mouse := event as InputEventMouseButton
		if release_mouse.button_index == MOUSE_BUTTON_LEFT and not release_mouse.pressed and not Input.is_key_pressed(KEY_SPACE):
			_fire_input_lock = false
	elif event is InputEventKey:
		var release_key := event as InputEventKey
		if release_key.keycode == KEY_SPACE and not release_key.pressed and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
			_fire_input_lock = false

	if event is InputEventMouseMotion:
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			return
		var zoom_mult: float = 0.55 if is_zoomed else 1.0
		var sens: float = mouse_sensitivity * zoom_mult
		if selected_weapon_id == "flakvierling_38":
			_aim_target_yaw -= event.relative.x * sens
			_aim_target_pitch = clampf(_aim_target_pitch - event.relative.y * sens, deg_to_rad(-65.0), deg_to_rad(65.0))
			_flak_sway_target.y = clampf(-event.relative.x * 0.00095, deg_to_rad(-2.2), deg_to_rad(2.2))
			_flak_sway_target.x = clampf(event.relative.y * 0.00085, deg_to_rad(-2.2), deg_to_rad(2.2))
			_flak_sway_target.z = clampf(-event.relative.x * 0.00055, deg_to_rad(-1.5), deg_to_rad(1.5))
		else:
			yaw_rad -= event.relative.x * sens
			_aim_target_yaw = yaw_rad
			yaw_pivot.rotation.y = yaw_rad
			pitch_rad = clampf(pitch_rad - event.relative.y * sens, deg_to_rad(-65.0), deg_to_rad(65.0))
			_aim_target_pitch = pitch_rad
			pitch_pivot.rotation.x = pitch_rad

	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
			if weapons.is_empty():
				return
			is_zoomed = not is_zoomed
			zoom_changed.emit(is_zoomed)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			select_weapon((current_index - 1 + weapons.size()) % weapons.size())
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			select_weapon((current_index + 1) % weapons.size())

	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_1: select_weapon(0)
			KEY_2: select_weapon(1)
			KEY_3: select_weapon(2)

func _physics_process(delta: float) -> void:
	if controls_enabled and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

	var current_weapon_id := get_current_weapon_id()
	if current_weapon_id == "flakvierling_38":
		var traverse_speed: float = 16.0 if is_zoomed else 20.0
		var follow := 1.0 - exp(-traverse_speed * delta)
		var yaw_error := wrapf(_aim_target_yaw - yaw_rad, -PI, PI)
		var pitch_error := _aim_target_pitch - pitch_rad
		var previous_yaw: float = yaw_rad
		var previous_pitch: float = pitch_rad
		yaw_rad += yaw_error * follow
		pitch_rad = clampf(pitch_rad + pitch_error * follow, deg_to_rad(-65.0), deg_to_rad(65.0))
		_aim_yaw_velocity = wrapf(yaw_rad - previous_yaw, -PI, PI) / maxf(delta, 0.0001)
		_aim_pitch_velocity = (pitch_rad - previous_pitch) / maxf(delta, 0.0001)
		if absf(yaw_error) < 0.0008 and absf(_aim_yaw_velocity) < 0.004:
			yaw_rad = _aim_target_yaw
			_aim_yaw_velocity = 0.0
		if absf(pitch_error) < 0.0008 and absf(_aim_pitch_velocity) < 0.004:
			pitch_rad = _aim_target_pitch
			_aim_pitch_velocity = 0.0
		yaw_pivot.rotation.y = yaw_rad
		var lag_limit := deg_to_rad(0.35 if is_zoomed else 0.8)
		var desired_lag_yaw := clampf(-_aim_yaw_velocity * 0.0045, -lag_limit, lag_limit)
		var desired_lag_pitch := clampf(_aim_pitch_velocity * 0.0045, -lag_limit, lag_limit)
		var lag_follow := 1.0 - exp(-18.0 * delta)
		_visual_lag_yaw = lerpf(_visual_lag_yaw, desired_lag_yaw, lag_follow)
		_visual_lag_pitch = lerpf(_visual_lag_pitch, desired_lag_pitch, lag_follow)
	else:
		_aim_yaw_velocity = 0.0
		_aim_pitch_velocity = 0.0
		_visual_lag_yaw = lerpf(_visual_lag_yaw, 0.0, 1.0 - exp(-12.0 * delta))
		_visual_lag_pitch = lerpf(_visual_lag_pitch, 0.0, 1.0 - exp(-12.0 * delta))
		_aim_target_yaw = yaw_rad
		_aim_target_pitch = pitch_rad

	var is_aa_sight_weapon := current_weapon_id in ["dual_autocannon", "flakvierling_38"]
	var dual_ads_target := 1.0 if is_aa_sight_weapon and is_zoomed else 0.0
	_dual_aa_ads_blend = move_toward(_dual_aa_ads_blend, dual_ads_target, delta * 3.1)
	ads_blend_changed.emit(_dual_aa_ads_blend)
	var ads_t := _dual_aa_ads_blend
	var dual_ads_curve := ads_t * ads_t * ads_t * (ads_t * (ads_t * 6.0 - 15.0) + 10.0)
	var aa_ads_fov := 50.0 if current_weapon_id == "flakvierling_38" else 42.0
	if is_aa_sight_weapon:
		camera.fov = lerpf(72.0, aa_ads_fov, dual_ads_curve)
	else:
		camera.fov = lerpf(camera.fov, 72.0, delta * 12.0)

	pitch_pivot.rotation.x = pitch_rad
	weapon_mount.visible = current_weapon_id != "flak88_station"

	_dynamic_spread = lerpf(_dynamic_spread, 0.0, delta * 3.8)
	if current_weapon_id == "dual_autocannon":
		if is_instance_valid(_dual_aa_sight_point):
			var dual_ads_mount := Vector3(0.0, 0.0, -0.56) - _dual_aa_sight_local_pos
			weapon_mount.position = _base_mount_pos.lerp(dual_ads_mount, dual_ads_curve)
		else:
			weapon_mount.position = _base_mount_pos
	elif current_weapon_id == "flakvierling_38":
		weapon_mount.position.x = _base_mount_pos.x
		weapon_mount.position.y = _base_mount_pos.y + sin(dual_ads_curve * PI) * -0.015
		weapon_mount.position.z = _base_mount_pos.z
		if is_instance_valid(_dual_aa_sight_point):
			_dual_aa_sight_local_pos = weapon_mount.to_local(_dual_aa_sight_point.global_position)
			var desired_sight_mount_pos: Vector3 = PlayerViewmodelBuilder.FLAK38_ADS_SIGHT_TARGET - _dual_aa_sight_local_pos
			weapon_mount.position = _base_mount_pos.lerp(desired_sight_mount_pos, dual_ads_curve)

	weapon_mount.rotation.x = _visual_lag_pitch if current_weapon_id == "flakvierling_38" else 0.0
	weapon_mount.rotation.y = _visual_lag_yaw if current_weapon_id == "flakvierling_38" else 0.0

	if current_weapon_id == "flakvierling_38":
		var ads_damping: float = lerpf(1.0, 0.2, dual_ads_curve)
		_flak_sway = _flak_sway.lerp(_flak_sway_target, 1.0 - exp(-17.0 * delta))
		_flak_sway_target = _flak_sway_target.lerp(Vector3.ZERO, 1.0 - exp(-8.0 * delta))
		_flak_sway.x = clampf(_flak_sway.x, deg_to_rad(-2.2), deg_to_rad(2.2))
		_flak_sway.y = clampf(_flak_sway.y, deg_to_rad(-2.2), deg_to_rad(2.2))
		_flak_sway.z = clampf(_flak_sway.z, deg_to_rad(-1.5), deg_to_rad(1.5))
		for i in range(_flak_barrels.size()):
			var barrel_accel: float = -260.0 * _flak_recoil_offsets[i] - 22.0 * _flak_barrel_velocities[i]
			_flak_barrel_velocities[i] += barrel_accel * delta
			_flak_recoil_offsets[i] += _flak_barrel_velocities[i] * delta
			if absf(_flak_recoil_offsets[i]) < 0.0005 and absf(_flak_barrel_velocities[i]) < 0.005:
				_flak_recoil_offsets[i] = 0.0
				_flak_barrel_velocities[i] = 0.0
			if is_instance_valid(_flak_barrels[i]):
				_flak_barrels[i].position = _flak_barrel_base_positions[i] + Vector3(0.0, 0.0, _flak_recoil_offsets[i])
		if is_instance_valid(_flak_vm_root):
			_flak_vm_root.position = _flak_vm_base_position
			_flak_vm_root.rotation = _flak_vm_base_rotation + Vector3(
				_visual_lag_pitch + _flak_sway.x * ads_damping,
				_visual_lag_yaw + _flak_sway.y * ads_damping,
				_flak_sway.z * ads_damping
			)
	else:
		_flak_sway = _flak_sway.lerp(Vector3.ZERO, 1.0 - exp(-16.0 * delta))
		_flak_sway_target = Vector3.ZERO
		if is_instance_valid(_flak_vm_root):
			_flak_vm_root.position = _flak_vm_base_position
			_flak_vm_root.rotation = _flak_vm_base_rotation

	_dual_left_recoil = lerpf(_dual_left_recoil, 0.0, clampf(delta * 13.5, 0.0, 1.0))
	_dual_right_recoil = lerpf(_dual_right_recoil, 0.0, clampf(delta * 13.5, 0.0, 1.0))
	if is_instance_valid(_dual_barrel_left):
		_dual_barrel_left.position = _dual_barrel_left_base_pos + _dual_barrel_recoil_axis * _dual_left_recoil
	if is_instance_valid(_dual_barrel_right):
		_dual_barrel_right.position = _dual_barrel_right_base_pos + _dual_barrel_recoil_axis * _dual_right_recoil

	_external_shake_strength = lerpf(_external_shake_strength, 0.0, delta * 5.5)
	_shake_strength = 0.0
	var combined_shake: float = maxf(_shake_strength, _external_shake_strength)
	camera.h_offset = randf_range(-combined_shake, combined_shake) if combined_shake > 0.001 else 0.0
	camera.v_offset = randf_range(-combined_shake, combined_shake) if combined_shake > 0.001 else 0.0

	if _muzzle_flash_timer > 0.0:
		_muzzle_flash_timer -= delta
		var flash_ratio := clampf(_muzzle_flash_timer / maxf(_muzzle_flash_max_time, 0.001), 0.0, 1.0)
		muzzle_light.light_energy = 4.5 * flash_ratio
		if is_instance_valid(_heavy_aa_muzzle_flash) and current_weapon_id == "flakvierling_38":
			_heavy_aa_muzzle_flash.scale = _heavy_aa_flash_base_scale * lerpf(0.78, 1.0, flash_ratio)
		else:
			muzzle_flash.scale = _muzzle_flash_base_scale * lerpf(0.65, 1.0, flash_ratio)
		if _muzzle_flash_timer <= 0.0:
			muzzle_flash.visible = false
			if is_instance_valid(_heavy_aa_muzzle_flash):
				_heavy_aa_muzzle_flash.visible = false
			for flak_flash in _flak_flash_rigs:
				if is_instance_valid(flak_flash):
					flak_flash.visible = false
			muzzle_light.light_energy = 0.0

	if _fire_cooldown > 0.0:
		_fire_cooldown -= delta

	if not controls_enabled or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return

	var key_yaw := 0.0
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		key_yaw += 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		key_yaw -= 1.0
	if key_yaw != 0.0:
		if current_weapon_id == "flakvierling_38":
			_aim_target_yaw += key_yaw * 1.8 * delta
		else:
			yaw_rad += key_yaw * 1.8 * delta
			_aim_target_yaw = yaw_rad
			yaw_pivot.rotation.y = yaw_rad

	var fire_input_down := Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) or Input.is_key_pressed(KEY_SPACE)
	if _fire_input_lock and not fire_input_down:
		_fire_input_lock = false
	var firing := not _fire_input_lock and not _station_transitioning and fire_input_down
	if firing and _fire_cooldown <= 0.0:
		_try_fire()

func select_weapon(index: int) -> void:
	if index < 0 or index >= weapons.size():
		return
	_dual_aa_ads_blend = 0.0
	ads_blend_changed.emit(0.0)
	_fire_input_lock = true
	_fire_cooldown = maxf(_fire_cooldown, 0.18)
	_dual_left_recoil = 0.0
	_dual_right_recoil = 0.0
	if is_instance_valid(sfx) and sfx.has_method("stop_weapon_audio"):
		sfx.call("stop_weapon_audio")
	weapon_mount.visible = true
	is_zoomed = false
	flak88_scoped = false
	flak88_ammo_menu_open = false
	if is_instance_valid(camera):
		camera.fov = 72.0
	current_index = index
	var selected_id := get_current_weapon_id()
	if has_dual_aa_station or has_flak88_station:
		var station_target := "main"
		if selected_id == "dual_autocannon" and has_dual_aa_station:
			station_target = "dual"
		elif selected_id == "flak88_station":
			station_target = "flak88"
		_start_station_glide(station_target)
	_aim_target_yaw = yaw_rad
	_aim_target_pitch = pitch_rad
	_aim_yaw_velocity = 0.0
	_aim_pitch_velocity = 0.0
	_visual_lag_yaw = 0.0
	_visual_lag_pitch = 0.0
	_flak_sway = Vector3.ZERO
	_flak_sway_target = Vector3.ZERO
	_flak_barrel_velocities.fill(0.0)
	zoom_changed.emit(false)
	if is_instance_valid(sfx):
		sfx.play("switch", -10.0, 0.05)
	if selected_id == "flakvierling_38":
		weapon_mount.rotation = Vector3.ZERO
	else:
		var switch_tween := create_tween()
		switch_tween.tween_property(weapon_mount, "rotation:z", 0.12, 0.08)
		switch_tween.tween_property(weapon_mount, "rotation:z", 0.0, 0.16)
	if selected_id == "flak88_station":
		_sync_flak88_weapon_slot()
		if not _active_viewmodel_id.is_empty() and _viewmodel_cache.has(_active_viewmodel_id):
			var previous_entry: Dictionary = _viewmodel_cache[_active_viewmodel_id]
			var previous_root := previous_entry.get("root") as Node3D
			if is_instance_valid(previous_root):
				previous_root.visible = false
		_active_viewmodel_id = ""
		weapon_mount.visible = false
	else:
		weapon_mount.visible = true
		_rebuild_weapon_viewmodel(weapons[current_index])
	weapon_changed.emit(weapons[current_index], current_index)
	ammo_changed.emit(weapons[current_index])

func clear_transient_weapon_effects() -> void:
	_muzzle_flash_timer = 0.0
	if is_instance_valid(muzzle_flash):
		muzzle_flash.visible = false
	if is_instance_valid(_heavy_aa_muzzle_flash):
		_heavy_aa_muzzle_flash.visible = false
	for flak_flash in _flak_flash_rigs:
		if is_instance_valid(flak_flash):
			flak_flash.visible = false
	if is_instance_valid(muzzle_light):
		muzzle_light.light_energy = 0.0
	if is_instance_valid(camera):
		camera.h_offset = 0.0
		camera.v_offset = 0.0

func get_current_weapon() -> Dictionary:
	return weapons[current_index]

func _sync_flak88_weapon_slot() -> void:
	var f88_idx := get_weapon_index_by_id("flak88_station")
	if f88_idx >= 0 and typeof(weapons[f88_idx]) == TYPE_DICTIONARY:
		weapons[f88_idx]["ammo"] = get_flak88_ammo_count(flak88_active_ammo)
		weapons[f88_idx]["active_ammo_type"] = flak88_active_ammo

func get_flak88_ammo_stock() -> Dictionary:
	return flak88_ammo.duplicate()

func get_flak88_ammo_count(ammo_id: String) -> int:
	return maxi(0, int(flak88_ammo.get(ammo_id, 0)))

func set_flak88_active_ammo(ammo_id: String) -> void:
	if not flak88_ammo.has(ammo_id):
		return
	flak88_active_ammo = ammo_id
	_sync_flak88_weapon_slot()
	var f88_idx := get_weapon_index_by_id("flak88_station")
	if current_index == f88_idx and f88_idx >= 0:
		ammo_changed.emit(weapons[f88_idx])

func add_flak88_ammo(ammo_id: String, amount: int) -> void:
	if not flak88_ammo.has(ammo_id) or amount <= 0:
		return
	flak88_ammo[ammo_id] = maxi(0, int(flak88_ammo[ammo_id]) + amount)
	_sync_flak88_weapon_slot()
	var f88_idx := get_weapon_index_by_id("flak88_station")
	if current_index == f88_idx and f88_idx >= 0:
		ammo_changed.emit(weapons[f88_idx])

func consume_flak88_ammo(ammo_id: String, amount: int = 1) -> bool:
	if not flak88_ammo.has(ammo_id) or amount <= 0:
		return false
	var cur := int(flak88_ammo[ammo_id])
	if cur < amount:
		return false
	flak88_ammo[ammo_id] = cur - amount
	_sync_flak88_weapon_slot()
	var f88_idx := get_weapon_index_by_id("flak88_station")
	if current_index == f88_idx and f88_idx >= 0:
		ammo_changed.emit(weapons[f88_idx])
	return true

func get_ammo_save_data() -> Dictionary:
	var ammo_data: Dictionary = {}
	for weapon in weapons:
		ammo_data[str(weapon["id"])] = {"ammo": int(weapon["ammo"])}
	ammo_data["flak88_ammo_types"] = flak88_ammo.duplicate()
	ammo_data["flak88_active_ammo"] = flak88_active_ammo
	return ammo_data

func load_ammo_save_data(ammo_data: Dictionary) -> void:
	for weapon in weapons:
		var weapon_id := str(weapon["id"])
		if not ammo_data.has(weapon_id) or typeof(ammo_data[weapon_id]) != TYPE_DICTIONARY:
			continue
		var saved_weapon: Dictionary = ammo_data[weapon_id]
		var saved_ammo := int(saved_weapon.get("ammo", -999999))
		if saved_ammo == -999999:
			saved_ammo = int(saved_weapon.get("ammo_in_mag", weapon["ammo"]))
			var legacy_reserve := int(saved_weapon.get("reserve_ammo", 0))
			if legacy_reserve >= 0:
				saved_ammo += legacy_reserve
		if int(weapon["ammo"]) < 0:
			weapon["ammo"] = -1
		else:
			weapon["ammo"] = maxi(0, saved_ammo)
	var saved_flak: Variant = ammo_data.get("flak88_ammo_types", null)
	flak88_ammo = Flak88AmmoData.create_default_stock()
	if typeof(saved_flak) == TYPE_DICTIONARY:
		for ammo_id in Flak88AmmoData.AMMO_ORDER:
			if saved_flak.has(ammo_id):
				flak88_ammo[ammo_id] = maxi(0, int(saved_flak[ammo_id]))
	var saved_active := str(ammo_data.get("flak88_active_ammo", "BONUS_155"))
	flak88_active_ammo = saved_active if flak88_ammo.has(saved_active) else "BONUS_155"
	_sync_flak88_weapon_slot()
	ammo_changed.emit(weapons[current_index])

func add_ammo(index: int, amount: int) -> void:
	if index < 0 or index >= weapons.size() or amount <= 0:
		return
	var weapon: Dictionary = weapons[index]
	if int(weapon["ammo"]) >= 0:
		weapon["ammo"] = int(weapon["ammo"]) + amount
	if index == current_index:
		ammo_changed.emit(weapon)

func consume_weapon_ammo(index: int, amount: int = 1) -> bool:
	if index < 0 or index >= weapons.size() or amount <= 0:
		return false
	var weapon: Dictionary = weapons[index]
	var current_ammo := int(weapon.get("ammo", 0))
	if current_ammo == 0:
		return false
	if current_ammo > 0:
		weapon["ammo"] = maxi(0, current_ammo - amount)
		weapons[index] = weapon
	if index == current_index:
		ammo_changed.emit(weapon)
	return true

func _try_fire() -> void:
	if _station_transitioning:
		return
	var wid := get_current_weapon_id()
	if wid == "flak88_station" or wid.is_empty():
		return
	var w: Dictionary = weapons[current_index]
	if int(w["ammo"]) == 0:
		_fire_cooldown = 0.25
		if sfx:
			sfx.play("empty", -8.0, 0.05)
		return

	if int(w["ammo"]) > 0:
		w["ammo"] = int(w["ammo"]) - 1
	if wid == "dual_autocannon":
		var fired_left: bool = _dual_barrel_next_left
		var selected_muzzle_pos: Vector3 = _muzzle_left_pos if fired_left else _muzzle_right_pos
		muzzle_point.global_position = weapon_mount.to_global(selected_muzzle_pos)
		if fired_left:
			_dual_left_recoil = _dual_barrel_kick_amount
		else:
			_dual_right_recoil = _dual_barrel_kick_amount
		_dual_barrel_next_left = not _dual_barrel_next_left
	elif wid == "flakvierling_38" and not _flak_barrels.is_empty() and _flak_muzzles.size() == _flak_barrels.size():
		var flak_index := _flak_barrel_next_index % _flak_barrels.size()
		_flak_last_fired_index = flak_index
		_flak_recoil_offsets[flak_index] = 0.17
		_flak_barrel_velocities[flak_index] = 0.0
		_flak_barrels[flak_index].position = _flak_barrel_base_positions[flak_index] + Vector3(0.0, 0.0, 0.17)
		var active_muzzle: Node3D = _flak_muzzles[flak_index]
		muzzle_point.global_position = active_muzzle.global_position
		_flak_barrel_next_index = (_flak_barrel_next_index + 1) % _flak_barrels.size()

	_fire_cooldown = float(w["fire_rate"])
	_dynamic_spread = minf(_dynamic_spread + float(w["spread"]) * 150.0 + float(w["recoil"]) * 32.0, 28.0)

	if shell_pool:
		var eject_pos := weapon_mount.global_position + camera.global_transform.basis.x * 0.20 + camera.global_transform.basis.y * 0.04
		shell_pool.eject(eject_pos, camera.global_transform.basis.x, false)
	ammo_changed.emit(w)

	var fscale := randf_range(1.55, 1.85) if wid == "dual_autocannon" else randf_range(1.35, 1.60)
	var flash_roll := randf_range(0.0, TAU)
	if wid == "flakvierling_38" and _flak_flash_rigs.size() == 4:
		muzzle_flash.visible = false
		if is_instance_valid(_heavy_aa_muzzle_flash):
			_heavy_aa_muzzle_flash.visible = false
		var active_flash := _flak_flash_rigs[_flak_last_fired_index]
		if is_instance_valid(active_flash):
			active_flash.visible = true
			active_flash.scale = Vector3(randf_range(0.85, 1.15), randf_range(0.85, 1.15), randf_range(0.85, 1.25))
			active_flash.rotation.z = flash_roll
	elif wid == "flakvierling_38" and is_instance_valid(_heavy_aa_muzzle_flash):
		muzzle_flash.visible = false
		_heavy_aa_muzzle_flash.visible = true
		_heavy_aa_flash_base_scale = Vector3.ONE * randf_range(0.85, 1.25)
		_heavy_aa_muzzle_flash.scale = _heavy_aa_flash_base_scale
		_heavy_aa_muzzle_flash.rotation.z = flash_roll
	else:
		muzzle_flash.visible = true
		_muzzle_flash_base_scale = Vector3.ONE * fscale
		muzzle_flash.scale = _muzzle_flash_base_scale
		muzzle_flash.rotation.z = flash_roll
	muzzle_light.light_energy = 5.2 if wid == "flakvierling_38" else 4.5
	_muzzle_flash_max_time = 0.055
	_muzzle_flash_timer = 0.052 if wid == "flakvierling_38" else _muzzle_flash_max_time
	muzzle_flash.basis = Basis.IDENTITY
	if world_root:
		VFX.spawn_muzzle_sparks(world_root, muzzle_point.global_position, -camera.global_transform.basis.z, wid)

	if sfx:
		sfx.play(w["sfx"], -5.0, 0.09)
	if world_root and float(w["fire_rate"]) <= 0.12 and randf() < 0.22:
		VFX.spawn_muzzle_smoke(world_root, muzzle_point.global_position)

	if str(w.get("projectile_type", "")) == "heavy_aa_kinetic":
		_fire_projectile(w, 0.0, false, 0.0, true)
	else:
		_fire_projectile(w, 0.015, true, 5.5, false)

func _fire_projectile(w: Dictionary, grav: float, is_flak: bool, p_flak_radius: float, is_heavy_kinetic: bool) -> void:
	if world_root == null:
		return
	var launch_pos := muzzle_point.global_position
	var forward := -camera.global_transform.basis.z
	var launch_speed := float(w["projectile_speed"])
	if is_heavy_kinetic:
		var aim_origin := camera.global_position
		var aim_forward := -camera.global_transform.basis.z
		var aim_query := PhysicsRayQueryParameters3D.create(aim_origin, aim_origin + aim_forward * 900.0, 0xFFFFFFFF)
		aim_query.collide_with_areas = true
		var aim_hit := get_world_3d().direct_space_state.intersect_ray(aim_query)
		var aim_point: Vector3 = aim_hit.position if not aim_hit.is_empty() else aim_origin + aim_forward * 900.0
		var converged_dir := (aim_point - launch_pos).normalized()
		var right_axis := camera.global_transform.basis.x.normalized()
		var up_axis := camera.global_transform.basis.y.normalized()
		var dispersion_deg := randf_range(0.60, 0.68) if is_zoomed else randf_range(0.72, 0.84)
		var dispersion := tan(deg_to_rad(dispersion_deg)) * sqrt(randf())
		var dispersion_angle := randf_range(0.0, TAU)
		forward = (converged_dir + right_axis * cos(dispersion_angle) * dispersion + up_axis * sin(dispersion_angle) * dispersion).normalized()
		launch_speed *= randf_range(0.96, 1.04)

	var proj: Node3D = ProjectileScript.acquire(world_root, is_flak, is_heavy_kinetic)
	if not is_instance_valid(proj):
		return
	proj.call(
		"setup",
		launch_pos,
		forward,
		launch_speed,
		float(w["damage"]) * damage_multiplier,
		float(w["splash_radius"]),
		float(w["armor_pen"]),
		grav,
		null,
		w.get("color", Color(1.0, 0.65, 0.15)),
		is_flak,
		p_flak_radius if is_flak else 0.0,
		is_heavy_kinetic,
		false,
		false,
		str(w.get("id", "")) == "flakvierling_38"
	)
	var suppress_shake := bool(proj.get("suppress_explosion_shake"))
	proj.connect("exploded", _on_projectile_exploded.bind(suppress_shake, str(w["id"]) == "dual_autocannon", str(w["id"])))

func _on_projectile_exploded(pos: Vector3, radius: float, damage: float, armor_pen: float, airburst: bool, direct_target: Node, proximity_trigger: bool, suppress_explosion_shake: bool = false, is_dual_aa_projectile: bool = false, weapon_id: String = "") -> void:
	if not suppress_explosion_shake and get_current_weapon_id() != "flakvierling_38":
		_shake_strength = maxf(_shake_strength, 0.09)
	if sfx and radius > 0.001:
		sfx.play("explosion", -3.0, 0.12)
	if world_root != null and radius > 0.001 and pos.y <= 1.2 and pos.z > 44.0:
		var terrain_node: Node = world_root.find_child("TerrainSystem", true, false)
		if is_instance_valid(terrain_node) and bool(terrain_node.get("_has_ocean")):
			VFX.spawn_water_splash(world_root, Vector3(pos.x, 0.05, pos.z), clampf(radius / 6.0, 0.75, 1.6))
	apply_splash_damage(pos, radius, damage, armor_pen, airburst, direct_target, proximity_trigger, is_dual_aa_projectile, weapon_id)

static func resolve_enemy_node(collider: Object) -> Node:
	return PlayerBallistics.resolve_enemy_node(collider)

static func resolve_supply_node(collider: Object) -> Node:
	return PlayerBallistics.resolve_supply_node(collider)

func apply_splash_damage(pos: Vector3, radius: float, damage: float, armor_pen: float, airburst: bool = false, direct_target: Node = null, proximity_trigger: bool = false, is_dual_aa: bool = false, weapon_id: String = "") -> void:
	var res := PlayerBallistics.apply_splash_damage(get_tree(), sfx, pos, radius, damage, armor_pen, airburst, direct_target, proximity_trigger, is_dual_aa, weapon_id)
	if bool(res.get("hit", false)):
		hit_confirmed.emit(bool(res.get("kill", false)))

func _rebuild_weapon_viewmodel(w: Dictionary) -> void:
	if not _active_viewmodel_id.is_empty() and _viewmodel_cache.has(_active_viewmodel_id):
		var old_entry: Dictionary = _viewmodel_cache[_active_viewmodel_id]
		var old_root := old_entry.get("root") as Node3D
		PlayerViewmodelBuilder.reset_recoil(old_entry)
		if is_instance_valid(old_root):
			old_root.visible = false

	var wid := str(w.get("id", ""))
	var entry := PlayerViewmodelBuilder.get_or_build(weapon_mount, _viewmodel_cache, w)
	var vm_root := entry.get("root") as Node3D
	if not is_instance_valid(vm_root):
		return
	vm_root.visible = true
	_active_viewmodel_id = wid

	_base_mount_pos = entry.get("base_mount_pos", PlayerViewmodelBuilder.get_weapon_base_mount_pos(wid))
	weapon_mount.position = _base_mount_pos
	muzzle_point.position = vm_root.position + (entry.get("muzzle_pos", Vector3(0.0, 0.04, -1.15)) as Vector3)
	_muzzle_left_pos = entry.get("muzzle_left_pos", Vector3(-0.145, 0.03, -1.60))
	_muzzle_right_pos = entry.get("muzzle_right_pos", Vector3(0.145, 0.03, -1.60))

	_dual_barrel_left = entry.get("dual_barrel_left") as Node3D
	_dual_barrel_right = entry.get("dual_barrel_right") as Node3D
	_dual_barrel_left_base_pos = entry.get("dual_barrel_left_base_pos", Vector3.ZERO)
	_dual_barrel_right_base_pos = entry.get("dual_barrel_right_base_pos", Vector3.ZERO)
	_dual_barrel_recoil_axis = entry.get("dual_barrel_recoil_axis", Vector3(0.0, 0.0, 1.0))
	_dual_barrel_kick_amount = float(entry.get("dual_barrel_kick_amount", 0.22))
	_dual_aa_sight_point = entry.get("dual_aa_sight_marker") as Node3D
	_dual_aa_sight_local_pos = entry.get("dual_aa_sight_local_pos", Vector3.ZERO)
	_flak_barrels.assign(entry.get("flak_barrels", []))
	_flak_muzzles.assign(entry.get("flak_muzzles", []))
	_flak_flash_rigs.assign(entry.get("flak_flash_rigs", []))
	_flak_barrel_base_positions.assign(entry.get("flak_barrel_base_positions", []))
	_flak_recoil_offsets.assign(entry.get("flak_recoil_offsets", []))
	_flak_barrel_velocities.assign(entry.get("flak_barrel_velocities", []))
	_flak_vm_root = vm_root if wid == "flakvierling_38" else null
	_flak_vm_base_position = vm_root.position
	_flak_vm_base_rotation = vm_root.rotation
	_flak_barrel_next_index = 0
	if wid == "flakvierling_38" and not _flak_muzzles.is_empty():
		muzzle_point.global_position = _flak_muzzles[0].global_position
	_dual_autocannon_external = bool(entry.get("dual_autocannon_external", false))
	_dual_left_recoil = 0.0
	_dual_right_recoil = 0.0

func warmup_weapons() -> void:
	if _weapons_warmed_up or not is_instance_valid(weapon_mount) or not is_instance_valid(muzzle_point):
		return
	_weapons_warmed_up = true
	var saved_mount_pos := weapon_mount.position
	var saved_muzzle_pos := muzzle_point.position
	var active_id := get_current_weapon_id()
	for weapon in weapons:
		var wid := str(weapon.get("id", ""))
		if wid == "flak88_station":
			continue
		var entry := PlayerViewmodelBuilder.get_or_build(weapon_mount, _viewmodel_cache, weapon)
		var root := entry.get("root") as Node3D
		if is_instance_valid(root):
			root.visible = wid == active_id
	weapon_mount.position = saved_mount_pos
	muzzle_point.position = saved_muzzle_pos
	_active_viewmodel_id = active_id

func _exit_tree() -> void:
	_viewmodel_cache.clear()
	_active_viewmodel_id = ""

func get_crosshair_spread() -> float:
	return _dynamic_spread

func is_dual_aa_ads_active() -> bool:
	return controls_enabled and _dual_aa_ads_blend > 0.65 and get_current_weapon_id() in ["dual_autocannon", "flakvierling_38"]

func get_aim_distance() -> float:
	if camera == null or not is_inside_tree():
		return 0.0
	var origin := camera.global_position
	var forward := -camera.global_transform.basis.z
	var query := PhysicsRayQueryParameters3D.create(origin, origin + forward * 300.0, 3)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	return origin.distance_to(hit["position"]) if not hit.is_empty() else 180.0
