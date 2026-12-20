extends RefCounted

# ==============================================================================
# 8.8 CM FLAK 36 — CAMERAS, OPTICAL SCOPE, RECOIL SPRING & DUAL RETICLE HUD
# ==============================================================================

const Flak88Config = preload("res://scripts/weapons/flak_88/config/flak88_config.gd")
const Flak88BonusOverlayScript = preload("res://scripts/weapons/flak_88/ui/flak88_bonus_overlay.gd")
const Flak88ReticleOverlay = preload("res://scripts/weapons/flak_88/ui/flak88_reticle_overlay.gd")
const Flak88ScopeOverlay = preload("res://scripts/weapons/flak_88/ui/flak88_scope_overlay.gd")

var camera: Camera3D = null
var hip_camera: Camera3D = null
var _scope_camera_base_position: Vector3 = Vector3.ZERO
var _scope_camera_base_rotation: Vector3 = Vector3.ZERO
var _hip_camera_base_position: Vector3 = Vector3.ZERO
var _hip_camera_base_rotation: Vector3 = Vector3.ZERO

var _scope_layer: CanvasLayer = null
var _scope_overlay: Flak88ScopeOverlay = null
var _hip_reticle_layer: CanvasLayer = null
var _hip_reticle_overlay: Flak88ReticleOverlay = null
var _hud_info_layer: CanvasLayer = null
var _hud_info_overlay: Flak88BonusOverlayScript = null
var _scope_mask_material: ShaderMaterial = null

var player_camera_original_cull_mask: int = 1
var _hud_crosshair_prev_visible: bool = true
var _hud_crosshair_cached: CanvasItem = null

var scoped: bool = false
var scope_zoom_target: float = Flak88Config.SCOPE_ZOOM_DEFAULT
var scope_zoom_current: float = Flak88Config.SCOPE_ZOOM_DEFAULT
var reticle_offset: Vector2 = Vector2.ZERO
var _scope_recoil_offset: Vector3 = Vector3.ZERO
var _scope_recoil_velocity: Vector3 = Vector3.ZERO
var _scope_fov_offset: float = 0.0
var _scope_eye_punch: float = 0.0
var _scope_shake_time: float = 0.0
var _last_horiz_sign: float = 1.0

static func zoom_to_fov(zoom_level: float) -> float:
	var safe_zoom: float = clampf(zoom_level, Flak88Config.SCOPE_ZOOM_MIN, Flak88Config.SCOPE_ZOOM_MAX)
	var half_hip_tan: float = tan(deg_to_rad(Flak88Config.HIP_FOV_BASE * 0.5))
	return rad_to_deg(2.0 * atan(half_hip_tan / safe_zoom))

func capture_player_camera_mask(player: Node3D) -> void:
	if not is_instance_valid(player):
		return
	var initial_player_camera: Camera3D = player.get("camera") as Camera3D
	if is_instance_valid(initial_player_camera):
		player_camera_original_cull_mask = initial_player_camera.cull_mask

