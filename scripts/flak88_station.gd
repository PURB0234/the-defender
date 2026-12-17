extends Node3D

const ProjectileScript = preload("res://scripts/projectile.gd")
const VFX = preload("res://scripts/vfx.gd")

const AIM_SENSITIVITY := 0.0021
const FIRE_INTERVAL := 1.85
const PROJECTILE_SPEED := 900.0
const PROJECTILE_DAMAGE := 245.0
const ARMOR_PENETRATION := 1.0
const FLAK88_SPLASH_RADIUS := 12.0
const FLAK88_HELI_KILL_RADIUS := 7.5
const FLAK88_EFFECTIVE_SPLASH_FALLOFF := 0.34

# --- WAR THUNDER STYLE DYNAMIC SCOPED RECOIL TUNING ---
const SCOPE_FOV_BASE := 19.0
const SCOPE_FOV_KICK := 0.90
const SCOPE_EYE_PUNCH_Z := 0.14
const SCOPE_RECOIL_STIFFNESS := 76.0
const SCOPE_RECOIL_DAMPING := 9.0
const SCOPE_PITCH_KICK_DEG_MIN := 1.15
const SCOPE_PITCH_KICK_DEG_MAX := 1.65
const SCOPE_YAW_KICK_DEG_MIN := 0.60
const SCOPE_YAW_KICK_DEG_MAX := 1.15
const SCOPE_ROLL_KICK_DEG_MIN := 0.60
const SCOPE_ROLL_KICK_DEG_MAX := 1.15
const SCOPE_BLAST_SHAKE_DURATION := 0.18

@export var scope_eye_offset: Vector3 = Vector3(0.0, 0.0, -0.55)

var player: Node3D
var world_root: Node3D
var sfx: Node
var camera: Camera3D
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
var _scope_layer: CanvasLayer
var _scope_overlay: ScopeOverlay
var _player_camera_original_cull_mask: int = 1
var _scope_camera_base_position: Vector3 = Vector3.ZERO
var _scope_camera_base_rotation: Vector3 = Vector3.ZERO
var _scope_recoil_offset: Vector3 = Vector3.ZERO
var _scope_recoil_velocity: Vector3 = Vector3.ZERO
var _scope_fov_offset: float = 0.0
var _scope_eye_punch: float = 0.0
var _scope_shake_time: float = 0.0
var _last_horiz_sign: float = 1.0
var _scope_mask_material: ShaderMaterial

