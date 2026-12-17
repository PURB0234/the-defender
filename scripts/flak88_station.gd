extends Node3D

const ProjectileScript = preload("res://scripts/projectile.gd")
const VFX = preload("res://scripts/vfx.gd")

const AIM_SENSITIVITY := 0.0021
const FIRE_INTERVAL := 1.85
const PROJECTILE_SPEED := 900.0
const PROJECTILE_DAMAGE := 245.0
const ARMOR_PENETRATION := 1.0
const FLAK88_SPLASH_RADIUS := 12.0
const FLAK88_EFFECTIVE_SPLASH_FALLOFF := 0.34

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
var _scope_camera_base_rotation: Vector3 = Vector3.ZERO
var _scope_recoil_offset: Vector2 = Vector2.ZERO
var _scope_recoil_velocity: Vector2 = Vector2.ZERO

class ScopeOverlay extends Control:
	var reticle_offset := Vector2.ZERO
	var ammo_count := 0

	func _draw() -> void:
		var center := size * 0.5
		var radius := minf(size.x, size.y) * 0.43
		var bright := Color(0.91, 0.94, 0.88, 0.88)
		var fine := Color(0.82, 0.87, 0.81, 0.68)
		var dim := Color(0.76, 0.82, 0.75, 0.48)
		draw_arc(center, radius, 0.0, TAU, 128, dim, 1.5, true)
		draw_arc(center, radius - 5.0, 0.0, TAU, 128, dim, 1.0, true)
		var division := 12.0
		for tick in range(-15, 16):
			if tick == 0:
				continue
			var major: bool = (abs(tick) % 5) == 0
			var half_len := 8.0 if major else 4.0
			var tint := bright if major else fine
			var x := center.x + float(tick) * division
			var y := center.y + float(tick) * division
			if absf(x - center.x) < radius - 14.0:
				draw_line(Vector2(x, center.y - half_len), Vector2(x, center.y + half_len), tint, 1.0, true)
			if absf(y - center.y) < radius - 14.0:
				draw_line(Vector2(center.x - half_len, y), Vector2(center.x + half_len, y), tint, 1.0, true)
		draw_line(center + Vector2(-42, 0), center + Vector2(-9, 0), bright, 1.35, true)
		draw_line(center + Vector2(9, 0), center + Vector2(42, 0), bright, 1.35, true)
		draw_line(center + Vector2(0, -42), center + Vector2(0, -9), bright, 1.35, true)
		draw_line(center + Vector2(0, 9), center + Vector2(0, 42), bright, 1.35, true)
		draw_arc(center, 6.0, 0.0, TAU, 48, bright, 1.1, true)
		draw_circle(center, 1.5, bright)
		var font := ThemeDB.fallback_font
		if font != null:
			for label_index in range(1, 4):
				var label_x := center.x + float(label_index * 5) * division
				var label_y := center.y - float(label_index * 5) * division
				if label_x < size.x - 24.0:
					draw_string(font, Vector2(label_x - 3.0, center.y + 24.0), str(label_index * 5), HORIZONTAL_ALIGNMENT_CENTER, 24.0, 10, fine)
				if label_y > 24.0:
					draw_string(font, Vector2(center.x + 17.0, label_y + 4.0), str(label_index * 5), HORIZONTAL_ALIGNMENT_LEFT, 24.0, 10, fine)
		var moving_center := center + reticle_offset
		draw_arc(moving_center, 13.0, 0.0, TAU, 48, dim, 1.0, true)
		if font != null:
			draw_string(font, Vector2(34, size.y - 34), "FLAK 88  |  88mm", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, bright)
			var ammo_text := "OUT OF AMMO  |  BUY AMMO IN INVENTORY" if ammo_count <= 0 else "SHELLS AVAILABLE: %02d" % ammo_count
			draw_string(font, Vector2(34, size.y - 12), ammo_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, fine)
			draw_string(font, Vector2(size.x - 300, size.y - 34), "LMB FIRE   RMB UNSCOPE", HORIZONTAL_ALIGNMENT_LEFT, 280, 13, fine)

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
		camera.fov = 19.0
		camera.near = 0.12
		camera.far = 900.0
		# Scope renders the world only; the Flak 88's own geometry is excluded.
		camera.cull_mask = 1
		_scope_camera_base_rotation = camera.rotation
	# Keep Flak 88 meshes on layer 2: the operator camera includes it, while
	# the optical scope camera uses layer 1 only so the gun cannot occlude its view.
	for mesh_node in model_root.find_children("*", "MeshInstance3D", true, false):
		(mesh_node as MeshInstance3D).layers = 2
	if is_instance_valid(turret_pivot):
		_turret_base_rotation = turret_pivot.rotation
	if is_instance_valid(elevation_pivot):
		_elevation_base_rotation = elevation_pivot.rotation
	if is_instance_valid(recoil_pivot):
		_recoil_base_position = recoil_pivot.position

