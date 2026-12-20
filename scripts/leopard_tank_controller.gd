class_name LeopardTankController
extends CharacterBody3D

# ==============================================================================
# LEOPARD 2A7A1 / 2A7+ — MAIN TANK CONTROLLER (MODULAR ARCHITECTURE)
# ==============================================================================

const AssetLoader = preload("res://scripts/asset_loader.gd")
const VFX = preload("res://scripts/vfx.gd")
const EnemyScript = preload("res://scripts/enemy.gd")
const LeopardAmmoData = preload("res://scripts/leopard_ammo_data.gd")
const LeopardConfig = preload("res://scripts/leopard/config/leopard_config.gd")
const LeopardAmmoOverlayScript = preload("res://scripts/leopard/ui/leopard_ammo_overlay.gd")
const LeopardReticleOverlayScript = preload("res://scripts/leopard/ui/leopard_reticle_overlay.gd")
const LeopardScopeOverlayScript = preload("res://scripts/leopard/ui/leopard_scope_overlay.gd")
const LeopardVfxController = preload("res://scripts/leopard/vfx/leopard_vfx_controller.gd")
const LeopardBallistics = preload("res://scripts/leopard/combat/leopard_ballistics.gd")
const LeopardDriveController = preload("res://scripts/leopard/movement/leopard_drive_controller.gd")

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
var _scope_cam_base_pos: Vector3 = Vector3.ZERO
var _scope_cam_base_rot: Vector3 = Vector3.ZERO
var _cmd_cam_base_pos: Vector3 = Vector3.ZERO
var _cmd_cam_base_rot: Vector3 = Vector3.ZERO

var _active: bool = false
var _scoped: bool = false
var _ready_for_use: bool = false
var _yaw_target: float = 0.0
var _pitch_target: float = 0.0
var _yaw_current: float = 0.0
var _pitch_current: float = 0.0
var _reticle_offset: Vector2 = Vector2.ZERO
var _fire_cooldown: float = 0.0
var _fire_requires_release: bool = false
var _recoil_amount: float = 0.0
var _recoil_tween: Tween = null
var _scope_zoom_target: float = LeopardConfig.SCOPE_ZOOM_DEFAULT
var _scope_zoom_current: float = LeopardConfig.SCOPE_ZOOM_DEFAULT
var _scope_recoil_offset: Vector3 = Vector3.ZERO
var _scope_recoil_velocity: Vector3 = Vector3.ZERO
var _scope_fov_offset: float = 0.0
var _scope_eye_punch: float = 0.0
var _scope_shake_time: float = 0.0
var _last_horiz_sign: float = 1.0

var ammo_stock: Dictionary = LeopardAmmoData.create_default_stock()
var active_ammo_type: String = "AP"
var _ammo_selector_open: bool = false
var _ammo_selector_index: int = 0
var _ammo_switch_timer: float = 0.0
var _pending_ammo_type: String = ""
var _hit_feedback_text: String = ""
var _hit_feedback_color: Color = Color.WHITE
var _hit_feedback_timer: float = 0.0
var _pen_probe_timer: float = 0.0
var _has_armor_probe: bool = false
var _armor_probe_color: Color = Color(0.28, 0.98, 0.45, 0.94)
var _armor_probe_text: String = ""
var _aim_range_m: float = 0.0
var _ammo_slot_entries: Array = []

var _cmd_reticle_layer: CanvasLayer = null
var _cmd_reticle_overlay: LeopardReticleOverlayScript = null
var _scope_layer: CanvasLayer = null
var _scope_overlay: LeopardScopeOverlayScript = null
var _scope_mask_material: ShaderMaterial = null
var _ammo_hud_layer: CanvasLayer = null
var _ammo_hud_overlay: LeopardAmmoOverlayScript = null
var _vfx: LeopardVfxController = null
var _ballistics: LeopardBallistics = null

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
	_init_ammo_slot_entries()
	_build_tank_model_and_collider()
	_build_cameras_and_ui()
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

