extends Node3D

# Kontrol Bunker 360 derajat khusus PC (Mouse untuk membidik, Klik Kiri tembak,
# Klik Kanan zoom, tombol 1-8 ganti senjata).

const WeaponData = preload("res://scripts/weapon_data.gd")
const ProjectileScript = preload("res://scripts/projectile.gd")
const EnemyScript = preload("res://scripts/enemy.gd")
const VFX = preload("res://scripts/vfx.gd")
const DUAL_AA_ARMOR_PEN: float = 1.25
const DUAL_AA_HIPFIRE_MOUNT_OFFSET: Vector3 = Vector3(0.0, -0.52, -1.28)
const DUAL_AA_CAMERA_CLEARANCE_Z: float = -0.35
const DUAL_AA_RETICLE_CLEARANCE_Y: float = -0.14
const FLAK38_HIP_SIGHT_TARGET: Vector3 = Vector3(0.0, -0.15, -0.48)
const FLAK38_ADS_SIGHT_TARGET: Vector3 = Vector3(0.0, 0.0, -0.38)
const AssetLoader = preload("res://scripts/asset_loader.gd")
const WeaponMeshes = preload("res://scripts/weapon_meshes.gd")
const MortarTargetingScript = preload("res://scripts/mortar_targeting.gd")

signal weapon_changed(weapon: Dictionary, index: int)
signal ammo_changed(weapon: Dictionary)
signal hit_confirmed(is_kill: bool)
signal zoom_changed(is_zoomed: bool)
signal ads_blend_changed(blend: float)
signal airstrike_requested(target_pos: Vector3, weapon: Dictionary)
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
var _missile_clu_toggled: bool = false
var controls_enabled: bool = true:
	set(value):
		controls_enabled = value
		if not value:
			# Leaving gameplay always clears every aim mode to prevent stale scope state.
			_fire_input_lock = true
			_stop_automatic_fire_audio(true)
			is_zoomed = false
			_dual_aa_ads_blend = 0.0
			ads_blend_changed.emit(0.0)
			_missile_clu_toggled = false
			if is_instance_valid(camera):
				camera.fov = 72.0
			if is_instance_valid(weapon_mount):
				weapon_mount.visible = true
			zoom_changed.emit(false)
			if is_instance_valid(sfx) and sfx.has_method("stop_weapon_audio"):
				sfx.call("stop_weapon_audio")
			if is_instance_valid(_mortar_targeting):
				_mortar_targeting.call("set_targeting_enabled", false)
		elif is_inside_tree():
			# Gameplay owns the mouse; menus explicitly disable controls before showing the cursor.
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

var _fire_cooldown: float = 0.0
var _fire_input_lock: bool = false
var _recoil_offset: float = 0.0
var _shake_strength: float = 0.0
var _external_shake_strength: float = 0.0
var _muzzle_flash_timer: float = 0.0
var _muzzle_flash_max_time: float = 0.055
var _muzzle_flash_base_scale: Vector3 = Vector3.ONE
var _heavy_aa_flash_base_scale: Vector3 = Vector3.ONE

# Komponen animasi senjata 3D baru
var _minigun_barrel: Node3D = null
var _minigun_glow: StandardMaterial3D = null
var _minigun_heat: float = 0.0
var _minigun_spin_speed: float = 0.0
var _recoil_slide: Node3D = null
var _recoil_slide_offset: float = 0.0
var _pda_sweep: Node3D = null
var _bolt_carrier: Node3D = null
var _bolt_base_z: float = 0.0
var _ammo_belt: Node3D = null
var _ammo_belt_time: float = 0.0
var _ammo_belt_kick: float = 0.0
var _base_mount_pos: Vector3 = Vector3(0.40, -0.33, -0.66)
var _minigun_vibration: float = 0.0
var _minigun_vibration_time: float = 0.0
var _cannon_camera_kick: float = 0.0
var _dual_barrel_next_left: bool = true
var _dual_autocannon_external: bool = false
var _dual_external_recoil: float = 0.0
var _dual_aa_ads_blend: float = 0.0
var _dual_aa_sight_point: Node3D = null
var _dual_aa_sight_local_pos: Vector3 = Vector3.ZERO
var _dual_aa_mount_correction: Vector3 = Vector3.ZERO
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
var _mortar_targeting: Node3D = null
var _mortar_pivot: Node3D = null
var _mortar_slide: Node3D = null
var _mortar_muzzle_marker: Marker3D = null
var _terrain_system: Node = null
var _mortar_range: float = 48.0
var _mortar_target_pos: Vector3 = Vector3.ZERO
var _mortar_camera_pitch: float = 0.0
var _mortar_saved_pitch_rad: float = 0.0

# Homing Missile Lock-On tracker
var _lock_target: Node3D = null
var _lock_progress: float = 0.0
var _lock_beep_timer: float = 0.0
var _lock_scan_timer: float = 0.0

var _dynamic_spread: float = 0.0
var _sway_target: Vector2 = Vector2.ZERO
var _sway_offset: Vector2 = Vector2.ZERO
var _breathing_time: float = 0.0

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		# Alt-tab/window focus loss must never leave a weapon loop playing.
		if is_instance_valid(sfx) and sfx.has_method("stop_weapon_audio"):
			sfx.call("stop_weapon_audio")


func set_bunker_anchor(origin_xz: Vector2, initial_yaw: float, anchor_y: float = 0.0, auto_snap: bool = true) -> void:
	bunker_origin_xz = origin_xz
	bunker_initial_yaw = initial_yaw
	bunker_anchor_y = anchor_y
	auto_snap_bunker_to_terrain = auto_snap
	yaw_rad = initial_yaw
	var initial_forward := Vector3(-sin(initial_yaw), 0.0, -cos(initial_yaw))
	_mortar_target_pos = Vector3(origin_xz.x, 0.0, origin_xz.y) + initial_forward * _mortar_range

func get_bunker_position() -> Vector3:
	return global_position

func is_dual_station_active() -> bool:
	return _station_is_dual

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
	_stop_automatic_fire_audio(true)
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

	if is_instance_valid(world_root):
		_mortar_targeting = MortarTargetingScript.new() as Node3D
		_mortar_targeting.name = "MortarTargeting"
		world_root.add_child(_mortar_targeting)
		_mortar_targeting.call("set_targeting_enabled", false)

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
	# The Flak 88 station has its own scope/fire handler. Capture the weapon wheel
	# early in the input pipeline so HUD Controls cannot swallow it while mounted.
	if not controls_enabled or weapons.is_empty():
		return
	if str(weapons[current_index].get("id", "")) != "flak88_station":
		return
	if event is InputEventMouseButton and event.pressed:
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
			KEY_4: key_index = 3
			KEY_5: key_index = 4
			KEY_6: key_index = 5
			KEY_7: key_index = 6
			KEY_8: key_index = 7
		if key_index >= 0 and key_index < weapons.size():
			select_weapon(key_index)
			get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if not controls_enabled:
		return

	# Aiming, firing and scope input are owned by Flak88StationController.
	# Do not consume all input here: the normal player handler must resume
	# immediately after the station changes the selected weapon.
	var selected_weapon_id := str(weapons[current_index].get("id", "")) if not weapons.is_empty() else ""
	if selected_weapon_id == "flak88_station":
		return

	# Hentikan loop otomatis pada event release, tidak menunggu physics tick.
	# Jika salah satu sumber input (mouse/space) masih ditahan, loop tetap aktif.
	if event is InputEventMouseButton:
		var release_mouse := event as InputEventMouseButton
		if (
			release_mouse.button_index == MOUSE_BUTTON_LEFT
			and not release_mouse.pressed
			and not Input.is_key_pressed(KEY_SPACE)
		):
			_fire_input_lock = false
			_stop_automatic_fire_audio()
	elif event is InputEventKey:
		var release_key := event as InputEventKey
		if (
			release_key.keycode == KEY_SPACE
			and not release_key.pressed
			and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
		):
			_fire_input_lock = false
			_stop_automatic_fire_audio()

	if event is InputEventMouseMotion:
		# Mouse motion is processed only in captured gameplay, but zoom never disables aim.
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			return
		var current_weapon_id := str(weapons[current_index].get("id", "")) if not weapons.is_empty() else ""
		var zoom_mult: float = 0.55 if current_weapon_id in ["dual_autocannon", "flakvierling_38"] and is_zoomed else (0.42 if is_zoomed else 1.0)
		var sens: float = mouse_sensitivity * zoom_mult
		if current_weapon_id == "flakvierling_38":
			_aim_target_yaw -= event.relative.x * sens
			_flak_sway_target.y = clampf(-event.relative.x * 0.00095, deg_to_rad(-2.2), deg_to_rad(2.2))
			_flak_sway_target.x = clampf(event.relative.y * 0.00085, deg_to_rad(-2.2), deg_to_rad(2.2))
			_flak_sway_target.z = clampf(-event.relative.x * 0.00055, deg_to_rad(-1.5), deg_to_rad(1.5))
		else:
			yaw_rad -= event.relative.x * sens
			_aim_target_yaw = yaw_rad
			yaw_pivot.rotation.y = yaw_rad
		if is_mortar_active():
			_mortar_range = clampf(_mortar_range - event.relative.y * 0.16, 16.0, 108.0)
		elif current_weapon_id == "flakvierling_38":
			_aim_target_pitch = clampf(_aim_target_pitch - event.relative.y * sens, deg_to_rad(-65.0), deg_to_rad(65.0))
		else:
			pitch_rad = clampf(pitch_rad - event.relative.y * sens, deg_to_rad(-65.0), deg_to_rad(65.0))
			_aim_target_pitch = pitch_rad
			pitch_pivot.rotation.x = pitch_rad
		_sway_target = Vector2(
			clampf(-event.relative.x * 0.0014, -0.055, 0.055),
			clampf(event.relative.y * 0.0014, -0.045, 0.045)
		)

	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
			if weapons.is_empty():
				return
			var weapon_id := str(weapons[current_index].get("id", ""))
			if weapon_id == "missile":
				# Missile uses its dedicated CLU toggle, independent from optical zoom.
				_missile_clu_toggled = not _missile_clu_toggled
				is_zoomed = false
				zoom_changed.emit(false)
			elif weapon_id == "pda":
				# PDA is a targeting device, not an optical scope.
				_missile_clu_toggled = false
				is_zoomed = false
				zoom_changed.emit(false)
			else:
				_missile_clu_toggled = false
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
			KEY_4: select_weapon(3)
			KEY_5: select_weapon(4)
			KEY_6: select_weapon(5)
			KEY_7: select_weapon(6)
			KEY_8: select_weapon(7)
			KEY_9: select_weapon(8)

