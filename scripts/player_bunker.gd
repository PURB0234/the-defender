extends Node3D

# ==============================================================================
# PLAYER BUNKER CONTROLLER (CLEAN 3-STATION MODULAR ARCHITECTURE)
# [1] Flakvierling 38 (Bunker Utama) | [2] Dual AA-Cannon | [3] Flak 88 Station
# ==============================================================================

const WeaponData = preload("res://scripts/weapon_data.gd")
const VFX = preload("res://scripts/vfx.gd")
const Flak88AmmoData = preload("res://scripts/weapons/flak_88/config/flak88_ammo_data.gd")
const PlayerBallistics = preload("res://scripts/player/combat/player_ballistics.gd")
const PlayerWeaponFiring = preload("res://scripts/player/combat/player_weapon_firing.gd")
const PlayerAmmoStore = preload("res://scripts/player/player_ammo_store.gd")
const PlayerStationMover = preload("res://scripts/player/player_station_mover.gd")
const PlayerViewmodelBuilder = preload("res://scripts/player/viewmodel/player_viewmodel_builder.gd")
const Flak38Controller = preload("res://scripts/weapons/flakvierling_38/combat/flak38_controller.gd")
const Flak38MuzzleFlashController = preload("res://scripts/weapons/flakvierling_38/vfx/flak38_muzzle_flash_controller.gd")
const Flak38ViewmodelBinding = preload("res://scripts/weapons/flakvierling_38/viewmodel/flak38_viewmodel_binding.gd")
const DualAAController = preload("res://scripts/weapons/dual_aa/dual_aa_controller.gd")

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
	return PlayerAmmoStore.get_weapon_index_by_id(weapons, weapon_id)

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

	var dest_info: Dictionary = PlayerStationMover.resolve_destination(
		world_root,
		target_id,
		bunker_origin_xz,
		bunker_anchor_y,
		bunker_initial_yaw,
		auto_snap_bunker_to_terrain,
		dual_aa_station_position,
		dual_aa_station_yaw,
		flak88_station_position,
		flak88_station_yaw
	)
	var on_complete: Callable = func() -> void:
		_station_is_dual = target_id == "dual"
		_station_is_flak88 = target_id == "flak88"
		_station_transitioning = false
		_station_transition_tween = null
		station_changed.emit(_station_is_dual, false)
	_station_transition_tween = PlayerStationMover.create_glide_tween(
		self,
		global_position,
		dest_info["position"] as Vector3,
		yaw_rad,
		float(dest_info["yaw"]),
		Callable(self, "_apply_station_glide"),
		on_complete
	)

func _apply_station_glide(t: float, start_position: Vector3, destination: Vector3, arc_lift: float, start_yaw: float, destination_yaw: float) -> void:
	var pose: Dictionary = PlayerStationMover.compute_glide_pose(t, start_position, destination, arc_lift, start_yaw, destination_yaw)
	global_position = pose["position"] as Vector3
	yaw_rad = float(pose["yaw"])
	_aim_target_yaw = yaw_rad
	if is_instance_valid(yaw_pivot):
		yaw_pivot.rotation.y = yaw_rad