func _init_ammo_slot_entries() -> void:
	_ammo_slot_entries.clear()
	for aid in LeopardAmmoData.AMMO_ORDER:
		var spec: Dictionary = LeopardAmmoData.get_spec(aid)
		_ammo_slot_entries.append({
			"id": aid,
			"qty": int(ammo_stock.get(aid, 0)),
			"badge_color": spec["badge_color"],
			"icon": LeopardAmmoData.get_icon(aid),
		})

func _build_tank_model_and_collider() -> void:
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(5.0, 3.8, 9.8)
	col.shape = box
	col.position = Vector3(0.0, 1.9, 0.0)
	add_child(col)

	model_root = Node3D.new()
	model_root.name = "LeopardModelRoot"
	add_child(model_root)

	var loaded: bool = false
	var glb_path: String = "res://assets/models/vehicles/Tank_Leopard_2A7A1.glb"
	if ResourceLoader.exists(glb_path):
		var packed := load(glb_path) as PackedScene
		if packed != null:
			var inst := packed.instantiate()
			if inst != null:
				model_root.add_child(inst)
				loaded = true
	if not loaded:
		loaded = AssetLoader.try_add_model(model_root, "vehicles", "Tank_Leopard_2A7A1", 4.0)
	if not loaded:
		push_warning("[Leopard2A7A1] Gagal memuat res://assets/models/vehicles/Tank_Leopard_2A7A1.glb!")
		return

	turret_pivot = model_root.find_child("Turret_Pivot", true, false) as Node3D
	elevation_pivot = model_root.find_child("Gun_Elevation_Pivot", true, false) as Node3D
	recoil_pivot = model_root.find_child("Barrel_Recoil_Pivot", true, false) as Node3D
	muzzle_marker = model_root.find_child("Muzzle_120mm", true, false) as Node3D
	sight_anchor = model_root.find_child("Aim_Sight_Camera", true, false) as Node3D
	commander_anchor = model_root.find_child("Commander_Camera_Anchor", true, false) as Node3D
	exhaust_left = model_root.find_child("Engine_Exhaust_L", true, false) as Node3D
	exhaust_right = model_root.find_child("Engine_Exhaust_R", true, false) as Node3D

	if is_instance_valid(turret_pivot):
		_turret_base_rotation = turret_pivot.rotation
	if is_instance_valid(elevation_pivot):
		_elevation_base_rotation = elevation_pivot.rotation
	if is_instance_valid(recoil_pivot):
		_recoil_base_position = recoil_pivot.position
	model_root.scale = Vector3.ONE * tank_visual_scale
	_calibrate_ground_visual_feet()

func _calibrate_ground_visual_feet() -> void:
	if not is_instance_valid(model_root):
		return
	var min_y: float = INF
	var mesh_nodes: Array[Node] = model_root.find_children("*", "MeshInstance3D", true, false)
	for node in mesh_nodes:
		var mesh_inst: MeshInstance3D = node as MeshInstance3D
		if not is_instance_valid(mesh_inst) or mesh_inst.mesh == null or not mesh_inst.visible:
			continue
		var aabb: AABB = mesh_inst.get_aabb()
		if aabb.size.length_squared() <= 0.000001:
			continue
		var rel_xform: Transform3D = _get_transform_relative_to_root(mesh_inst)
		var pos: Vector3 = aabb.position
		var sz: Vector3 = aabb.size
		for ix in range(2):
			for iy in range(2):
				for iz in range(2):
					var corner := Vector3(
						pos.x + (sz.x if ix == 1 else 0.0),
						pos.y + (sz.y if iy == 1 else 0.0),
						pos.z + (sz.z if iz == 1 else 0.0)
					)
					var local_corner: Vector3 = rel_xform * corner
					min_y = minf(min_y, local_corner.y)
	if is_finite(min_y):
		var shift_y: float = clampf(-min_y, -2.5, 4.5)
		model_root.position.y += shift_y

func _get_transform_relative_to_root(node: Node3D) -> Transform3D:
	var result: Transform3D = Transform3D.IDENTITY
	var current: Node = node
	while is_instance_valid(current) and current != self:
		if current is Node3D:
			result = (current as Node3D).transform * result
		current = current.get_parent()
	return result