func build_cameras_and_overlays(
	owner_node: Node3D,
	turret_pivot: Node3D,
	elevation_pivot: Node3D,
	sight_anchor: Node3D,
	scope_eye_offset: Vector3,
	hip_pov_offset: Vector3
) -> void:
	if is_instance_valid(sight_anchor):
		camera = sight_anchor as Camera3D
		if not is_instance_valid(camera):
			camera = Camera3D.new()
			camera.name = "Flak88OpticalCamera"
			sight_anchor.add_child(camera)
		camera.position += scope_eye_offset
		camera.current = false
		camera.fov = zoom_to_fov(Flak88Config.SCOPE_ZOOM_DEFAULT)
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
		hip_camera.cull_mask = player_camera_original_cull_mask | 2
		hip_camera.current = false
		hip_parent.add_child(hip_camera)
		_hip_camera_base_position = hip_camera.position
		_hip_camera_base_rotation = hip_camera.rotation

	if not is_instance_valid(camera) and is_instance_valid(turret_pivot):
		camera = Camera3D.new()
		camera.name = "Flak88OpticalCameraFallback"
		camera.position = Vector3(0.0, 2.1, -2.2)
		camera.rotation = Vector3(0.0, PI, 0.0)
		camera.fov = zoom_to_fov(Flak88Config.SCOPE_ZOOM_DEFAULT)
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
	owner_node.add_child(_hip_reticle_layer)
	_hip_reticle_overlay = Flak88ReticleOverlay.new()
	_hip_reticle_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hip_reticle_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hip_reticle_layer.add_child(_hip_reticle_overlay)
	_hip_reticle_layer.visible = false

	_scope_layer = CanvasLayer.new()
	_scope_layer.name = "Flak88OpticalScope"
	_scope_layer.layer = 40
	owner_node.add_child(_scope_layer)

	var viewport_size: Vector2 = owner_node.get_viewport().get_visible_rect().size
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
	owner_node.add_child(_hud_info_layer)
	_hud_info_overlay = Flak88BonusOverlayScript.new()
	_hud_info_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hud_info_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_info_overlay.bonus_icon = Flak88BonusOverlayScript.get_bonus_icon()
	_hud_info_layer.add_child(_hud_info_overlay)
	_hud_info_layer.visible = false

func set_hud_crosshair_hidden(tree: SceneTree, hidden: bool) -> void:
	if hidden:
		if _hud_crosshair_cached == null and tree != null:
			var main_node: Node = tree.current_scene
			if is_instance_valid(main_node):
				var hud_node: Node = main_node.get("hud") as Node
				if is_instance_valid(hud_node):
					var crosshair: CanvasItem = hud_node.get("crosshair_root") as CanvasItem
					if is_instance_valid(crosshair):
						_hud_crosshair_cached = crosshair
						_hud_crosshair_prev_visible = crosshair.visible
		if is_instance_valid(_hud_crosshair_cached):
			_hud_crosshair_cached.visible = false
	else:
		if is_instance_valid(_hud_crosshair_cached):
			_hud_crosshair_cached.visible = _hud_crosshair_prev_visible
			_hud_crosshair_cached = null

func get_active_camera(player: Node3D) -> Camera3D:
	if scoped and is_instance_valid(camera):
		return camera
	if is_instance_valid(hip_camera):
		return hip_camera
	return player.get("camera") as Camera3D if is_instance_valid(player) else null

func on_activate(tree: SceneTree, player: Node3D) -> void:
	scoped = false
	scope_zoom_target = Flak88Config.SCOPE_ZOOM_DEFAULT
	scope_zoom_current = Flak88Config.SCOPE_ZOOM_DEFAULT
	reset_recoil()
	set_hud_crosshair_hidden(tree, true)
	if is_instance_valid(hip_camera):
		hip_camera.cull_mask = player_camera_original_cull_mask | 2
		hip_camera.make_current()
	elif is_instance_valid(player):
		var player_camera: Camera3D = player.get("camera") as Camera3D
		if is_instance_valid(player_camera):
			player_camera.cull_mask = player_camera_original_cull_mask | 2
			player_camera.make_current()
	if is_instance_valid(_scope_layer):
		_scope_layer.visible = false
	if is_instance_valid(_hip_reticle_layer):
		_hip_reticle_layer.visible = true
	if is_instance_valid(_hud_info_layer):
		_hud_info_layer.visible = true

func on_deactivate(tree: SceneTree, player: Node3D) -> void:
	scoped = false
	scope_zoom_target = Flak88Config.SCOPE_ZOOM_DEFAULT
	scope_zoom_current = Flak88Config.SCOPE_ZOOM_DEFAULT
	reset_recoil()
	if is_instance_valid(_scope_layer):
		_scope_layer.visible = false
	if is_instance_valid(_hip_reticle_layer):
		_hip_reticle_layer.visible = false
	if is_instance_valid(_hud_info_layer):
		_hud_info_layer.visible = false
	set_hud_crosshair_hidden(tree, false)
	var player_camera: Camera3D = player.get("camera") as Camera3D if is_instance_valid(player) else null
	if is_instance_valid(player_camera):
		player_camera.cull_mask = player_camera_original_cull_mask
		player_camera.make_current()

