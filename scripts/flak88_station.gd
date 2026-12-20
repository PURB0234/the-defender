extends Node3D

# ==============================================================================
# 8.8 CM FLAK 36 — MAIN STATION CONTROLLER (MODULAR ARCHITECTURE)
# Entry point utama untuk Flak 88 (tetap kompatibel 100% dengan main.gd & HUD).
# Sub-sistem terpisah di res://scripts/weapons/flak_88/:
#   - config/flak88_config.gd
#   - audio/flak88_audio_controller.gd
#   - combat/flak88_ballistics.gd
#   - ui/flak88_bonus_overlay.gd, flak88_reticle_overlay.gd, flak88_scope_overlay.gd
#   - vfx/flak88_vfx_resources.gd, flak88_vfx_controller.gd
# ==============================================================================

const ProjectileScript = preload("res://scripts/projectile.gd")
const Flak88Config = preload("res://scripts/weapons/flak_88/config/flak88_config.gd")
const Flak88AudioController = preload("res://scripts/weapons/flak_88/audio/flak88_audio_controller.gd")
const Flak88Ballistics = preload("res://scripts/weapons/flak_88/combat/flak88_ballistics.gd")
const Flak88BonusOverlayScript = preload("res://scripts/weapons/flak_88/ui/flak88_bonus_overlay.gd")
const Flak88ReticleOverlay = preload("res://scripts/weapons/flak_88/ui/flak88_reticle_overlay.gd")
const Flak88ScopeOverlay = preload("res://scripts/weapons/flak_88/ui/flak88_scope_overlay.gd")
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

var _turret_base_rotation := Vector3.ZERO
var _elevation_base_rotation := Vector3.ZERO
var _recoil_base_position := Vector3.ZERO
var _yaw_target := 0.0
var _pitch_target := 0.0
var _yaw_current := 0.0
var _pitch_current := 0.0
var _reticle_offset := Vector2.ZERO
var _fire_cooldown := 0.0
var _fire_requires_release := false
var _ammo := 0
var _recoil_amount := 0.0
var _recoil_tween: Tween
var _shot_sequence: int = 0
var _active := false
var _scoped := false
var _ready_for_use := false
var _scope_zoom_target: float = Flak88Config.SCOPE_ZOOM_DEFAULT
var _scope_zoom_current: float = Flak88Config.SCOPE_ZOOM_DEFAULT

var _scope_layer: CanvasLayer
var _scope_overlay: Flak88ScopeOverlay
var _hip_reticle_layer: CanvasLayer
var _hip_reticle_overlay: Flak88ReticleOverlay
var _hud_info_layer: CanvasLayer
var _hud_info_overlay: Flak88BonusOverlayScript
var _scope_mask_material: ShaderMaterial

var _player_camera_original_cull_mask: int = 1
var _hud_crosshair_prev_visible: bool = true
var _hud_crosshair_cached: CanvasItem = null
var _scope_camera_base_position: Vector3 = Vector3.ZERO
var _scope_camera_base_rotation: Vector3 = Vector3.ZERO
var _hip_camera_base_position: Vector3 = Vector3.ZERO
var _hip_camera_base_rotation: Vector3 = Vector3.ZERO
var _scope_recoil_offset: Vector3 = Vector3.ZERO
var _scope_recoil_velocity: Vector3 = Vector3.ZERO
var _scope_fov_offset: float = 0.0
var _scope_eye_punch: float = 0.0
var _scope_shake_time: float = 0.0
var _last_horiz_sign: float = 1.0

var _vfx_controller: Flak88VfxController = null
var _audio_controller: Flak88AudioController = null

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

func _zoom_to_fov(zoom_level: float) -> float:
	var safe_zoom := clampf(zoom_level, Flak88Config.SCOPE_ZOOM_MIN, Flak88Config.SCOPE_ZOOM_MAX)
	var half_hip_tan := tan(deg_to_rad(Flak88Config.HIP_FOV_BASE * 0.5))
	return rad_to_deg(2.0 * atan(half_hip_tan / safe_zoom))