func _physics_process(delta: float) -> void:
	# Recover capture automatically if gameplay unexpectedly lost the cursor.
	# Paused/menu states set controls_enabled=false and are therefore untouched.
	if controls_enabled and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

	# Dual AA memakai ADS pisir 3D; senjata lain mempertahankan zoom optik lama.
	var current_weapon_id := str(weapons[current_index]["id"]) if not weapons.is_empty() else ""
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
	var dual_ads_target := 1.0 if is_aa_sight_weapon and is_zoomed  else 0.0
	_dual_aa_ads_blend = move_toward(_dual_aa_ads_blend, dual_ads_target, delta * 3.1)
	ads_blend_changed.emit(_dual_aa_ads_blend)
	var ads_t := _dual_aa_ads_blend
	var dual_ads_curve := ads_t * ads_t * ads_t * (ads_t * (ads_t * 6.0 - 15.0) + 10.0)
	var aa_ads_fov := 50.0 if current_weapon_id == "flakvierling_38" else 42.0
	var target_fov := aa_ads_fov if is_aa_sight_weapon and is_zoomed else (32.0 if is_zoomed else 72.0)
	if is_aa_sight_weapon:
		camera.fov = lerpf(72.0, aa_ads_fov, dual_ads_curve)
	else:
		camera.fov = lerpf(camera.fov, target_fov, delta * 12.0)
	_cannon_camera_kick = 0.0 if is_aa_sight_weapon else lerpf(_cannon_camera_kick, 0.0, delta * 11.0)
	if current_weapon_id == "mortar":
		var range_t := inverse_lerp(16.0, 108.0, _mortar_range)
		var desired_mortar_pitch := lerpf(deg_to_rad(-16.0), deg_to_rad(6.0), range_t)
		_mortar_camera_pitch = lerpf(_mortar_camera_pitch, desired_mortar_pitch, clampf(delta * 3.0, 0.0, 1.0))
		pitch_pivot.rotation.x = _mortar_camera_pitch + _cannon_camera_kick
	else:
		pitch_pivot.rotation.x = pitch_rad + _cannon_camera_kick

	# CLU mode hides only the first-person launcher model.
	# AA ADS keeps its weapon mesh visible so the authored 3D sight/reticle remains in view.
	weapon_mount.visible = not is_missile_clu_active()

	# Weapon sway elastis, breathing idle, dan recovery crosshair
	_breathing_time += delta
	_sway_offset = _sway_offset.lerp(_sway_target, delta * 7.5)
	_sway_target = _sway_target.lerp(Vector2.ZERO, delta * 3.5)
	_dynamic_spread = lerpf(_dynamic_spread, 0.0, delta * 3.8)
	var mount_zoom_offset := Vector3.ZERO
	if is_zoomed and absf(_base_mount_pos.x) < 0.05 and current_weapon_id != "flakvierling_38":
		mount_zoom_offset = Vector3(0.0, -0.03 if current_weapon_id == "cannon" else -0.02, -0.06)
	_minigun_vibration = lerpf(_minigun_vibration, 0.0, delta * 9.0)
	_minigun_vibration_time += delta * 52.0
	var turret_x := sin(_minigun_vibration_time * 1.17) * _minigun_vibration * 0.0025 if current_weapon_id == "minigun" else 0.0
	var turret_y := cos(_minigun_vibration_time * 0.93) * _minigun_vibration * 0.0020 if current_weapon_id == "minigun" else 0.0
	if current_weapon_id == "dual_autocannon":
		# Hipfire AABB correction is already included in _base_mount_pos.
		# ADS independently aligns the authored left-side 3D vintage sight
		# to the camera aim axis; never reuse hipfire correction or force x=0.
		if is_instance_valid(_dual_aa_sight_point):
			var dual_ads_sight_target := Vector3(0.0, 0.0, -0.56)
			var dual_ads_mount := dual_ads_sight_target - _dual_aa_sight_local_pos
			weapon_mount.position = _base_mount_pos.lerp(dual_ads_mount, dual_ads_curve)
		else:
			# Fail safe: don't snap a sight-less model to a false centered ADS pose.
			weapon_mount.position = _base_mount_pos
	elif is_aa_sight_weapon:
		# Keep the Flak sight assembly centered; recoil stays on individual barrels.
		weapon_mount.position.x = _base_mount_pos.x + mount_zoom_offset.x
		var ads_arc_y := sin(dual_ads_curve * PI) * -0.015
		weapon_mount.position.y = _base_mount_pos.y + mount_zoom_offset.y + ads_arc_y
	elif current_weapon_id == "cannon":
		# Keep the heavy cannon locked to exact screen center on X.
		weapon_mount.position.x = _base_mount_pos.x
		weapon_mount.position.y = _base_mount_pos.y + mount_zoom_offset.y + _sway_offset.y * 0.18 + cos(_breathing_time * 1.4) * 0.0015
	else:
		weapon_mount.position.x = _base_mount_pos.x + mount_zoom_offset.x + _sway_offset.x * (0.35 if current_weapon_id == "minigun" else 1.0) + turret_x + sin(_breathing_time * 1.4) * 0.003
		weapon_mount.position.y = _base_mount_pos.y + mount_zoom_offset.y + _sway_offset.y * (0.35 if current_weapon_id == "minigun" else 1.0) + turret_y + cos(_breathing_time * 1.4) * 0.003

	# Efek recoil kembali ke posisi normal
	_recoil_offset = lerpf(_recoil_offset, 0.0, delta * 14.0)
	_dual_external_recoil = lerpf(_dual_external_recoil, 0.0, delta * 18.0)
	var ads_recoil_scale := lerpf(1.0, 0.45, dual_ads_curve) if current_weapon_id == "dual_autocannon" else 1.0
	var generic_recoil_scale := 0.0 if current_weapon_id == "mortar" else (1.25 if current_weapon_id == "minigun" else 2.8)
	var whole_mount_recoil: float = 0.0 if is_aa_sight_weapon else _recoil_offset * generic_recoil_scale * ads_recoil_scale
	if current_weapon_id != "dual_autocannon":
		weapon_mount.position.z = _base_mount_pos.z + mount_zoom_offset.z + whole_mount_recoil
	var generic_tilt_scale := 0.0 if current_weapon_id == "mortar" else (0.22 if current_weapon_id == "minigun" else 1.35)
	weapon_mount.rotation.x = _visual_lag_pitch if current_weapon_id == "flakvierling_38" else (0.0 if is_aa_sight_weapon else _recoil_offset * generic_tilt_scale * ads_recoil_scale)
	weapon_mount.rotation.y = _visual_lag_yaw if current_weapon_id == "flakvierling_38" else 0.0
	if current_weapon_id == "flakvierling_38" and is_instance_valid(_dual_aa_sight_point):
		# Flak retains its authored sight alignment; Dual AA uses the dedicated forward-safe offsets above.
		_dual_aa_sight_local_pos = weapon_mount.to_local(_dual_aa_sight_point.global_position)
		var desired_sight_mount_pos: Vector3 = FLAK38_ADS_SIGHT_TARGET - _dual_aa_sight_local_pos
		weapon_mount.position = _base_mount_pos.lerp(desired_sight_mount_pos, dual_ads_curve)

	if current_weapon_id == "flakvierling_38":
		# The receiver, cradle and sight stay rigid; only the four barrel groups recoil.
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

	# Bolt carrier dan sabuk peluru bergerak ringan saat firing.
	if is_instance_valid(_bolt_carrier):
		_bolt_carrier.position.z = lerpf(_bolt_carrier.position.z, _bolt_base_z, delta * 24.0)
	if is_instance_valid(_ammo_belt):
		_ammo_belt_kick = lerpf(_ammo_belt_kick, 0.0, delta * 13.0)
		_ammo_belt_time += delta * 28.0
		_ammo_belt.rotation.x = sin(_ammo_belt_time) * _ammo_belt_kick * 0.18
		_ammo_belt.rotation.z = cos(_ammo_belt_time * 0.7) * _ammo_belt_kick * 0.12

	# Recoil mortar bergerak sepanjang sumbu tabung lokal -Y; cannon tetap pada sumbu Z.
	if current_weapon_id == "mortar" and is_instance_valid(_mortar_slide):
		_mortar_slide.position.y = lerpf(_mortar_slide.position.y, 0.0, delta * 15.0)
	elif is_instance_valid(_recoil_slide):
		var slide_return_speed := 5.0 if current_weapon_id == "cannon" else 8.5
		_recoil_slide_offset = lerpf(_recoil_slide_offset, 0.0, delta * slide_return_speed)
		_recoil_slide.position.z = _recoil_slide_offset

	# Independent hydraulic return on the two alternating autocannon barrels.
	_dual_left_recoil = lerpf(_dual_left_recoil, 0.0, clampf(delta * 13.5, 0.0, 1.0))
	_dual_right_recoil = lerpf(_dual_right_recoil, 0.0, clampf(delta * 13.5, 0.0, 1.0))
	if is_instance_valid(_dual_barrel_left):
		_dual_barrel_left.position = _dual_barrel_left_base_pos + _dual_barrel_recoil_axis * _dual_left_recoil
	if is_instance_valid(_dual_barrel_right):
		_dual_barrel_right.position = _dual_barrel_right_base_pos + _dual_barrel_recoil_axis * _dual_right_recoil

	# Animasi sapuan layar radar PDA
	if is_instance_valid(_pda_sweep):
		_pda_sweep.rotation.z -= delta * 2.6

	# External blast trauma is independent from weapon recoil and does not alter aim pivots.
	_external_shake_strength = lerpf(_external_shake_strength, 0.0, delta * 5.5)
	if current_weapon_id in ["dual_autocannon", "flakvierling_38"]:
		_shake_strength = 0.0
	else:
		_shake_strength = lerpf(_shake_strength, 0.0, delta * 10.0)
	var combined_shake: float = maxf(_shake_strength, _external_shake_strength)
	camera.h_offset = randf_range(-combined_shake, combined_shake) if combined_shake > 0.001 else 0.0
	camera.v_offset = randf_range(-combined_shake, combined_shake) if combined_shake > 0.001 else 0.0

	if _muzzle_flash_timer > 0.0:
		_muzzle_flash_timer -= delta
		var flash_ratio := clampf(_muzzle_flash_timer / maxf(_muzzle_flash_max_time, 0.001), 0.0, 1.0)
		muzzle_light.light_energy = 4.5 * flash_ratio
		var flash_scale := lerpf(0.65, 1.0, flash_ratio)
		if is_instance_valid(_heavy_aa_muzzle_flash) and current_weapon_id == "flakvierling_38":
			_heavy_aa_muzzle_flash.scale = _heavy_aa_flash_base_scale * lerpf(0.78, 1.0, flash_ratio)
		else:
			muzzle_flash.scale = _muzzle_flash_base_scale * flash_scale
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
		# Jangan biarkan loop tertinggal ketika gameplay kehilangan mouse capture.
		_stop_automatic_fire_audio(true)
		if is_instance_valid(sfx) and sfx.has_method("update_minigun_motor"):
			sfx.call("update_minigun_motor", 0.0)
		return

	# Kontrol alternatif putar kamera pakai tombol A/D atau Panah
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

	_update_mortar_targeting(delta)

	# Update sistem Lock-On saat memegang Missile
	_update_missile_lock(delta)

	# Tembak selama Klik Kiri atau Spasi ditahan
	var fire_input_down := Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) or Input.is_key_pressed(KEY_SPACE)
	if _fire_input_lock and not fire_input_down:
		_fire_input_lock = false
	var firing := not _fire_input_lock and not _station_transitioning and fire_input_down
	var cur_id := str(weapons[current_index]["id"])
	var automatic_audio_active := (
		firing
		and cur_id in ["lmg", "minigun"]
		and int(weapons[current_index]["ammo"]) != 0
		
	)
	if is_instance_valid(sfx) and sfx.has_method("set_weapon_fire_loop"):
		sfx.call("set_weapon_fire_loop", cur_id, automatic_audio_active)

	if is_instance_valid(_minigun_barrel) and cur_id == "minigun":
		var target_spin := 34.0 if (firing and weapons[current_index]["ammo"] > 0 ) else 0.0
		_minigun_spin_speed = lerpf(_minigun_spin_speed, target_spin, delta * 6.5)
		_minigun_barrel.rotation.z += _minigun_spin_speed * delta
		if is_instance_valid(sfx) and sfx.has_method("update_minigun_motor"):
			sfx.call("update_minigun_motor", clampf(_minigun_spin_speed / 34.0, 0.0, 1.0))
		_minigun_heat = clampf(_minigun_heat + delta * (0.42 if target_spin > 10.0 else -0.28), 0.0, 1.0)
		if _minigun_glow:
			_minigun_glow.emission = Color(1.0, 0.14 + _minigun_heat * 0.36, 0.02)
			_minigun_glow.emission_energy_multiplier = _minigun_heat * 3.8
	else:
		_minigun_spin_speed = 0.0
		if is_instance_valid(sfx) and sfx.has_method("update_minigun_motor"):
			sfx.call("update_minigun_motor", 0.0)
		_minigun_heat = maxf(0.0, _minigun_heat - delta * 0.35)

	if firing and _fire_cooldown <= 0.0 :
		_try_fire()

