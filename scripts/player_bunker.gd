extends Node3D

# Kontrol Bunker 360 derajat khusus PC (Mouse untuk membidik, Klik Kiri tembak,
# Klik Kanan zoom, tombol 1-7 ganti senjata, R reload).

const WeaponData = preload("res://scripts/weapon_data.gd")
const ProjectileScript = preload("res://scripts/projectile.gd")
const VFX = preload("res://scripts/vfx.gd")
const AssetLoader = preload("res://scripts/asset_loader.gd")

signal weapon_changed(weapon: Dictionary, index: int)
signal ammo_changed(weapon: Dictionary)
signal hit_confirmed(is_kill: bool)
signal reload_state_changed(is_reloading: bool)
signal zoom_changed(is_zoomed: bool)
signal airstrike_requested(target_pos: Vector3, weapon: Dictionary)

var camera: Camera3D
var yaw_pivot: Node3D
var pitch_pivot: Node3D
var weapon_mount: Node3D
var muzzle_point: Marker3D
var muzzle_light: OmniLight3D
var muzzle_flash: MeshInstance3D

var weapons: Array[Dictionary] = []
var current_index: int = 0
var sfx: Node = null
var shell_pool: Node = null
var world_root: Node3D = null

var yaw_rad: float = 0.0
var pitch_rad: float = 0.0
var mouse_sensitivity: float = 0.0024
var damage_multiplier: float = 1.0
var reload_multiplier: float = 1.0
var is_zoomed: bool = false
var is_reloading: bool = false
var controls_enabled: bool = true

var _fire_cooldown: float = 0.0
var _reload_timer: float = 0.0
var _recoil_offset: float = 0.0
var _shake_strength: float = 0.0
var _muzzle_flash_timer: float = 0.0
var _minigun_barrel: Node3D = null
var _minigun_glow: StandardMaterial3D = null
var _minigun_heat: float = 0.0
var _dynamic_spread: float = 0.0
var _sway_target: Vector2 = Vector2.ZERO
var _sway_offset: Vector2 = Vector2.ZERO
var _breathing_time: float = 0.0

func _ready() -> void:
	position = Vector3(0.0, 1.85, 0.0)
	weapons = WeaponData.get_weapons()

	yaw_pivot = Node3D.new()
	add_child(yaw_pivot)

	pitch_pivot = Node3D.new()
	yaw_pivot.add_child(pitch_pivot)

	camera = Camera3D.new()
	camera.fov = 72.0
	camera.near = 0.1
	camera.far = 350.0
	pitch_pivot.add_child(camera)

	weapon_mount = Node3D.new()
	weapon_mount.position = Vector3(0.42, -0.34, -0.68)
	camera.add_child(weapon_mount)

	muzzle_point = Marker3D.new()
	muzzle_point.position = Vector3(0.0, 0.05, -0.95)
	weapon_mount.add_child(muzzle_point)

	muzzle_light = OmniLight3D.new()
	muzzle_light.light_color = Color(1.0, 0.78, 0.35)
	muzzle_light.light_energy = 0.0
	muzzle_light.omni_range = 7.0
	muzzle_point.add_child(muzzle_light)

	muzzle_flash = MeshInstance3D.new()
	var flash_mesh := BoxMesh.new()
	flash_mesh.size = Vector3(0.09, 0.09, 0.56)
	muzzle_flash.mesh = flash_mesh
	var fmat := StandardMaterial3D.new()
	fmat.albedo_color = Color(1.0, 0.85, 0.3)
	fmat.emission_enabled = true
	fmat.emission = Color(1.0, 0.75, 0.2)
	fmat.emission_energy_multiplier = 4.0
	fmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	muzzle_flash.material_override = fmat
	muzzle_flash.visible = false
	muzzle_point.add_child(muzzle_flash)
	for axis in [Vector3(0.0, 0.0, PI * 0.5), Vector3(PI * 0.5, 0.0, 0.0)]:
		var flare_spoke := MeshInstance3D.new()
		var spoke_mesh := BoxMesh.new()
		spoke_mesh.size = Vector3(0.07, 0.07, 0.50)
		flare_spoke.mesh = spoke_mesh
		flare_spoke.rotation = axis
		flare_spoke.material_override = fmat
		muzzle_flash.add_child(flare_spoke)

	select_weapon(0)