func set_scoped(value: bool, active: bool, player: Node3D) -> void:
	if not active or scoped == value:
		return
	scoped = value
	if is_instance_valid(player):
		player.set("flak88_scoped", scoped)
	if is_instance_valid(_scope_layer):
		_scope_layer.visible = scoped
	if is_instance_valid(_hip_reticle_layer):
		_hip_reticle_layer.visible = not scoped
	if scoped:
		scope_zoom_current = scope_zoom_target
		if is_instance_valid(camera):
			camera.fov = zoom_to_fov(scope_zoom_current)
			camera.make_current()
	else:
		if is_instance_valid(hip_camera):
			hip_camera.make_current()
		else:
			var player_camera: Camera3D = player.get("camera") as Camera3D if is_instance_valid(player) else null
			if is_instance_valid(player_camera):
				player_camera.make_current()

func step_zoom(delta_steps: float) -> void:
	scope_zoom_target = clampf(
		scope_zoom_target + delta_steps * Flak88Config.SCOPE_ZOOM_STEP,
		Flak88Config.SCOPE_ZOOM_MIN,
		Flak88Config.SCOPE_ZOOM_MAX
	)

func add_aim_reticle_motion(relative: Vector2) -> void:
	reticle_offset += Vector2(relative.x * 0.18, relative.y * 0.18)
	reticle_offset.x = clampf(reticle_offset.x, -44.0, 44.0)
	reticle_offset.y = clampf(reticle_offset.y, -44.0, 44.0)

func trigger_recoil_impulse() -> void:
	var horiz_sign: float = -_last_horiz_sign if randf() < 0.72 else _last_horiz_sign
	_last_horiz_sign = horiz_sign
	var pitch_peak: float = deg_to_rad(randf_range(Flak88Config.SCOPE_PITCH_KICK_DEG_MIN, Flak88Config.SCOPE_PITCH_KICK_DEG_MAX))
	var yaw_peak: float = horiz_sign * deg_to_rad(randf_range(Flak88Config.SCOPE_YAW_KICK_DEG_MIN, Flak88Config.SCOPE_YAW_KICK_DEG_MAX))
	var roll_peak: float = -horiz_sign * deg_to_rad(randf_range(Flak88Config.SCOPE_ROLL_KICK_DEG_MIN, Flak88Config.SCOPE_ROLL_KICK_DEG_MAX))
	const VEL_GAIN: float = 16.5
	_scope_recoil_velocity += Vector3(pitch_peak * VEL_GAIN, yaw_peak * VEL_GAIN, roll_peak * VEL_GAIN)
	_scope_shake_time = Flak88Config.SCOPE_BLAST_SHAKE_DURATION
	if scoped:
		_scope_fov_offset = Flak88Config.SCOPE_FOV_KICK
		_scope_eye_punch = Flak88Config.SCOPE_EYE_PUNCH_Z
		reticle_offset += Vector2(-horiz_sign * randf_range(14.0, 22.0), randf_range(12.0, 18.0))
		reticle_offset.x = clampf(reticle_offset.x, -44.0, 44.0)
		reticle_offset.y = clampf(reticle_offset.y, -44.0, 44.0)

func reset_recoil() -> void:
	_scope_recoil_offset = Vector3.ZERO
	_scope_recoil_velocity = Vector3.ZERO
	_scope_fov_offset = 0.0
	_scope_eye_punch = 0.0
	_scope_shake_time = 0.0
	reticle_offset = Vector2.ZERO
	if is_instance_valid(camera):
		camera.position = _scope_camera_base_position
		camera.rotation = _scope_camera_base_rotation
		camera.fov = zoom_to_fov(scope_zoom_current)
	if is_instance_valid(hip_camera):
		hip_camera.position = _hip_camera_base_position
		hip_camera.rotation = _hip_camera_base_rotation
		hip_camera.fov = Flak88Config.HIP_FOV_BASE

