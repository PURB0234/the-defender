extends RefCounted

# ==============================================================================
# LEOPARD 2A7A1 — CAMERAS, OPTICAL SCOPE, RECOIL SPRING & TELEMETRY OVERLAYS
# ==============================================================================

const LeopardAmmoData = preload("res://scripts/leopard/config/leopard_ammo_data.gd")
const LeopardConfig = preload("res://scripts/leopard/config/leopard_config.gd")
const LeopardAmmoOverlayScript = preload("res://scripts/leopard/ui/leopard_ammo_overlay.gd")
const LeopardReticleOverlayScript = preload("res://scripts/leopard/ui/leopard_reticle_overlay.gd")
const LeopardScopeOverlayScript = preload("res://scripts/leopard/ui/leopard_scope_overlay.gd")

var scope_camera: Camera3D = null
var commander_camera: Camera3D = null
var _scope_cam_base_pos: Vector3 = Vector3.ZERO
var _scope_cam_base_rot: Vector3 = Vector3.ZERO
var _cmd_cam_base_pos: Vector3 = Vector3.ZERO
var _cmd_cam_base_rot: Vector3 = Vector3.ZERO

var _cmd_reticle_layer: CanvasLayer = null
var _cmd_reticle_overlay: LeopardReticleOverlayScript = null
var _scope_layer: CanvasLayer = null
var _scope_overlay: LeopardScopeOverlayScript = null
var _scope_mask_material: ShaderMaterial = null
var _ammo_hud_layer: CanvasLayer = null
var _ammo_hud_overlay: LeopardAmmoOverlayScript = null
var _ammo_slot_entries: Array = []

var scoped: bool = false
var scope_zoom_target: float = LeopardConfig.SCOPE_ZOOM_DEFAULT
var scope_zoom_current: float = LeopardConfig.SCOPE_ZOOM_DEFAULT
var reticle_offset: Vector2 = Vector2.ZERO
var _scope_recoil_offset: Vector3 = Vector3.ZERO
var _scope_recoil_velocity: Vector3 = Vector3.ZERO
var _scope_fov_offset: float = 0.0
var _scope_eye_punch: float = 0.0
var _scope_shake_time: float = 0.0
var _last_horiz_sign: float = 1.0

static func zoom_to_fov(zoom_level: float) -> float:
	var safe_zoom: float = clampf(zoom_level, LeopardConfig.SCOPE_ZOOM_MIN, LeopardConfig.SCOPE_ZOOM_MAX)
	var half_hip_tan: float = tan(deg_to_rad(LeopardConfig.HIP_FOV_BASE * 0.5))
	return rad_to_deg(2.0 * atan(half_hip_tan / safe_zoom))

func init_ammo_slot_entries(ammo_stock: Dictionary) -> void:
	_ammo_slot_entries.clear()
	for aid in LeopardAmmoData.AMMO_ORDER:
		var spec: Dictionary = LeopardAmmoData.get_spec(aid)
		_ammo_slot_entries.append({
			"id": aid,
			"qty": int(ammo_stock.get(aid, 0)),
			"badge_color": spec["badge_color"],
			"icon": LeopardAmmoData.get_icon(aid),
		})