func _stop_automatic_fire_audio(immediate: bool = false) -> void:
	if not is_instance_valid(sfx):
		return
	if sfx.has_method("set_weapon_fire_loop"):
		sfx.call("set_weapon_fire_loop", "lmg", false, immediate)
		sfx.call("set_weapon_fire_loop", "minigun", false, immediate)
	if immediate and sfx.has_method("update_minigun_motor"):
		sfx.call("update_minigun_motor", 0.0)


func _update_missile_lock(delta: float) -> void:
	# Lock-on is disabled whenever the toggled CLU mode is inactive.
	if not is_missile_clu_active():
		_lock_target = null
		_lock_progress = 0.0
		_lock_beep_timer = 0.0
		_lock_scan_timer = 0.0
		return
	_lock_scan_timer = maxf(0.0, _lock_scan_timer - delta)
	var candidate: Node3D = _lock_target if is_instance_valid(_lock_target) else null
	if _lock_scan_timer <= 0.0:
		_lock_scan_timer = 0.12
		candidate = _find_best_homing_target()
	if candidate != null and is_instance_valid(candidate):
		if candidate != _lock_target:
			_lock_target = candidate
			_lock_progress = 0.20
		else:
			_lock_progress = minf(1.0, _lock_progress + delta * 1.55)
		_lock_beep_timer -= delta
		if _lock_beep_timer <= 0.0:
			_lock_beep_timer = 0.16 if _lock_progress >= 0.99 else 0.34
			if is_instance_valid(sfx):
				sfx.play("lock_beep", -11.0, 0.02)
	else:
		_lock_target = null
		_lock_progress = 0.0
		_lock_beep_timer = 0.0

func get_lock_info() -> Dictionary:
	if not is_missile_clu_active() or _lock_target == null or not is_instance_valid(_lock_target) or camera == null:
		return {"active": false}
	var target_world := _lock_target.global_position + Vector3(0.0, 1.4, 0.0)
	if camera.is_position_behind(target_world):
		return {"active": false}
	return {
		"active": true,
		"screen_pos": camera.unproject_position(target_world),
		"progress": _lock_progress,
		"locked": _lock_progress >= 0.95
	}

func get_minigun_heat() -> float:
	if not weapons.is_empty() and str(weapons[current_index]["id"]) == "minigun":
		return _minigun_heat
	return 0.0

