class_name LeopardTankController
extends CharacterBody3D

# ==============================================================================
# LEOPARD 2A7A1 / 2A7+ — MAIN TANK CONTROLLER (MODULAR ARCHITECTURE)
# ==============================================================================

const VFX = preload("res://scripts/vfx.gd")
const LeopardAmmoData = preload("res://scripts/leopard/config/leopard_ammo_data.gd")
const LeopardConfig = preload("res://scripts/leopard/config/leopard_config.gd")
const LeopardVfxController = preload("res://scripts/leopard/vfx/leopard_vfx_controller.gd")
const LeopardBallistics = preload("res://scripts/leopard/combat/leopard_ballistics.gd")
const LeopardArmorProbe = preload("res://scripts/leopard/combat/leopard_armor_probe.gd")
const LeopardDriveController = preload("res://scripts/leopard/movement/leopard_drive_controller.gd")
const LeopardModelBuilder = preload("res://scripts/leopard/visuals/leopard_model_builder.gd")
const LeopardOpticsAndHud = preload("res://scripts/leopard/ui/leopard_optics_and_hud.gd")

signal hit_confirmed(is_kill: bool)
signal tank_destroyed()

@export var tank_visual_scale: float = 1.0
@export var commander_cam_offset: Vector3 = Vector3(0.0, 3.6, 10.5)
@export var scope_eye_offset: Vector3 = Vector3(0.0, 0.0, -0.45)

var world_root: Node3D = null
var terrain: Node3D = null
var sfx: Node = null
var shell_pool: Node = null
var damage_multiplier: float = 1.0
var is_beachhead_map: bool = false

var max_hp: float = 280.0
var hp: float = 280.0
var _tracks_disabled_timer: float = 0.0
var _engine_damaged_timer: float = 0.0
var _engine_smoke_timer: float = 0.0
var _forward_speed: float = 0.0
var _hull_yaw: float = 0.0
var _target_ground_pitch: float = 0.0
var _target_ground_roll: float = 0.0
var _terrain_align_timer: float = 0.0
var _cached_ground_normal: Vector3 = Vector3.UP

var model_root: Node3D = null
var turret_pivot: Node3D = null
var elevation_pivot: Node3D = null
var recoil_pivot: Node3D = null
var muzzle_marker: Node3D = null
var sight_anchor: Node3D = null
var commander_anchor: Node3D = null
var exhaust_left: Node3D = null
var exhaust_right: Node3D = null

var scope_camera: Camera3D = null
var commander_camera: Camera3D = null
var _turret_base_rotation: Vector3 = Vector3.ZERO
var _elevation_base_rotation: Vector3 = Vector3.ZERO
var _recoil_base_position: Vector3 = Vector3.ZERO

var _active: bool = false
var _ready_for_use: bool = false
var _yaw_target: float = 0.0
var _pitch_target: float = 0.0
var _yaw_current: float = 0.0
var _pitch_current: float = 0.0
var _fire_cooldown: float = 0.0
var _fire_requires_release: bool = false
var _recoil_amount: float = 0.0
var _recoil_tween: Tween = null

var ammo_stock: Dictionary = LeopardAmmoData.create_default_stock()
var active_ammo_type: String = "AP"
var _ammo_selector_open: bool = false
var _ammo_selector_index: int = 0
var _ammo_switch_timer: float = 0.0
var _pending_ammo_type: String = ""
var _hit_feedback_text: String = ""
var _hit_feedback_color: Color = Color.WHITE
var _hit_feedback_timer: float = 0.0

var _vfx: LeopardVfxController = null
var _ballistics: LeopardBallistics = null
var _armor_probe: LeopardArmorProbe = LeopardArmorProbe.new()
var _optics_hud: LeopardOpticsAndHud = LeopardOpticsAndHud.new()

static func prewarm_fx_resources() -> void:
	LeopardVfxController.ensure_resources()