class ScopeOverlay extends Control:
	var reticle_offset := Vector2.ZERO
	var ammo_count := 0
	var blast_flash := 0.0
	var heading_deg := 0.0

	func _draw() -> void:
		var w: float = size.x
		var h: float = size.y
		var center: Vector2 = size * 0.5
		var radius: float = minf(w, h) * 0.44
		var font: Font = ThemeDB.fallback_font

		var etch_main := Color(0.05, 0.06, 0.06, 0.86)
		var etch_fine := Color(0.06, 0.07, 0.07, 0.70)
		var etch_text := Color(0.05, 0.06, 0.06, 0.88)
		var ring_white := Color(0.95, 0.96, 0.94, 0.82)
		var rim_col := Color(0.10, 0.12, 0.11, 0.72)
		var hud_bright := Color(0.92, 0.94, 0.90, 0.86)
		var hud_soft := Color(0.84, 0.88, 0.83, 0.72)

		# Kilatan ledakan tipis khusus di dalam lingkaran kaca optik
		if blast_flash > 0.01:
			draw_circle(center, radius, Color(1.0, 0.90, 0.68, blast_flash * 0.10))

		# 1. GARIS SILANG UTAMA TIPIS (TERPOTONG RAPI DI TEPI LENSA BULAT)
		draw_line(Vector2(center.x - radius, center.y), Vector2(center.x + radius, center.y), etch_main, 1.0, true)
		draw_line(Vector2(center.x, center.y - radius), Vector2(center.x, center.y + radius), etch_main, 1.0, true)

		# 2. SKALA MIL HORIZONTAL (8, 16, 24, 32 DI KIRI & KANAN)
		var mil_px: float = clampf(radius * 0.0195, 5.0, 9.0)
		var sides: Array[float] = [-1.0, 1.0]
		for side: float in sides:
			for mil: int in range(4, 37, 4):
				var tx: float = center.x + side * float(mil) * mil_px
				if absf(tx - center.x) > radius - 14.0:
					continue
				var is_major: bool = (mil % 8) == 0
				var tick_len: float = 12.0 if is_major else 6.0
				draw_line(Vector2(tx, center.y - tick_len), Vector2(tx, center.y + tick_len), etch_main if is_major else etch_fine, 1.0, true)
				if is_major and mil <= 32 and font != null:
					draw_string(font, Vector2(tx - 12.0, center.y - tick_len - 6.0), str(mil), HORIZONTAL_ALIGNMENT_CENTER, 24.0, 11, etch_text)

		# 3. TANGGA JARAK VERTIKAL (4, 8, 12 ... 60) DI DALAM LENSA BULAT
		var step_2_px: float = clampf(radius * 0.032, 8.0, 14.0)
		var left_col_x: float = center.x - 24.0 * mil_px
		for unit: int in range(2, 62, 2):
			var ty: float = center.y + (float(unit) * 0.5) * step_2_px
			var dy: float = ty - center.y
			if dy > radius - 16.0:
				break
			var is_major: bool = (unit % 4) == 0
			var half_tick: float = 6.5 if is_major else 3.5
			draw_line(Vector2(center.x - half_tick, ty), Vector2(center.x + half_tick, ty), etch_main if is_major else etch_fine, 1.0, true)

			if is_major:
				var chord_half: float = sqrt(maxf(0.0, radius * radius - dy * dy))
				var inner_left: float = center.x - chord_half + 14.0
				var bar_start_x: float = maxf(inner_left + 26.0, left_col_x - 28.0)
				var bar_end_x: float = left_col_x + (14.0 if (unit % 8) == 0 else 4.0)
				if bar_end_x > bar_start_x + 4.0 and bar_end_x < center.x - 16.0:
					draw_line(Vector2(bar_start_x, ty), Vector2(bar_end_x, ty), etch_fine, 1.0, true)
				if font != null and (bar_start_x - 26.0) >= inner_left:
					draw_string(font, Vector2(bar_start_x - 28.0, ty + 4.0), str(unit), HORIZONTAL_ALIGNMENT_RIGHT, 24.0, 11, etch_text)

		# 4. GARIS BINGKAI LENSA BULAT HALUS
		draw_arc(center, radius, 0.0, TAU, 128, rim_col, 1.5, true)

		# 5. CINCIN BIDIK PUTIH TIPIS (WAR THUNDER MOUSE AIM CIRCLE)
		var aim_center: Vector2 = center + reticle_offset
		draw_arc(aim_center, 17.5, 0.0, TAU, 56, ring_white, 1.2, true)
		draw_circle(aim_center, 1.3, ring_white)

		# 6. KOMPAS ATAS TIPIS (DINAMIS MENGIKUTI YAW TURRET)
		var compass_y: float = 24.0
		var compass_half_w: float = minf(w * 0.30, 260.0)
		var px_per_deg: float = 10.5
		var base_deg: float = fposmod(heading_deg, 360.0)
		var center_deg_int: int = int(floor(base_deg))
		for offset: int in range(-28, 29):
			var deg_val: int = center_deg_int + offset
			var delta_deg: float = float(deg_val) - base_deg
			var cx: float = center.x + delta_deg * px_per_deg
			if absf(cx - center.x) > compass_half_w:
				continue
			var wrapped: int = posmod(deg_val, 360)
			var is_cardinal: bool = (wrapped % 90) == 0
			var is_ten: bool = (wrapped % 10) == 0
			var is_five: bool = (wrapped % 5) == 0
			if not is_five:
				continue
			var tick_h: float = 8.0 if (is_cardinal or is_ten) else 4.5
			var alpha_fade: float = clampf(1.0 - absf(cx - center.x) / compass_half_w, 0.0, 1.0)
			var tick_col := Color(hud_bright.r, hud_bright.g, hud_bright.b, alpha_fade * 0.80)
			draw_line(Vector2(cx, compass_y), Vector2(cx, compass_y + tick_h), tick_col, 1.0, true)
			if font != null and (is_cardinal or is_ten):
				var label: String = str(wrapped)
				match wrapped:
					0:
						label = "N"
					90:
						label = "E"
					180:
						label = "S"
					270:
						label = "W"
				draw_string(font, Vector2(cx - 16.0, compass_y - 5.0), label, HORIZONTAL_ALIGNMENT_CENTER, 32.0, 11, tick_col)

		draw_line(Vector2(center.x - 5.0, compass_y + 15.0), Vector2(center.x, compass_y + 9.0), hud_bright, 1.1, true)
		draw_line(Vector2(center.x + 5.0, compass_y + 15.0), Vector2(center.x, compass_y + 9.0), hud_bright, 1.1, true)

		# 7. INFO AMUNISI & KONTROL MINIMALIS DI SUDUT BAWAH
		if font != null:
			draw_string(font, Vector2(26.0, h - 32.0), "8.8 CM FLAK 36", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, hud_bright)
			var ammo_text: String = "OUT OF AMMO  |  BUY IN INVENTORY" if ammo_count <= 0 else "SHELLS: %02d" % ammo_count
			draw_string(font, Vector2(26.0, h - 14.0), ammo_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, hud_soft)
			draw_string(font, Vector2(w - 230.0, h - 18.0), "LMB FIRE   |   RMB UNSCOPE", HORIZONTAL_ALIGNMENT_RIGHT, 204.0, 12, hud_soft)
			