func _set_hud_crosshair_hidden(hidden: bool) -> void:
	if hidden:
		if _hud_crosshair_cached == null:
			var main_node: Node = get_tree().current_scene
			if is_instance_valid(main_node):
				var hud_node: Node = main_node.get("hud") as Node
				if is_instance_valid(hud_node):
					var crosshair := hud_node.get("crosshair_root") as CanvasItem
					if is_instance_valid(crosshair):
						_hud_crosshair_cached = crosshair
						_hud_crosshair_prev_visible = crosshair.visible
		if is_instance_valid(_hud_crosshair_cached):
			_hud_crosshair_cached.visible = false
	else:
		if is_instance_valid(_hud_crosshair_cached):
			_hud_crosshair_cached.visible = _hud_crosshair_prev_visible
			_hud_crosshair_cached = null

func _ready() -> void:
	if is_instance_valid(player):
		var initial_player_camera := player.get("camera") as Camera3D
		if is_instance_valid(initial_player_camera):
			_player_camera_original_cull_mask = initial_player_camera.cull_mask
		player.set("flak88_ammo_menu_open", false)
		if player.has_method("set_flak88_active_ammo"):
			player.call("set_flak88_active_ammo", Flak88Config.BACKING_AMMO_KEY)
	Flak88VfxResources.ensure_ready()
	_resolve_model_nodes()
	_build_camera_and_scope()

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

func _resolve_model_nodes() -> void:
	var emplacement := get_parent() as Node3D
	if not is_instance_valid(emplacement):
		return
	var model_root := emplacement.find_child("Flak88ModelRoot", true, false) as Node3D
	if not is_instance_valid(model_root):
		return
	turret_pivot = model_root.find_child("Turret_Pivot", true, false) as Node3D
	elevation_pivot = model_root.find_child("Gun_Elevation_Pivot", true, false) as Node3D
	recoil_pivot = model_root.find_child("Barrel_Recoil_Pivot", true, false) as Node3D
	muzzle_marker = model_root.find_child("Muzzle_88mm", true, false) as Node3D
	sight_anchor = model_root.find_child("Aim_Sight_Camera", true, false) as Node3D
	if is_instance_valid(sight_anchor):
		if is_instance_valid(elevation_pivot) and not elevation_pivot.is_ancestor_of(sight_anchor):
			sight_anchor.reparent(elevation_pivot, true)
		camera = sight_anchor as Camera3D
		if not is_instance_valid(camera):
			camera = Camera3D.new()
			camera.name = "Flak88OpticalCamera"
			sight_anchor.add_child(camera)
		camera.position += scope_eye_offset
		camera.current = false
		camera.fov = _zoom_to_fov(Flak88Config.SCOPE_ZOOM_DEFAULT)
		camera.near = 0.12
		camera.far = 900.0
		camera.cull_mask = 1
		_scope_camera_base_position = camera.position
		_scope_camera_base_rotation = camera.rotation

	var hip_parent: Node3D = elevation_pivot if is_instance_valid(elevation_pivot) else turret_pivot
	if is_instance_valid(hip_parent):
		hip_camera = Camera3D.new()
		hip_camera.name = "Flak88RightSidePOVCamera"
		hip_camera.position = hip_pov_offset
		hip_camera.rotation = Vector3.ZERO
		hip_camera.fov = Flak88Config.HIP_FOV_BASE
		hip_camera.near = 0.12
		hip_camera.far = 900.0
		hip_camera.cull_mask = _player_camera_original_cull_mask | 2
		hip_camera.current = false
		hip_parent.add_child(hip_camera)
		_hip_camera_base_position = hip_camera.position
		_hip_camera_base_rotation = hip_camera.rotation

	for mesh_node in model_root.find_children("*", "MeshInstance3D", true, false):
		(mesh_node as MeshInstance3D).layers = 2
	if is_instance_valid(turret_pivot):
		_turret_base_rotation = turret_pivot.rotation
	if is_instance_valid(elevation_pivot):
		_elevation_base_rotation = elevation_pivot.rotation
	if is_instance_valid(recoil_pivot):
		_recoil_base_position = recoil_pivot.position