func build_cameras_and_ui(
	owner_node: Node3D,
	sight_anchor: Node3D,
	elevation_pivot: Node3D,
	turret_pivot: Node3D,
	scope_eye_offset: Vector3,
	commander_cam_offset: Vector3,
	tank_visual_scale: float
) -> void:
	var safe_scale: float = maxf(tank_visual_scale, 0.1)

	# 1. Gunner Optical Scope Camera
	var scope_parent: Node3D = sight_anchor if is_instance_valid(sight_anchor) else (elevation_pivot if is_instance_valid(elevation_pivot) else owner_node)
	scope_camera = Camera3D.new()
	scope_camera.name = "LeopardScopeCamera"
	scope_camera.position = scope_eye_offset / safe_scale
	scope_camera.fov = zoom_to_fov(LeopardConfig.SCOPE_ZOOM_DEFAULT)
	scope_camera.near = 0.12
	scope_camera.far = 950.0
	scope_camera.current = false
	scope_parent.add_child(scope_camera)
	_scope_cam_base_pos = scope_camera.position
	_scope_cam_base_rot = scope_camera.rotation

	# 2. Commander 3rd-Person Camera
	var cmd_parent: Node3D = turret_pivot if is_instance_valid(turret_pivot) else owner_node
	commander_camera = Camera3D.new()
	commander_camera.name = "LeopardCommanderCamera"
	commander_camera.position = commander_cam_offset / safe_scale
	commander_camera.rotation = Vector3(deg_to_rad(-10.0), 0.0, 0.0)
	commander_camera.fov = LeopardConfig.HIP_FOV_BASE
	commander_camera.near = 0.15
	commander_camera.far = 950.0
	commander_camera.current = false
	cmd_parent.add_child(commander_camera)
	_cmd_cam_base_pos = commander_camera.position
	_cmd_cam_base_rot = commander_camera.rotation

	# 3. Commander Reticle Layer (layer 36)
	_cmd_reticle_layer = CanvasLayer.new()
	_cmd_reticle_layer.name = "LeopardReticleLayer"
	_cmd_reticle_layer.layer = 36
	owner_node.add_child(_cmd_reticle_layer)
	_cmd_reticle_overlay = LeopardReticleOverlayScript.new()
	_cmd_reticle_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_cmd_reticle_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cmd_reticle_layer.add_child(_cmd_reticle_overlay)
	_cmd_reticle_layer.visible = false

	# 4. Optical Scope Layer (layer 41)
	_scope_layer = CanvasLayer.new()
	_scope_layer.name = "LeopardScopeLayer"
	_scope_layer.layer = 41
	owner_node.add_child(_scope_layer)

	var vp: Vector2 = owner_node.get_viewport().get_visible_rect().size
	var mask_data: Dictionary = LeopardScopeOverlayScript.create_scope_mask(vp)
	var mask: ColorRect = mask_data["rect"] as ColorRect
	_scope_mask_material = mask_data["material"] as ShaderMaterial
	_scope_layer.add_child(mask)

	_scope_overlay = LeopardScopeOverlayScript.new()
	_scope_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_scope_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_scope_layer.add_child(_scope_overlay)
	_scope_layer.visible = false

	# 5. Ammo Switcher & Tank Telemetry HUD Layer (layer 46)
	_ammo_hud_layer = CanvasLayer.new()
	_ammo_hud_layer.name = "LeopardAmmoHUDLayer"
	_ammo_hud_layer.layer = 46
	owner_node.add_child(_ammo_hud_layer)
	_ammo_hud_overlay = LeopardAmmoOverlayScript.new()
	_ammo_hud_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ammo_hud_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ammo_hud_overlay.slot_entries = _ammo_slot_entries
	_ammo_hud_layer.add_child(_ammo_hud_overlay)
	_ammo_hud_layer.visible = false

func on_activate(model_root: Node3D) -> void:
	scoped = false
	scope_zoom_target = LeopardConfig.SCOPE_ZOOM_DEFAULT
	scope_zoom_current = LeopardConfig.SCOPE_ZOOM_DEFAULT
	reset_recoil()
	if is_instance_valid(model_root):
		model_root.visible = true
	if is_instance_valid(commander_camera):
		commander_camera.make_current()
	if is_instance_valid(_cmd_reticle_layer):
		_cmd_reticle_layer.visible = true
	if is_instance_valid(_scope_layer):
		_scope_layer.visible = false
	if is_instance_valid(_ammo_hud_layer):
		_ammo_hud_layer.visible = true

func on_deactivate(model_root: Node3D) -> void:
	scoped = false
	reset_recoil()
	if is_instance_valid(model_root):
		model_root.visible = true
	if is_instance_valid(_cmd_reticle_layer):
		_cmd_reticle_layer.visible = false
	if is_instance_valid(_scope_layer):
		_scope_layer.visible = false
	if is_instance_valid(_ammo_hud_layer):
		_ammo_hud_layer.visible = false

func set_scoped(value: bool, active: bool, model_root: Node3D) -> void:
	if not active or scoped == value:
		return
	scoped = value
	if is_instance_valid(model_root):
		model_root.visible = not scoped
	if is_instance_valid(_scope_layer):
		_scope_layer.visible = scoped
	if is_instance_valid(_cmd_reticle_layer):
		_cmd_reticle_layer.visible = not scoped
	if scoped:
		scope_zoom_current = scope_zoom_target
		if is_instance_valid(scope_camera):
			scope_camera.fov = zoom_to_fov(scope_zoom_current)
			scope_camera.make_current()
	else:
		if is_instance_valid(commander_camera):
			commander_camera.make_current()

