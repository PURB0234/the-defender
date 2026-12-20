extends Node3D

# ==============================================================================
# 8.8 CM FLAK 36 — MAIN STATION CONTROLLER (MODULAR ARCHITECTURE)
# Entry point utama untuk Flak 88 (kompatibel 100% dengan main.gd & HUD).
# Sub-sistem terpisah di res://scripts/weapons/flak_88/:
#   - config/flak88_config.gd, flak88_ammo_data.gd
#   - audio/flak88_audio_controller.gd
#   - combat/flak88_ballistics.gd, flak88_station_rig.gd
#   - ui/flak88_optics_and_hud.gd, flak88_bonus_overlay.gd, flak88_reticle_overlay.gd, flak88_scope_overlay.gd
#   - vfx/flak88_vfx_resources.gd, flak88_vfx_controller.gd
# ==============================================================================

const ProjectileScript = preload("res://scripts/projectile.gd")
const Flak88Config = preload("res://scripts/weapons/flak_88/config/flak88_config.gd")
const Flak88AudioController = preload("res://scripts/weapons/flak_88/audio/flak88_audio_controller.gd")
const Flak88Ballistics = preload("res://scripts/weapons/flak_88/combat/flak88_ballistics.gd")
const Flak88StationRig = preload("res://scripts/weapons/flak_88/combat/flak88_station_rig.gd")
const Flak88OpticsAndHud = preload("res://scripts/weapons/flak_88/ui/flak88_optics_and_hud.gd")
const Flak88VfxResources = preload("res://scripts/weapons/flak_88/vfx/flak88_vfx_resources.gd")
const Flak88VfxController = preload("res://scripts/weapons/flak_88/vfx/flak88_vfx_controller.gd")

@export var scope_eye_offset: Vector3 = Vector3(0.0, 0.0, -0.55)
@export var hip_pov_offset: Vector3 = Vector3(1.15, 0.42, -1.10)

var player: Node3D
var world_root: Node3D
var sfx: Node
var shell_pool: Node
var camera: Camera3D
var hip_camera: Camera3D
var sight_anchor: Node3D
var turret_pivot: Node3D
var elevation_pivot: Node3D
var recoil_pivot: Node3D
var muzzle_marker: Node3D

var _turret_base_rotation: Vector3 = Vector3.ZERO
var _elevation_base_rotation: Vector3 = Vector3.ZERO
var _recoil_base_position: Vector3 = Vector3.ZERO
var _yaw_target: float = 0.0
var _pitch_target: float = 0.0
var _yaw_current: float = 0.0
var _pitch_current: float = 0.0
var _fire_cooldown: float = 0.0
var _fire_requires_release: bool = false
var _ammo: int = 0
var _recoil_amount: float = 0.0
var _recoil_tween: Tween = null
var _shot_sequence: int = 0
var _active: bool = false
var _ready_for_use: bool = false

var _vfx_controller: Flak88VfxController = null
var _audio_controller: Flak88AudioController = null
var _optics_hud: Flak88OpticsAndHud = Flak88OpticsAndHud.new()

var _hit_feedback_text: String = ""
var _hit_feedback_color: Color = Color.WHITE
var _hit_feedback_timer: float = 0.0
var _range_probe_timer: float = 0.0
var _aim_range_m: float = 0.0

static func prewarm_fx_resources() -> void:
	Flak88VfxResources.ensure_ready()

func configure(player_ref: Node3D, world_ref: Node3D, sfx_ref: Node, shell_pool_ref: Node = null) -> void:
	player = player_ref
	world_root = world_ref
	sfx = sfx_ref
	shell_pool = shell_pool_ref