func _build_camera_and_scope() -> void:
	if not is_instance_valid(camera) and is_instance_valid(turret_pivot):
		camera = Camera3D.new()
		camera.name = "Flak88OpticalCameraFallback"
		camera.position = Vector3(0.0, 2.1, -2.2)
		camera.rotation = Vector3(0.0, PI, 0.0)
		camera.fov = _zoom_to_fov(Flak88Config.SCOPE_ZOOM_DEFAULT)
		camera.near = 0.08
		camera.far = 900.0
		camera.cull_mask = 1
		turret_pivot.add_child(camera)
		_scope_camera_base_position = camera.position
		_scope_camera_base_rotation = camera.rotation
	if is_instance_valid(camera):
		camera.current = false

	_hip_reticle_layer = CanvasLayer.new()
	_hip_reticle_layer.name = "Flak88WarThunderReticle"
	_hip_reticle_layer.layer = 35
	add_child(_hip_reticle_layer)
	_hip_reticle_overlay = Flak88ReticleOverlay.new()
	_hip_reticle_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hip_reticle_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hip_reticle_layer.add_child(_hip_reticle_overlay)
	_hip_reticle_layer.visible = false

	_scope_layer = CanvasLayer.new()
	_scope_layer.name = "Flak88OpticalScope"
	_scope_layer.layer = 40
	add_child(_scope_layer)

	var viewport_size: Vector2 = get_viewport().get_visible_rect().size
	var mask_data: Dictionary = Flak88ScopeOverlay.create_scope_mask(viewport_size)
	var mask: ColorRect = mask_data["rect"] as ColorRect
	_scope_mask_material = mask_data["material"] as ShaderMaterial
	_scope_layer.add_child(mask)

	_scope_overlay = Flak88ScopeOverlay.new()
	_scope_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_scope_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_scope_layer.add_child(_scope_overlay)
	_scope_layer.visible = false

	_hud_info_layer = CanvasLayer.new()
	_hud_info_layer.name = "Flak88BonusHUD"
	_hud_info_layer.layer = 45
	add_child(_hud_info_layer)
	_hud_info_overlay = Flak88BonusOverlayScript.new()
	_hud_info_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hud_info_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_info_overlay.bonus_icon = Flak88BonusOverlayScript.get_bonus_icon()
	_hud_info_layer.add_child(_hud_info_overlay)
	_hud_info_layer.visible = false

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
	if _scoped and event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_scope_zoom_target = clampf(_scope_zoom_target + Flak88Config.SCOPE_ZOOM_STEP, Flak88Config.SCOPE_ZOOM_MIN, Flak88Config.SCOPE_ZOOM_MAX)
			get_viewport().set_input_as_handled()
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_scope_zoom_target = clampf(_scope_zoom_target - Flak88Config.SCOPE_ZOOM_STEP, Flak88Config.SCOPE_ZOOM_MIN, Flak88Config.SCOPE_ZOOM_MAX)
			get_viewport().set_input_as_handled()

func _unhandled_input(event: InputEvent) -> void:
	if not _ready_for_use or not _active:
		return
	if is_instance_valid(player) and player.get("controls_enabled") != true:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		_fire_requires_release = false
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var motion := event as InputEventMouseMotion
		var sens := Flak88Config.AIM_SENSITIVITY * (clampf(2.8 / maxf(_scope_zoom_current, 1.0), 0.15, 1.0) if _scoped else 1.0)
		_yaw_target = wrapf(_yaw_target - motion.relative.x * sens, -PI, PI)
		_pitch_target = clampf(_pitch_target - motion.relative.y * sens, deg_to_rad(Flak88Config.PITCH_MIN_DEG), deg_to_rad(Flak88Config.PITCH_MAX_DEG))
		_reticle_offset += Vector2(motion.relative.x * 0.18, motion.relative.y * 0.18)
		_reticle_offset.x = clampf(_reticle_offset.x, -44.0, 44.0)
		_reticle_offset.y = clampf(_reticle_offset.y, -44.0, 44.0)
	elif event is InputEventMouseButton and event.pressed:
		match event.button_index:
			MOUSE_BUTTON_LEFT:
				get_viewport().set_input_as_handled()
			MOUSE_BUTTON_RIGHT:
				_set_scoped(not _scoped)
				get_viewport().set_input_as_handled()