func select_weapon(index: int) -> void:
	if index < 0 or index >= weapons.size():
		return
	_dual_aa_ads_blend = 0.0
	ads_blend_changed.emit(0.0)
	_fire_input_lock = true
	_fire_cooldown = maxf(_fire_cooldown, 0.18)
	_stop_automatic_fire_audio(true)
	_minigun_spin_speed = 0.0
	_minigun_vibration = 0.0
	_recoil_offset = 0.0
	_cannon_camera_kick = 0.0
	_dual_left_recoil = 0.0
	_dual_right_recoil = 0.0
	if is_instance_valid(sfx) and sfx.has_method("stop_weapon_audio"):
		sfx.call("stop_weapon_audio")
	weapon_mount.visible = true
	_missile_clu_toggled = false
	is_zoomed = false
	if is_instance_valid(camera):
		camera.fov = 72.0
	var was_mortar := is_mortar_active()
	current_index = index
	var selected_id := str(weapons[current_index].get("id", ""))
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
	if was_mortar and not is_mortar_active():
		pitch_rad = _mortar_saved_pitch_rad
		pitch_pivot.rotation.x = pitch_rad
	elif not was_mortar and is_mortar_active():
		_mortar_saved_pitch_rad = pitch_rad
		_mortar_camera_pitch = pitch_rad
	_aim_target_yaw = yaw_rad
	_aim_target_pitch = pitch_rad
	_flak_sway = Vector3.ZERO
	_flak_sway_target = Vector3.ZERO
	_flak_barrel_velocities.fill(0.0)
	if is_instance_valid(_mortar_targeting):
		_mortar_targeting.call("set_targeting_enabled", is_mortar_active() and controls_enabled)
	_lock_target = null
	_lock_progress = 0.0
	_missile_clu_toggled = false
	is_zoomed = false
	zoom_changed.emit(false)
	if is_instance_valid(sfx):
		sfx.play("switch", -10.0, 0.05)
	if str(weapons[current_index].get("id", "")) == "flakvierling_38":
		weapon_mount.rotation = Vector3.ZERO
	else:
		var switch_tween := create_tween()
		switch_tween.tween_property(weapon_mount, "rotation:z", 0.12, 0.08)
		switch_tween.tween_property(weapon_mount, "rotation:z", 0.0, 0.16)
	if selected_id == "flak88_station":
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

func get_ammo_save_data() -> Dictionary:
	var ammo_data: Dictionary = {}
	for weapon in weapons:
		ammo_data[str(weapon["id"])] = {"ammo": int(weapon["ammo"])}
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
			# Simpan total peluru tanpa batas kapasitas; kompatibel dengan save lama.
			weapon["ammo"] = maxi(0, saved_ammo)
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
	# Flak 88 has its own station controller and muzzle. Never fire the
	# generic first-person weapon projectile while that station is selected.
	if not weapons.is_empty() and str(weapons[current_index].get("id", "")) == "flak88_station":
		return
	var w: Dictionary = weapons[current_index]
	if int(w["ammo"]) == 0:
		_fire_cooldown = 0.25
		if sfx:
			sfx.play("empty", -8.0, 0.05)
		return

	if int(w["ammo"]) > 0:
		w["ammo"] -= 1
	if str(w["id"]) == "dual_autocannon":
		var fired_left: bool = _dual_barrel_next_left
		var selected_muzzle_pos: Vector3 = _muzzle_left_pos if fired_left else _muzzle_right_pos
		muzzle_point.global_position = weapon_mount.to_global(selected_muzzle_pos)
		if fired_left:
			_dual_left_recoil = _dual_barrel_kick_amount
		else:
			_dual_right_recoil = _dual_barrel_kick_amount
		_dual_barrel_next_left = not _dual_barrel_next_left
	elif str(w["id"]) == "flakvierling_38" and not _flak_barrels.is_empty() and _flak_muzzles.size() == _flak_barrels.size():
		var flak_index := _flak_barrel_next_index % _flak_barrels.size()
		_flak_last_fired_index = flak_index
		_flak_recoil_offsets[flak_index] = 0.17
		_flak_barrel_velocities[flak_index] = 0.0
		_flak_barrels[flak_index].position = _flak_barrel_base_positions[flak_index] + Vector3(0.0, 0.0, 0.17)
		# Read the live muzzle marker after recoil so flash/tracer/projectile origin follows the barrel.
		var active_muzzle: Node3D = _flak_muzzles[flak_index]
		muzzle_point.global_position = active_muzzle.global_position
		_flak_barrel_next_index = (_flak_barrel_next_index + 1) % _flak_barrels.size()
	_fire_cooldown = w["fire_rate"]
	if str(w["id"]) not in ["dual_autocannon", "flakvierling_38"]:
		_recoil_offset = minf(_recoil_offset + (float(w["recoil"]) * 0.28 if str(w["id"]) == "minigun" else float(w["recoil"])), 0.14)
	if str(w["id"]) == "minigun":
		_minigun_vibration = 1.0
	_dynamic_spread = minf(_dynamic_spread + float(w["spread"]) * 150.0 + float(w["recoil"]) * 32.0, 28.0)

	# Animasi mekanik senjata per-tipe.
	if str(w["id"]) == "mortar" and is_instance_valid(_mortar_slide):
		_mortar_slide.position.y = -0.14
	elif is_instance_valid(_recoil_slide):
		_recoil_slide_offset = 0.34 if str(w["id"]) == "cannon" else 0.22
	if str(w["id"]) == "cannon":
		_cannon_camera_kick = 0.035
	if is_instance_valid(_bolt_carrier):
		_bolt_carrier.position.z = _bolt_base_z + 0.075
	if is_instance_valid(_ammo_belt):
		_ammo_belt_kick = 1.65 if str(w["id"]) == "minigun" else 1.0
	if shell_pool and (w["id"] == "lmg" or w["id"] == "minigun" or w["id"] == "cannon" or w["id"] == "dual_autocannon" or w["id"] == "flakvierling_38"):
		var eject_pos: Vector3
		var eject_direction: Vector3 = camera.global_transform.basis.x
		if str(w["id"]) == "cannon":
			# Large brass artillery case leaves the rear-right breech at the audio clunk.
			var cannon_eject_pos := weapon_mount.global_position + camera.global_transform.basis.x * 0.16 - camera.global_transform.basis.y * 0.08
			var cannon_eject_direction := (camera.global_transform.basis.x - camera.global_transform.basis.y * 0.32).normalized()
			var delayed_shell_pool: Node = shell_pool
			var eject_tween := create_tween()
			eject_tween.tween_interval(0.17)
			eject_tween.tween_callback(func() -> void:
				if is_instance_valid(self) and is_instance_valid(delayed_shell_pool):
					delayed_shell_pool.call("eject", cannon_eject_pos, cannon_eject_direction, true)
			)
		elif str(w["id"]) == "minigun":
			eject_pos = weapon_mount.global_position + camera.global_transform.basis.x * 0.24 - camera.global_transform.basis.y * 0.04
			eject_direction = (camera.global_transform.basis.x - camera.global_transform.basis.y * 0.28).normalized()
			shell_pool.eject(eject_pos, eject_direction, false)
		else:
			eject_pos = weapon_mount.global_position + camera.global_transform.basis.x * 0.20 + camera.global_transform.basis.y * 0.04
			shell_pool.eject(eject_pos, eject_direction, false)
	if str(w["id"]) not in ["dual_autocannon", "flakvierling_38"]:
		_shake_strength = maxf(_shake_strength, 0.085 if str(w["id"]) == "cannon" else float(w["recoil"]) * 1.4)
	ammo_changed.emit(w)

	if w["fire_type"] != WeaponData.FireType.AIRSTRIKE_PDA:
		var wid := str(w["id"])
		var fscale := 1.0
		match wid:
			"lmg": fscale = randf_range(0.78, 1.05)
			"minigun": fscale = randf_range(0.92, 1.22)
			"cannon": fscale = randf_range(1.95, 2.30)
			"dual_autocannon": fscale = randf_range(1.55, 1.85)
			"flakvierling_38": fscale = randf_range(1.35, 1.60)
			"mortar": fscale = randf_range(1.55, 1.85)
			"missile": fscale = randf_range(1.30, 1.60)
		var flash_roll := randf_range(0.0, TAU)
		if wid == "flakvierling_38" and _flak_flash_rigs.size() == 4:
			muzzle_flash.visible = false
			if is_instance_valid(_heavy_aa_muzzle_flash):
				_heavy_aa_muzzle_flash.visible = false
			var active_flash := _flak_flash_rigs[_flak_last_fired_index]
			if is_instance_valid(active_flash):
				active_flash.visible = true
				active_flash.scale = Vector3(
					randf_range(0.85, 1.15),
					randf_range(0.85, 1.15),
					randf_range(0.85, 1.25)
				)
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
		_muzzle_flash_max_time = 0.055 if wid in ["cannon", "mortar", "dual_autocannon", "flakvierling_38"] else 0.042
		_muzzle_flash_timer = 0.052 if wid == "flakvierling_38" else _muzzle_flash_max_time
		var flash_fwd := -camera.global_transform.basis.z
		if wid == "mortar" and is_instance_valid(_mortar_pivot):
			flash_fwd = _mortar_pivot.global_transform.basis.y.normalized()
			muzzle_flash.global_basis = Basis(Quaternion(Vector3.UP, flash_fwd.normalized()))
		else:
			muzzle_flash.basis = Basis.IDENTITY
		if world_root:
			VFX.spawn_muzzle_sparks(world_root, muzzle_point.global_position, flash_fwd, wid)

	# LMG/minigun sudah memiliki loop trigger-state; jangan memutar klip kedua
	# setiap peluru karena itu menyebabkan suara bertumpuk.
	if sfx and str(w["id"]) not in ["lmg", "minigun"]:
		sfx.play(w["sfx"], -5.0, 0.09)
	if world_root and float(w["fire_rate"]) <= 0.12 and randf() < 0.22:
		VFX.spawn_muzzle_smoke(world_root, muzzle_point.global_position)

	match w["fire_type"]:
		WeaponData.FireType.HITSCAN:
			_fire_hitscan(w)
		WeaponData.FireType.CANNON_SHELL:
			_fire_projectile(w, 0.18, false)
		WeaponData.FireType.HOMING_MISSILE:
			_fire_projectile(w, 0.0, true)
		WeaponData.FireType.MORTAR_ARC:
			_fire_projectile(w, 1.35, false)
		WeaponData.FireType.FLAK_AUTOCANNON:
			if str(w.get("projectile_type", "")) == "heavy_aa_kinetic":
				_fire_projectile(w, 0.0, false, 0.0, false, 0.0, true)
			else:
				var p_flak_radius: float = 5.5
				_fire_projectile(w, 0.015, false, 0.0, true, p_flak_radius)
		WeaponData.FireType.AIRSTRIKE_PDA:
			_call_airstrike(w)