func configure(world_ref: Node3D, terrain_ref: Node3D, sfx_ref: Node, shell_pool_ref: Node, spawn_pos: Vector3, initial_yaw: float, beachhead: bool = false) -> void:
	world_root = world_ref
	terrain = terrain_ref
	sfx = sfx_ref
	shell_pool = shell_pool_ref
	is_beachhead_map = beachhead
	_hull_yaw = initial_yaw
	global_position = spawn_pos
	rotation = Vector3(0.0, initial_yaw, 0.0)

func _ready() -> void:
	collision_layer = 4
	collision_mask = 0
	add_to_group("player_tank")
	LeopardVfxController.ensure_resources()
	_optics_hud.init_ammo_slot_entries(ammo_stock)

	var built: Dictionary = LeopardModelBuilder.build_model_and_collider(self, tank_visual_scale)
	model_root = built["model_root"] as Node3D
	turret_pivot = built["turret_pivot"] as Node3D
	elevation_pivot = built["elevation_pivot"] as Node3D
	recoil_pivot = built["recoil_pivot"] as Node3D
	muzzle_marker = built["muzzle_marker"] as Node3D
	sight_anchor = built["sight_anchor"] as Node3D
	commander_anchor = built["commander_anchor"] as Node3D
	exhaust_left = built["exhaust_left"] as Node3D
	exhaust_right = built["exhaust_right"] as Node3D
	if is_instance_valid(turret_pivot):
		_turret_base_rotation = turret_pivot.rotation
	if is_instance_valid(elevation_pivot):
		_elevation_base_rotation = elevation_pivot.rotation
	if is_instance_valid(recoil_pivot):
		_recoil_base_position = recoil_pivot.position

	_optics_hud.build_cameras_and_ui(self, sight_anchor, elevation_pivot, turret_pivot, scope_eye_offset, commander_cam_offset, tank_visual_scale)
	scope_camera = _optics_hud.scope_camera
	commander_camera = _optics_hud.commander_camera

	_vfx = LeopardVfxController.new()
	_vfx.name = "LeopardVfxController"
	add_child(_vfx)
	_vfx.setup(world_root, muzzle_marker)

	_ballistics = LeopardBallistics.new()
	_ballistics.setup(
		self,
		world_root,
		sfx,
		Callable(self, "_sample_terrain_height"),
		Callable(self, "_emit_hit_confirmed"),
		Callable(self, "_push_hit_feedback")
	)

	_snap_to_terrain_immediate()
	_ready_for_use = is_instance_valid(turret_pivot) and is_instance_valid(elevation_pivot) and is_instance_valid(muzzle_marker)
	if not _ready_for_use:
		push_warning("[Leopard2A7A1] Beberapa pivot/marker tidak ditemukan di Tank_Leopard_2A7A1.glb.")
	set_process_input(true)
	set_process_unhandled_input(true)
	set_process(true)
	set_physics_process(true)

func _exit_tree() -> void:
	if is_instance_valid(_vfx):
		_vfx.destroy()
	if _ballistics != null:
		_ballistics.destroy()

# ==============================================================================
# PUBLIC API (DIPANGGIL LEOPARD_SESSION_BRIDGE / SHOP_ECONOMY / MAIN.GD)
# ==============================================================================
func is_active() -> bool:
	return _active

func activate() -> bool:
	if not _ready_for_use or hp <= 0.0:
		return false
	if _active:
		return true
	_active = true
	_ammo_selector_open = false
	_ammo_switch_timer = 0.0
	_pending_ammo_type = ""
	_fire_requires_release = true
	_reset_recoil_state()
	_snap_to_terrain_immediate()
	_optics_hud.on_activate(model_root)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	return true

func deactivate() -> void:
	if not _active:
		return
	_active = false
	_ammo_selector_open = false
	_ammo_switch_timer = 0.0
	_pending_ammo_type = ""
	_forward_speed = 0.0
	_reset_recoil_state()
	_optics_hud.on_deactivate(model_root)