func _get_active_camera() -> Camera3D:
	if _scoped and is_instance_valid(camera):
		return camera
	if is_instance_valid(hip_camera):
		return hip_camera
	return player.get("camera") as Camera3D if is_instance_valid(player) else null

func _update_rangefinder(dt: float) -> void:
	_range_probe_timer -= dt
	if _range_probe_timer > 0.0:
		return
	_range_probe_timer = 0.08
	if not is_instance_valid(muzzle_marker):
		return
	var origin := muzzle_marker.global_position
	var fwd := (-muzzle_marker.global_transform.basis.z).normalized()
	var ray_to := origin + fwd * 500.0
	var space_state := get_world_3d().direct_space_state
	if space_state != null:
		var q := PhysicsRayQueryParameters3D.create(origin, ray_to, 3)
		var res := space_state.intersect_ray(q)
		_aim_range_m = origin.distance_to(res["position"] as Vector3) if not res.is_empty() else 0.0

func _push_hit_feedback(msg: String, col: Color, duration: float = 2.4) -> void:
	_hit_feedback_text = msg
	_hit_feedback_color = col
	_hit_feedback_timer = duration

func _update_dual_reticles(_dt: float, flash_ratio: float) -> void:
	var active_cam: Camera3D = _get_active_camera()
	var vp_size: Vector2 = get_viewport().get_visible_rect().size
	var screen_center: Vector2 = vp_size * 0.5
	var controls_ok: bool = (not is_instance_valid(player)) or (player.get("controls_enabled") == true)

	var yaw_err: float = absf(wrapf(_yaw_target - _yaw_current, -PI, PI))
	var pitch_err: float = absf(_pitch_target - _pitch_current)
	var is_aligned: bool = yaw_err <= deg_to_rad(0.95) and pitch_err <= deg_to_rad(0.95)

	var outer_screen: Vector2 = screen_center
	var inner_screen: Vector2 = screen_center
	var has_outer := false
	var has_inner := false

	if is_instance_valid(active_cam) and is_instance_valid(muzzle_marker):
		var gun_fwd: Vector3 = (-muzzle_marker.global_transform.basis.z).normalized()
		var gun_world: Vector3 = muzzle_marker.global_position + gun_fwd * 400.0
		if not active_cam.is_position_behind(gun_world):
			inner_screen = active_cam.unproject_position(gun_world)
			has_inner = true

		var yaw_delta: float = wrapf(_yaw_target - _yaw_current, -PI, PI)
		var pitch_delta: float = _pitch_target - _pitch_current
		var right_axis: Vector3 = gun_fwd.cross(Vector3.UP).normalized()
		if right_axis.length_squared() <= 0.001:
			right_axis = Vector3.RIGHT
		var aim_world: Vector3 = muzzle_marker.global_position + (
			gun_fwd.rotated(Vector3.UP, yaw_delta).rotated(right_axis, pitch_delta).normalized()
		) * 400.0
		if not active_cam.is_position_behind(aim_world):
			outer_screen = active_cam.unproject_position(aim_world)
			has_outer = true

	if is_instance_valid(_hip_reticle_layer):
		_hip_reticle_layer.visible = _active and controls_ok and not _scoped
	if is_instance_valid(_hip_reticle_overlay):
		_hip_reticle_overlay.outer_pos = outer_screen
		_hip_reticle_overlay.inner_pos = inner_screen
		_hip_reticle_overlay.has_outer = has_outer
		_hip_reticle_overlay.has_inner = has_inner
		_hip_reticle_overlay.aligned = is_aligned
		_hip_reticle_overlay.ammo_count = _ammo
		_hip_reticle_overlay.queue_redraw()

	if is_instance_valid(_scope_layer):
		_scope_layer.visible = _active and controls_ok and _scoped
	if is_instance_valid(_scope_overlay):
		_scope_overlay.reticle_offset = _reticle_offset
		var gun_delta: Vector2 = (inner_screen - outer_screen) if (has_outer and has_inner) else Vector2.ZERO
		gun_delta.x = clampf(gun_delta.x, -vp_size.x * 0.35, vp_size.x * 0.35)
		gun_delta.y = clampf(gun_delta.y, -vp_size.y * 0.35, vp_size.y * 0.35)
		_scope_overlay.gun_reticle_offset = _reticle_offset + gun_delta
		_scope_overlay.gun_aligned = is_aligned
		_scope_overlay.ammo_count = _ammo
		_scope_overlay.zoom_level = _scope_zoom_current
		_scope_overlay.blast_flash = flash_ratio
		if is_instance_valid(turret_pivot):
			_scope_overlay.heading_deg = fposmod(-rad_to_deg(turret_pivot.global_rotation.y), 360.0)
		_scope_overlay.queue_redraw()

	if is_instance_valid(_hud_info_layer):
		_hud_info_layer.visible = _active and controls_ok
	if is_instance_valid(_hud_info_overlay) and _active and controls_ok:
		_hud_info_overlay.ammo_count = _ammo
		_hud_info_overlay.fire_cooldown = _fire_cooldown
		_hud_info_overlay.fire_interval = Flak88Config.FIRE_INTERVAL
		_hud_info_overlay.feedback_text = _hit_feedback_text if _hit_feedback_timer > 0.0 else ""
		_hud_info_overlay.feedback_color = _hit_feedback_color
		_hud_info_overlay.range_m = _aim_range_m
		_hud_info_overlay.queue_redraw()