func _fire_hitscan(w: Dictionary) -> void:
	var cam_origin := camera.global_position
	var forward := -camera.global_transform.basis.z
	var spread: float = w["spread"] * (0.45 if is_zoomed else 1.0)
	var pellet_count := 1
	var any_hit := false
	var any_kill := false
	var tracer_end := cam_origin + forward * 110.0
	for pellet in range(pellet_count):
		var pellet_dir := (forward + Vector3(
			randf_range(-spread, spread),
			randf_range(-spread, spread),
			randf_range(-spread, spread)
		)).normalized()
		var target := cam_origin + pellet_dir * (110.0 if pellet_count > 1 else 260.0)
		var query := PhysicsRayQueryParameters3D.create(cam_origin, target, 3)
		var result := get_world_3d().direct_space_state.intersect_ray(query)
		if result.is_empty():
			continue
		tracer_end = result.position
		var col: Object = result.collider
		var hit_supply := resolve_supply_node(col)
		var hit_enemy := resolve_enemy_node(col)
		if world_root:
			VFX.spawn_impact(world_root, result.position, result.normal, hit_enemy != null)
		if is_instance_valid(hit_supply):
			hit_supply.call("take_damage", float(w["damage"]) * damage_multiplier, float(w["armor_pen"]))
			any_hit = true
		elif hit_enemy != null and hit_enemy.has_method("take_damage"):
			var killed: bool
			if hit_enemy.is_in_group("landing_craft") and hit_enemy.has_method("apply_weapon_damage"):
				killed = bool(hit_enemy.call("apply_weapon_damage", w["damage"] * damage_multiplier, w["armor_pen"], str(w["id"]), result.position))
			else:
				killed = bool(hit_enemy.call("take_damage", w["damage"] * damage_multiplier, w["armor_pen"], result.position))
			any_hit = true
			any_kill = any_kill or killed
	if world_root:
		VFX.spawn_tracer(world_root, muzzle_point.global_position, tracer_end)
	if any_hit:
		hit_confirmed.emit(any_kill)
		if sfx:
			sfx.play("kill" if any_kill else "hit", -7.0, 0.06)