func configure(player_ref: Node3D, world_ref: Node3D, sfx_ref: Node) -> void:
	player = player_ref
	world_root = world_ref
	sfx = sfx_ref

func _ready() -> void:
	_resolve_model_nodes()
	_build_camera_and_scope()
	_ready_for_use = is_instance_valid(turret_pivot) and is_instance_valid(elevation_pivot) and is_instance_valid(muzzle_marker) and is_instance_valid(player) and is_instance_valid(player.get("camera"))
	if is_instance_valid(player):
		var initial_player_camera := player.get("camera") as Camera3D
		if is_instance_valid(initial_player_camera):
			_player_camera_original_cull_mask = initial_player_camera.cull_mask
	if is_instance_valid(player) and player.has_signal("weapon_changed"):
		var weapon_callback := Callable(self, "_on_player_weapon_changed")
		if not player.is_connected("weapon_changed", weapon_callback):
			player.connect("weapon_changed", weapon_callback)
	if not _ready_for_use:
		push_warning("[Flak88] Station setup incomplete; check imported pivot, sight camera and muzzle node names.")
	elif int(player.get("current_index")) == 8:
		activate()
	set_process(true)
	set_physics_process(true)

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
		camera.fov = SCOPE_FOV_BASE
		camera.near = 0.12
		camera.far = 900.0
		camera.cull_mask = 1
		_scope_camera_base_position = camera.position
		_scope_camera_base_rotation = camera.rotation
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
		camera.fov = SCOPE_FOV_BASE
		camera.near = 0.08
		camera.far = 900.0
		camera.cull_mask = 1
		turret_pivot.add_child(camera)
		_scope_camera_base_position = camera.position
		_scope_camera_base_rotation = camera.rotation
	if is_instance_valid(camera):
		camera.current = false
	_scope_layer = CanvasLayer.new()
	_scope_layer.name = "Flak88OpticalScope"
	_scope_layer.layer = 40
	add_child(_scope_layer)

	# Masker hitam optik bulat + bayangan eye-relief halus di tepi dalam lensa
	var mask := ColorRect.new()
	mask.set_anchors_preset(Control.PRESET_FULL_RECT)
	mask.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mask_shader := Shader.new()
	mask_shader.code = """
shader_type canvas_item;
uniform float aspect_ratio = 1.777;
uniform float scope_radius = 0.44;
void fragment() {
	vec2 p = UV - vec2(0.5);
	p.x *= aspect_ratio;
	float d = length(p);
	if (d > scope_radius) {
		COLOR = vec4(0.0, 0.0, 0.0, 1.0);
	} else {
		float tube_shadow = smoothstep(scope_radius - 0.045, scope_radius, d) * 0.55;
		COLOR = vec4(0.006, 0.012, 0.008, 0.08 + tube_shadow);
	}
}
"""
	_scope_mask_material = ShaderMaterial.new()
	_scope_mask_material.shader = mask_shader
	var viewport_size: Vector2 = get_viewport().get_visible_rect().size
	_scope_mask_material.set_shader_parameter("aspect_ratio", viewport_size.x / maxf(viewport_size.y, 1.0))
	_scope_mask_material.set_shader_parameter("scope_radius", 0.44)
	mask.material = _scope_mask_material
	_scope_layer.add_child(mask)

	_scope_overlay = ScopeOverlay.new()
	_scope_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_scope_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_scope_layer.add_child(_scope_overlay)
	_scope_layer.visible = false