func _process(delta: float) -> void:
	var dt := minf(delta, 0.05)
	if is_instance_valid(_vfx_controller):
		_vfx_controller.update(dt)
	if not _active:
		return
	if is_instance_valid(player):
		player.set("flak88_scoped", _scoped)
		player.set("flak88_ammo_menu_open", false)
	_set_hud_crosshair_hidden(true)
	_fire_cooldown = maxf(0.0, _fire_cooldown - dt)
	if _hit_feedback_timer > 0.0:
		_hit_feedback_timer = maxf(0.0, _hit_feedback_timer - dt)

	_ammo = _get_ammo_count()
	_reticle_offset = _reticle_offset.lerp(Vector2.ZERO, 1.0 - exp(-7.2 * dt))
	_scope_zoom_current = lerpf(_scope_zoom_current, _scope_zoom_target, 1.0 - exp(-Flak88Config.SCOPE_ZOOM_LERP_SPEED * dt))
	_update_rangefinder(dt)

	var recoil_accel := -_scope_recoil_offset * Flak88Config.SCOPE_RECOIL_STIFFNESS - _scope_recoil_velocity * Flak88Config.SCOPE_RECOIL_DAMPING
	_scope_recoil_velocity += recoil_accel * dt
	_scope_recoil_offset += _scope_recoil_velocity * dt
	if _scope_recoil_offset.length_squared() < 0.000001 and _scope_recoil_velocity.length_squared() < 0.0001:
		_scope_recoil_offset = Vector3.ZERO
		_scope_recoil_velocity = Vector3.ZERO

	_scope_fov_offset = lerpf(_scope_fov_offset, 0.0, 1.0 - exp(-11.0 * dt))
	_scope_eye_punch = lerpf(_scope_eye_punch, 0.0, 1.0 - exp(-12.5 * dt))
	var shake_angles := Vector3.ZERO
	var flash_ratio := 0.0
	if _scope_shake_time > 0.0:
		_scope_shake_time = maxf(0.0, _scope_shake_time - dt)
		var norm := _scope_shake_time / Flak88Config.SCOPE_BLAST_SHAKE_DURATION
		flash_ratio = norm * norm
		var shake_amp := deg_to_rad(0.22) * norm
		shake_angles = Vector3(
			randf_range(-shake_amp, shake_amp),
			randf_range(-shake_amp * 1.15, shake_amp * 1.15),
			randf_range(-shake_amp * 0.85, shake_amp * 0.85)
		)

	var yaw_speed: float = Flak88Config.TURRET_YAW_SPEED_ADS if _scoped else Flak88Config.TURRET_YAW_SPEED_HIP
	var pitch_speed: float = Flak88Config.ELEVATION_PITCH_SPEED_ADS if _scoped else Flak88Config.ELEVATION_PITCH_SPEED_HIP
	var yaw_diff: float = wrapf(_yaw_target - _yaw_current, -PI, PI)
	var pitch_diff: float = _pitch_target - _pitch_current
	_yaw_current += clampf(yaw_diff * (1.0 - exp(-5.2 * dt)), -yaw_speed * dt, yaw_speed * dt)
	_pitch_current += clampf(pitch_diff * (1.0 - exp(-4.4 * dt)), -pitch_speed * dt, pitch_speed * dt)

	if is_instance_valid(turret_pivot):
		turret_pivot.rotation = _turret_base_rotation + Vector3(0.0, _yaw_current, 0.0)
	if is_instance_valid(elevation_pivot):
		elevation_pivot.rotation = _elevation_base_rotation + Vector3(_pitch_current, 0.0, 0.0)

	if _scoped and is_instance_valid(_scope_mask_material):
		var vp_size: Vector2 = get_viewport().get_visible_rect().size
		_scope_mask_material.set_shader_parameter("aspect_ratio", vp_size.x / maxf(vp_size.y, 1.0))

	_update_dual_reticles(dt, flash_ratio)

	if is_instance_valid(camera):
		var camera_pitch_base := _scope_camera_base_rotation.x
		if is_instance_valid(turret_pivot) and turret_pivot.is_ancestor_of(camera) and not elevation_pivot.is_ancestor_of(camera):
			camera_pitch_base += _pitch_current
		camera.rotation = Vector3(
			camera_pitch_base + _scope_recoil_offset.x + shake_angles.x,
			_scope_camera_base_rotation.y + _scope_recoil_offset.y + shake_angles.y,
			_scope_camera_base_rotation.z + _scope_recoil_offset.z + shake_angles.z
		)
		camera.position = _scope_camera_base_position + Vector3(0.0, 0.0, _scope_eye_punch)
		var base_scope_fov := _zoom_to_fov(_scope_zoom_current)
		var kick_scale := clampf(base_scope_fov / Flak88Config.SCOPE_FOV_BASE, 0.28, 1.65)
		camera.fov = clampf(base_scope_fov + _scope_fov_offset * kick_scale, 2.5, 70.0)

	if is_instance_valid(hip_camera):
		hip_camera.rotation = Vector3(
			_hip_camera_base_rotation.x + (_scope_recoil_offset.x + shake_angles.x) * 0.45,
			_hip_camera_base_rotation.y + (_scope_recoil_offset.y + shake_angles.y) * 0.45,
			_hip_camera_base_rotation.z + (_scope_recoil_offset.z + shake_angles.z) * 0.45
		)
		hip_camera.position = _hip_camera_base_position + Vector3(0.0, 0.0, _scope_eye_punch * 0.5)

	if is_instance_valid(player) and is_instance_valid(turret_pivot):
		var hip_kick_yaw := 0.0 if _scoped else (_scope_recoil_offset.y + shake_angles.y) * 0.45
		var hip_kick_pitch := 0.0 if _scoped else (_scope_recoil_offset.x + shake_angles.x) * 0.45
		var player_yaw := turret_pivot.global_rotation.y + hip_kick_yaw
		player.set("yaw_rad", player_yaw)
		player.set("_aim_target_yaw", player_yaw)
		var player_yaw_pivot := player.get("yaw_pivot") as Node3D
		if is_instance_valid(player_yaw_pivot):
			player_yaw_pivot.rotation.y = player_yaw
		if is_instance_valid(elevation_pivot):
			var player_pitch := elevation_pivot.global_rotation.x + hip_kick_pitch
			player.set("pitch_rad", player_pitch)
			player.set("_aim_target_pitch", player_pitch)
			var player_pitch_pivot := player.get("pitch_pivot") as Node3D
			if is_instance_valid(player_pitch_pivot):
				player_pitch_pivot.rotation.x = player_pitch