func _build_cameras_and_ui() -> void:
	# 1. Gunner Optical Scope Camera
	var scope_parent: Node3D = sight_anchor if is_instance_valid(sight_anchor) else (elevation_pivot if is_instance_valid(elevation_pivot) else self)
	scope_camera = Camera3D.new()
	scope_camera.name = "LeopardScopeCamera"
	scope_camera.position = scope_eye_offset / maxf(tank_visual_scale, 0.1)
	scope_camera.fov = _zoom_to_fov(LeopardConfig.SCOPE_ZOOM_DEFAULT)
	scope_camera.near = 0.12
	scope_camera.far = 950.0
	scope_camera.current = false
	scope_parent.add_child(scope_camera)
	_scope_cam_base_pos = scope_camera.position
	_scope_cam_base_rot = scope_camera.rotation

	# 2. Commander 3rd-Person Camera (mengikuti putaran turret agar nyaman saat membidik + WASD)
	var cmd_parent: Node3D = turret_pivot if is_instance_valid(turret_pivot) else self
	commander_camera = Camera3D.new()
	commander_camera.name = "LeopardCommanderCamera"
	commander_camera.position = commander_cam_offset / maxf(tank_visual_scale, 0.1)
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
	add_child(_cmd_reticle_layer)
	_cmd_reticle_overlay = LeopardReticleOverlayScript.new()
	_cmd_reticle_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_cmd_reticle_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cmd_reticle_layer.add_child(_cmd_reticle_overlay)
	_cmd_reticle_layer.visible = false

	# 4. Optical Scope Layer (layer 41)
	_scope_layer = CanvasLayer.new()
	_scope_layer.name = "LeopardScopeLayer"
	_scope_layer.layer = 41
	add_child(_scope_layer)

	var vp: Vector2 = get_viewport().get_visible_rect().size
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
	add_child(_ammo_hud_layer)
	_ammo_hud_overlay = LeopardAmmoOverlayScript.new()
	_ammo_hud_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ammo_hud_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ammo_hud_overlay.slot_entries = _ammo_slot_entries
	_ammo_hud_layer.add_child(_ammo_hud_overlay)
	_ammo_hud_layer.visible = false

func _zoom_to_fov(zoom_level: float) -> float:
	var safe_zoom: float = clampf(zoom_level, LeopardConfig.SCOPE_ZOOM_MIN, LeopardConfig.SCOPE_ZOOM_MAX)
	var half_hip_tan: float = tan(deg_to_rad(LeopardConfig.HIP_FOV_BASE * 0.5))
	return rad_to_deg(2.0 * atan(half_hip_tan / safe_zoom))

# ==============================================================================
# PUBLIC API (DIPANGGIL MAIN.GD SAAT TEKAN [T] ATAU SAVE/LOAD)
# ==============================================================================
func is_active() -> bool:
	return _active

func activate() -> bool:
	if not _ready_for_use or hp <= 0.0:
		return false
	if _active:
		return true
	_active = true
	_scoped = false
	_ammo_selector_open = false
	_ammo_switch_timer = 0.0
	_pending_ammo_type = ""
	_fire_requires_release = true
	_scope_zoom_target = LeopardConfig.SCOPE_ZOOM_DEFAULT
	_scope_zoom_current = LeopardConfig.SCOPE_ZOOM_DEFAULT
	_reset_recoil_state()
	_snap_to_terrain_immediate()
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
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	return true