func _on_player_weapon_changed(_weapon: Dictionary, index: int) -> void:
	if index == 8:
		activate()
	elif _active:
		deactivate()

func _unhandled_input(event: InputEvent) -> void:
	if not _ready_for_use or not _active:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		_fire_requires_release = false
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var motion := event as InputEventMouseMotion
		_yaw_target = wrapf(_yaw_target - motion.relative.x * AIM_SENSITIVITY, -PI, PI)
		_pitch_target = clampf(_pitch_target - motion.relative.y * AIM_SENSITIVITY, deg_to_rad(-7.0), deg_to_rad(76.0))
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

func _process(delta: float) -> void:
	if not _active:
		return
	var dt := minf(delta, 0.05)
	_fire_cooldown = maxf(0.0, _fire_cooldown - dt)
	_ammo = _get_shared_ammo()
	_reticle_offset = _reticle_offset.lerp(Vector2.ZERO, 1.0 - exp(-7.2 * dt))

	# Underdamped 3-axis recoil spring (pitch + horizontal yaw + roll) ala War Thunder
	var recoil_accel := -_scope_recoil_offset * SCOPE_RECOIL_STIFFNESS - _scope_recoil_velocity * SCOPE_RECOIL_DAMPING
	_scope_recoil_velocity += recoil_accel * dt
	_scope_recoil_offset += _scope_recoil_velocity * dt
	if _scope_recoil_offset.length_squared() < 0.000001 and _scope_recoil_velocity.length_squared() < 0.0001:
		_scope_recoil_offset = Vector3.ZERO
		_scope_recoil_velocity = Vector3.ZERO

	# Blast vibration + eye-relief punch + FOV pulse decay
	_scope_fov_offset = lerpf(_scope_fov_offset, 0.0, 1.0 - exp(-11.0 * dt))
	_scope_eye_punch = lerpf(_scope_eye_punch, 0.0, 1.0 - exp(-12.5 * dt))
	var shake_angles := Vector3.ZERO
	var flash_ratio := 0.0
	if _scope_shake_time > 0.0:
		_scope_shake_time = maxf(0.0, _scope_shake_time - dt)
		var norm := _scope_shake_time / SCOPE_BLAST_SHAKE_DURATION
		flash_ratio = norm * norm
		var shake_amp := deg_to_rad(0.22) * norm
		shake_angles = Vector3(
			randf_range(-shake_amp, shake_amp),
			randf_range(-shake_amp * 1.15, shake_amp * 1.15),
			randf_range(-shake_amp * 0.85, shake_amp * 0.85)
		)

	_yaw_current = lerp_angle(_yaw_current, _yaw_target, 1.0 - exp(-13.0 * dt))
	_pitch_current = lerpf(_pitch_current, _pitch_target, 1.0 - exp(-13.0 * dt))
	if is_instance_valid(turret_pivot):
		turret_pivot.rotation = _turret_base_rotation + Vector3(0.0, _yaw_current, 0.0)
	if is_instance_valid(elevation_pivot):
		elevation_pivot.rotation = _elevation_base_rotation + Vector3(_pitch_current, 0.0, 0.0)
		
	if _scoped and is_instance_valid(_scope_mask_material):
		var vp_size: Vector2 = get_viewport().get_visible_rect().size
		_scope_mask_material.set_shader_parameter("aspect_ratio", vp_size.x / maxf(vp_size.y, 1.0))

	if is_instance_valid(_scope_overlay):
		_scope_overlay.reticle_offset = _reticle_offset
		_scope_overlay.ammo_count = _ammo
		_scope_overlay.blast_flash = flash_ratio
		if is_instance_valid(turret_pivot):
			_scope_overlay.heading_deg = fposmod(-rad_to_deg(turret_pivot.global_rotation.y), 360.0)
		_scope_overlay.queue_redraw()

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
		camera.fov = SCOPE_FOV_BASE + _scope_fov_offset

	# Keep normal player camera aligned (plus lighter dynamic kick while hip-firing)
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
	if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and _fire_cooldown <= 0.0 and not _fire_requires_release:
		_fire_shell()