func repair_full() -> void:
	hp = max_hp
	_tracks_disabled_timer = 0.0
	_engine_damaged_timer = 0.0

func get_ammo_stock() -> Dictionary:
	return ammo_stock.duplicate()

func get_active_ammo() -> String:
	return active_ammo_type

func add_ammo(ammo_id: String, quantity: int) -> void:
	if quantity <= 0 or not ammo_stock.has(ammo_id):
		return
	ammo_stock[ammo_id] = maxi(0, int(ammo_stock[ammo_id]) + quantity)

func get_ammo_save_data() -> Dictionary:
	return {"stock": ammo_stock.duplicate(), "active": active_ammo_type}

func load_ammo_save_data(data: Dictionary) -> void:
	ammo_stock = LeopardAmmoData.create_default_stock()
	var saved_stock: Variant = data.get("stock", null)
	if typeof(saved_stock) == TYPE_DICTIONARY:
		for aid in LeopardAmmoData.AMMO_ORDER:
			if saved_stock.has(aid):
				ammo_stock[aid] = maxi(0, int(saved_stock[aid]))
	var saved_active: String = str(data.get("active", "AP"))
	active_ammo_type = saved_active if ammo_stock.has(saved_active) else "AP"

func apply_incoming_enemy_hit(raw_damage: float, source_pos: Vector3) -> Dictionary:
	if hp <= 0.0:
		return {"destroyed": false}
	var res: Dictionary = LeopardAmmoData.evaluate_incoming_hit_on_leopard(self, source_pos, raw_damage)
	var final_dmg: float = float(res["final_damage"])
	var outcome: String = str(res["outcome"])
	var zone: String = str(res["zone"])
	var mod_hit: String = str(res["module_hit"])

	if outcome == "RICOCHET":
		if is_instance_valid(sfx) and sfx.has_method("play"):
			sfx.call("play", "ricochet", -6.0, 0.08)
		if _active:
			_push_hit_feedback("ARMOR BLOCK! RICOCHET (%s)" % zone, Color(0.50, 0.92, 1.0), 1.4)
		return {"destroyed": false, "damage": 0.0}

	hp = maxf(0.0, hp - final_dmg)
	if mod_hit == "TRACKS":
		_tracks_disabled_timer = maxf(_tracks_disabled_timer, 5.0)
		if _active:
			_push_hit_feedback("WARNING: RANTAI PUTUS (5.0s)!", Color(1.0, 0.45, 0.22), 2.2)
	elif mod_hit == "ENGINE":
		_engine_damaged_timer = maxf(_engine_damaged_timer, 10.0)
		if _active:
			_push_hit_feedback("WARNING: MESIN RUSAK (-50% SPEED)!", Color(1.0, 0.65, 0.20), 2.2)

	if hp <= 0.0:
		if is_instance_valid(world_root):
			VFX.spawn_explosion(world_root, global_position + Vector3(0.0, 1.8, 0.0), 8.0)
		deactivate()
		tank_destroyed.emit()
		return {"destroyed": true, "damage": final_dmg}
	return {"destroyed": false, "damage": final_dmg}

# ==============================================================================
# INPUT HANDLING (MOUSE AIM, RMB SCOPE, [E] AMMO SWITCHER, SCROLL ZOOM)
# ==============================================================================
func _set_ammo_selector_open(open_state: bool) -> void:
	if _ammo_selector_open == open_state:
		return
	_ammo_selector_open = open_state
	if _ammo_selector_open:
		_ammo_selector_index = maxi(0, LeopardAmmoData.AMMO_ORDER.find(active_ammo_type))
	if is_instance_valid(sfx) and sfx.has_method("play"):
		sfx.call("play", "switch", -10.0, 0.04)