func deactivate() -> void:
	if not _active:
		return
	_active = false
	_scoped = false
	_ammo_selector_open = false
	_ammo_switch_timer = 0.0
	_pending_ammo_type = ""
	_forward_speed = 0.0
	_reset_recoil_state()
	if is_instance_valid(model_root):
		model_root.visible = true
	if is_instance_valid(_cmd_reticle_layer):
		_cmd_reticle_layer.visible = false
	if is_instance_valid(_scope_layer):
		_scope_layer.visible = false
	if is_instance_valid(_ammo_hud_layer):
		_ammo_hud_layer.visible = false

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
# INPUT HANDLING (WASD, MOUSE AIM, RMB SCOPE, [E] AMMO SWITCHER, SCROLL ZOOM)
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
			if event.keycode == KEY_LEFT or event.physical_keycode == KEY_A:
				_ammo_selector_index = (_ammo_selector_index - 1 + LeopardAmmoData.AMMO_ORDER.size()) % LeopardAmmoData.AMMO_ORDER.size()
				get_viewport().set_input_as_handled()
				return
			elif event.keycode == KEY_RIGHT or event.physical_keycode == KEY_D:
				_ammo_selector_index = (_ammo_selector_index + 1) % LeopardAmmoData.AMMO_ORDER.size()
				get_viewport().set_input_as_handled()
				return
			elif event.keycode == KEY_ENTER or event.keycode == KEY_KP_ENTER:
				_confirm_ammo_selection()
				get_viewport().set_input_as_handled()
				return

	if _ammo_selector_open:
		if event is InputEventMouseButton and event.pressed:
			match event.button_index:
				MOUSE_BUTTON_WHEEL_UP:
					_ammo_selector_index = (_ammo_selector_index - 1 + LeopardAmmoData.AMMO_ORDER.size()) % LeopardAmmoData.AMMO_ORDER.size()
					get_viewport().set_input_as_handled()
				MOUSE_BUTTON_WHEEL_DOWN:
					_ammo_selector_index = (_ammo_selector_index + 1) % LeopardAmmoData.AMMO_ORDER.size()
					get_viewport().set_input_as_handled()
				MOUSE_BUTTON_LEFT:
					_confirm_ammo_selection()
					get_viewport().set_input_as_handled()
				MOUSE_BUTTON_RIGHT:
					_set_ammo_selector_open(false)
					get_viewport().set_input_as_handled()
		return

	if _scoped and event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_scope_zoom_target = clampf(_scope_zoom_target + LeopardConfig.SCOPE_ZOOM_STEP, LeopardConfig.SCOPE_ZOOM_MIN, LeopardConfig.SCOPE_ZOOM_MAX)
			get_viewport().set_input_as_handled()
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_scope_zoom_target = clampf(_scope_zoom_target - LeopardConfig.SCOPE_ZOOM_STEP, LeopardConfig.SCOPE_ZOOM_MIN, LeopardConfig.SCOPE_ZOOM_MAX)
			get_viewport().set_input_as_handled()

func _unhandled_input(event: InputEvent) -> void:
	if not _active or get_tree().paused:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		_fire_requires_release = false
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var motion := event as InputEventMouseMotion
		var sens: float = LeopardConfig.AIM_SENSITIVITY * (clampf(2.8 / maxf(_scope_zoom_current, 1.0), 0.15, 1.0) if _scoped else 1.0)
		_yaw_target = wrapf(_yaw_target - motion.relative.x * sens, -PI, PI)
		_pitch_target = clampf(_pitch_target - motion.relative.y * sens, deg_to_rad(LeopardConfig.PITCH_MIN_DEG), deg_to_rad(LeopardConfig.PITCH_MAX_DEG))
		_reticle_offset += Vector2(motion.relative.x * 0.18, motion.relative.y * 0.18)
		_reticle_offset.x = clampf(_reticle_offset.x, -44.0, 44.0)
		_reticle_offset.y = clampf(_reticle_offset.y, -44.0, 44.0)
	elif event is InputEventMouseButton and event.pressed and not _ammo_selector_open:
		match event.button_index:
			MOUSE_BUTTON_LEFT:
				get_viewport().set_input_as_handled()
			MOUSE_BUTTON_RIGHT:
				_set_scoped(not _scoped)
				get_viewport().set_input_as_handled()

func _set_scoped(value: bool) -> void:
	if not _active or _scoped == value:
		return
	_scoped = value
	if is_instance_valid(model_root):
		model_root.visible = not _scoped
	if is_instance_valid(_scope_layer):
		_scope_layer.visible = _scoped
	if is_instance_valid(_cmd_reticle_layer):
		_cmd_reticle_layer.visible = not _scoped
	if _scoped:
		_scope_zoom_current = _scope_zoom_target
		if is_instance_valid(scope_camera):
			scope_camera.fov = _zoom_to_fov(_scope_zoom_current)
			scope_camera.make_current()
	else:
		if is_instance_valid(commander_camera):
			commander_camera.make_current()