func _reset_recoil_state() -> void:
	_scope_recoil_offset = Vector3.ZERO
	_scope_recoil_velocity = Vector3.ZERO
	_scope_fov_offset = 0.0
	_scope_eye_punch = 0.0
	_scope_shake_time = 0.0
	_reticle_offset = Vector2.ZERO
	if is_instance_valid(camera):
		camera.position = _scope_camera_base_position
		camera.rotation = _scope_camera_base_rotation
		camera.fov = SCOPE_FOV_BASE

func activate() -> void:
	if not _ready_for_use or _active:
		return
	_fire_requires_release = false
	_active = true
	_scoped = false
	_yaw_target = 0.0
	_pitch_target = 0.0
	_yaw_current = 0.0
	_pitch_current = 0.0
	_reset_recoil_state()
	var player_camera := player.get("camera") as Camera3D
	if is_instance_valid(player_camera):
		player_camera.cull_mask = _player_camera_original_cull_mask | 2
		player_camera.make_current()
	_scope_layer.visible = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _set_scoped(value: bool) -> void:
	if not _active or _scoped == value:
		return
	_scoped = value
	_scope_layer.visible = _scoped
	if _scoped:
		if is_instance_valid(camera):
			camera.make_current()
	else:
		var player_camera := player.get("camera") as Camera3D if is_instance_valid(player) else null
		if is_instance_valid(player_camera):
			player_camera.make_current()