func _ready() -> void:
	if is_instance_valid(player):
		_optics_hud.capture_player_camera_mask(player)
		player.set("flak88_ammo_menu_open", false)
		if player.has_method("set_flak88_active_ammo"):
			player.call("set_flak88_active_ammo", Flak88Config.BACKING_AMMO_KEY)

	Flak88VfxResources.ensure_ready()

	var rig: Dictionary = Flak88StationRig.resolve_model_nodes(get_parent() as Node3D)
	turret_pivot = rig["turret_pivot"] as Node3D
	elevation_pivot = rig["elevation_pivot"] as Node3D
	recoil_pivot = rig["recoil_pivot"] as Node3D
	muzzle_marker = rig["muzzle_marker"] as Node3D
	sight_anchor = rig["sight_anchor"] as Node3D
	_turret_base_rotation = rig["turret_base_rotation"] as Vector3
	_elevation_base_rotation = rig["elevation_base_rotation"] as Vector3
	_recoil_base_position = rig["recoil_base_position"] as Vector3

	_optics_hud.build_cameras_and_overlays(self, turret_pivot, elevation_pivot, sight_anchor, scope_eye_offset, hip_pov_offset)
	camera = _optics_hud.camera
	hip_camera = _optics_hud.hip_camera

	_vfx_controller = Flak88VfxController.new()
	_vfx_controller.name = "Flak88VfxController"
	add_child(_vfx_controller)
	_vfx_controller.setup(world_root, muzzle_marker, recoil_pivot)

	_audio_controller = Flak88AudioController.new()
	_audio_controller.name = "Flak88AudioController"
	add_child(_audio_controller)
	_audio_controller.setup(sfx)

	_ready_for_use = is_instance_valid(turret_pivot) and is_instance_valid(elevation_pivot) and is_instance_valid(muzzle_marker) and is_instance_valid(player) and is_instance_valid(player.get("camera"))
	if is_instance_valid(player) and player.has_signal("weapon_changed"):
		var weapon_callback := Callable(self, "_on_player_weapon_changed")
		if not player.is_connected("weapon_changed", weapon_callback):
			player.connect("weapon_changed", weapon_callback)
	if not _ready_for_use:
		push_warning("[Flak88] Station setup incomplete; check imported pivot, sight camera and muzzle node names.")
	elif player.has_method("get_current_weapon_id") and str(player.call("get_current_weapon_id")) == "flak88_station":
		activate()
	set_process_input(true)
	set_process_unhandled_input(true)
	set_process(true)
	set_physics_process(true)

func _exit_tree() -> void:
	if is_instance_valid(_vfx_controller):
		_vfx_controller.destroy()

func _on_player_weapon_changed(weapon: Dictionary, _index: int) -> void:
	if str(weapon.get("id", "")) == "flak88_station":
		activate()
	elif _active:
		deactivate()

func _input(event: InputEvent) -> void:
	if not _ready_for_use or not _active:
		return
	if is_instance_valid(player) and player.get("controls_enabled") != true:
		return
	if _optics_hud.scoped and event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_optics_hud.step_zoom(1.0)
			get_viewport().set_input_as_handled()
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_optics_hud.step_zoom(-1.0)
			get_viewport().set_input_as_handled()

func _unhandled_input(event: InputEvent) -> void:
	if not _ready_for_use or not _active:
		return
	if is_instance_valid(player) and player.get("controls_enabled") != true:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		_fire_requires_release = false
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var motion: InputEventMouseMotion = event as InputEventMouseMotion
		var sens: float = Flak88Config.AIM_SENSITIVITY * (clampf(2.8 / maxf(_optics_hud.scope_zoom_current, 1.0), 0.15, 1.0) if _optics_hud.scoped else 1.0)
		_yaw_target = wrapf(_yaw_target - motion.relative.x * sens, -PI, PI)
		_pitch_target = clampf(_pitch_target - motion.relative.y * sens, deg_to_rad(Flak88Config.PITCH_MIN_DEG), deg_to_rad(Flak88Config.PITCH_MAX_DEG))
		_optics_hud.add_aim_reticle_motion(motion.relative)
	elif event is InputEventMouseButton and event.pressed:
		match event.button_index:
			MOUSE_BUTTON_LEFT:
				get_viewport().set_input_as_handled()
			MOUSE_BUTTON_RIGHT:
				_optics_hud.set_scoped(not _optics_hud.scoped, _active, player)
				get_viewport().set_input_as_handled()

func _update_rangefinder(dt: float) -> void:
	_range_probe_timer -= dt
	if _range_probe_timer > 0.0:
		return
	_range_probe_timer = 0.08
	_aim_range_m = Flak88StationRig.query_rangefinder_m(get_world_3d(), muzzle_marker)

func _push_hit_feedback(msg: String, col: Color, duration: float = 2.4) -> void:
	_hit_feedback_text = msg
	_hit_feedback_color = col
	_hit_feedback_timer = duration