# ==============================================================================
# DRIVING, TERRAIN ALIGNMENT, TURRET TRAVERSE & BALLISTICS UPDATE
# ==============================================================================
var _cached_ground_normal: Vector3 = Vector3.UP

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

	_reticle_offset = _reticle_offset.lerp(Vector2.ZERO, 1.0 - exp(-7.2 * dt))
	_scope_zoom_current = lerpf(_scope_zoom_current, _scope_zoom_target, 1.0 - exp(-LeopardConfig.SCOPE_ZOOM_LERP_SPEED * dt))
	_update_armor_and_range_probe(dt)

	# Spring recoil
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

	# Heavy Turret Traverse & Gun Elevation
	var yaw_speed: float = LeopardConfig.TURRET_YAW_SPEED_ADS if _scoped else LeopardConfig.TURRET_YAW_SPEED_HIP
	var pitch_speed: float = LeopardConfig.ELEVATION_PITCH_SPEED_ADS if _scoped else LeopardConfig.ELEVATION_PITCH_SPEED_HIP
	var yaw_diff: float = wrapf(_yaw_target - _yaw_current, -PI, PI)
	var pitch_diff: float = _pitch_target - _pitch_current
	_yaw_current = wrapf(_yaw_current + clampf(yaw_diff * (1.0 - exp(-6.0 * dt)), -yaw_speed * dt, yaw_speed * dt), -PI, PI)
	_pitch_current += clampf(pitch_diff * (1.0 - exp(-5.0 * dt)), -pitch_speed * dt, pitch_speed * dt)

	if is_instance_valid(turret_pivot):
		turret_pivot.rotation = _turret_base_rotation + Vector3(0.0, _yaw_current, 0.0)
	if is_instance_valid(elevation_pivot):
		elevation_pivot.rotation = _elevation_base_rotation + Vector3(_pitch_current, 0.0, 0.0)

	if _scoped and is_instance_valid(_scope_mask_material):
		var vp: Vector2 = get_viewport().get_visible_rect().size
		_scope_mask_material.set_shader_parameter("aspect_ratio", vp.x / maxf(vp.y, 1.0))

	if is_instance_valid(scope_camera):
		scope_camera.rotation = _scope_cam_base_rot + _scope_recoil_offset + shake_angles
		scope_camera.position = _scope_cam_base_pos + Vector3(0.0, 0.0, _scope_eye_punch)
		var base_scope_fov: float = _zoom_to_fov(_scope_zoom_current)
		var kick_scale: float = clampf(base_scope_fov / LeopardConfig.SCOPE_FOV_BASE, 0.28, 1.65)
		scope_camera.fov = clampf(base_scope_fov + _scope_fov_offset * kick_scale, 2.5, 70.0)

	if is_instance_valid(commander_camera):
		commander_camera.rotation = _cmd_cam_base_rot + (_scope_recoil_offset + shake_angles) * 0.45
		commander_camera.position = _cmd_cam_base_pos + Vector3(0.0, 0.0, _scope_eye_punch * 0.6)

	_update_overlays(flash_ratio, not paused_now)