func _ready() -> void:
	position = PlayerStationMover.resolve_bunker_eye_position(world_root, bunker_origin_xz, bunker_anchor_y, auto_snap_bunker_to_terrain)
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
	global_position = PlayerStationMover.resolve_bunker_eye_position(world_root, bunker_origin_xz, bunker_anchor_y, auto_snap_bunker_to_terrain)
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
		var key_index: int = -1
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
	var selected_weapon_id: String = get_current_weapon_id()
	if selected_weapon_id == "flak88_station":
		return

	if event is InputEventMouseButton:
		var release_mouse: InputEventMouseButton = event as InputEventMouseButton
		if release_mouse.button_index == MOUSE_BUTTON_LEFT and not release_mouse.pressed and not Input.is_key_pressed(KEY_SPACE):
			_fire_input_lock = false
	elif event is InputEventKey:
		var release_key: InputEventKey = event as InputEventKey
		if release_key.keycode == KEY_SPACE and not release_key.pressed and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
			_fire_input_lock = false

	if event is InputEventMouseMotion:
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			return
		var zoom_mult: float = 0.55 if is_zoomed else 1.0
		var sens: float = mouse_sensitivity * zoom_mult
		if selected_weapon_id == "flakvierling_38":
			Flak38Controller.apply_mouse_motion(self, event.relative, sens)
		else:
			yaw_rad -= event.relative.x * sens
			_aim_target_yaw = yaw_rad
			yaw_pivot.rotation.y = yaw_rad
			pitch_rad = clampf(pitch_rad - event.relative.y * sens, deg_to_rad(-65.0), deg_to_rad(65.0))
			_aim_target_pitch = pitch_rad
			pitch_pivot.rotation.x = pitch_rad

	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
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

	var current_weapon_id: String = get_current_weapon_id()
	if current_weapon_id == "flakvierling_38":
		Flak38Controller.update_aim(self, delta)
	else:
		_aim_yaw_velocity = 0.0
		_aim_pitch_velocity = 0.0
		_visual_lag_yaw = lerpf(_visual_lag_yaw, 0.0, 1.0 - exp(-12.0 * delta))
		_visual_lag_pitch = lerpf(_visual_lag_pitch, 0.0, 1.0 - exp(-12.0 * delta))
		_aim_target_yaw = yaw_rad
		_aim_target_pitch = pitch_rad

	var is_aa_sight_weapon: bool = current_weapon_id in ["dual_autocannon", "flakvierling_38"]
	var dual_ads_target: float = 1.0 if is_aa_sight_weapon and is_zoomed else 0.0
	_dual_aa_ads_blend = move_toward(_dual_aa_ads_blend, dual_ads_target, delta * 3.1)
	ads_blend_changed.emit(_dual_aa_ads_blend)
	var ads_t: float = _dual_aa_ads_blend
	var dual_ads_curve: float = ads_t * ads_t * ads_t * (ads_t * (ads_t * 6.0 - 15.0) + 10.0)
	var aa_ads_fov: float = 50.0 if current_weapon_id == "flakvierling_38" else 42.0
	if is_aa_sight_weapon:
		camera.fov = lerpf(72.0, aa_ads_fov, dual_ads_curve)
	else:
		camera.fov = lerpf(camera.fov, 72.0, delta * 12.0)

	pitch_pivot.rotation.x = pitch_rad
	weapon_mount.visible = current_weapon_id != "flak88_station"

	_dynamic_spread = lerpf(_dynamic_spread, 0.0, delta * 3.8)
	if current_weapon_id == "dual_autocannon":
		if is_instance_valid(_dual_aa_sight_point):
			var dual_ads_mount: Vector3 = Vector3(0.0, 0.0, -0.56) - _dual_aa_sight_local_pos
			weapon_mount.position = _base_mount_pos.lerp(dual_ads_mount, dual_ads_curve)
		else:
			weapon_mount.position = _base_mount_pos
	elif current_weapon_id == "flakvierling_38":
		Flak38Controller.update_ads_mount(self, dual_ads_curve)

	weapon_mount.rotation.x = _visual_lag_pitch if current_weapon_id == "flakvierling_38" else 0.0
	weapon_mount.rotation.y = _visual_lag_yaw if current_weapon_id == "flakvierling_38" else 0.0

	if current_weapon_id == "flakvierling_38":
		Flak38Controller.update_recoil_and_sway(self, delta, dual_ads_curve)
	else:
		Flak38Controller.settle_sway(self, delta)

	DualAAController.update_recoil(self, delta)

	_external_shake_strength = lerpf(_external_shake_strength, 0.0, delta * 5.5)
	_shake_strength = 0.0
	var combined_shake: float = maxf(_shake_strength, _external_shake_strength)
	camera.h_offset = randf_range(-combined_shake, combined_shake) if combined_shake > 0.001 else 0.0
	camera.v_offset = randf_range(-combined_shake, combined_shake) if combined_shake > 0.001 else 0.0

	if _muzzle_flash_timer > 0.0:
		_muzzle_flash_timer -= delta
		var flash_ratio: float = clampf(_muzzle_flash_timer / maxf(_muzzle_flash_max_time, 0.001), 0.0, 1.0)
		muzzle_light.light_energy = 4.5 * flash_ratio
		if is_instance_valid(_heavy_aa_muzzle_flash) and current_weapon_id == "flakvierling_38":
			_heavy_aa_muzzle_flash.scale = _heavy_aa_flash_base_scale * lerpf(0.78, 1.0, flash_ratio)
		else:
			muzzle_flash.scale = _muzzle_flash_base_scale * lerpf(0.65, 1.0, flash_ratio)
		if _muzzle_flash_timer <= 0.0:
			Flak38MuzzleFlashController.clear_all_flash(self)

	if _fire_cooldown > 0.0:
		_fire_cooldown -= delta

	if not controls_enabled or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return

	var key_yaw: float = 0.0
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

	var fire_input_down: bool = Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) or Input.is_key_pressed(KEY_SPACE)
	if _fire_input_lock and not fire_input_down:
		_fire_input_lock = false
	var firing: bool = not _fire_input_lock and not _station_transitioning and fire_input_down
	if firing and _fire_cooldown <= 0.0:
		_try_fire()