func _fire_projectile(w: Dictionary, grav: float, is_homing: bool, extra_pitch_up: float = 0.0, is_flak: bool = false, p_flak_radius: float = 5.5, is_heavy_kinetic: bool = false) -> void:
	if world_root == null:
		return
	var launch_pos := muzzle_point.global_position
	var forward := -camera.global_transform.basis.z
	var launch_speed := float(w["projectile_speed"])
	if is_heavy_kinetic:
		# Converge each offset muzzle onto the camera's actual crosshair ray before dispersion.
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
	if str(w["id"]) == "mortar" or w["fire_type"] == WeaponData.FireType.MORTAR_ARC:
		var solution: Dictionary = MortarTargetingScript.solve_ballistic(launch_pos, _mortar_target_pos, 26.0 * grav)
		var ballistic_velocity: Vector3 = solution["velocity"]
		# Projectile.gd integrates gravity before moving each physics tick (semi-implicit Euler).
		# Compensate for that discrete integration so the final physics step reaches the target center.
		var physics_step := maxf(get_physics_process_delta_time(), 0.001)
		var flight_steps := maxi(1, ceili(float(solution["flight_time"]) / physics_step))
		var integrated_time := float(flight_steps) * physics_step
		var gravity_accel := 26.0 * grav
		var displacement := _mortar_target_pos - launch_pos
		ballistic_velocity.x = displacement.x / integrated_time
		ballistic_velocity.z = displacement.z / integrated_time
		ballistic_velocity.y = (displacement.y + gravity_accel * physics_step * physics_step * float(flight_steps * (flight_steps + 1)) * 0.5) / integrated_time
		forward = ballistic_velocity.normalized()
		launch_speed = ballistic_velocity.length()
	elif extra_pitch_up > 0.0:
		forward = (forward + Vector3(0.0, extra_pitch_up, 0.0)).normalized()

	var homing_target: Node3D = null
	if is_homing and is_missile_clu_active() and _lock_progress >= 0.95 and is_instance_valid(_lock_target):
		# A seeker target is passed only after a completed vehicle lock.
		homing_target = _lock_target

	var proj: Node3D = ProjectileScript.acquire(world_root, is_flak, is_heavy_kinetic)
	if not is_instance_valid(proj):
		return
	proj.call(
		"setup",
		launch_pos,
		forward,
		launch_speed,
		w["damage"] * damage_multiplier,
		w["splash_radius"],
		w["armor_pen"],
		grav,
		homing_target,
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

func _call_airstrike(w: Dictionary) -> void:
	var cam_origin := camera.global_position
	var forward := -camera.global_transform.basis.z
	var query := PhysicsRayQueryParameters3D.create(cam_origin, cam_origin + forward * 200.0, 3)
	var res := get_world_3d().direct_space_state.intersect_ray(query)
	var strike_pos := cam_origin + Vector3(forward.x, 0.0, forward.z).normalized() * 48.0
	strike_pos.y = 0.2
	if not res.is_empty():
		strike_pos = res.position
	airstrike_requested.emit(strike_pos, w)

func _on_projectile_exploded(pos: Vector3, radius: float, damage: float, armor_pen: float, airburst: bool, direct_target: Node, proximity_trigger: bool, suppress_explosion_shake: bool = false, is_dual_aa_projectile: bool = false, weapon_id: String = "") -> void:
	var active_weapon_id := str(weapons[current_index].get("id", "")) if not weapons.is_empty() else ""
	if not suppress_explosion_shake and active_weapon_id != "flakvierling_38":
		_shake_strength = maxf(_shake_strength, 0.09)
	if sfx and radius > 0.001:
		sfx.play("explosion", -3.0, 0.12)
	if world_root != null and radius > 0.001 and pos.y <= 1.2 and pos.z > 44.0:
		var terrain_node: Node = world_root.find_child("TerrainSystem", true, false)
		if is_instance_valid(terrain_node) and bool(terrain_node.get("_has_ocean")):
			VFX.spawn_water_splash(world_root, Vector3(pos.x, 0.05, pos.z), clampf(radius / 6.0, 0.75, 1.6))
	apply_splash_damage(pos, radius, damage, armor_pen, airburst, direct_target, proximity_trigger, is_dual_aa_projectile, weapon_id)

static func resolve_enemy_node(collider: Object) -> Node:
	var cur := collider as Node
	var depth := 0
	while cur != null and depth < 6:
		# Only enemy roots belong to the armor-aware damage pipeline.
		# Supply airdrops also expose take_damage(), but accept only two arguments.
		if cur.is_in_group("enemies"):
			return cur
		cur = cur.get_parent()
		depth += 1
	return null

static func resolve_supply_node(collider: Object) -> Node:
	var cur := collider as Node
	var depth := 0
	while cur != null and depth < 6:
		if cur.is_in_group("airdrops"):
			return cur
		cur = cur.get_parent()
		depth += 1
	return null


func _compute_dual_aa_target_damage(enemy: Node, base_damage: float, falloff: float, is_primary_hit: bool) -> float:
	if not is_instance_valid(enemy):
		return base_damage * falloff
	var enemy_type_value: Variant = enemy.get("enemy_type")
	var target_max_hp_value: Variant = enemy.get("max_hp")
	var target_armor_value: Variant = enemy.get("armor")
	if target_max_hp_value == null:
		return base_damage * falloff
	var target_max_hp: float = maxf(1.0, float(target_max_hp_value))
	var target_armor: float = maxf(0.0, float(target_armor_value)) if target_armor_value != null else 0.0
	var effective_damage_factor: float = maxf(1.0 - maxf(0.0, target_armor - DUAL_AA_ARMOR_PEN * 0.65), 0.15)
	var guaranteed_actual_damage: float = 0.0
	match int(enemy_type_value):
		0, 4: # INFANTRY / SCOUT
			if is_primary_hit or falloff >= 0.35:
				guaranteed_actual_damage = target_max_hp * 1.15
		3: # HELICOPTER
			if is_primary_hit or falloff >= 0.55:
				guaranteed_actual_damage = target_max_hp * 1.15
		2, 7: # TANK / LANDING_CRAFT
			if is_primary_hit or falloff >= 0.65:
				guaranteed_actual_damage = target_max_hp * 0.57
	if guaranteed_actual_damage > 0.0:
		return guaranteed_actual_damage / effective_damage_factor
	return base_damage * falloff


func apply_splash_damage(pos: Vector3, radius: float, damage: float, armor_pen: float, airburst: bool = false, direct_target: Node = null, proximity_trigger: bool = false, is_dual_aa: bool = false, weapon_id: String = "") -> void:
	var any_hit := false
	var any_kill := false
	var direct_enemy: Node = direct_target if is_instance_valid(direct_target) and direct_target.has_method("take_damage") else null
	if direct_enemy != null:
		var direct_type: Variant = direct_enemy.get("enemy_type")
		var direct_multiplier := 0.90 if proximity_trigger else 1.0
		if airburst and (direct_type == 3 or direct_type == 6):
			direct_multiplier *= 1.35
		var direct_damage: float = damage * direct_multiplier
		if is_dual_aa:
			direct_damage = _compute_dual_aa_target_damage(direct_enemy, damage, 1.0, true)
			if airburst and direct_type == 6:
				direct_damage *= 1.35
		var direct_killed := _apply_weapon_damage_to_target(direct_enemy, direct_damage, armor_pen, pos, weapon_id)
		any_hit = true
		any_kill = any_kill or direct_killed

	if radius <= 0.001:
		if any_hit:
			hit_confirmed.emit(any_kill)
			if sfx:
				sfx.play("kill" if any_kill else "hit", -6.0, 0.06)
		return

	# Explosive weapons (including PDA airstrike) can claim a supply drop by splash.
	for supply in get_tree().get_nodes_in_group("airdrops"):
		if not is_instance_valid(supply) or not supply is Node3D:
			continue
		var supply_node := supply as Node3D
		var supply_center := supply_node.global_position + Vector3(0.0, 2.2, 0.0)
		if supply_center.distance_to(pos) <= radius + 2.0 and supply_node.has_method("take_damage"):
			supply_node.call("take_damage", damage, armor_pen)
			any_hit = true

	var safe_radius := maxf(radius, 0.001)
	for enemy in EnemyScript.get_active_enemies():
		if not is_instance_valid(enemy) or enemy == direct_enemy or not enemy.has_method("take_damage"):
			continue
		var enemy_node := enemy as Node3D
		if enemy_node == null:
			continue
		var enemy_type: Variant = enemy_node.get("enemy_type")
		var is_air_target: bool = enemy_type == 3 or enemy_type == 6
		var center := enemy_node.global_position if is_air_target else enemy_node.global_position + Vector3(0.0, 1.2, 0.0)
		var raw_dist := pos.distance_to(center)
		var body_pad := 0.6
		if enemy_type in [7, 5]:
			body_pad = 4.5
		elif enemy_type in [1, 2, 3, 6]:
			body_pad = 2.5
		var eff_dist := maxf(0.0, raw_dist - body_pad)
		if eff_dist <= radius:
			var falloff := 1.0 - (eff_dist / safe_radius) * 0.55
			var air_multiplier := 1.35 if airburst and is_air_target else 1.0
			var splash_damage: float = damage * falloff * air_multiplier
			if is_dual_aa:
				splash_damage = _compute_dual_aa_target_damage(enemy_node, damage, falloff, false)
				if enemy_type == 6 and airburst:
					splash_damage *= 1.35
			var killed := _apply_weapon_damage_to_target(enemy_node, splash_damage, armor_pen, pos, weapon_id)
			any_hit = true
			any_kill = any_kill or killed
	if any_hit:
		hit_confirmed.emit(any_kill)
		if sfx:
			sfx.play("kill" if any_kill else "hit", -6.0, 0.06)

func _apply_weapon_damage_to_target(target: Node, amount: float, armor_pen: float, hit_pos: Vector3, weapon_id: String) -> bool:
	if not is_instance_valid(target):
		return false
	if target.is_in_group("landing_craft") and target.has_method("apply_weapon_damage"):
		return bool(target.call("apply_weapon_damage", amount, armor_pen, weapon_id, hit_pos))
	if target.has_method("take_damage"):
		return bool(target.call("take_damage", amount, armor_pen, hit_pos))
	return false

func _find_best_homing_target() -> Node3D:
	var cam_pos := camera.global_position
	var cam_fwd := -camera.global_transform.basis.z
	var best_enemy: Node3D = null
	var best_score := 0.86
	for enemy in EnemyScript.get_active_enemies():
		if not is_instance_valid(enemy) or not enemy.has_method("is_vehicle"):
			continue
		if not bool(enemy.call("is_vehicle")):
			continue
		var target_pos: Vector3 = enemy.global_position + Vector3(0.0, 1.2, 0.0)
		var to_target := target_pos - cam_pos
		if to_target.length_squared() < 0.001:
			continue
		var dot := cam_fwd.dot(to_target.normalized())
		if dot > best_score:
			best_score = dot
			best_enemy = enemy as Node3D
	return best_enemy

func _get_weapon_base_mount_pos(weapon_id: String) -> Vector3:
	if weapon_id == "mortar":
		return Vector3(0.42, -0.40, -0.74)
	if weapon_id == "dual_autocannon":
		return DUAL_AA_HIPFIRE_MOUNT_OFFSET
	if weapon_id == "flakvierling_38":
		return Vector3(0.0, -0.43, -0.84)
	if weapon_id == "minigun":
		return Vector3(0.0, -0.45, -0.78)
	if weapon_id == "cannon":
		return Vector3(0.0, -0.46, -0.80)
	return Vector3(0.40, -0.33, -0.66)


func _measure_dual_aa_camera_clearance(model_root: Node3D) -> Vector3:
	var combined_bounds := AABB()
	var has_bounds := false
	for mesh_variant in model_root.find_children("*", "MeshInstance3D", true, false):
		var mesh_node := mesh_variant as MeshInstance3D
		if not is_instance_valid(mesh_node) or mesh_node.mesh == null:
			continue
		var local_transform := _get_local_transform_relative_to(model_root, mesh_node)
		var mesh_bounds: AABB = mesh_node.get_aabb() * local_transform
		combined_bounds = mesh_bounds if not has_bounds else combined_bounds.merge(mesh_bounds)
		has_bounds = true
	_dual_aa_mount_correction = Vector3.ZERO
	if not has_bounds:
		return DUAL_AA_HIPFIRE_MOUNT_OFFSET
	var camera_bounds := combined_bounds
	camera_bounds.position += DUAL_AA_HIPFIRE_MOUNT_OFFSET
	if camera_bounds.end.z > DUAL_AA_CAMERA_CLEARANCE_Z:
		_dual_aa_mount_correction.z = DUAL_AA_CAMERA_CLEARANCE_Z - camera_bounds.end.z - 0.02
	camera_bounds.position.z += _dual_aa_mount_correction.z
	if camera_bounds.end.y > DUAL_AA_RETICLE_CLEARANCE_Y:
		_dual_aa_mount_correction.y = DUAL_AA_RETICLE_CLEARANCE_Y - camera_bounds.end.y - 0.02
	return DUAL_AA_HIPFIRE_MOUNT_OFFSET + _dual_aa_mount_correction


func _get_local_transform_relative_to(root: Node3D, node: Node3D) -> Transform3D:
	var relative := Transform3D.IDENTITY
	var cursor: Node = node
	while cursor != null and cursor != root:
		if cursor is Node3D:
			relative = (cursor as Node3D).transform * relative
		cursor = cursor.get_parent()
	return relative


func _get_node_local_pos_in_root(node: Node3D, root: Node3D) -> Vector3:
	return _get_local_transform_relative_to(root, node).origin


func _get_or_build_weapon_viewmodel(w: Dictionary) -> Dictionary:
	var wid := str(w.get("id", ""))
	if _viewmodel_cache.has(wid):
		var cached_entry: Dictionary = _viewmodel_cache[wid]
		var cached_root := cached_entry.get("root") as Node3D
		if is_instance_valid(cached_root):
			return cached_entry

	var vm_root := Node3D.new()
	vm_root.name = "Viewmodel_%s" % wid
	vm_root.position = Vector3.ZERO
	vm_root.visible = false
	weapon_mount.add_child(vm_root)

	var base_mount_pos := _get_weapon_base_mount_pos(wid)
	var muzzle_pos := Vector3(0.0, 0.04, -1.15)
	var muzzle_left_pos := Vector3(-0.145, 0.03, -1.60)
	var muzzle_right_pos := Vector3(0.145, 0.03, -1.60)
	var external_model := AssetLoader.try_add_model(vm_root, "weapons", wid, 1.0)
	if external_model and wid == "flakvierling_38":
		AssetLoader.set_flakvierling_first_person_mode(vm_root, true)
	var parts: Dictionary = {}
	if external_model:
		var external_muzzle := AssetLoader.find_muzzle(vm_root)
		if external_muzzle != null:
			muzzle_pos = _get_local_transform_relative_to(vm_root, external_muzzle).origin
		if wid == "dual_autocannon":
			muzzle_left_pos = Vector3(-0.132, muzzle_pos.y, muzzle_pos.z)
			muzzle_right_pos = Vector3(0.132, muzzle_pos.y, muzzle_pos.z)
	else:
		parts = WeaponMeshes.build_weapon(vm_root, wid)
		base_mount_pos = parts.get("viewmodel_offset", base_mount_pos)
		muzzle_pos = parts.get("muzzle_pos", muzzle_pos)
		if wid != "dual_autocannon":
			muzzle_left_pos = Vector3(-0.145, muzzle_pos.y, muzzle_pos.z)
			muzzle_right_pos = Vector3(0.145, muzzle_pos.y, muzzle_pos.z)

	var mortar_pivot: Node3D = parts.get("mortar_pivot") as Node3D
	var mortar_slide: Node3D = parts.get("mortar_slide") as Node3D
	var mortar_muzzle_marker: Marker3D = parts.get("mortar_muzzle_marker") as Marker3D
	var minigun_barrel: Node3D = parts.get("minigun_barrel") as Node3D
	var minigun_glow: StandardMaterial3D = parts.get("minigun_glow") as StandardMaterial3D
	var recoil_slide: Node3D = parts.get("recoil_slide") as Node3D
	var pda_sweep: Node3D = parts.get("pda_sweep") as Node3D
	var bolt_carrier: Node3D = parts.get("bolt_carrier") as Node3D
	var ammo_belt: Node3D = parts.get("ammo_belt") as Node3D
	var dual_barrel_left: Node3D = parts.get("dual_barrel_left") as Node3D
	var dual_barrel_right: Node3D = parts.get("dual_barrel_right") as Node3D
	var dual_aa_sight_marker: Node3D = parts.get("aa_sight_point") as Node3D

	if external_model:
		mortar_pivot = vm_root.find_child("MortarPivot", true, false) as Node3D
		mortar_slide = vm_root.find_child("MortarSlide", true, false) as Node3D
		mortar_muzzle_marker = vm_root.find_child("MortarMuzzleMarker", true, false) as Marker3D
		minigun_barrel = vm_root.find_child("MinigunBarrel", true, false) as Node3D
		recoil_slide = vm_root.find_child("RecoilSlide", true, false) as Node3D
		pda_sweep = vm_root.find_child("PDASweep", true, false) as Node3D
		bolt_carrier = vm_root.find_child("BoltCarrier", true, false) as Node3D
		ammo_belt = vm_root.find_child("AmmoBelt", true, false) as Node3D
		dual_barrel_left = vm_root.find_child("DualBarrelLeft", true, false) as Node3D
		dual_barrel_right = vm_root.find_child("DualBarrelRight", true, false) as Node3D
		# Imported GLB empties may be plain Node3D rather than Marker3D.
		# Resolve the authored optical marker generically for both AA weapons.
		dual_aa_sight_marker = vm_root.find_child("AASightPoint", true, false) as Node3D

	var flak_barrels: Array[Node3D] = []
	var flak_muzzles: Array[Node3D] = []
	var flak_barrel_base_positions: Array[Vector3] = []
	var flak_recoil_offsets: Array[float] = []
	var flak_barrel_velocities: Array[float] = []
	var flak_flash_rigs: Array[Node3D] = []
	if wid == "flakvierling_38":
		var flak_suffixes: Array[String] = ["TL", "BR", "TR", "BL"]
		for suffix in flak_suffixes:
			var barrel_node := vm_root.find_child("Barrel_" + suffix, true, false) as Node3D
			var muzzle_node := vm_root.find_child("Muzzle_" + suffix, true, false) as Node3D
			if is_instance_valid(barrel_node) and is_instance_valid(muzzle_node):
				flak_barrels.append(barrel_node)
				flak_muzzles.append(muzzle_node)
				flak_barrel_base_positions.append(barrel_node.position)
				flak_recoil_offsets.append(0.0)
				flak_barrel_velocities.append(0.0)
				flak_flash_rigs.append(VFX.build_heavy_aa_muzzle_flash(muzzle_node))
		if is_instance_valid(dual_aa_sight_marker):
			var sight_local: Vector3 = _get_node_local_pos_in_root(dual_aa_sight_marker, vm_root)
			base_mount_pos = FLAK38_HIP_SIGHT_TARGET - sight_local
			if not flak_muzzles.is_empty():
				var first_muzzle_local: Vector3 = _get_node_local_pos_in_root(flak_muzzles[0], vm_root)
				if first_muzzle_local.z >= sight_local.z:
					push_warning("[Flakvierling38] Forward validation failed: muzzle must be at negative Z ahead of AASightPoint.")
		else:
			push_warning("[Flakvierling38] Missing AASightPoint node; 3D ADS cannot align.")
		if flak_barrels.size() != 4 or flak_muzzles.size() != 4:
			push_warning("[Flakvierling38] Expected four separate barrel and muzzle markers; found %d/%d." % [flak_barrels.size(), flak_muzzles.size()])

	if wid == "dual_autocannon":
		base_mount_pos = _measure_dual_aa_camera_clearance(vm_root)
	var dual_left_base := dual_barrel_left.position if is_instance_valid(dual_barrel_left) else Vector3.ZERO
	var dual_right_base := dual_barrel_right.position if is_instance_valid(dual_barrel_right) else Vector3.ZERO
	var dual_recoil_axis := Vector3(1.0, 0.0, 0.0) if external_model and wid == "dual_autocannon" else Vector3(0.0, 0.0, 1.0)
	var dual_kick_amount := 0.088 if external_model and wid == "dual_autocannon" else 0.22
	var sight_local_pos: Vector3 = _get_node_local_pos_in_root(dual_aa_sight_marker, vm_root) if is_instance_valid(dual_aa_sight_marker) else Vector3.ZERO
	if wid == "dual_autocannon" and not is_instance_valid(dual_aa_sight_marker):
		push_warning("[DualAA] Missing AASightPoint; keeping hipfire framing instead of applying a false centered ADS offset.")
	var bolt_base_z := bolt_carrier.position.z if is_instance_valid(bolt_carrier) else 0.0
	var recoil_slide_base_pos := recoil_slide.position if is_instance_valid(recoil_slide) else Vector3.ZERO
	var bolt_carrier_base_pos := bolt_carrier.position if is_instance_valid(bolt_carrier) else Vector3.ZERO
	var mortar_slide_base_pos := mortar_slide.position if is_instance_valid(mortar_slide) else Vector3.ZERO

	for mesh_node in vm_root.find_children("*", "MeshInstance3D", true, false):
		(mesh_node as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var entry: Dictionary = {
		"root": vm_root,
		"base_mount_pos": base_mount_pos,
		"muzzle_pos": muzzle_pos,
		"muzzle_left_pos": muzzle_left_pos,
		"muzzle_right_pos": muzzle_right_pos,
		"mortar_pivot": mortar_pivot,
		"mortar_slide": mortar_slide,
		"mortar_muzzle_marker": mortar_muzzle_marker,
		"minigun_barrel": minigun_barrel,
		"minigun_glow": minigun_glow,
		"recoil_slide": recoil_slide,
		"recoil_slide_base_pos": recoil_slide_base_pos,
		"pda_sweep": pda_sweep,
		"bolt_carrier": bolt_carrier,
		"bolt_base_z": bolt_base_z,
		"bolt_carrier_base_pos": bolt_carrier_base_pos,
		"ammo_belt": ammo_belt,
		"dual_barrel_left": dual_barrel_left,
		"dual_barrel_right": dual_barrel_right,
		"dual_barrel_left_base_pos": dual_left_base,
		"dual_barrel_right_base_pos": dual_right_base,
		"dual_barrel_recoil_axis": dual_recoil_axis,
		"dual_barrel_kick_amount": dual_kick_amount,
		"dual_aa_sight_marker": dual_aa_sight_marker,
		"dual_aa_sight_local_pos": sight_local_pos,
		"dual_autocannon_external": external_model and wid == "dual_autocannon",
		"mortar_slide_base_pos": mortar_slide_base_pos,
		"flak_barrels": flak_barrels,
		"flak_muzzles": flak_muzzles,
		"flak_flash_rigs": flak_flash_rigs,
		"flak_barrel_base_positions": flak_barrel_base_positions,
		"flak_recoil_offsets": flak_recoil_offsets,
		"flak_barrel_velocities": flak_barrel_velocities
	}
	vm_root.visible = false
	_viewmodel_cache[wid] = entry
	return entry


func _reset_viewmodel_recoil(entry: Dictionary) -> void:
	var left_barrel := entry.get("dual_barrel_left") as Node3D
	var right_barrel := entry.get("dual_barrel_right") as Node3D
	var left_base_pos: Vector3 = entry.get("dual_barrel_left_base_pos", Vector3.ZERO)
	var right_base_pos: Vector3 = entry.get("dual_barrel_right_base_pos", Vector3.ZERO)
	if is_instance_valid(left_barrel):
		left_barrel.position = left_base_pos
	if is_instance_valid(right_barrel):
		right_barrel.position = right_base_pos
	var recoil_slide := entry.get("recoil_slide") as Node3D
	var recoil_base_pos: Vector3 = entry.get("recoil_slide_base_pos", Vector3.ZERO)
	if is_instance_valid(recoil_slide):
		recoil_slide.position = recoil_base_pos
	var bolt_carrier := entry.get("bolt_carrier") as Node3D
	var bolt_base_pos: Vector3 = entry.get("bolt_carrier_base_pos", Vector3.ZERO)
	if is_instance_valid(bolt_carrier):
		bolt_carrier.position = bolt_base_pos
	var mortar_slide := entry.get("mortar_slide") as Node3D
	var mortar_base_pos: Vector3 = entry.get("mortar_slide_base_pos", Vector3.ZERO)
	if is_instance_valid(mortar_slide):
		mortar_slide.position = mortar_base_pos
	var flak_barrels: Array = entry.get("flak_barrels", [])
	var flak_base_positions: Array = entry.get("flak_barrel_base_positions", [])
	var flak_offsets: Array = entry.get("flak_recoil_offsets", [])
	for i in range(mini(flak_barrels.size(), flak_base_positions.size())):
		var flak_barrel := flak_barrels[i] as Node3D
		if is_instance_valid(flak_barrel):
			flak_barrel.position = flak_base_positions[i]
		if i < flak_offsets.size():
			flak_offsets[i] = 0.0


func _rebuild_weapon_viewmodel(w: Dictionary) -> void:
	if not _active_viewmodel_id.is_empty() and _viewmodel_cache.has(_active_viewmodel_id):
		var old_entry: Dictionary = _viewmodel_cache[_active_viewmodel_id]
		var old_root := old_entry.get("root") as Node3D
		_reset_viewmodel_recoil(old_entry)
		if is_instance_valid(old_root):
			old_root.visible = false

	var wid := str(w.get("id", ""))
	var entry := _get_or_build_weapon_viewmodel(w)
	var vm_root := entry.get("root") as Node3D
	if not is_instance_valid(vm_root):
		return
	vm_root.visible = true
	_active_viewmodel_id = wid

	var cached_base_mount_pos: Vector3 = entry.get("base_mount_pos", _get_weapon_base_mount_pos(wid))
	var cached_muzzle_pos: Vector3 = entry.get("muzzle_pos", Vector3(0.0, 0.04, -1.15))
	_base_mount_pos = cached_base_mount_pos
	weapon_mount.position = _base_mount_pos
	muzzle_point.position = vm_root.position + cached_muzzle_pos
	_muzzle_left_pos = entry.get("muzzle_left_pos", Vector3(-0.145, 0.03, -1.60))
	_muzzle_right_pos = entry.get("muzzle_right_pos", Vector3(0.145, 0.03, -1.60))

	_mortar_pivot = entry.get("mortar_pivot") as Node3D
	_mortar_slide = entry.get("mortar_slide") as Node3D
	_mortar_muzzle_marker = entry.get("mortar_muzzle_marker") as Marker3D
	_minigun_barrel = entry.get("minigun_barrel") as Node3D
	_minigun_glow = entry.get("minigun_glow") as StandardMaterial3D
	_recoil_slide = entry.get("recoil_slide") as Node3D
	_recoil_slide_offset = 0.0
	_pda_sweep = entry.get("pda_sweep") as Node3D
	_bolt_carrier = entry.get("bolt_carrier") as Node3D
	_bolt_base_z = float(entry.get("bolt_base_z", 0.0))
	_ammo_belt = entry.get("ammo_belt") as Node3D
	_dual_barrel_left = entry.get("dual_barrel_left") as Node3D
	_dual_barrel_right = entry.get("dual_barrel_right") as Node3D
	_dual_barrel_left_base_pos = entry.get("dual_barrel_left_base_pos", Vector3.ZERO)
	_dual_barrel_right_base_pos = entry.get("dual_barrel_right_base_pos", Vector3.ZERO)
	_dual_barrel_recoil_axis = entry.get("dual_barrel_recoil_axis", Vector3(0.0, 0.0, 1.0))
	_dual_barrel_kick_amount = float(entry.get("dual_barrel_kick_amount", 0.22))
	_dual_aa_sight_point = entry.get("dual_aa_sight_marker") as Node3D
	_dual_aa_sight_local_pos = entry.get("dual_aa_sight_local_pos", Vector3.ZERO)
	_flak_barrels = entry.get("flak_barrels", [])
	_flak_muzzles = entry.get("flak_muzzles", [])
	_flak_flash_rigs = entry.get("flak_flash_rigs", [])
	_flak_barrel_base_positions = entry.get("flak_barrel_base_positions", [])
	_flak_recoil_offsets = entry.get("flak_recoil_offsets", [])
	_flak_barrel_velocities = entry.get("flak_barrel_velocities", [])
	_flak_vm_root = vm_root if wid == "flakvierling_38" else null
	_flak_vm_base_position = vm_root.position
	_flak_vm_base_rotation = vm_root.rotation
	_flak_barrel_next_index = 0
	if wid == "flakvierling_38" and not _flak_muzzles.is_empty():
		muzzle_point.global_position = _flak_muzzles[0].global_position
	_dual_autocannon_external = bool(entry.get("dual_autocannon_external", false))
	_dual_left_recoil = 0.0
	_dual_right_recoil = 0.0
	_dual_external_recoil = 0.0
	_cannon_camera_kick = 0.0


func warmup_weapons() -> void:
	if _weapons_warmed_up or not is_instance_valid(weapon_mount) or not is_instance_valid(muzzle_point):
		return
	_weapons_warmed_up = true
	var saved_mount_pos := weapon_mount.position
	var saved_muzzle_pos := muzzle_point.position
	var active_id := str(weapons[current_index].get("id", "")) if not weapons.is_empty() else ""
	for weapon in weapons:
		var wid := str(weapon.get("id", ""))
		var entry := _get_or_build_weapon_viewmodel(weapon)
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
	return (
		controls_enabled
		and _dual_aa_ads_blend > 0.65
		and not weapons.is_empty()
		and str(weapons[current_index]["id"]) in ["dual_autocannon", "flakvierling_38"]
	)


func is_missile_clu_active() -> bool:
	return (
		controls_enabled
		and _missile_clu_toggled
		and not weapons.is_empty()
		and str(weapons[current_index]["id"]) == "missile"
	)

func is_mortar_active() -> bool:
	return not weapons.is_empty() and str(weapons[current_index]["id"]) == "mortar"

func get_mortar_range() -> float:
	return _mortar_range

func _update_mortar_targeting(delta: float) -> void:
	if not is_mortar_active() or not is_instance_valid(_mortar_targeting):
		if is_instance_valid(_mortar_targeting):
			_mortar_targeting.call("set_targeting_enabled", false)
		return
	if not controls_enabled or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		_mortar_targeting.call("set_targeting_enabled", false)
		return

	_mortar_targeting.call("set_targeting_enabled", true)
	var range_t := inverse_lerp(16.0, 108.0, _mortar_range)
	if is_instance_valid(_mortar_pivot):
		var desired_elevation := lerpf(-24.0, -42.0, range_t)
		_mortar_pivot.rotation_degrees.x = lerpf(_mortar_pivot.rotation_degrees.x, desired_elevation, clampf(delta * 5.0, 0.0, 1.0))

	if not is_instance_valid(_terrain_system):
		_terrain_system = world_root.find_child("TerrainSystem", true, false) if is_instance_valid(world_root) else null
	var flat_fwd := Vector3(-sin(yaw_rad), 0.0, -cos(yaw_rad)).normalized()
	var tx := bunker_origin_xz.x + flat_fwd.x * _mortar_range
	var tz := bunker_origin_xz.y + flat_fwd.z * _mortar_range
	var ty := 0.0
	var ground_normal := Vector3.UP
	if is_instance_valid(_terrain_system):
		if _terrain_system.has_method("get_terrain_height"):
			ty = float(_terrain_system.call("get_terrain_height", tx, tz))
		if _terrain_system.has_method("get_terrain_normal"):
			var sampled_normal: Vector3 = _terrain_system.call("get_terrain_normal", tx, tz)
			ground_normal = sampled_normal
	_mortar_target_pos = Vector3(tx, ty, tz)

	if is_instance_valid(_mortar_muzzle_marker):
		muzzle_point.global_position = _mortar_muzzle_marker.global_position
	_mortar_targeting.call(
		"update_targeting",
		muzzle_point.global_position,
		_mortar_target_pos,
		ground_normal,
		float(weapons[current_index]["splash_radius"]),
		false,
		delta
	)

func get_aim_distance() -> float:
	if is_mortar_active():
		return _mortar_range
	var origin := camera.global_position
	var target := origin + (-camera.global_transform.basis.z) * 500.0
	var query := PhysicsRayQueryParameters3D.create(origin, target, 3)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	return origin.distance_to(hit.position) if not hit.is_empty() else 500.0