func deactivate() -> void:
	if not _active:
		return
	_active = false
	_scoped = false
	_reset_recoil_state()
	_scope_layer.visible = false
	var player_camera := player.get("camera") as Camera3D if is_instance_valid(player) else null
	if is_instance_valid(player_camera):
		player_camera.cull_mask = _player_camera_original_cull_mask
		player_camera.make_current()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _fire_shell() -> void:
	if not _active or _fire_cooldown > 0.0:
		return
	_ammo = _get_shared_ammo()
	if _ammo <= 0:
		_fire_requires_release = true
		return
	if not is_instance_valid(muzzle_marker) or not is_instance_valid(world_root):
		return
	var direction := -muzzle_marker.global_transform.basis.z.normalized()
	if direction.length_squared() < 0.5:
		return
	if not player.has_method("consume_weapon_ammo") or not bool(player.call("consume_weapon_ammo", 8, 1)):
		_ammo = _get_shared_ammo()
		_fire_requires_release = true
		return
	_ammo = _get_shared_ammo()
	if _ammo <= 0:
		_fire_requires_release = true
	_fire_cooldown = FIRE_INTERVAL

	var projectile := ProjectileScript.acquire(world_root, false, false, false, true)
	if not is_instance_valid(projectile):
		if player.has_method("add_ammo"):
			player.call("add_ammo", 8, 1)
		_ammo = _get_shared_ammo()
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
		PROJECTILE_SPEED,
		PROJECTILE_DAMAGE,
		FLAK88_SPLASH_RADIUS,
		ARMOR_PENETRATION,
		0.0,
		null,
		Color(1.0, 0.84, 0.50),
		false,
		0.0,
		false,
		false,
		false,
		false,
		true
	)
	_play_recoil()
	VFX.spawn_muzzle_sparks(world_root, muzzle_marker.global_position, direction, "cannon")
	VFX.spawn_muzzle_smoke(world_root, muzzle_marker.global_position)
	if is_instance_valid(sfx) and sfx.has_method("play"):
		sfx.call("play", "flak88", -1.0, 0.012)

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

	var pitch_peak := deg_to_rad(randf_range(SCOPE_PITCH_KICK_DEG_MIN, SCOPE_PITCH_KICK_DEG_MAX))
	var yaw_peak := horiz_sign * deg_to_rad(randf_range(SCOPE_YAW_KICK_DEG_MIN, SCOPE_YAW_KICK_DEG_MAX))
	var roll_peak := -horiz_sign * deg_to_rad(randf_range(SCOPE_ROLL_KICK_DEG_MIN, SCOPE_ROLL_KICK_DEG_MAX))

	const VEL_GAIN := 16.5
	_scope_recoil_velocity += Vector3(
		pitch_peak * VEL_GAIN,
		yaw_peak * VEL_GAIN,
		roll_peak * VEL_GAIN
	)
	_scope_shake_time = SCOPE_BLAST_SHAKE_DURATION
	if _scoped:
		_scope_fov_offset = SCOPE_FOV_KICK
		_scope_eye_punch = SCOPE_EYE_PUNCH_Z
		_reticle_offset += Vector2(
			-horiz_sign * randf_range(14.0, 22.0),
			randf_range(12.0, 18.0)
		)
		_reticle_offset.x = clampf(_reticle_offset.x, -44.0, 44.0)
		_reticle_offset.y = clampf(_reticle_offset.y, -44.0, 44.0)

func _set_recoil_amount(value: float) -> void:
	_recoil_amount = value
	if is_instance_valid(recoil_pivot):
		recoil_pivot.position = _recoil_base_position + Vector3(0.0, 0.0, _recoil_amount)

func _get_shared_ammo() -> int:
	if not is_instance_valid(player):
		return 0
	var weapon_list: Array = player.get("weapons")
	if weapon_list.size() <= 8 or typeof(weapon_list[8]) != TYPE_DICTIONARY:
		return 0
	var flak_weapon: Dictionary = weapon_list[8]
	return maxi(0, int(flak_weapon.get("ammo", 0)))

func _is_same_or_related(a: Node, b: Node) -> bool:
	if not is_instance_valid(a) or not is_instance_valid(b):
		return false
	return a == b or a.is_ancestor_of(b) or b.is_ancestor_of(a)

func _get_target_hp(target: Node3D) -> float:
	for prop in ["hp", "health", "current_hp"]:
		var val: Variant = target.get(prop)
		if val != null and (val is float or val is int):
			return float(val)
	return -1.0