func step_zoom(delta_steps: float) -> void:
	scope_zoom_target = clampf(
		scope_zoom_target + delta_steps * LeopardConfig.SCOPE_ZOOM_STEP,
		LeopardConfig.SCOPE_ZOOM_MIN,
		LeopardConfig.SCOPE_ZOOM_MAX
	)

func add_aim_reticle_motion(relative: Vector2) -> void:
	reticle_offset += Vector2(relative.x * 0.18, relative.y * 0.18)
	reticle_offset.x = clampf(reticle_offset.x, -44.0, 44.0)
	reticle_offset.y = clampf(reticle_offset.y, -44.0, 44.0)

func trigger_recoil_impulse() -> void:
	var horiz_sign: float = -_last_horiz_sign if randf() < 0.72 else _last_horiz_sign
	_last_horiz_sign = horiz_sign
	var pitch_peak: float = deg_to_rad(randf_range(1.20, 1.75))
	var yaw_peak: float = horiz_sign * deg_to_rad(randf_range(0.55, 1.10))
	var roll_peak: float = -horiz_sign * deg_to_rad(randf_range(0.55, 1.10))
	const VEL_GAIN: float = 16.5
	_scope_recoil_velocity += Vector3(pitch_peak * VEL_GAIN, yaw_peak * VEL_GAIN, roll_peak * VEL_GAIN)
	_scope_shake_time = LeopardConfig.SCOPE_BLAST_SHAKE_DURATION
	if scoped:
		_scope_fov_offset = LeopardConfig.SCOPE_FOV_KICK
		_scope_eye_punch = LeopardConfig.SCOPE_EYE_PUNCH_Z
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

func step_cameras(dt: float, viewport_size: Vector2) -> float:
	reticle_offset = reticle_offset.lerp(Vector2.ZERO, 1.0 - exp(-7.2 * dt))
	scope_zoom_current = lerpf(scope_zoom_current, scope_zoom_target, 1.0 - exp(-LeopardConfig.SCOPE_ZOOM_LERP_SPEED * dt))

	var recoil_accel: Vector3 = -_scope_recoil_offset * LeopardConfig.SCOPE_RECOIL_STIFFNESS - _scope_recoil_velocity * LeopardConfig.SCOPE_RECOIL_DAMPING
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
		var norm: float = _scope_shake_time / LeopardConfig.SCOPE_BLAST_SHAKE_DURATION
		flash_ratio = norm * norm
		var shake_amp: float = deg_to_rad(0.24) * norm
		shake_angles = Vector3(
			randf_range(-shake_amp, shake_amp),
			randf_range(-shake_amp * 1.15, shake_amp * 1.15),
			randf_range(-shake_amp * 0.85, shake_amp * 0.85)
		)

	if scoped and is_instance_valid(_scope_mask_material):
		_scope_mask_material.set_shader_parameter("aspect_ratio", viewport_size.x / maxf(viewport_size.y, 1.0))

	if is_instance_valid(scope_camera):
		scope_camera.rotation = _scope_cam_base_rot + _scope_recoil_offset + shake_angles
		scope_camera.position = _scope_cam_base_pos + Vector3(0.0, 0.0, _scope_eye_punch)
		var base_scope_fov: float = zoom_to_fov(scope_zoom_current)
		var kick_scale: float = clampf(base_scope_fov / LeopardConfig.SCOPE_FOV_BASE, 0.28, 1.65)
		scope_camera.fov = clampf(base_scope_fov + _scope_fov_offset * kick_scale, 2.5, 70.0)

	if is_instance_valid(commander_camera):
		commander_camera.rotation = _cmd_cam_base_rot + (_scope_recoil_offset + shake_angles) * 0.45
		commander_camera.position = _cmd_cam_base_pos + Vector3(0.0, 0.0, _scope_eye_punch * 0.6)

	return flash_ratio