func _confirm_ammo_selection() -> void:
	var chosen: String = LeopardAmmoData.AMMO_ORDER[_ammo_selector_index]
	_set_ammo_selector_open(false)
	_fire_requires_release = true
	if chosen == active_ammo_type and _ammo_switch_timer <= 0.0:
		return
	if int(ammo_stock.get(chosen, 0)) <= 0:
		_push_hit_feedback("STOK 120MM %s HABIS!" % chosen, Color(1.0, 0.36, 0.28), 2.0)
		if is_instance_valid(sfx) and sfx.has_method("play"):
			sfx.call("play", "empty", -8.0, 0.05)
		return
	_pending_ammo_type = chosen
	_ammo_switch_timer = LeopardAmmoData.AMMO_SWITCH_TIME
	if is_instance_valid(sfx) and sfx.has_method("play"):
		sfx.call("play", "breech_reload", -3.0, 0.03)

func _input(event: InputEvent) -> void:
	if not _active or get_tree().paused:
		return

	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_E or event.physical_keycode == KEY_E:
			_set_ammo_selector_open(not _ammo_selector_open)
			get_viewport().set_input_as_handled()
			return
		if _ammo_selector_open:
			var ammo_count: int = LeopardAmmoData.AMMO_ORDER.size()
			if event.keycode == KEY_LEFT or event.physical_keycode == KEY_A:
				_ammo_selector_index = (_ammo_selector_index - 1 + ammo_count) % ammo_count
				get_viewport().set_input_as_handled()
				return
			elif event.keycode == KEY_RIGHT or event.physical_keycode == KEY_D:
				_ammo_selector_index = (_ammo_selector_index + 1) % ammo_count
				get_viewport().set_input_as_handled()
				return
			elif event.keycode == KEY_ENTER or event.keycode == KEY_KP_ENTER:
				_confirm_ammo_selection()
				get_viewport().set_input_as_handled()
				return

	if _ammo_selector_open:
		if event is InputEventMouseButton and event.pressed:
			var ammo_count: int = LeopardAmmoData.AMMO_ORDER.size()
			match event.button_index:
				MOUSE_BUTTON_WHEEL_UP:
					_ammo_selector_index = (_ammo_selector_index - 1 + ammo_count) % ammo_count
					get_viewport().set_input_as_handled()
				MOUSE_BUTTON_WHEEL_DOWN:
					_ammo_selector_index = (_ammo_selector_index + 1) % ammo_count
					get_viewport().set_input_as_handled()
				MOUSE_BUTTON_LEFT:
					_confirm_ammo_selection()
					get_viewport().set_input_as_handled()
				MOUSE_BUTTON_RIGHT:
					_set_ammo_selector_open(false)
					get_viewport().set_input_as_handled()
		return

	if _optics_hud.scoped and event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_optics_hud.step_zoom(1.0)
			get_viewport().set_input_as_handled()
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_optics_hud.step_zoom(-1.0)
			get_viewport().set_input_as_handled()

func _unhandled_input(event: InputEvent) -> void:
	if not _active or get_tree().paused:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		_fire_requires_release = false
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var motion: InputEventMouseMotion = event as InputEventMouseMotion
		var sens: float = LeopardConfig.AIM_SENSITIVITY * (clampf(2.8 / maxf(_optics_hud.scope_zoom_current, 1.0), 0.15, 1.0) if _optics_hud.scoped else 1.0)
		_yaw_target = wrapf(_yaw_target - motion.relative.x * sens, -PI, PI)
		_pitch_target = clampf(_pitch_target - motion.relative.y * sens, deg_to_rad(LeopardConfig.PITCH_MIN_DEG), deg_to_rad(LeopardConfig.PITCH_MAX_DEG))
		_optics_hud.add_aim_reticle_motion(motion.relative)
	elif event is InputEventMouseButton and event.pressed and not _ammo_selector_open:
		match event.button_index:
			MOUSE_BUTTON_LEFT:
				get_viewport().set_input_as_handled()
			MOUSE_BUTTON_RIGHT:
				_optics_hud.set_scoped(not _optics_hud.scoped, _active, model_root)
				get_viewport().set_input_as_handled()