func select_weapon(index: int) -> void:
	if index < 0 or index >= weapons.size():
		return
	# Clear the outgoing weapon's flash before _rebuild_weapon_viewmodel()
	# replaces the active Flakvierling rig references with the next weapon's.
	Flak38MuzzleFlashController.clear_all_flash(self)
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
	var selected_id: String = get_current_weapon_id()
	if has_dual_aa_station or has_flak88_station:
		var station_target: String = "main"
		if selected_id == "dual_autocannon" and has_dual_aa_station:
			station_target = "dual"
		elif selected_id == "flak88_station":
			station_target = "flak88"
		_start_station_glide(station_target)
	sync_aim_targets()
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
		var switch_tween: Tween = create_tween()
		switch_tween.tween_property(weapon_mount, "rotation:z", 0.12, 0.08)
		switch_tween.tween_property(weapon_mount, "rotation:z", 0.0, 0.16)
	if selected_id == "flak88_station":
		_sync_flak88_weapon_slot()
		if not _active_viewmodel_id.is_empty() and _viewmodel_cache.has(_active_viewmodel_id):
			var previous_entry: Dictionary = _viewmodel_cache[_active_viewmodel_id]
			var previous_root: Node3D = previous_entry.get("root") as Node3D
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
	Flak38MuzzleFlashController.clear_all_flash(self)
	if is_instance_valid(camera):
		camera.h_offset = 0.0
		camera.v_offset = 0.0

func get_current_weapon() -> Dictionary:
	return weapons[current_index]

func _sync_flak88_weapon_slot() -> void:
	PlayerAmmoStore.sync_flak88_weapon_slot(weapons, flak88_ammo, flak88_active_ammo)

func get_flak88_ammo_stock() -> Dictionary:
	return flak88_ammo.duplicate()

func get_flak88_ammo_count(ammo_id: String) -> int:
	return PlayerAmmoStore.get_flak88_ammo_count(flak88_ammo, ammo_id)

func set_flak88_active_ammo(ammo_id: String) -> void:
	if not flak88_ammo.has(ammo_id):
		return
	flak88_active_ammo = ammo_id
	var f88_idx: int = PlayerAmmoStore.sync_flak88_weapon_slot(weapons, flak88_ammo, flak88_active_ammo)
	if current_index == f88_idx and f88_idx >= 0:
		ammo_changed.emit(weapons[f88_idx])

func add_flak88_ammo(ammo_id: String, amount: int) -> void:
	var f88_idx: int = PlayerAmmoStore.add_flak88_ammo(weapons, flak88_ammo, flak88_active_ammo, ammo_id, amount)
	if f88_idx >= 0 and current_index == f88_idx:
		ammo_changed.emit(weapons[f88_idx])

func consume_flak88_ammo(ammo_id: String, amount: int = 1) -> bool:
	var res: Dictionary = PlayerAmmoStore.consume_flak88_ammo(weapons, flak88_ammo, flak88_active_ammo, ammo_id, amount)
	if not bool(res["ok"]):
		return false
	var f88_idx: int = int(res["slot_index"])
	if current_index == f88_idx and f88_idx >= 0:
		ammo_changed.emit(weapons[f88_idx])
	return true