func _unhandled_input(event: InputEvent) -> void:
	if not controls_enabled:
		return

	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var sens := mouse_sensitivity * (0.45 if is_zoomed else 1.0)
		yaw_rad -= event.relative.x * sens
		_sway_target.x = clampf(-event.relative.x * 0.00065, -0.09, 0.09)
		_sway_target.y = clampf(event.relative.y * 0.0005, -0.06, 0.06)
		pitch_rad = clampf(pitch_rad - event.relative.y * sens, deg_to_rad(-22.0), deg_to_rad(68.0))
		yaw_pivot.rotation.y = yaw_rad
		pitch_pivot.rotation.x = pitch_rad

	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_RIGHT:
			is_zoomed = event.pressed
			zoom_changed.emit(is_zoomed)
		elif event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
			select_weapon((current_index - 1 + weapons.size()) % weapons.size())
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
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
			KEY_R: start_reload()

func _physics_process(delta: float) -> void:
	# Zoom FOV halus
	var target_fov := 32.0 if is_zoomed else 72.0
	camera.fov = lerpf(camera.fov, target_fov, delta * 12.0)

	# Weapon sway elastis, breathing idle, dan recovery crosshair
	_breathing_time += delta
	_sway_offset = _sway_offset.lerp(_sway_target, delta * 7.0)
	_sway_target = _sway_target.lerp(Vector2.ZERO, delta * 3.0)
	_dynamic_spread = lerpf(_dynamic_spread, 0.0, delta * 3.8)
	weapon_mount.position.x = 0.42 + _sway_offset.x + sin(_breathing_time * 1.4) * 0.006
	weapon_mount.position.y = -0.34 + _sway_offset.y + cos(_breathing_time * 1.4) * 0.005

	# Efek recoil kembali ke posisi normal
	_recoil_offset = lerpf(_recoil_offset, 0.0, delta * 14.0)
	weapon_mount.position.z = -0.68 + _recoil_offset * 3.0
	weapon_mount.rotation.x = _recoil_offset * 1.4

	# Screen shake halus
	if _shake_strength > 0.001:
		camera.h_offset = randf_range(-_shake_strength, _shake_strength)
		camera.v_offset = randf_range(-_shake_strength, _shake_strength)
		_shake_strength = lerpf(_shake_strength, 0.0, delta * 10.0)
	else:
		camera.h_offset = 0.0
		camera.v_offset = 0.0

	if _muzzle_flash_timer > 0.0:
		_muzzle_flash_timer -= delta
		if _muzzle_flash_timer <= 0.0:
			muzzle_flash.visible = false
			muzzle_light.light_energy = 0.0

	if _fire_cooldown > 0.0:
		_fire_cooldown -= delta

	if is_reloading:
		_reload_timer -= delta
		if _reload_timer <= 0.0:
			_finish_reload()

	if not controls_enabled or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return

	# Kontrol alternatif putar kamera pakai tombol A/D atau Panah (opsional selain mouse)
	var key_yaw := 0.0
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		key_yaw += 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		key_yaw -= 1.0
	if key_yaw != 0.0:
		yaw_rad += key_yaw * 1.8 * delta
		yaw_pivot.rotation.y = yaw_rad

	# Tembak selama Klik Kiri atau Spasi ditahan
	var firing := Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) or Input.is_key_pressed(KEY_SPACE)
	if _minigun_barrel and weapons[current_index]["id"] == "minigun":
		_minigun_heat = clampf(_minigun_heat + delta * (0.95 if firing else -0.32), 0.0, 1.0)
		if firing:
			_minigun_barrel.rotation.z += 28.0 * delta
		if _minigun_glow:
			_minigun_glow.emission = Color(1.0, 0.08 + _minigun_heat * 0.34, 0.01)
			_minigun_glow.emission_energy_multiplier = 1.0 + _minigun_heat * 5.0
	if firing and _fire_cooldown <= 0.0 and not is_reloading:
		_try_fire()

func select_weapon(index: int) -> void:
	if index < 0 or index >= weapons.size():
		return
	if is_reloading:
		is_reloading = false
		reload_state_changed.emit(false)
	current_index = index
	if is_instance_valid(sfx):
		sfx.play("switch", -10.0, 0.05)
	var switch_tween := create_tween()
	switch_tween.tween_property(weapon_mount, "rotation:z", 0.12, 0.08)
	switch_tween.tween_property(weapon_mount, "rotation:z", 0.0, 0.16)
	_rebuild_weapon_viewmodel(weapons[current_index])
	weapon_changed.emit(weapons[current_index], current_index)
	ammo_changed.emit(weapons[current_index])