func _physics_process(_delta: float) -> void:
	if not _active:
		return
	if is_instance_valid(player) and player.get("controls_enabled") != true:
		return
	if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and _fire_cooldown <= 0.0 and not _fire_requires_release:
		_fire_shell()

func _reset_recoil_state() -> void:
	_scope_recoil_offset = Vector3.ZERO
	_scope_recoil_velocity = Vector3.ZERO
	_scope_fov_offset = 0.0
	_scope_eye_punch = 0.0
	_scope_shake_time = 0.0
	_reticle_offset = Vector2.ZERO
	if is_instance_valid(_vfx_controller):
		_vfx_controller.reset_burst_fx()
	if is_instance_valid(camera):
		camera.position = _scope_camera_base_position
		camera.rotation = _scope_camera_base_rotation
		camera.fov = _zoom_to_fov(_scope_zoom_current)
	if is_instance_valid(hip_camera):
		hip_camera.position = _hip_camera_base_position
		hip_camera.rotation = _hip_camera_base_rotation
		hip_camera.fov = Flak88Config.HIP_FOV_BASE

func activate() -> void:
	if not _ready_for_use or _active:
		return
	_fire_requires_release = false
	_active = true
	_scoped = false
	_scope_zoom_target = Flak88Config.SCOPE_ZOOM_DEFAULT
	_scope_zoom_current = Flak88Config.SCOPE_ZOOM_DEFAULT
	if is_instance_valid(player):
		player.set("flak88_scoped", false)
		player.set("flak88_ammo_menu_open", false)
	_yaw_target = 0.0
	_pitch_target = 0.0
	_yaw_current = 0.0
	_pitch_current = 0.0
	_reset_recoil_state()
	_set_hud_crosshair_hidden(true)
	if is_instance_valid(hip_camera):
		hip_camera.cull_mask = _player_camera_original_cull_mask | 2
		hip_camera.make_current()
	else:
		var player_camera := player.get("camera") as Camera3D
		if is_instance_valid(player_camera):
			player_camera.cull_mask = _player_camera_original_cull_mask | 2
			player_camera.make_current()
	_scope_layer.visible = false
	if is_instance_valid(_hip_reticle_layer):
		_hip_reticle_layer.visible = true
	if is_instance_valid(_hud_info_layer):
		_hud_info_layer.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _set_scoped(value: bool) -> void:
	if not _active or _scoped == value:
		return
	_scoped = value
	if is_instance_valid(player):
		player.set("flak88_scoped", _scoped)
	_scope_layer.visible = _scoped
	if is_instance_valid(_hip_reticle_layer):
		_hip_reticle_layer.visible = not _scoped
	if _scoped:
		_scope_zoom_current = _scope_zoom_target
		if is_instance_valid(camera):
			camera.fov = _zoom_to_fov(_scope_zoom_current)
			camera.make_current()
	else:
		if is_instance_valid(hip_camera):
			hip_camera.make_current()
		else:
			var player_camera := player.get("camera") as Camera3D if is_instance_valid(player) else null
			if is_instance_valid(player_camera):
				player_camera.make_current()