func get_ammo_save_data() -> Dictionary:
	return PlayerAmmoStore.serialize_ammo(weapons, flak88_ammo, flak88_active_ammo)

func load_ammo_save_data(ammo_data: Dictionary) -> void:
	var restored: Dictionary = PlayerAmmoStore.apply_saved_ammo(weapons, ammo_data)
	flak88_ammo = restored["flak88_ammo"] as Dictionary
	flak88_active_ammo = str(restored["flak88_active_ammo"])
	ammo_changed.emit(weapons[current_index])

func add_ammo(index: int, amount: int) -> void:
	if PlayerAmmoStore.add_weapon_ammo(weapons, index, amount) and index == current_index:
		ammo_changed.emit(weapons[index])

func consume_weapon_ammo(index: int, amount: int = 1) -> bool:
	if not PlayerAmmoStore.consume_weapon_ammo(weapons, index, amount):
		return false
	if index == current_index:
		ammo_changed.emit(weapons[index])
	return true

func _try_fire() -> void:
	if _station_transitioning:
		return
	var wid: String = get_current_weapon_id()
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
		DualAAController.prepare_shot(self)
	elif wid == "flakvierling_38":
		Flak38Controller.prepare_shot(self)

	_fire_cooldown = float(w["fire_rate"])
	_dynamic_spread = minf(_dynamic_spread + float(w["spread"]) * 150.0 + float(w["recoil"]) * 32.0, 28.0)

	var fscale: float = randf_range(1.55, 1.85) if wid == "dual_autocannon" else randf_range(1.35, 1.60)
	var flash_roll: float = randf_range(0.0, TAU)
	if not Flak38MuzzleFlashController.show_shot_flash(self, wid, flash_roll):
		muzzle_flash.visible = true
		_muzzle_flash_base_scale = Vector3.ONE * fscale
		muzzle_flash.scale = _muzzle_flash_base_scale
		muzzle_flash.rotation.z = flash_roll
	muzzle_light.light_energy = 5.2 if wid == "flakvierling_38" else 4.5
	_muzzle_flash_max_time = 0.055
	_muzzle_flash_timer = 0.052 if wid == "flakvierling_38" else _muzzle_flash_max_time
	muzzle_flash.basis = Basis.IDENTITY

	ammo_changed.emit(w)
	PlayerWeaponFiring.emit_shot_world_fx(world_root, camera, weapon_mount, muzzle_point, shell_pool, sfx, w, wid)

	if str(w.get("projectile_type", "")) == "heavy_aa_kinetic":
		_fire_projectile(w, 0.0, false, 0.0, true)
	else:
		_fire_projectile(w, 0.015, true, 5.5, false)

func _fire_projectile(w: Dictionary, grav: float, is_flak: bool, p_flak_radius: float, is_heavy_kinetic: bool) -> void:
	PlayerWeaponFiring.spawn_projectile(
		get_world_3d(),
		world_root,
		camera,
		muzzle_point,
		w,
		damage_multiplier,
		is_zoomed,
		grav,
		is_flak,
		p_flak_radius,
		is_heavy_kinetic,
		Callable(self, "_on_projectile_exploded")
	)

func _on_projectile_exploded(pos: Vector3, radius: float, damage: float, armor_pen: float, airburst: bool, direct_target: Node, proximity_trigger: bool, suppress_explosion_shake: bool = false, is_dual_aa_projectile: bool = false, weapon_id: String = "") -> void:
	if not suppress_explosion_shake and get_current_weapon_id() != "flakvierling_38":
		_shake_strength = maxf(_shake_strength, 0.09)
	PlayerWeaponFiring.play_explosion_side_effects(world_root, sfx, pos, radius)
	apply_splash_damage(pos, radius, damage, armor_pen, airburst, direct_target, proximity_trigger, is_dual_aa_projectile, weapon_id)

static func resolve_enemy_node(collider: Object) -> Node:
	return PlayerBallistics.resolve_enemy_node(collider)