func step_recoil_and_zoom(dt: float) -> Dictionary:
	reticle_offset = reticle_offset.lerp(Vector2.ZERO, 1.0 - exp(-7.2 * dt))
	scope_zoom_current = lerpf(scope_zoom_current, scope_zoom_target, 1.0 - exp(-Flak88Config.SCOPE_ZOOM_LERP_SPEED * dt))

	var recoil_accel: Vector3 = -_scope_recoil_offset * Flak88Config.SCOPE_RECOIL_STIFFNESS - _scope_recoil_velocity * Flak88Config.SCOPE_RECOIL_DAMPING
	_scope_recoil_velocity += recoil_accel * dt
	_scope_recoil_offset += _scope_recoil_velocity * dt
	if _scope_recoil_offset.length_squared() < 0.000001 and _scope_recoil_velocity.length_squared() < 0.0001:
		_scope_recoil_offset = Vector3.ZERO
		_scope_recoil_velocity = Vector3.ZERO

	_scope_fov_offset = lerpf(_scope_fov_offset, 0.0, 1.0 - exp(-11.0 * dt))
	_scope_eye_punch = lerpf(_scope_eye_punch, 0.0, 1.0 - exp(-12.5 * dt))
	var shake_angles: Vector3 = Vector3.ZERO
	var flash_ratio: float = 0.0
	if _scope_shake_time > 0.0:
		_scope_shake_time = maxf(0.0, _scope_shake_time - dt)
		var norm: float = _scope_shake_time / Flak88Config.SCOPE_BLAST_SHAKE_DURATION
		flash_ratio = norm * norm
		var shake_amp: float = deg_to_rad(0.22) * norm
		shake_angles = Vector3(
			randf_range(-shake_amp, shake_amp),
			randf_range(-shake_amp * 1.15, shake_amp * 1.15),
			randf_range(-shake_amp * 0.85, shake_amp * 0.85)
		)

	return {
		"flash_ratio": flash_ratio,
		"shake_angles": shake_angles,
		"recoil_offset": _scope_recoil_offset,
	}

func apply_camera_transforms(
	vp_size: Vector2,
	turret_pivot: Node3D,
	elevation_pivot: Node3D,
	pitch_current: float,
	shake_angles: Vector3
) -> void:
	if scoped and is_instance_valid(_scope_mask_material):
		_scope_mask_material.set_shader_parameter("aspect_ratio", vp_size.x / maxf(vp_size.y, 1.0))

	if is_instance_valid(camera):
		var camera_pitch_base: float = _scope_camera_base_rotation.x
		var under_turret_only: bool = is_instance_valid(turret_pivot) and turret_pivot.is_ancestor_of(camera) and (not is_instance_valid(elevation_pivot) or not elevation_pivot.is_ancestor_of(camera))
		if under_turret_only:
			camera_pitch_base += pitch_current
		camera.rotation = Vector3(
			camera_pitch_base + _scope_recoil_offset.x + shake_angles.x,
			_scope_camera_base_rotation.y + _scope_recoil_offset.y + shake_angles.y,
			_scope_camera_base_rotation.z + _scope_recoil_offset.z + shake_angles.z
		)
		camera.position = _scope_camera_base_position + Vector3(0.0, 0.0, _scope_eye_punch)
		var base_scope_fov: float = zoom_to_fov(scope_zoom_current)
		var kick_scale: float = clampf(base_scope_fov / Flak88Config.SCOPE_FOV_BASE, 0.28, 1.65)
		camera.fov = clampf(base_scope_fov + _scope_fov_offset * kick_scale, 2.5, 70.0)

	if is_instance_valid(hip_camera):
		hip_camera.rotation = Vector3(
			_hip_camera_base_rotation.x + (_scope_recoil_offset.x + shake_angles.x) * 0.45,
			_hip_camera_base_rotation.y + (_scope_recoil_offset.y + shake_angles.y) * 0.45,
			_hip_camera_base_rotation.z + (_scope_recoil_offset.z + shake_angles.z) * 0.45
		)
		hip_camera.position = _hip_camera_base_position + Vector3(0.0, 0.0, _scope_eye_punch * 0.5)