func deactivate() -> void:
	if not _active:
		return
	_active = false
	_scoped = false
	_scope_zoom_target = Flak88Config.SCOPE_ZOOM_DEFAULT
	_scope_zoom_current = Flak88Config.SCOPE_ZOOM_DEFAULT
	if is_instance_valid(player):
		player.set("flak88_scoped", false)
		player.set("flak88_ammo_menu_open", false)
	_reset_recoil_state()
	_scope_layer.visible = false
	if is_instance_valid(_hip_reticle_layer):
		_hip_reticle_layer.visible = false
	if is_instance_valid(_hud_info_layer):
		_hud_info_layer.visible = false
	_set_hud_crosshair_hidden(false)
	var player_camera := player.get("camera") as Camera3D if is_instance_valid(player) else null
	if is_instance_valid(player_camera):
		player_camera.cull_mask = _player_camera_original_cull_mask
		player_camera.make_current()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _eject_brass_casing(barrel_dir: Vector3) -> void:
	if not is_instance_valid(shell_pool) or not shell_pool.has_method("eject"):
		return
	var anchor := recoil_pivot if is_instance_valid(recoil_pivot) else elevation_pivot
	if not is_instance_valid(anchor):
		return
	var right_axis := barrel_dir.cross(Vector3.UP).normalized()
	if right_axis.length_squared() < 0.001:
		right_axis = Vector3.RIGHT
	var eject_pos := anchor.global_position - barrel_dir * 0.55 + right_axis * 0.25
	var eject_dir := (-barrel_dir * 0.65 + right_axis * 0.65 + Vector3.UP * 0.25).normalized()
	var sp: Node = shell_pool
	var tw := create_tween()
	tw.tween_interval(0.18)
	tw.tween_callback(func() -> void:
		if is_instance_valid(self) and is_instance_valid(sp):
			sp.call("eject", eject_pos, eject_dir, true)
	)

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
	var direction := -muzzle_marker.global_transform.basis.z.normalized()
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

	var projectile := ProjectileScript.acquire(world_root, false, false, false, true)
	if not is_instance_valid(projectile):
		if is_instance_valid(player) and player.has_method("add_flak88_ammo"):
			player.call("add_flak88_ammo", Flak88Config.BACKING_AMMO_KEY, 1)
		_ammo = _get_ammo_count()
		_fire_cooldown = 0.0
		return
	_shot_sequence += 1
	var shot_token := "%d:%d" % [get_instance_id(), _shot_sequence]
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
	_eject_brass_casing(direction)
	if is_instance_valid(_vfx_controller):
		_vfx_controller.trigger_fire_burst(direction)
		_vfx_controller.trigger_smoke_burst(direction)
	if is_instance_valid(_audio_controller):
		_audio_controller.play_fire()