func _update_armor_and_range_probe(dt: float) -> void:
	_pen_probe_timer -= dt
	if _pen_probe_timer > 0.0:
		return
	_pen_probe_timer = 0.08
	_has_armor_probe = false
	_armor_probe_text = ""
	if not is_instance_valid(muzzle_marker):
		return
	var origin: Vector3 = muzzle_marker.global_position
	var fwd: Vector3 = (-muzzle_marker.global_transform.basis.z).normalized()
	var ray_to: Vector3 = origin + fwd * 500.0

	var best_sherman: Node3D = null
	var best_hit: Dictionary = {}
	var best_t: float = INF
	for candidate in EnemyScript.get_active_enemies():
		if not is_instance_valid(candidate) or candidate.get("_is_dead") == true:
			continue
		var et: Variant = candidate.get("enemy_type")
		if et == null or int(et) != 1:
			continue
		var h: Dictionary = LeopardAmmoData.evaluate_sherman_ray_hit(candidate, origin, ray_to)
		if not h.is_empty() and float(h["t_enter"]) < best_t:
			best_t = float(h["t_enter"])
			best_sherman = candidate
			best_hit = h
	if is_instance_valid(best_sherman):
		var dist: float = origin.distance_to(best_hit["world_pos"] as Vector3)
		_aim_range_m = dist
		var eval: Dictionary = LeopardAmmoData.resolve_sherman_ballistics(active_ammo_type, best_sherman, origin, ray_to, dist, false, best_hit)
		if eval.get("hit", false):
			_has_armor_probe = true
			_armor_probe_color = eval.get("pen_chance_color", Color(0.28, 0.98, 0.45))
			var tag: String = "RICOCHET" if str(eval["outcome"]) == "RICOCHET" else ("EFF %dmm" % int(round(float(eval["effective_mm"]))))
			_armor_probe_text = "M4 SHERMAN %s (%dmm @ %d° -> %s | 120MM PEN %dmm)" % [
				str(eval["zone_name"]),
				int(round(float(eval["nominal_mm"]))),
				int(round(float(eval["impact_angle_deg"]))),
				tag,
				int(round(float(eval["pen_nominal"])))
			]
		return

	var space_state := get_world_3d().direct_space_state
	if space_state != null:
		var q := PhysicsRayQueryParameters3D.create(origin, ray_to, 3)
		var res := space_state.intersect_ray(q)
		_aim_range_m = origin.distance_to(res["position"] as Vector3) if not res.is_empty() else 0.0

func _update_overlays(flash_ratio: float, ui_visible: bool) -> void:
	var active_cam: Camera3D = scope_camera if (_scoped and is_instance_valid(scope_camera)) else commander_camera
	var vp_size: Vector2 = get_viewport().get_visible_rect().size
	var screen_center: Vector2 = vp_size * 0.5
	var yaw_err: float = absf(wrapf(_yaw_target - _yaw_current, -PI, PI))
	var pitch_err: float = absf(_pitch_target - _pitch_current)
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

	var cur_ammo: int = int(ammo_stock.get(active_ammo_type, 0))

	if is_instance_valid(_cmd_reticle_layer):
		_cmd_reticle_layer.visible = _active and ui_visible and not _scoped
	if is_instance_valid(_cmd_reticle_overlay) and _cmd_reticle_layer.visible:
		_cmd_reticle_overlay.outer_pos = outer_screen
		_cmd_reticle_overlay.inner_pos = inner_screen
		_cmd_reticle_overlay.has_outer = has_outer
		_cmd_reticle_overlay.has_inner = has_inner
		_cmd_reticle_overlay.aligned = is_aligned
		_cmd_reticle_overlay.ammo_count = cur_ammo
		_cmd_reticle_overlay.active_ammo = active_ammo_type
		_cmd_reticle_overlay.has_probe = _has_armor_probe
		_cmd_reticle_overlay.probe_color = _armor_probe_color
		_cmd_reticle_overlay.queue_redraw()

	if is_instance_valid(_scope_layer):
		_scope_layer.visible = _active and ui_visible and _scoped
	if is_instance_valid(_scope_overlay) and _scope_layer.visible:
		_scope_overlay.reticle_offset = _reticle_offset
		var gun_delta: Vector2 = (inner_screen - outer_screen) if (has_outer and has_inner) else Vector2.ZERO
		gun_delta.x = clampf(gun_delta.x, -vp_size.x * 0.35, vp_size.x * 0.35)
		gun_delta.y = clampf(gun_delta.y, -vp_size.y * 0.35, vp_size.y * 0.35)
		_scope_overlay.gun_reticle_offset = _reticle_offset + gun_delta
		_scope_overlay.gun_aligned = is_aligned
		_scope_overlay.ammo_count = cur_ammo
		_scope_overlay.active_ammo = active_ammo_type
		_scope_overlay.has_probe = _has_armor_probe
		_scope_overlay.probe_color = _armor_probe_color
		_scope_overlay.zoom_level = _scope_zoom_current
		_scope_overlay.blast_flash = flash_ratio
		if is_instance_valid(turret_pivot):
			_scope_overlay.heading_deg = fposmod(-rad_to_deg(turret_pivot.global_rotation.y), 360.0)
		_scope_overlay.queue_redraw()

	if is_instance_valid(_ammo_hud_layer):
		_ammo_hud_layer.visible = _active and ui_visible
	if is_instance_valid(_ammo_hud_overlay) and _ammo_hud_layer.visible:
		for i in range(_ammo_slot_entries.size()):
			var entry: Dictionary = _ammo_slot_entries[i]
			entry["qty"] = int(ammo_stock.get(str(entry["id"]), 0))
		_ammo_hud_overlay.active_ammo = active_ammo_type
		_ammo_hud_overlay.selector_open = _ammo_selector_open
		_ammo_hud_overlay.selector_idx = _ammo_selector_index
		_ammo_hud_overlay.switch_timer = _ammo_switch_timer
		_ammo_hud_overlay.switch_duration = LeopardAmmoData.AMMO_SWITCH_TIME
		_ammo_hud_overlay.pending_ammo = _pending_ammo_type
		_ammo_hud_overlay.fire_cooldown = _fire_cooldown
		_ammo_hud_overlay.fire_interval = LeopardConfig.FIRE_INTERVAL
		_ammo_hud_overlay.feedback_text = _hit_feedback_text if _hit_feedback_timer > 0.0 else ""
		_ammo_hud_overlay.feedback_color = _hit_feedback_color
		_ammo_hud_overlay.probe_text = _armor_probe_text
		_ammo_hud_overlay.probe_color = _armor_probe_color
		_ammo_hud_overlay.range_m = _aim_range_m
		_ammo_hud_overlay.tank_hp = hp
		_ammo_hud_overlay.tank_max_hp = max_hp
		_ammo_hud_overlay.speed_kmh = _forward_speed * 3.6
		_ammo_hud_overlay.tracks_down = _tracks_disabled_timer
		_ammo_hud_overlay.engine_down = _engine_damaged_timer
		_ammo_hud_overlay.queue_redraw()