func _process(delta: float) -> void:
	var dt: float = minf(delta, 0.05)
	if is_instance_valid(_vfx_controller):
		_vfx_controller.update(dt)
	if not _active:
		return
	if is_instance_valid(player):
		player.set("flak88_scoped", _optics_hud.scoped)
		player.set("flak88_ammo_menu_open", false)
	_optics_hud.set_hud_crosshair_hidden(get_tree(), true)
	_fire_cooldown = maxf(0.0, _fire_cooldown - dt)
	if _hit_feedback_timer > 0.0:
		_hit_feedback_timer = maxf(0.0, _hit_feedback_timer - dt)

	_ammo = _get_ammo_count()
	_update_rangefinder(dt)

	var recoil_step: Dictionary = _optics_hud.step_recoil_and_zoom(dt)
	var flash_ratio: float = float(recoil_step["flash_ratio"])
	var shake_angles: Vector3 = recoil_step["shake_angles"] as Vector3
	var recoil_offset: Vector3 = recoil_step["recoil_offset"] as Vector3

	var yaw_speed: float = Flak88Config.TURRET_YAW_SPEED_ADS if _optics_hud.scoped else Flak88Config.TURRET_YAW_SPEED_HIP
	var pitch_speed: float = Flak88Config.ELEVATION_PITCH_SPEED_ADS if _optics_hud.scoped else Flak88Config.ELEVATION_PITCH_SPEED_HIP
	var yaw_diff: float = wrapf(_yaw_target - _yaw_current, -PI, PI)
	var pitch_diff: float = _pitch_target - _pitch_current
	_yaw_current += clampf(yaw_diff * (1.0 - exp(-5.2 * dt)), -yaw_speed * dt, yaw_speed * dt)
	_pitch_current += clampf(pitch_diff * (1.0 - exp(-4.4 * dt)), -pitch_speed * dt, pitch_speed * dt)

	if is_instance_valid(turret_pivot):
		turret_pivot.rotation = _turret_base_rotation + Vector3(0.0, _yaw_current, 0.0)
	if is_instance_valid(elevation_pivot):
		elevation_pivot.rotation = _elevation_base_rotation + Vector3(_pitch_current, 0.0, 0.0)

	var vp_size: Vector2 = get_viewport().get_visible_rect().size
	var controls_ok: bool = (not is_instance_valid(player)) or (player.get("controls_enabled") == true)
	_optics_hud.apply_camera_transforms(vp_size, turret_pivot, elevation_pivot, _pitch_current, shake_angles)
	_optics_hud.update_overlays({
		"active": _active,
		"controls_ok": controls_ok,
		"vp_size": vp_size,
		"player": player,
		"turret_pivot": turret_pivot,
		"muzzle_marker": muzzle_marker,
		"yaw_target": _yaw_target,
		"yaw_current": _yaw_current,
		"pitch_target": _pitch_target,
		"pitch_current": _pitch_current,
		"ammo": _ammo,
		"flash_ratio": flash_ratio,
		"fire_cooldown": _fire_cooldown,
		"feedback_text": _hit_feedback_text if _hit_feedback_timer > 0.0 else "",
		"feedback_color": _hit_feedback_color,
		"range_m": _aim_range_m,
	})

	Flak88StationRig.sync_player_pose(player, turret_pivot, elevation_pivot, _optics_hud.scoped, recoil_offset, shake_angles)

func _physics_process(_delta: float) -> void:
	if not _active:
		return
	if is_instance_valid(player) and player.get("controls_enabled") != true:
		return
	if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and _fire_cooldown <= 0.0 and not _fire_requires_release:
		_fire_shell()

func _reset_recoil_state() -> void:
	_optics_hud.reset_recoil()
	if is_instance_valid(_vfx_controller):
		_vfx_controller.reset_burst_fx()