func _build_camera_and_scope() -> void:
	# Prefer the authored Aim_Sight_Camera in the GLB; fallback stays forward of the shield.
	if not is_instance_valid(camera) and is_instance_valid(turret_pivot):
		camera = Camera3D.new()
		camera.name = "Flak88OpticalCameraFallback"
		camera.position = Vector3(0.0, 2.1, -2.2)
		camera.rotation = Vector3(0.0, PI, 0.0)
		camera.fov = 19.0
		camera.near = 0.08
		camera.far = 900.0
		camera.cull_mask = 1
		turret_pivot.add_child(camera)
	if is_instance_valid(camera):
		camera.current = false
	_scope_layer = CanvasLayer.new()
	_scope_layer.name = "Flak88OpticalScope"
	_scope_layer.layer = 40
	add_child(_scope_layer)
	var mask := ColorRect.new()
	mask.set_anchors_preset(Control.PRESET_FULL_RECT)
	mask.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mask_shader := Shader.new()
	mask_shader.code = """
shader_type canvas_item;
uniform float aspect_ratio = 1.777;
void fragment() {
	vec2 p = UV - vec2(0.5);
	p.x *= aspect_ratio;
	float d = length(p);
	if (d > 0.43) {
		COLOR = vec4(0.0, 0.0, 0.0, 1.0);
	} else {
		COLOR = vec4(0.008, 0.016, 0.010, 0.12);
	}
}
"""
	var mask_material := ShaderMaterial.new()
	mask_material.shader = mask_shader
	var viewport_size := get_viewport().get_visible_rect().size
	mask_material.set_shader_parameter("aspect_ratio", viewport_size.x / maxf(viewport_size.y, 1.0))
	mask.material = mask_material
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
		_reticle_offset += Vector2(-motion.relative.x * 0.20, -motion.relative.y * 0.20)
		_reticle_offset.x = clampf(_reticle_offset.x, -38.0, 38.0)
		_reticle_offset.y = clampf(_reticle_offset.y, -38.0, 38.0)
	elif event is InputEventMouseButton and event.pressed:
		match event.button_index:
			MOUSE_BUTTON_LEFT:
				# _physics_process is the sole owner of firing to avoid
				# spawning once from the press event and again from held input.
				get_viewport().set_input_as_handled()
			MOUSE_BUTTON_RIGHT:
				_set_scoped(not _scoped)
				get_viewport().set_input_as_handled()