# ==============================================================================
# DRIVING, TERRAIN ALIGNMENT, TURRET TRAVERSE & BALLISTICS UPDATE
# ==============================================================================
func _sample_terrain_height(x: float, z: float, allow_high_search: bool = false) -> float:
	return LeopardDriveController.sample_terrain_height(self, x, z, allow_high_search)

func _sample_terrain_normal(x: float, z: float) -> Vector3:
	return LeopardDriveController.sample_terrain_normal(self, x, z)

func _snap_to_terrain_immediate() -> void:
	LeopardDriveController.snap_to_terrain_immediate(self)

func _physics_process(delta: float) -> void:
	LeopardDriveController.step_physics(self, delta)

func _process(delta: float) -> void:
	var dt: float = minf(delta, 0.05)
	if is_instance_valid(_vfx):
		_vfx.update(dt)
	if not _active:
		return

	var paused_now: bool = get_tree().paused
	if paused_now and _ammo_selector_open:
		_set_ammo_selector_open(false)
	if not paused_now and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

	_fire_cooldown = maxf(0.0, _fire_cooldown - dt)
	if _hit_feedback_timer > 0.0:
		_hit_feedback_timer = maxf(0.0, _hit_feedback_timer - dt)

	if _ammo_switch_timer > 0.0:
		_ammo_switch_timer = maxf(0.0, _ammo_switch_timer - dt)
		if _ammo_switch_timer <= 0.0 and not _pending_ammo_type.is_empty():
			active_ammo_type = _pending_ammo_type
			_pending_ammo_type = ""
			_fire_cooldown = 0.0
			_push_hit_feedback("120MM [%s] SIAP TEMBAK!" % active_ammo_type, Color(0.42, 1.0, 0.56), 1.6)
			if is_instance_valid(sfx) and sfx.has_method("play"):
				sfx.call("play", "breech_reload", -2.0, 0.02)

	_armor_probe.update(dt, get_world_3d(), muzzle_marker, active_ammo_type)

	# Heavy Turret Traverse & Gun Elevation
	var yaw_speed: float = LeopardConfig.TURRET_YAW_SPEED_ADS if _optics_hud.scoped else LeopardConfig.TURRET_YAW_SPEED_HIP
	var pitch_speed: float = LeopardConfig.ELEVATION_PITCH_SPEED_ADS if _optics_hud.scoped else LeopardConfig.ELEVATION_PITCH_SPEED_HIP
	var yaw_diff: float = wrapf(_yaw_target - _yaw_current, -PI, PI)
	var pitch_diff: float = _pitch_target - _pitch_current
	_yaw_current = wrapf(_yaw_current + clampf(yaw_diff * (1.0 - exp(-6.0 * dt)), -yaw_speed * dt, yaw_speed * dt), -PI, PI)
	_pitch_current += clampf(pitch_diff * (1.0 - exp(-5.0 * dt)), -pitch_speed * dt, pitch_speed * dt)

	if is_instance_valid(turret_pivot):
		turret_pivot.rotation = _turret_base_rotation + Vector3(0.0, _yaw_current, 0.0)
	if is_instance_valid(elevation_pivot):
		elevation_pivot.rotation = _elevation_base_rotation + Vector3(_pitch_current, 0.0, 0.0)

	var vp_size: Vector2 = get_viewport().get_visible_rect().size
	var flash_ratio: float = _optics_hud.step_cameras(dt, vp_size)

	_optics_hud.update_overlays({
		"active": _active,
		"ui_visible": not paused_now,
		"vp_size": vp_size,
		"turret_pivot": turret_pivot,
		"muzzle_marker": muzzle_marker,
		"yaw_target": _yaw_target,
		"yaw_current": _yaw_current,
		"pitch_target": _pitch_target,
		"pitch_current": _pitch_current,
		"ammo_stock": ammo_stock,
		"active_ammo_type": active_ammo_type,
		"has_probe": _armor_probe.has_armor_probe,
		"probe_color": _armor_probe.armor_probe_color,
		"probe_text": _armor_probe.armor_probe_text,
		"range_m": _armor_probe.aim_range_m,
		"flash_ratio": flash_ratio,
		"selector_open": _ammo_selector_open,
		"selector_idx": _ammo_selector_index,
		"switch_timer": _ammo_switch_timer,
		"pending_ammo": _pending_ammo_type,
		"fire_cooldown": _fire_cooldown,
		"feedback_text": _hit_feedback_text if _hit_feedback_timer > 0.0 else "",
		"feedback_color": _hit_feedback_color,
		"tank_hp": hp,
		"tank_max_hp": max_hp,
		"speed_kmh": _forward_speed * 3.6,
		"tracks_down": _tracks_disabled_timer,
		"engine_down": _engine_damaged_timer,
	})