func get_current_weapon() -> Dictionary:
	return weapons[current_index]

func get_ammo_save_data() -> Dictionary:
	var ammo_data: Dictionary = {}
	for weapon in weapons:
		var weapon_id := str(weapon["id"])
		ammo_data[weapon_id] = {
			"ammo_in_mag": int(weapon["ammo_in_mag"]),
			"reserve_ammo": int(weapon["reserve_ammo"])
		}
	return ammo_data

func load_ammo_save_data(ammo_data: Dictionary) -> void:
	for weapon in weapons:
		var weapon_id := str(weapon["id"])
		if not ammo_data.has(weapon_id) or typeof(ammo_data[weapon_id]) != TYPE_DICTIONARY:
			continue
		var saved_weapon: Dictionary = ammo_data[weapon_id]
		weapon["ammo_in_mag"] = clampi(
			int(saved_weapon.get("ammo_in_mag", weapon["ammo_in_mag"])),
			0,
			int(weapon["mag_size"])
		)
		if int(weapon["reserve_ammo"]) < 0:
			weapon["reserve_ammo"] = -1
		else:
			weapon["reserve_ammo"] = clampi(
				int(saved_weapon.get("reserve_ammo", weapon["reserve_ammo"])),
				0,
				99999
			)
	ammo_changed.emit(weapons[current_index])

func add_ammo(index: int, amount: int) -> void:
	if index < 0 or index >= weapons.size():
		return
	var w: Dictionary = weapons[index]
	if w["reserve_ammo"] >= 0:
		w["reserve_ammo"] += amount
		if index == current_index:
			ammo_changed.emit(w)

func start_reload() -> void:
	if is_reloading:
		return
	var w: Dictionary = weapons[current_index]
	if w["ammo_in_mag"] >= w["mag_size"]:
		return
	if w["reserve_ammo"] == 0:
		return
	is_reloading = true
	_reload_timer = w["reload_time"] * reload_multiplier
	var reload_tween := create_tween()
	reload_tween.tween_property(weapon_mount, "rotation:z", -0.20, 0.24).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	reload_tween.tween_property(weapon_mount, "rotation:z", 0.0, 0.30).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	reload_state_changed.emit(true)
	if sfx:
		sfx.play("reload", -6.0, 0.04)

func _finish_reload() -> void:
	is_reloading = false
	var w: Dictionary = weapons[current_index]
	var needed: int = w["mag_size"] - w["ammo_in_mag"]
	if w["reserve_ammo"] < 0:
		w["ammo_in_mag"] = w["mag_size"]
	else:
		var taken: int = mini(needed, w["reserve_ammo"])
		w["ammo_in_mag"] += taken
		w["reserve_ammo"] -= taken
	reload_state_changed.emit(false)
	ammo_changed.emit(w)

func _try_fire() -> void:
	var w: Dictionary = weapons[current_index]
	if w["ammo_in_mag"] <= 0:
		if w["reserve_ammo"] != 0:
			start_reload()
		else:
			_fire_cooldown = 0.25
			if sfx:
				sfx.play("empty", -8.0, 0.05)
		return

	w["ammo_in_mag"] -= 1
	_fire_cooldown = w["fire_rate"]
	_recoil_offset = minf(_recoil_offset + w["recoil"], 0.14)
	_dynamic_spread = minf(_dynamic_spread + float(w["spread"]) * 150.0 + float(w["recoil"]) * 32.0, 28.0)
	if shell_pool and (w["id"] == "lmg" or w["id"] == "minigun" or w["id"] == "cannon"):
		var eject_pos := weapon_mount.global_position + camera.global_transform.basis.x * 0.22 + camera.global_transform.basis.y * 0.04
		shell_pool.eject(eject_pos, camera.global_transform.basis.x, w["id"] == "cannon")
	_shake_strength = maxf(_shake_strength, w["recoil"] * 1.4)
	ammo_changed.emit(w)

	# Kilatan laras senjata
	if w["fire_type"] != WeaponData.FireType.AIRSTRIKE_PDA:
		muzzle_flash.visible = true
		muzzle_light.light_energy = 4.0
		_muzzle_flash_timer = 0.045

	if sfx:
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
			_fire_projectile(w, 1.35, false, 0.35)
		WeaponData.FireType.AIRSTRIKE_PDA:
			_call_airstrike(w)

	if w["ammo_in_mag"] == 0 and w["reserve_ammo"] != 0:
		start_reload()