func update_overlays(state: Dictionary) -> void:
	var active: bool = bool(state["active"])
	var ui_visible: bool = bool(state["ui_visible"])
	var vp_size: Vector2 = state["vp_size"] as Vector2
	var turret_pivot: Node3D = state["turret_pivot"] as Node3D
	var muzzle_marker: Node3D = state["muzzle_marker"] as Node3D
	var yaw_target: float = float(state["yaw_target"])
	var yaw_current: float = float(state["yaw_current"])
	var pitch_target: float = float(state["pitch_target"])
	var pitch_current: float = float(state["pitch_current"])
	var ammo_stock: Dictionary = state["ammo_stock"] as Dictionary
	var active_ammo_type: String = str(state["active_ammo_type"])
	var has_probe: bool = bool(state["has_probe"])
	var probe_color: Color = state["probe_color"] as Color
	var flash_ratio: float = float(state["flash_ratio"])

	var active_cam: Camera3D = scope_camera if (scoped and is_instance_valid(scope_camera)) else commander_camera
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

	var cur_ammo: int = int(ammo_stock.get(active_ammo_type, 0))

	if is_instance_valid(_cmd_reticle_layer):
		_cmd_reticle_layer.visible = active and ui_visible and not scoped
	if is_instance_valid(_cmd_reticle_overlay) and _cmd_reticle_layer.visible:
		_cmd_reticle_overlay.outer_pos = outer_screen
		_cmd_reticle_overlay.inner_pos = inner_screen
		_cmd_reticle_overlay.has_outer = has_outer
		_cmd_reticle_overlay.has_inner = has_inner
		_cmd_reticle_overlay.aligned = is_aligned
		_cmd_reticle_overlay.ammo_count = cur_ammo
		_cmd_reticle_overlay.active_ammo = active_ammo_type
		_cmd_reticle_overlay.has_probe = has_probe
		_cmd_reticle_overlay.probe_color = probe_color
		_cmd_reticle_overlay.queue_redraw()

	if is_instance_valid(_scope_layer):
		_scope_layer.visible = active and ui_visible and scoped
	if is_instance_valid(_scope_overlay) and _scope_layer.visible:
		_scope_overlay.reticle_offset = reticle_offset
		var gun_delta: Vector2 = (inner_screen - outer_screen) if (has_outer and has_inner) else Vector2.ZERO
		gun_delta.x = clampf(gun_delta.x, -vp_size.x * 0.35, vp_size.x * 0.35)
		gun_delta.y = clampf(gun_delta.y, -vp_size.y * 0.35, vp_size.y * 0.35)
		_scope_overlay.gun_reticle_offset = reticle_offset + gun_delta
		_scope_overlay.gun_aligned = is_aligned
		_scope_overlay.ammo_count = cur_ammo
		_scope_overlay.active_ammo = active_ammo_type
		_scope_overlay.has_probe = has_probe
		_scope_overlay.probe_color = probe_color
		_scope_overlay.zoom_level = scope_zoom_current
		_scope_overlay.blast_flash = flash_ratio
		if is_instance_valid(turret_pivot):
			_scope_overlay.heading_deg = fposmod(-rad_to_deg(turret_pivot.global_rotation.y), 360.0)
		_scope_overlay.queue_redraw()

	if is_instance_valid(_ammo_hud_layer):
		_ammo_hud_layer.visible = active and ui_visible
	if is_instance_valid(_ammo_hud_overlay) and _ammo_hud_layer.visible:
		for i in range(_ammo_slot_entries.size()):
			var entry: Dictionary = _ammo_slot_entries[i]
			entry["qty"] = int(ammo_stock.get(str(entry["id"]), 0))
		_ammo_hud_overlay.active_ammo = active_ammo_type
		_ammo_hud_overlay.selector_open = bool(state["selector_open"])
		_ammo_hud_overlay.selector_idx = int(state["selector_idx"])
		_ammo_hud_overlay.switch_timer = float(state["switch_timer"])
		_ammo_hud_overlay.switch_duration = LeopardAmmoData.AMMO_SWITCH_TIME
		_ammo_hud_overlay.pending_ammo = str(state["pending_ammo"])
		_ammo_hud_overlay.fire_cooldown = float(state["fire_cooldown"])
		_ammo_hud_overlay.fire_interval = LeopardConfig.FIRE_INTERVAL
		_ammo_hud_overlay.feedback_text = str(state["feedback_text"])
		_ammo_hud_overlay.feedback_color = state["feedback_color"] as Color
		_ammo_hud_overlay.probe_text = str(state["probe_text"])
		_ammo_hud_overlay.probe_color = probe_color
		_ammo_hud_overlay.range_m = float(state["range_m"])
		_ammo_hud_overlay.tank_hp = float(state["tank_hp"])
		_ammo_hud_overlay.tank_max_hp = float(state["tank_max_hp"])
		_ammo_hud_overlay.speed_kmh = float(state["speed_kmh"])
		_ammo_hud_overlay.tracks_down = float(state["tracks_down"])
		_ammo_hud_overlay.engine_down = float(state["engine_down"])
		_ammo_hud_overlay.queue_redraw()