static func resolve_supply_node(collider: Object) -> Node:
	return PlayerBallistics.resolve_supply_node(collider)

func apply_splash_damage(pos: Vector3, radius: float, damage: float, armor_pen: float, airburst: bool = false, direct_target: Node = null, proximity_trigger: bool = false, is_dual_aa: bool = false, weapon_id: String = "") -> void:
	var res: Dictionary = PlayerBallistics.apply_splash_damage(get_tree(), sfx, pos, radius, damage, armor_pen, airburst, direct_target, proximity_trigger, is_dual_aa, weapon_id)
	if bool(res.get("hit", false)):
		hit_confirmed.emit(bool(res.get("kill", false)))

func _rebuild_weapon_viewmodel(w: Dictionary) -> void:
	if not _active_viewmodel_id.is_empty() and _viewmodel_cache.has(_active_viewmodel_id):
		var old_entry: Dictionary = _viewmodel_cache[_active_viewmodel_id]
		var old_root: Node3D = old_entry.get("root") as Node3D
		PlayerViewmodelBuilder.reset_recoil(old_entry)
		if is_instance_valid(old_root):
			old_root.visible = false

	var wid: String = str(w.get("id", ""))
	var entry: Dictionary = PlayerViewmodelBuilder.get_or_build(weapon_mount, _viewmodel_cache, w)
	var vm_root: Node3D = entry.get("root") as Node3D
	if not is_instance_valid(vm_root):
		return
	vm_root.visible = true
	_active_viewmodel_id = wid

	_base_mount_pos = entry.get("base_mount_pos", PlayerViewmodelBuilder.get_weapon_base_mount_pos(wid)) as Vector3
	weapon_mount.position = _base_mount_pos
	muzzle_point.position = vm_root.position + (entry.get("muzzle_pos", Vector3(0.0, 0.04, -1.15)) as Vector3)
	_muzzle_left_pos = entry.get("muzzle_left_pos", Vector3(-0.145, 0.03, -1.60)) as Vector3
	_muzzle_right_pos = entry.get("muzzle_right_pos", Vector3(0.145, 0.03, -1.60)) as Vector3

	_dual_barrel_left = entry.get("dual_barrel_left") as Node3D
	_dual_barrel_right = entry.get("dual_barrel_right") as Node3D
	_dual_barrel_left_base_pos = entry.get("dual_barrel_left_base_pos", Vector3.ZERO) as Vector3
	_dual_barrel_right_base_pos = entry.get("dual_barrel_right_base_pos", Vector3.ZERO) as Vector3
	_dual_barrel_recoil_axis = entry.get("dual_barrel_recoil_axis", Vector3(0.0, 0.0, 1.0)) as Vector3
	_dual_barrel_kick_amount = float(entry.get("dual_barrel_kick_amount", 0.22))
	_dual_aa_sight_point = entry.get("dual_aa_sight_marker") as Node3D
	_dual_aa_sight_local_pos = entry.get("dual_aa_sight_local_pos", Vector3.ZERO) as Vector3
	Flak38ViewmodelBinding.bind_cached_entry(self, entry, vm_root, wid)
	_dual_autocannon_external = bool(entry.get("dual_autocannon_external", false))
	_dual_left_recoil = 0.0
	_dual_right_recoil = 0.0

func warmup_weapons() -> void:
	if _weapons_warmed_up or not is_instance_valid(weapon_mount) or not is_instance_valid(muzzle_point):
		return
	_weapons_warmed_up = true
	var saved_mount_pos: Vector3 = weapon_mount.position
	var saved_muzzle_pos: Vector3 = muzzle_point.position
	var active_id: String = get_current_weapon_id()
	for weapon in weapons:
		var wid: String = str(weapon.get("id", ""))
		if wid == "flak88_station":
			continue
		var entry: Dictionary = PlayerViewmodelBuilder.get_or_build(weapon_mount, _viewmodel_cache, weapon)
		var root: Node3D = entry.get("root") as Node3D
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
	return PlayerWeaponFiring.query_aim_distance(get_world_3d(), camera)