func _fire_hitscan(w: Dictionary) -> void:
	var cam_origin := camera.global_position
	var forward := -camera.global_transform.basis.z
	var spread: float = w["spread"] * (0.45 if is_zoomed else 1.0)
	var pellet_count := 8 if w["id"] == "shotgun" else 1
	var any_hit := false
	var any_kill := false
	var tracer_end := cam_origin + forward * 110.0
	for pellet in range(pellet_count):
		var pellet_dir := (forward + Vector3(
			randf_range(-spread, spread),
			randf_range(-spread, spread),
			randf_range(-spread, spread)
		)).normalized()
		var target := cam_origin + pellet_dir * (110.0 if pellet_count > 1 else 240.0)
		var query := PhysicsRayQueryParameters3D.create(cam_origin, target, 3)
		var result := get_world_3d().direct_space_state.intersect_ray(query)
		if result.is_empty():
			continue
		tracer_end = result.position
		var col = result.collider
		if world_root:
			VFX.spawn_impact(world_root, result.position, result.normal, col != null and col.is_in_group("enemies"))
		if col != null and col.has_method("take_damage"):
			var killed: bool = col.take_damage(w["damage"] * damage_multiplier, w["armor_pen"])
			any_hit = true
			any_kill = any_kill or killed
	if world_root:
		VFX.spawn_tracer(world_root, muzzle_point.global_position, tracer_end)
	if any_hit:
		hit_confirmed.emit(any_kill)
		if sfx:
			sfx.play("kill" if any_kill else "hit", -7.0, 0.06)

func _fire_projectile(w: Dictionary, grav: float, is_homing: bool, extra_pitch_up: float = 0.0) -> void:
	if world_root == null:
		return
	var forward := -camera.global_transform.basis.z
	if extra_pitch_up > 0.0:
		forward = (forward + Vector3(0.0, extra_pitch_up, 0.0)).normalized()

	var homing_target: Node3D = null
	if is_homing:
		homing_target = _find_best_homing_target()

	var proj := ProjectileScript.new()
	world_root.add_child(proj)
	proj.setup(
		muzzle_point.global_position,
		forward,
		w["projectile_speed"],
		w["damage"] * damage_multiplier,
		w["splash_radius"],
		w["armor_pen"],
		grav,
		homing_target
	)
	proj.exploded.connect(_on_projectile_exploded)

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

func _on_projectile_exploded(pos: Vector3, radius: float, damage: float, armor_pen: float) -> void:
	_shake_strength = maxf(_shake_strength, 0.09)
	if sfx:
		sfx.play("explosion", -3.0, 0.12)
	apply_splash_damage(pos, radius, damage, armor_pen)

func apply_splash_damage(pos: Vector3, radius: float, damage: float, armor_pen: float) -> void:
	var any_hit := false
	var any_kill := false
	for enemy in get_tree().get_nodes_in_group("enemies"):
		if not is_instance_valid(enemy):
			continue
		var dist: float = enemy.global_position.distance_to(pos)
		if dist <= radius:
			var falloff := 1.0 - (dist / radius) * 0.55
			var killed: bool = enemy.take_damage(damage * falloff, armor_pen)
			any_hit = true
			if killed:
				any_kill = true
	if any_hit:
		hit_confirmed.emit(any_kill)
		if sfx:
			sfx.play("kill" if any_kill else "hit", -6.0, 0.06)

func _find_best_homing_target() -> Node3D:
	var cam_pos := camera.global_position
	var cam_fwd := -camera.global_transform.basis.z
	var best_enemy: Node3D = null
	var best_score := 0.88 # minimal menghadap dekat crosshair
	for enemy in get_tree().get_nodes_in_group("enemies"):
		if not is_instance_valid(enemy):
			continue
		var dir: Vector3 = (enemy.global_position - cam_pos).normalized()
		var dot := cam_fwd.dot(dir)
		if dot > best_score:
			best_score = dot
			best_enemy = enemy
	return best_enemy