func update_overlays(state: Dictionary) -> void:
	var active: bool = bool(state["active"])
	var controls_ok: bool = bool(state["controls_ok"])
	var vp_size: Vector2 = state["vp_size"] as Vector2
	var player: Node3D = state["player"] as Node3D
	var turret_pivot: Node3D = state["turret_pivot"] as Node3D
	var muzzle_marker: Node3D = state["muzzle_marker"] as Node3D
	var yaw_target: float = float(state["yaw_target"])
	var yaw_current: float = float(state["yaw_current"])
	var pitch_target: float = float(state["pitch_target"])
	var pitch_current: float = float(state["pitch_current"])
	var ammo: int = int(state["ammo"])
	var flash_ratio: float = float(state["flash_ratio"])

	var active_cam: Camera3D = get_active_camera(player)
	var screen_center: Vector2 = vp_size * 0.5
	var yaw_err: float = absf(wrapf(yaw_target - yaw_current, -PI, PI))
	var pitch_err: float = absf(pitch_target - pitch_current)
	var is_aligned: bool = yaw_err <= deg_to_rad(0.95) and pitch_err <= deg_to_rad(0.95)

	var outer_screen: Vector2 = screen_center
	var inner_screen: Vector2 = screen_center
	var has_outer: bool = false
	var has_inner: bool = false

	if is_instance_valid(active_cam) and is_instance_valid(muzzle_marker):
		var gun_fwd: Vector3 = (-muzzle_marker.global_transform.basis.z).normalized()
		var gun_world: Vector3 = muzzle_marker.global_position + gun_fwd * 400.0
		if not active_cam.is_position_behind(gun_world):
			inner_screen = active_cam.unproject_position(gun_world)
			has_inner = true

		var yaw_delta: float = wrapf(yaw_target - yaw_current, -PI, PI)
		var pitch_delta: float = pitch_target - pitch_current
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
		_hip_reticle_layer.visible = active and controls_ok and not scoped
	if is_instance_valid(_hip_reticle_overlay):
		_hip_reticle_overlay.outer_pos = outer_screen
		_hip_reticle_overlay.inner_pos = inner_screen
		_hip_reticle_overlay.has_outer = has_outer
		_hip_reticle_overlay.has_inner = has_inner
		_hip_reticle_overlay.aligned = is_aligned
		_hip_reticle_overlay.ammo_count = ammo
		_hip_reticle_overlay.queue_redraw()

	if is_instance_valid(_scope_layer):
		_scope_layer.visible = active and controls_ok and scoped
	if is_instance_valid(_scope_overlay):
		_scope_overlay.reticle_offset = reticle_offset
		var gun_delta: Vector2 = (inner_screen - outer_screen) if (has_outer and has_inner) else Vector2.ZERO
		gun_delta.x = clampf(gun_delta.x, -vp_size.x * 0.35, vp_size.x * 0.35)
		gun_delta.y = clampf(gun_delta.y, -vp_size.y * 0.35, vp_size.y * 0.35)
		_scope_overlay.gun_reticle_offset = reticle_offset + gun_delta
		_scope_overlay.gun_aligned = is_aligned
		_scope_overlay.ammo_count = ammo
		_scope_overlay.zoom_level = scope_zoom_current
		_scope_overlay.blast_flash = flash_ratio
		if is_instance_valid(turret_pivot):
			_scope_overlay.heading_deg = fposmod(-rad_to_deg(turret_pivot.global_rotation.y), 360.0)
		_scope_overlay.queue_redraw()

	if is_instance_valid(_hud_info_layer):
		_hud_info_layer.visible = active and controls_ok
	if is_instance_valid(_hud_info_overlay) and active and controls_ok:
		_hud_info_overlay.ammo_count = ammo
		_hud_info_overlay.fire_cooldown = float(state["fire_cooldown"])
		_hud_info_overlay.fire_interval = Flak88Config.FIRE_INTERVAL
		_hud_info_overlay.feedback_text = str(state["feedback_text"])
		_hud_info_overlay.feedback_color = state["feedback_color"] as Color
		_hud_info_overlay.range_m = float(state["range_m"])
		_hud_info_overlay.queue_redraw()