func _push_hit_feedback(msg: String, col: Color, duration: float = 2.4) -> void:
	_hit_feedback_text = msg
	_hit_feedback_color = col
	_hit_feedback_timer = duration

func _emit_hit_confirmed(is_kill: bool) -> void:
	hit_confirmed.emit(is_kill)

# ==============================================================================
# 120MM L/55A1 FIRING & BARREL RECOIL
# ==============================================================================
func _fire_120mm_shell() -> void:
	if not _active or _fire_cooldown > 0.0 or _ammo_switch_timer > 0.0:
		return
	var ammo_id: String = active_ammo_type
	var cur_qty: int = int(ammo_stock.get(ammo_id, 0))
	if cur_qty <= 0:
		_fire_requires_release = true
		_push_hit_feedback("PELURU 120MM %s HABIS! TEKAN [E] GANTI!" % ammo_id, Color(1.0, 0.36, 0.28), 2.0)
		return
	if not is_instance_valid(muzzle_marker) or not is_instance_valid(world_root):
		return

	var dir: Vector3 = (-muzzle_marker.global_transform.basis.z).normalized()
	if dir.length_squared() < 0.5:
		return

	ammo_stock[ammo_id] = cur_qty - 1
	if cur_qty - 1 <= 0:
		_fire_requires_release = true
	_fire_cooldown = LeopardConfig.FIRE_INTERVAL

	var spec: Dictionary = LeopardAmmoData.get_spec(ammo_id)
	var start_pos: Vector3 = muzzle_marker.global_position
	if _ballistics != null:
		_ballistics.spawn_shell(start_pos, dir, ammo_id, spec)

	_play_recoil()
	if is_instance_valid(_vfx):
		_vfx.trigger_muzzle_fire_burst(dir)
		_vfx.trigger_muzzle_smoke_burst(dir)
	VFX.spawn_muzzle_sparks(world_root, start_pos, dir, "cannon")
	if is_instance_valid(sfx) and sfx.has_method("play"):
		sfx.call("play", "flak88", -0.5, 0.015)

func _play_recoil() -> void:
	if is_instance_valid(recoil_pivot):
		if _recoil_tween != null and _recoil_tween.is_running():
			_recoil_tween.kill()
		var start_amount: float = _recoil_amount
		_recoil_tween = create_tween()
		_recoil_tween.tween_method(Callable(self, "_set_recoil_amount"), start_amount, 0.42, 0.075).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_recoil_tween.tween_interval(0.05)
		_recoil_tween.tween_method(Callable(self, "_set_recoil_amount"), 0.42, 0.0, 0.46).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_optics_hud.trigger_recoil_impulse()

func _set_recoil_amount(value: float) -> void:
	_recoil_amount = value
	if is_instance_valid(recoil_pivot):
		recoil_pivot.position = _recoil_base_position + Vector3(0.0, 0.0, _recoil_amount)

func _reset_recoil_state() -> void:
	_optics_hud.reset_recoil()
	if is_instance_valid(_vfx):
		_vfx.reset_barrel_smoke()