func activate() -> void:
	if not _ready_for_use or _active:
		return
	_fire_requires_release = false
	_active = true
	if is_instance_valid(player):
		player.set("flak88_scoped", false)
		player.set("flak88_ammo_menu_open", false)
	_yaw_target = 0.0
	_pitch_target = 0.0
	_yaw_current = 0.0
	_pitch_current = 0.0
	_optics_hud.on_activate(get_tree(), player)
	if is_instance_valid(_vfx_controller):
		_vfx_controller.reset_burst_fx()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func deactivate() -> void:
	if not _active:
		return
	_active = false
	if is_instance_valid(player):
		player.set("flak88_scoped", false)
		player.set("flak88_ammo_menu_open", false)
	_optics_hud.on_deactivate(get_tree(), player)
	if is_instance_valid(_vfx_controller):
		_vfx_controller.reset_burst_fx()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _fire_shell() -> void:
	if not _active or _fire_cooldown > 0.0:
		return
	_ammo = _get_ammo_count()
	if _ammo <= 0:
		_fire_requires_release = true
		_push_hit_feedback("155mm BONUS HABIS! BELI DI TOKO [TAB]", Color(1.0, 0.36, 0.28), 2.0)
		return
	if not is_instance_valid(muzzle_marker) or not is_instance_valid(world_root):
		return
	var direction: Vector3 = -muzzle_marker.global_transform.basis.z.normalized()
	if direction.length_squared() < 0.5:
		return
	if not _consume_ammo():
		_ammo = _get_ammo_count()
		_fire_requires_release = true
		return
	_ammo = _get_ammo_count()
	if _ammo <= 0:
		_fire_requires_release = true
	_fire_cooldown = Flak88Config.FIRE_INTERVAL

	var projectile: Node3D = ProjectileScript.acquire(world_root, false, false, false, true)
	if not is_instance_valid(projectile):
		if is_instance_valid(player) and player.has_method("add_flak88_ammo"):
			player.call("add_flak88_ammo", Flak88Config.BACKING_AMMO_KEY, 1)
		_ammo = _get_ammo_count()
		_fire_cooldown = 0.0
		return
	_shot_sequence += 1
	var shot_token: String = "%d:%d" % [get_instance_id(), _shot_sequence]
	var shot_callback := Callable(self, "_on_projectile_exploded").bind(shot_token)
	if projectile.has_signal("exploded"):
		projectile.connect("exploded", shot_callback, CONNECT_ONE_SHOT)
	projectile.call(
		"setup",
		muzzle_marker.global_position,
		direction,
		Flak88Config.BONUS_SHELL_SPEED,
		Flak88Config.BONUS_SOFT_DAMAGE,
		Flak88Config.BONUS_SPLASH_RADIUS,
		1.0,
		Flak88Config.BONUS_SHELL_GRAVITY,
		null,
		Flak88Config.BONUS_TRACER_COLOR,
		false,
		0.0,
		false,
		false,
		false,
		false,
		true
	)
	if projectile.has_method("configure_flak88_shell"):
		projectile.call("configure_flak88_shell", "BONUS_155", muzzle_marker.global_position)
	_play_recoil()
	Flak88StationRig.eject_brass_casing(self, shell_pool, recoil_pivot, elevation_pivot, direction)
	if is_instance_valid(_vfx_controller):
		_vfx_controller.trigger_fire_burst(direction)
		_vfx_controller.trigger_smoke_burst(direction)
	if is_instance_valid(_audio_controller):
		_audio_controller.play_fire()

func _play_recoil() -> void:
	if is_instance_valid(recoil_pivot):
		if _recoil_tween != null and _recoil_tween.is_running():
			_recoil_tween.kill()
		var start_amount: float = _recoil_amount
		_recoil_tween = create_tween()
		_recoil_tween.tween_method(Callable(self, "_set_recoil_amount"), start_amount, 0.34, 0.075).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_recoil_tween.tween_interval(0.045)
		_recoil_tween.tween_method(Callable(self, "_set_recoil_amount"), 0.34, 0.0, 0.42).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_optics_hud.trigger_recoil_impulse()

func _set_recoil_amount(value: float) -> void:
	_recoil_amount = value
	if is_instance_valid(recoil_pivot):
		recoil_pivot.position = _recoil_base_position + Vector3(0.0, 0.0, _recoil_amount)

func _get_ammo_count() -> int:
	if is_instance_valid(player) and player.has_method("get_flak88_ammo_count"):
		return int(player.call("get_flak88_ammo_count", Flak88Config.BACKING_AMMO_KEY))
	return 0

func _consume_ammo() -> bool:
	if is_instance_valid(player) and player.has_method("consume_flak88_ammo"):
		return player.call("consume_flak88_ammo", Flak88Config.BACKING_AMMO_KEY, 1) == true
	return false

func _on_projectile_exploded(impact_pos: Vector3, radius: float, damage: float, armor_pen: float, _airburst: bool, direct_target: Node, _proximity: bool, shot_token: String) -> void:
	Flak88Ballistics.resolve_projectile_explosion(
		get_tree(),
		player,
		world_root,
		sfx,
		impact_pos,
		radius,
		damage,
		armor_pen,
		direct_target,
		shot_token,
		Callable(self, "_push_hit_feedback")
	)