func _call_take_damage_safe(target: Node3D, amount: float, armor_pen: float, impact_pos: Vector3) -> void:
	if not target.has_method("take_damage"):
		return
	var arg_count := -1
	for m in target.get_method_list():
		if String(m.get("name", "")) == "take_damage":
			var args: Array = m.get("args", [])
			arg_count = args.size()
			break
	match arg_count:
		1:
			target.call("take_damage", amount)
		2:
			target.call("take_damage", amount, armor_pen)
		3:
			target.call("take_damage", amount, armor_pen, impact_pos)
		4:
			target.call("take_damage", amount, armor_pen, impact_pos, "flak88")
		_:
			target.call("take_damage", amount, armor_pen, impact_pos)

func _on_projectile_exploded(impact_pos: Vector3, radius: float, damage: float, armor_pen: float, _airburst: bool, direct_target: Node, _proximity: bool, shot_token: String) -> void:
	var blast_radius := maxf(radius, FLAK88_SPLASH_RADIUS)
	var seen_ids := {}
	var candidates: Array[Node] = []
	for group_name in ["enemies", "helicopters"]:
		for node in get_tree().get_nodes_in_group(group_name):
			if not is_instance_valid(node):
				continue
			var nid := node.get_instance_id()
			if not seen_ids.has(nid):
				seen_ids[nid] = true
				candidates.append(node)

	for candidate in candidates:
		if not is_instance_valid(candidate) or not (candidate is Node3D):
			continue
		var target := candidate as Node3D
		if not target.is_inside_tree() or target.is_queued_for_deletion():
			continue
		if target.has_method("is_combat_targetable") and not bool(target.call("is_combat_targetable")):
			continue

		var hp_before := _get_target_hp(target)
		if hp_before >= 0.0 and hp_before <= 0.0:
			continue

		var is_direct := _is_same_or_related(target, direct_target)
		var enemy_type_value: Variant = target.get("enemy_type")
		var is_helicopter := target.is_in_group("helicopters") or (enemy_type_value != null and int(enemy_type_value) == 3)
		var target_center := target.global_position + (Vector3.ZERO if is_helicopter else Vector3(0.0, 1.0, 0.0))
		var distance := 0.0 if is_direct else target_center.distance_to(impact_pos)
		if not is_direct and distance > blast_radius:
			continue

		var falloff := 1.0 if is_direct else lerpf(0.20, 0.78, 1.0 - clampf(distance / blast_radius, 0.0, 1.0))

		if target.has_method("apply_flak88_hit"):
			if is_direct or falloff >= FLAK88_EFFECTIVE_SPLASH_FALLOFF:
				target.call("apply_flak88_hit", shot_token, impact_pos)
			continue

		var applied_damage := damage * falloff
		var is_heli_lethal := is_helicopter and (is_direct or distance <= FLAK88_HELI_KILL_RADIUS)
		var effective_hp := maxf(hp_before, 1000.0)

		if is_heli_lethal:
			applied_damage = maxf(applied_damage, effective_hp * 25.0)
		elif is_direct and enemy_type_value != null and int(enemy_type_value) == 1:
			applied_damage = maxf(applied_damage, effective_hp * 1.35)

		if target.has_method("apply_weapon_damage"):
			target.call("apply_weapon_damage", applied_damage, armor_pen, "flak88_station", impact_pos)
			if is_heli_lethal and is_instance_valid(target) and not target.is_queued_for_deletion():
				var hp_mid := _get_target_hp(target)
				if hp_mid > 0.0:
					target.call("apply_weapon_damage", applied_damage, 1.0, "flak", impact_pos)
				if is_instance_valid(target) and not target.is_queued_for_deletion() and _get_target_hp(target) > 0.0:
					_call_take_damage_safe(target, applied_damage, 1.0, impact_pos)
		elif target.has_method("take_damage"):
			_call_take_damage_safe(target, applied_damage, armor_pen, impact_pos)

		if is_helicopter:
			var hp_after := _get_target_hp(target) if is_instance_valid(target) else 0.0
			print("[Flak88] Heli hit | direct=%s dist=%.1fm hp: %.1f -> %.1f" % [str(is_direct), distance, hp_before, hp_after])