func _push_hit_feedback(msg: String, col: Color, duration: float = 2.4) -> void:
	_hit_feedback_text = msg
	_hit_feedback_color = col
	_hit_feedback_timer = duration

# ==============================================================================
# STANDALONE 120MM L/55A1 FIRING & POOLED BALLISTIC SHELL SIMULATION
# ==============================================================================
func _emit_hit_confirmed(is_kill: bool) -> void:
	hit_confirmed.emit(is_kill)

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

	var horiz_sign: float = -_last_horiz_sign if randf() < 0.72 else _last_horiz_sign
	_last_horiz_sign = horiz_sign
	var pitch_peak: float = deg_to_rad(randf_range(1.20, 1.75))
	var yaw_peak: float = horiz_sign * deg_to_rad(randf_range(0.55, 1.10))
	var roll_peak: float = -horiz_sign * deg_to_rad(randf_range(0.55, 1.10))
	const VEL_GAIN: float = 16.5
	_scope_recoil_velocity += Vector3(pitch_peak * VEL_GAIN, yaw_peak * VEL_GAIN, roll_peak * VEL_GAIN)
	_scope_shake_time = LeopardConfig.SCOPE_BLAST_SHAKE_DURATION
	if _scoped:
		_scope_fov_offset = LeopardConfig.SCOPE_FOV_KICK
		_scope_eye_punch = LeopardConfig.SCOPE_EYE_PUNCH_Z
		_reticle_offset += Vector2(-horiz_sign * randf_range(14.0, 22.0), randf_range(12.0, 18.0))
		_reticle_offset.x = clampf(_reticle_offset.x, -44.0, 44.0)
		_reticle_offset.y = clampf(_reticle_offset.y, -44.0, 44.0)

func _set_recoil_amount(value: float) -> void:
	_recoil_amount = value
	if is_instance_valid(recoil_pivot):
		recoil_pivot.position = _recoil_base_position + Vector3(0.0, 0.0, _recoil_amount)

func _reset_recoil_state() -> void:
	_scope_recoil_offset = Vector3.ZERO
	_scope_recoil_velocity = Vector3.ZERO
	_scope_fov_offset = 0.0
	_scope_eye_punch = 0.0
	_scope_shake_time = 0.0
	_reticle_offset = Vector2.ZERO
	if is_instance_valid(_vfx):
		_vfx.reset_barrel_smoke()