func _play_recoil() -> void:
	if is_instance_valid(recoil_pivot):
		if _recoil_tween != null and _recoil_tween.is_running():
			_recoil_tween.kill()
		var start_amount := _recoil_amount
		_recoil_tween = create_tween()
		_recoil_tween.tween_method(Callable(self, "_set_recoil_amount"), start_amount, 0.34, 0.075).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_recoil_tween.tween_interval(0.045)
		_recoil_tween.tween_method(Callable(self, "_set_recoil_amount"), 0.34, 0.0, 0.42).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)

	var horiz_sign := -_last_horiz_sign if randf() < 0.72 else _last_horiz_sign
	_last_horiz_sign = horiz_sign
	var pitch_peak := deg_to_rad(randf_range(Flak88Config.SCOPE_PITCH_KICK_DEG_MIN, Flak88Config.SCOPE_PITCH_KICK_DEG_MAX))
	var yaw_peak := horiz_sign * deg_to_rad(randf_range(Flak88Config.SCOPE_YAW_KICK_DEG_MIN, Flak88Config.SCOPE_YAW_KICK_DEG_MAX))
	var roll_peak := -horiz_sign * deg_to_rad(randf_range(Flak88Config.SCOPE_ROLL_KICK_DEG_MIN, Flak88Config.SCOPE_ROLL_KICK_DEG_MAX))
	const VEL_GAIN := 16.5
	_scope_recoil_velocity += Vector3(pitch_peak * VEL_GAIN, yaw_peak * VEL_GAIN, roll_peak * VEL_GAIN)
	_scope_shake_time = Flak88Config.SCOPE_BLAST_SHAKE_DURATION
	if _scoped:
		_scope_fov_offset = Flak88Config.SCOPE_FOV_KICK
		_scope_eye_punch = Flak88Config.SCOPE_EYE_PUNCH_Z
		_reticle_offset += Vector2(-horiz_sign * randf_range(14.0, 22.0), randf_range(12.0, 18.0))
		_reticle_offset.x = clampf(_reticle_offset.x, -44.0, 44.0)
		_reticle_offset.y = clampf(_reticle_offset.y, -44.0, 44.0)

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