func _rebuild_weapon_viewmodel(w: Dictionary) -> void:
	_minigun_barrel = null
	_minigun_glow = null
	for child in weapon_mount.get_children():
		if child != muzzle_point:
			child.queue_free()

	if AssetLoader.try_add_model(weapon_mount, "weapons", str(w["id"]), 0.35):
		var external_muzzle := AssetLoader.find_muzzle(weapon_mount)
		if external_muzzle != null:
			muzzle_point.position = weapon_mount.to_local(external_muzzle.global_position)
		return

	var metal := StandardMaterial3D.new()
	metal.albedo_color = w["color"]
	metal.roughness = 0.42
	metal.metallic = 0.72
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.075, 0.085, 0.08)
	dark.roughness = 0.68
	var rubber := StandardMaterial3D.new()
	rubber.albedo_color = Color(0.10, 0.11, 0.10)
	rubber.roughness = 0.92
	var brass := StandardMaterial3D.new()
	brass.albedo_color = Color(0.68, 0.48, 0.19)
	brass.metallic = 0.78
	brass.roughness = 0.3

	match w["id"]:
		"lmg":
			_vm_box(Vector3(0.18, 0.20, 0.72), Vector3(0.0, 0.0, -0.12), metal)
			_vm_cyl(0.036, 0.94, Vector3(0.0, 0.045, -0.70), dark)
			_vm_box(Vector3(0.22, 0.26, 0.22), Vector3(-0.10, -0.15, -0.12), dark)
			_vm_box(Vector3(0.16, 0.22, 0.34), Vector3(0.16, -0.02, -0.02), brass)
			_vm_box(Vector3(0.11, 0.12, 0.14), Vector3(0.0, 0.16, -0.28), dark)
			_vm_box(Vector3(0.10, 0.10, 0.12), Vector3(0.0, 0.15, -0.78), dark)
			for i in range(5):
				var hole_z := -0.42 - float(i) * 0.10
				_vm_cyl(0.072, 0.025, Vector3(0.0, 0.045, hole_z), dark)
			_vm_cyl(0.018, 0.34, Vector3(-0.11, -0.23, -0.42), dark, Vector3(0.0, 0.0, -28.0))
			_vm_cyl(0.018, 0.34, Vector3(0.11, -0.23, -0.42), dark, Vector3(0.0, 0.0, 28.0))
			muzzle_point.position = Vector3(0.0, 0.04, -1.18)
		"minigun":
			_vm_box(Vector3(0.32, 0.30, 0.46), Vector3(0.0, -0.02, 0.06), dark)
			_vm_cyl(0.19, 0.10, Vector3(0.0, 0.0, -0.25), metal)
			_minigun_barrel = Node3D.new()
			_minigun_barrel.position = Vector3(0.0, 0.0, -0.56)
			weapon_mount.add_child(_minigun_barrel)
			_minigun_glow = StandardMaterial3D.new()
			_minigun_glow.albedo_color = Color(0.13, 0.14, 0.13)
			_minigun_glow.metallic = 0.7
			_minigun_glow.emission_enabled = true
			_minigun_glow.emission = Color(1.0, 0.08, 0.01)
			_minigun_glow.emission_energy_multiplier = 1.2
			for i in range(6):
				var ang := float(i) / 6.0 * TAU
				var barrel := MeshInstance3D.new()
				var cm := CylinderMesh.new()
				cm.top_radius = 0.027
				cm.bottom_radius = 0.027
				cm.height = 1.02
				cm.radial_segments = 8
				barrel.mesh = cm
				barrel.material_override = _minigun_glow
				barrel.rotation_degrees.x = 90.0
				barrel.position = Vector3(cos(ang) * 0.095, sin(ang) * 0.095, 0.0)
				_minigun_barrel.add_child(barrel)
			_vm_cyl(0.19, 0.075, Vector3(0.0, 0.0, -0.24), metal)
			_vm_cyl(0.19, 0.075, Vector3(0.0, 0.0, -0.88), metal)
			_vm_box(Vector3(0.32, 0.10, 0.22), Vector3(0.0, 0.22, 0.08), dark)
			_vm_box(Vector3(0.12, 0.22, 0.14), Vector3(0.0, -0.24, 0.12), rubber)
			muzzle_point.position = Vector3(0.0, 0.0, -1.16)
		"cannon":
			_vm_box(Vector3(0.42, 0.34, 0.58), Vector3(0.0, -0.08, 0.10), dark)
			_vm_cyl(0.13, 1.30, Vector3(0.0, 0.06, -0.72), metal)
			_vm_cyl(0.17, 0.18, Vector3(0.0, 0.06, -1.40), dark)
			_vm_cyl(0.045, 0.72, Vector3(-0.22, -0.18, -0.35), brass, Vector3(90.0, 0.0, -6.0))
			_vm_cyl(0.045, 0.72, Vector3(0.22, -0.18, -0.35), brass, Vector3(90.0, 0.0, 6.0))
			_vm_box(Vector3(0.22, 0.20, 0.30), Vector3(0.0, -0.27, 0.18), rubber)
			muzzle_point.position = Vector3(0.0, 0.06, -1.52)
		"missile":
			_vm_box(Vector3(0.42, 0.34, 0.72), Vector3(0.0, -0.04, 0.08), dark)
			for side in [-1.0, 1.0]:
				_vm_cyl(0.105, 1.0, Vector3(side * 0.13, 0.08, -0.58), metal)
				_vm_cyl(0.13, 0.13, Vector3(side * 0.13, 0.08, -1.12), dark)
				_vm_cyl(0.12, 0.22, Vector3(side * 0.13, 0.08, 0.67), brass)
			_vm_box(Vector3(0.16, 0.18, 0.28), Vector3(-0.28, 0.12, -0.12), rubber)
			_vm_box(Vector3(0.12, 0.12, 0.18), Vector3(0.0, -0.28, 0.12), dark)
			muzzle_point.position = Vector3(0.0, 0.08, -1.28)
		"mortar":
			_vm_cyl(0.16, 1.12, Vector3(0.0, 0.04, -0.50), metal, Vector3(68.0, 0.0, 0.0))
			_vm_box(Vector3(0.38, 0.08, 0.44), Vector3(0.0, -0.34, -0.18), dark)
			_vm_cyl(0.025, 0.62, Vector3(-0.22, -0.25, -0.32), rubber, Vector3(68.0, 0.0, -22.0))
			_vm_cyl(0.025, 0.62, Vector3(0.22, -0.25, -0.32), rubber, Vector3(68.0, 0.0, 22.0))
			_vm_box(Vector3(0.42, 0.06, 0.34), Vector3(0.0, -0.43, 0.0), dark)
			muzzle_point.position = Vector3(0.0, 0.24, -0.90)
		"shotgun":
			_vm_box(Vector3(0.24, 0.22, 0.72), Vector3(0.0, -0.02, -0.12), metal)
			_vm_cyl(0.058, 0.92, Vector3(0.0, 0.05, -0.76), dark)
			_vm_box(Vector3(0.24, 0.17, 0.34), Vector3(0.0, -0.15, 0.18), rubber)
			_vm_box(Vector3(0.16, 0.13, 0.36), Vector3(0.0, -0.11, -0.42), dark)
			_vm_cyl(0.018, 0.42, Vector3(0.16, -0.02, -0.15), brass, Vector3(90.0, 0.0, 90.0))
			_vm_box(Vector3(0.08, 0.12, 0.10), Vector3(0.0, 0.17, -0.62), dark)
			muzzle_point.position = Vector3(0.0, 0.05, -1.24)
		"pda":
			_vm_box(Vector3(0.40, 0.30, 0.06), Vector3(-0.18, -0.05, -0.10), dark)
			var screen_m := StandardMaterial3D.new()
			screen_m.albedo_color = Color(0.08, 0.46, 0.22)
			screen_m.emission_enabled = true
			screen_m.emission = Color(0.10, 0.85, 0.32)
			screen_m.emission_energy_multiplier = 2.2
			_vm_box(Vector3(0.32, 0.22, 0.018), Vector3(-0.18, -0.05, -0.14), screen_m)
			for row in range(3):
				for col in range(4):
					_vm_box(Vector3(0.045, 0.025, 0.008), Vector3(-0.29 + float(col) * 0.075, -0.10 + float(row) * 0.065, -0.153), screen_m)
			_vm_cyl(0.012, 0.26, Vector3(0.04, 0.20, -0.08), brass, Vector3(0.0, 0.0, 0.0))
			_vm_box(Vector3(0.08, 0.06, 0.10), Vector3(-0.18, -0.23, 0.0), rubber)
			muzzle_point.position = Vector3(0.0, 0.0, -0.6)

func get_crosshair_spread() -> float:
	return _dynamic_spread

func get_aim_distance() -> float:
	var origin := camera.global_position
	var target := origin + (-camera.global_transform.basis.z) * 500.0
	var query := PhysicsRayQueryParameters3D.create(origin, target, 3)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	return origin.distance_to(hit.position) if not hit.is_empty() else 500.0

func _vm_box(size: Vector3, pos: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	weapon_mount.add_child(mi)

func _vm_cyl(radius: float, height: float, pos: Vector3, mat: Material, rot_deg: Vector3 = Vector3(90.0, 0.0, 0.0)) -> void:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = radius
	cm.bottom_radius = radius
	cm.height = height
	mi.mesh = cm
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot_deg
	weapon_mount.add_child(mi)