func _process(delta: float) -> void:
	if not _active:
		return
	_fire_cooldown = maxf(0.0, _fire_cooldown - delta)
	_ammo = _get_shared_ammo()
	_reticle_offset = _reticle_offset.lerp(Vector2.ZERO, 1.0 - exp(-5.8 * delta))
	if is_instance_valid(_scope_overlay):
		_scope_overlay.reticle_offset = _reticle_offset
		_scope_overlay.ammo_count = _ammo
		_scope_overlay.queue_redraw()
	# A damped spring drives the optical camera recoil back to its resting aim.
	var scope_recoil_acceleration := -_scope_recoil_offset * 100.0 - _scope_recoil_velocity * 18.0
	_scope_recoil_velocity += scope_recoil_acceleration * delta
	_scope_recoil_offset += _scope_recoil_velocity * delta
	if _scope_recoil_offset.length_squared() < 0.000001 and _scope_recoil_velocity.length_squared() < 0.0001:
		_scope_recoil_offset = Vector2.ZERO
		_scope_recoil_velocity = Vector2.ZERO
	_yaw_current = lerp_angle(_yaw_current, _yaw_target, 1.0 - exp(-13.0 * delta))
	_pitch_current = lerpf(_pitch_current, _pitch_target, 1.0 - exp(-13.0 * delta))
	if is_instance_valid(turret_pivot):
		turret_pivot.rotation = _turret_base_rotation + Vector3(0.0, _yaw_current, 0.0)
	if is_instance_valid(elevation_pivot):
		elevation_pivot.rotation = _elevation_base_rotation + Vector3(_pitch_current, 0.0, 0.0)
	# Keep the scope camera aligned with the gun while adding independent spring recoil.
	if is_instance_valid(camera):
		var camera_pitch_base := _scope_camera_base_rotation.x
		if is_instance_valid(turret_pivot) and turret_pivot.is_ancestor_of(camera) and not elevation_pivot.is_ancestor_of(camera):
			camera_pitch_base += _pitch_current
		camera.rotation = Vector3(
			camera_pitch_base + _scope_recoil_offset.x,
			_scope_camera_base_rotation.y + _scope_recoil_offset.y,
			_scope_camera_base_rotation.z
		)
	# Keep the normal player camera aligned with the mounted gun while hip-firing.
	# RMB switches to the authored optical camera for the scoped view.
	if is_instance_valid(player) and is_instance_valid(turret_pivot):
		var player_yaw := turret_pivot.global_rotation.y
		player.set("yaw_rad", player_yaw)
		player.set("_aim_target_yaw", player_yaw)
		var player_yaw_pivot := player.get("yaw_pivot") as Node3D
		if is_instance_valid(player_yaw_pivot):
			player_yaw_pivot.rotation.y = player_yaw
		if is_instance_valid(elevation_pivot):
			var player_pitch := elevation_pivot.global_rotation.x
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
	_reticle_offset = Vector2.ZERO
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
	# Reserve one shared shell before spawning anything. The Flak 88 uses
	# the standard cannon-shell path, not the Flakvierling heavy-AA kinetic path.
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
	if projectile.has_signal("exploded") and not projectile.is_connected("exploded", shot_callback):
		projectile.connect("exploded", shot_callback)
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
		_recoil_tween.tween_method(Callable(self, "_set_recoil_amount"), start_amount, 0.29, 0.085).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_recoil_tween.tween_interval(0.045)
		_recoil_tween.tween_method(Callable(self, "_set_recoil_amount"), 0.29, 0.0, 0.39).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	if _scoped:
		# The optic kicks vertically and sideways, then settles through the spring above.
		_scope_recoil_velocity += Vector2(
			deg_to_rad(randf_range(1.0, 1.4)) * 1.8,
			deg_to_rad(randf_range(-0.8, 0.8)) * 1.8
		)
		_reticle_offset += Vector2(randf_range(-9.0, 9.0), randf_range(7.0, 12.0))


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

func _on_projectile_exploded(impact_pos: Vector3, radius: float, damage: float, armor_pen: float, _airburst: bool, direct_target: Node, _proximity: bool, shot_token: String) -> void:
	var blast_radius := maxf(radius, FLAK88_SPLASH_RADIUS)
	for candidate in get_tree().get_nodes_in_group("enemies"):
		if not is_instance_valid(candidate) or not candidate is Node3D:
			continue
		var target := candidate as Node3D
		if not target.is_inside_tree() or target.is_queued_for_deletion():
			continue
		if target.has_method("is_combat_targetable") and not bool(target.call("is_combat_targetable")):
			continue
		var hp_value: Variant = target.get("hp")
		if hp_value != null and float(hp_value) <= 0.0:
			continue
		var is_direct := target == direct_target
		var target_center := target.global_position + Vector3(0.0, 1.0, 0.0)
		var distance := 0.0 if is_direct else target_center.distance_to(impact_pos)
		if not is_direct and distance > blast_radius:
			continue
		var falloff := 1.0 if is_direct else lerpf(0.20, 0.78, 1.0 - clampf(distance / blast_radius, 0.0, 1.0))

		# Landing craft count one unique Flak 88 shell as one effective hit.
		if target.has_method("apply_flak88_hit"):
			if is_direct or falloff >= FLAK88_EFFECTIVE_SPLASH_FALLOFF:
				target.call("apply_flak88_hit", shot_token, impact_pos)
			continue

		var applied_damage := damage * falloff
		var enemy_type_value: Variant = target.get("enemy_type")
		if is_direct and enemy_type_value != null:
			if int(enemy_type_value) == 3:
				# Helicopters use the aircraft_armor damage factor (0.18), even at full penetration.
				# Compensate for that reduction so one direct 88 mm hit is genuinely lethal.
				applied_damage = maxf(applied_damage, float(hp_value) * 6.0)
			elif int(enemy_type_value) == 1:
				# A direct 88 mm hit is lethal to the M4 Sherman through its armor calculation.
				applied_damage = maxf(applied_damage, float(hp_value) * 1.30)
		if target.has_method("apply_weapon_damage"):
			target.call("apply_weapon_damage", applied_damage, armor_pen, "flak88_station", impact_pos)
		elif target.has_method("take_damage"):
			target.call("take_damage", applied_damage, armor_pen, impact_pos)
