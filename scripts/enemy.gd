extends CharacterBody3D

# 6 tipe musuh ala The Last Defender:
# 1. INFANTRY  : Tentara berlari mendekat dan menembak
# 2. JEEP      : Kendaraan lapis baja ringan & cepat
# 3. TANK      : Tank berat (kebal sebagian peluru biasa, lemah terhadap Cannon/Missile/Mortar)
# 4. HELICOPTER: Helikopter tempur terbang mengitari pangkalan
# 5. SCOUT      : Infanteri ringan yang bergerak cepat
# 6. BOSS       : Tank komandan berlapis baja, muncul tiap 5 wave

const VFX = preload("res://scripts/vfx.gd")
const AssetLoader = preload("res://scripts/asset_loader.gd")
const PBRMaterials = preload("res://scripts/pbr_materials.gd")

enum EnemyType { INFANTRY, JEEP, TANK, HELICOPTER, SCOUT, BOSS }

signal died(enemy: Node3D, reward_coins: int, score_value: int)
signal attacked_bunker(damage: float)

var sfx: Node = null
var terrain: Node3D = null
var enemy_type: int = EnemyType.INFANTRY
var max_hp: float = 60.0
var hp: float = 60.0
var armor: float = 0.0 # 0.0 = tanpa armor, 0.7 = armor berat
var move_speed: float = 7.0
var stop_distance: float = 16.0
var attack_damage: float = 5.0
var attack_interval: float = 1.6
var reward_coins: int = 50
var score_value: int = 100

var _attack_timer: float = 1.5
var _anim_time: float = 0.0
var _heli_orbit_dir: float = 1.0
var _heli_altitude: float = 18.0
var _visual_root: Node3D
var _rotor_node: Node3D
var _tail_rotor_node: Node3D
var _nav_lights: Array[MeshInstance3D] = []
var _damage_fx_timer: float = 0.0
var _leg_l: Node3D
var _leg_r: Node3D
var _arm_l: Node3D
var _arm_r: Node3D
var _hp_bar_fill: MeshInstance3D
var _hit_overlay_material: StandardMaterial3D
var _hit_flash_tween: Tween
var _is_dead: bool = false

func set_terrain(surface: Node3D) -> void:
	terrain = surface

func _terrain_height_at(x: float, z: float) -> float:
	if is_instance_valid(terrain) and terrain.has_method("get_terrain_height"):
		return float(terrain.call("get_terrain_height", x, z))
	return 0.0

func _terrain_normal_at(x: float, z: float) -> Vector3:
	if is_instance_valid(terrain) and terrain.has_method("get_terrain_normal"):
		var normal: Vector3 = terrain.call("get_terrain_normal", x, z)
		return normal
	return Vector3.UP

func setup(e_type: int, spawn_pos: Vector3, wave_multiplier: float = 1.0) -> void:
	enemy_type = e_type
	collision_layer = 2 # Layer Enemies
	collision_mask = 0
	add_to_group("enemies")

	match enemy_type:
		EnemyType.INFANTRY:
			max_hp = 52.0 * wave_multiplier
			armor = 0.0
			move_speed = randf_range(6.2, 8.2)
			stop_distance = randf_range(13.0, 22.0)
			attack_damage = 3.5
			attack_interval = randf_range(1.4, 2.1)
			reward_coins = 45
			score_value = 100
		EnemyType.JEEP:
			max_hp = 155.0 * wave_multiplier
			armor = 0.35
			move_speed = randf_range(11.5, 14.0)
			stop_distance = randf_range(22.0, 30.0)
			attack_damage = 7.5
			attack_interval = 1.5
			reward_coins = 110
			score_value = 250
		EnemyType.TANK:
			max_hp = 340.0 * wave_multiplier
			armor = 0.72
			move_speed = 4.8
			stop_distance = randf_range(28.0, 38.0)
			attack_damage = 16.0
			attack_interval = 3.2
			reward_coins = 220
			score_value = 500
		EnemyType.SCOUT:
			max_hp = 38.0 * wave_multiplier
			armor = 0.0
			move_speed = randf_range(10.5, 13.0)
			stop_distance = randf_range(10.0, 16.0)
			attack_damage = 2.8
			attack_interval = 1.25
			reward_coins = 55
			score_value = 140
		EnemyType.BOSS:
			max_hp = 1800.0 * wave_multiplier
			armor = 0.78
			move_speed = 3.2
			stop_distance = 36.0
			attack_damage = 28.0
			attack_interval = 2.2
			reward_coins = 1200
			score_value = 3000
		EnemyType.HELICOPTER:
			max_hp = 230.0 * wave_multiplier
			armor = 0.45
			move_speed = 14.5
			stop_distance = randf_range(30.0, 44.0)
			attack_damage = 10.0
			attack_interval = 2.1
			reward_coins = 260
			score_value = 600
			_heli_orbit_dir = -1.0 if randf() < 0.5 else 1.0
			_heli_altitude = randf_range(16.0, 24.0)

	# HP meningkat 14% per wave dari Main; damage naik lebih landai agar
	# musuh makin berbahaya tanpa membuat bunker cepat hancur.
	attack_damage *= 1.0 + maxf(0.0, wave_multiplier - 1.0) * 0.35

	hp = max_hp
	_attack_timer = randf_range(1.2, attack_interval)
	global_position = spawn_pos
	if enemy_type != EnemyType.HELICOPTER:
		global_position.y = _terrain_height_at(global_position.x, global_position.z)
	if enemy_type == EnemyType.HELICOPTER:
		global_position.y = _heli_altitude

	_build_mesh_and_collider()
	_build_hp_bar()
	# Siapkan overlay sekali; hit berikutnya cukup mengubah alpha material.
	_hit_overlay_material = StandardMaterial3D.new()
	_hit_overlay_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_hit_overlay_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_hit_overlay_material.albedo_color = Color(1.0, 1.0, 1.0, 0.0)
	_apply_overlay_recursive(_visual_root, _hit_overlay_material)

func _build_mesh_and_collider() -> void:
	_visual_root = Node3D.new()
	add_child(_visual_root)

	var col := CollisionShape3D.new()
	add_child(col)

	match enemy_type:
		EnemyType.INFANTRY, EnemyType.SCOUT:
			var box := BoxShape3D.new()
			box.size = Vector3(1.2, 2.2, 1.2)
			col.shape = box
			col.position = Vector3(0.0, 1.1, 0.0)
			_build_infantry_visual()
			if enemy_type == EnemyType.SCOUT:
				_visual_root.scale = Vector3.ONE * 0.88
		EnemyType.JEEP:
			var box := BoxShape3D.new()
			box.size = Vector3(2.8, 2.1, 4.6)
			col.shape = box
			col.position = Vector3(0.0, 1.1, 0.0)
			_build_jeep_visual()
		EnemyType.TANK, EnemyType.BOSS:
			var box := BoxShape3D.new()
			box.size = Vector3(4.2, 2.8, 6.2) if enemy_type == EnemyType.TANK else Vector3(6.0, 4.0, 8.0)
			col.shape = box
			col.position = Vector3(0.0, 1.4, 0.0)
			_build_tank_visual()
			if enemy_type == EnemyType.BOSS:
				_visual_root.scale = Vector3.ONE * 1.45
		EnemyType.HELICOPTER:
			var box := BoxShape3D.new()
			box.size = Vector3(4.8, 3.2, 8.2)
			col.shape = box
			col.position = Vector3(0.0, 0.5, 0.0)
			_build_helicopter_visual()

func _build_infantry_visual() -> void:
	var infantry_asset := "paratrooper" if enemy_type == EnemyType.SCOUT else "infantry"
	if AssetLoader.try_add_model(_visual_root, "enemies", infantry_asset, 2.2):
		return
	var uniform := _mat(Color(0.24, 0.28, 0.22))
	var vest := _mat(Color(0.16, 0.18, 0.16))
	var skin := _mat(Color(0.76, 0.60, 0.48))
	var helmet_m := _mat(Color(0.20, 0.26, 0.18))
	var gun_m := _mat(Color(0.12, 0.12, 0.13))

	_add_box(_visual_root, Vector3(0.68, 0.85, 0.40), Vector3(0.0, 1.25, 0.0), vest)
	_add_box(_visual_root, Vector3(0.42, 0.42, 0.42), Vector3(0.0, 1.92, 0.0), skin)
	_add_box(_visual_root, Vector3(0.48, 0.24, 0.48), Vector3(0.0, 2.08, 0.0), helmet_m)
	_add_box(_visual_root, Vector3(0.14, 0.16, 1.05), Vector3(0.32, 1.28, -0.45), gun_m)
	_add_box(_visual_root, Vector3(0.52, 0.66, 0.28), Vector3(0.0, 1.28, 0.31), uniform)
	_arm_l = Node3D.new()
	_arm_l.position = Vector3(-0.38, 1.62, -0.04)
	_visual_root.add_child(_arm_l)
	_add_box(_arm_l, Vector3(0.18, 0.18, 0.62), Vector3(0.0, -0.10, -0.24), uniform)
	_arm_r = Node3D.new()
	_arm_r.position = Vector3(0.38, 1.62, -0.04)
	_visual_root.add_child(_arm_r)
	_add_box(_arm_r, Vector3(0.18, 0.18, 0.62), Vector3(0.0, -0.10, -0.24), uniform)

	_leg_l = Node3D.new()
	_leg_l.position = Vector3(-0.18, 0.82, 0.0)
	_visual_root.add_child(_leg_l)
	_add_box(_leg_l, Vector3(0.24, 0.82, 0.26), Vector3(0.0, -0.41, 0.0), uniform)

	_leg_r = Node3D.new()
	_leg_r.position = Vector3(0.18, 0.82, 0.0)
	_visual_root.add_child(_leg_r)
	_add_box(_leg_r, Vector3(0.24, 0.82, 0.26), Vector3(0.0, -0.41, 0.0), uniform)

func _build_jeep_visual() -> void:
	if AssetLoader.try_add_model(_visual_root, "enemies", "jeep", 2.6):
		return
	var body_m := _mat(Color(0.34, 0.38, 0.26))
	var glass_m := PBRMaterials.get_material("tinted_glass", Color(0.22, 0.34, 0.39))
	var wheel_m := _mat(Color(0.12, 0.12, 0.12))
	var frame_m := PBRMaterials.get_material("gunmetal", Color(0.32, 0.36, 0.29))

	_add_box(_visual_root, Vector3(2.4, 1.0, 4.4), Vector3(0.0, 0.9, 0.0), body_m)
	_add_box(_visual_root, Vector3(2.1, 0.85, 2.0), Vector3(0.0, 1.75, 0.2), glass_m)
	_add_box(_visual_root, Vector3(0.24, 0.24, 1.5), Vector3(0.0, 2.3, -0.5), wheel_m)
	for wx in [-1.25, 1.25]:
		for wz in [-1.4, 1.4]:
			_add_box(_visual_root, Vector3(0.45, 0.9, 0.9), Vector3(wx, 0.45, wz), wheel_m)
	for wx in [-0.95, 0.95]:
		_add_box(_visual_root, Vector3(0.12, 1.35, 0.12), Vector3(wx, 1.85, -0.55), frame_m)
		_add_box(_visual_root, Vector3(0.12, 1.35, 0.12), Vector3(wx, 1.85, 0.85), frame_m)
		_add_box(_visual_root, Vector3(0.12, 0.12, 1.55), Vector3(wx, 2.5, 0.15), frame_m)
	_add_box(_visual_root, Vector3(0.18, 0.24, 1.6), Vector3(0.0, 2.65, -0.2), frame_m)
	_add_box(_visual_root, Vector3(0.12, 0.12, 0.16), Vector3(-0.82, 1.0, -2.15), _mat(Color(1.0, 0.78, 0.35)))
	_add_box(_visual_root, Vector3(0.12, 0.12, 0.16), Vector3(0.82, 1.0, -2.15), _mat(Color(1.0, 0.78, 0.35)))

func _build_tank_visual() -> void:
	var tank_asset := "boss_tank" if enemy_type == EnemyType.BOSS else "tank"
	if AssetLoader.try_add_model(_visual_root, "enemies", tank_asset, 3.2):
		return
	var hull_m := PBRMaterials.get_material("tank_armor", Color(0.85, 0.91, 0.72))
	var track_m := _mat(Color(0.14, 0.14, 0.14))
	var turret_m := _mat(Color(0.32, 0.37, 0.25))

	_add_box(_visual_root, Vector3(3.6, 1.2, 5.8), Vector3(0.0, 0.95, 0.0), hull_m)
	_add_box(_visual_root, Vector3(0.7, 1.0, 6.0), Vector3(-1.95, 0.55, 0.0), track_m)
	_add_box(_visual_root, Vector3(0.7, 1.0, 6.0), Vector3(1.95, 0.55, 0.0), track_m)
	_add_box(_visual_root, Vector3(2.5, 1.05, 2.8), Vector3(0.0, 2.05, 0.15), turret_m)
	_add_box(_visual_root, Vector3(0.34, 0.34, 4.2), Vector3(0.0, 2.08, -2.6), track_m)
	for side in [-1.0, 1.0]:
		for i in range(5):
			var wheel := MeshInstance3D.new()
			var wheel_mesh := CylinderMesh.new()
			wheel_mesh.top_radius = 0.34
			wheel_mesh.bottom_radius = 0.34
			wheel_mesh.height = 0.18
			wheel.mesh = wheel_mesh
			wheel.rotation_degrees.z = 90.0
			wheel.position = Vector3(side * 2.28, 0.55, -2.25 + float(i) * 1.12)
			wheel.material_override = track_m
			_visual_root.add_child(wheel)
		var angled_plate := _add_box(_visual_root, Vector3(0.42, 0.68, 2.0), Vector3(side * 1.55, 1.75, -1.45), hull_m)
		angled_plate.rotation_degrees.x = -18.0
	_add_box(_visual_root, Vector3(0.20, 0.42, 0.22), Vector3(0.9, 2.55, 0.85), track_m)
	_add_box(_visual_root, Vector3(0.08, 1.2, 0.08), Vector3(-0.95, 2.95, 0.75), track_m)
	_add_box(_visual_root, Vector3(0.22, 0.20, 0.18), Vector3(-1.25, 1.35, -2.95), _mat(Color(1.0, 0.78, 0.35)))
	_add_box(_visual_root, Vector3(0.22, 0.20, 0.18), Vector3(1.25, 1.35, -2.95), _mat(Color(1.0, 0.78, 0.35)))

func _build_helicopter_visual() -> void:
	if AssetLoader.try_add_model(_visual_root, "enemies", "helicopter", 3):
		return
	var body_m := _mat(Color(0.25, 0.28, 0.26))
	var cockpit_m := PBRMaterials.get_material("tinted_glass", Color(0.24, 0.42, 0.52))
	var rotor_m := _mat(Color(0.10, 0.10, 0.10))

	_add_box(_visual_root, Vector3(2.4, 2.0, 5.2), Vector3(0.0, 0.5, 0.0), body_m)
	_add_box(_visual_root, Vector3(2.0, 1.2, 1.8), Vector3(0.0, 0.65, -2.5), cockpit_m)
	_add_box(_visual_root, Vector3(0.42, 0.46, 1.4), Vector3(-1.38, 0.0, -0.6), body_m)
	_add_box(_visual_root, Vector3(0.42, 0.46, 1.4), Vector3(1.38, 0.0, -0.6), body_m)
	_add_box(_visual_root, Vector3(0.18, 0.18, 2.8), Vector3(-1.38, -0.15, -0.6), rotor_m)
	_add_box(_visual_root, Vector3(0.18, 0.18, 2.8), Vector3(1.38, -0.15, -0.6), rotor_m)
	_add_box(_visual_root, Vector3(0.75, 0.75, 4.8), Vector3(0.0, 0.85, 4.6), body_m)
	_add_box(_visual_root, Vector3(4.6, 0.3, 1.1), Vector3(0.0, 0.25, -0.4), body_m)

	_rotor_node = Node3D.new()
	_rotor_node.position = Vector3(0.0, 1.85, 0.0)
	_visual_root.add_child(_rotor_node)
	_add_box(_rotor_node, Vector3(10.5, 0.1, 0.4), Vector3.ZERO, rotor_m)
	_add_box(_rotor_node, Vector3(0.4, 0.1, 10.5), Vector3.ZERO, rotor_m)
	_tail_rotor_node = Node3D.new()
	_tail_rotor_node.position = Vector3(0.0, 0.85, 6.8)
	_visual_root.add_child(_tail_rotor_node)
	_add_box(_tail_rotor_node, Vector3(0.12, 2.2, 0.18), Vector3.ZERO, rotor_m)
	_add_box(_tail_rotor_node, Vector3(1.8, 0.12, 0.18), Vector3.ZERO, rotor_m)
	for side in [-1.0, 1.0]:
		var nav := MeshInstance3D.new()
		var nav_mesh := SphereMesh.new()
		nav_mesh.radius = 0.12
		nav_mesh.height = 0.24
		nav.mesh = nav_mesh
		var nav_mat := StandardMaterial3D.new()
		nav_mat.albedo_color = Color(1.0, 0.04, 0.025) if side < 0.0 else Color(0.08, 1.0, 0.22)
		nav_mat.emission_enabled = true
		nav_mat.emission = nav_mat.albedo_color
		nav_mat.emission_energy_multiplier = 2.8
		nav.material_override = nav_mat
		nav.position = Vector3(side * 2.5, 0.7, 0.0)
		_visual_root.add_child(nav)
		_nav_lights.append(nav)

func _build_hp_bar() -> void:
	var bar_y := 2.7
	if enemy_type == EnemyType.BOSS:
		bar_y = 5.2
	elif enemy_type == EnemyType.TANK:
		bar_y = 3.5
	elif enemy_type == EnemyType.HELICOPTER:
		bar_y = 2.8

	_hp_bar_fill = MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(2.2, 0.22, 0.08)
	_hp_bar_fill.mesh = bm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.95, 0.22, 0.18)
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_hp_bar_fill.material_override = mat
	_hp_bar_fill.position = Vector3(0.0, bar_y, 0.0)
	_hp_bar_fill.visible = false
	add_child(_hp_bar_fill)

func _physics_process(delta: float) -> void:
	if _is_dead:
		return
	_anim_time += delta
	if enemy_type == EnemyType.HELICOPTER:
		AssetLoader.rotate_model_components(_visual_root, delta)
		if _tail_rotor_node:
			_tail_rotor_node.rotation.z += 32.0 * delta
		for nav_light in _nav_lights:
			nav_light.visible = fmod(_anim_time, 0.8) < 0.4
	if enemy_type != EnemyType.INFANTRY and enemy_type != EnemyType.SCOUT and hp / max_hp < 0.45:
		_damage_fx_timer -= delta
		if _damage_fx_timer <= 0.0:
			_damage_fx_timer = 0.32
			VFX.spawn_smoke_puff(get_parent(), global_position + Vector3(0.0, 1.8, 0.0))
			if randf() < 0.28:
				VFX.spawn_impact(get_parent(), global_position + Vector3(0.0, 1.2, 0.0), Vector3.UP, true)

	var to_bunker := Vector3(-global_position.x, 0.0, -global_position.z)
	var flat_dist := to_bunker.length()
	var dir_to_bunker := to_bunker.normalized() if flat_dist > 0.01 else Vector3.FORWARD

	if enemy_type == EnemyType.HELICOPTER:
		_update_helicopter(delta, flat_dist, dir_to_bunker)
	else:
		_update_ground_unit(delta, flat_dist, dir_to_bunker)

	# Arahkan HP bar menghadap bunker (pusat 0,0,0)
	if _hp_bar_fill.visible and flat_dist > 0.5:
		_hp_bar_fill.look_at(Vector3(0.0, _hp_bar_fill.global_position.y, 0.0), Vector3.UP)

	# Menyerang bunker saat masuk jangkauan tembak
	if flat_dist <= stop_distance + 18.0:
		_attack_timer -= delta
		if _attack_timer <= 0.0:
			_attack_timer = attack_interval
			_fire_at_bunker()

func _update_ground_unit(delta: float, flat_dist: float, dir_to_bunker: Vector3) -> void:
	if flat_dist > stop_distance:
		global_position += dir_to_bunker * move_speed * delta
		global_position.y = _terrain_height_at(global_position.x, global_position.z)
		if (enemy_type == EnemyType.INFANTRY or enemy_type == EnemyType.SCOUT) and _leg_l and _leg_r:
			var swing := sin(_anim_time * 11.0) * 0.65
			_leg_l.rotation.x = swing
			_leg_r.rotation.x = -swing
	else:
		if (enemy_type == EnemyType.INFANTRY or enemy_type == EnemyType.SCOUT) and _leg_l and _leg_r:
			_leg_l.rotation.x = 0.0
			_leg_r.rotation.x = 0.0

	var target_look := Vector3(0.0, global_position.y, 0.0)
	if global_position.distance_to(target_look) > 0.5:
		look_at(target_look, Vector3.UP)
	if enemy_type == EnemyType.JEEP or enemy_type == EnemyType.TANK or enemy_type == EnemyType.BOSS:
		var terrain_normal := _terrain_normal_at(global_position.x, global_position.z)
		var target_pitch := atan2(terrain_normal.z, terrain_normal.y)
		var target_roll := -atan2(terrain_normal.x, terrain_normal.y)
		rotation.x = lerp_angle(rotation.x, target_pitch, clampf(delta * 3.5, 0.0, 1.0))
		rotation.z = lerp_angle(rotation.z, target_roll, clampf(delta * 3.5, 0.0, 1.0))

func _update_helicopter(delta: float, flat_dist: float, dir_to_bunker: Vector3) -> void:
	if _rotor_node:
		_rotor_node.rotation.y += 24.0 * delta

	var tangent := Vector3(-dir_to_bunker.z, 0.0, dir_to_bunker.x) * _heli_orbit_dir
	var radial_push := 0.0
	if flat_dist > stop_distance + 4.0:
		radial_push = 1.0
	elif flat_dist < stop_distance - 4.0:
		radial_push = -0.6

	var move_dir := (tangent * 0.85 + dir_to_bunker * radial_push).normalized()
	global_position += move_dir * move_speed * delta
	global_position.y = _terrain_height_at(global_position.x, global_position.z) + _heli_altitude + sin(_anim_time * 2.2) * 1.4

	var target_look := Vector3(0.0, global_position.y - 4.0, 0.0)
	if global_position.distance_to(target_look) > 1.0:
		look_at(target_look, Vector3.UP)

func _fire_at_bunker() -> void:
	var muzzle := global_position + Vector3(0.0, 1.5, 0.0)
	var bunker_pos := Vector3(randf_range(-1.8, 1.8), randf_range(0.8, 1.6), randf_range(-1.8, 1.8))
	if (enemy_type == EnemyType.INFANTRY or enemy_type == EnemyType.SCOUT) and _arm_l and _arm_r:
		var arm_tween := create_tween()
		arm_tween.tween_property(_arm_l, "rotation:x", -0.12, 0.06)
		arm_tween.parallel().tween_property(_arm_r, "rotation:x", -0.12, 0.06)
		arm_tween.tween_property(_arm_l, "rotation:x", 0.0, 0.12)
		arm_tween.parallel().tween_property(_arm_r, "rotation:x", 0.0, 0.12)
	VFX.spawn_enemy_muzzle(get_parent(), muzzle, Color(1.0, 0.30, 0.12))
	if is_instance_valid(sfx):
		sfx.play("enemy_fire", -16.0, 0.18)
	VFX.spawn_tracer(get_parent(), muzzle, bunker_pos, Color(1.0, 0.32, 0.18))
	attacked_bunker.emit(attack_damage)

func take_damage(raw_damage: float, armor_pen: float = 0.5) -> bool:
	if _is_dead:
		return false
	var effective_armor := maxf(0.0, armor - armor_pen * 0.65)
	var final_dmg := raw_damage * (1.0 - effective_armor)
	hp -= maxf(final_dmg, raw_damage * 0.15)

	_hp_bar_fill.visible = true
	var ratio := clampf(hp / max_hp, 0.02, 1.0)
	_hp_bar_fill.scale.x = ratio

	_flash_hit_overlay()
	if hp <= 0.0:
		_die()
		return true
	return false

func _flash_hit_overlay() -> void:
	if _hit_overlay_material == null:
		return
	if _hit_flash_tween != null and _hit_flash_tween.is_running():
		_hit_flash_tween.kill()
	_hit_overlay_material.albedo_color.a = 0.72
	_hit_flash_tween = create_tween()
	_hit_flash_tween.tween_property(_hit_overlay_material, "albedo_color:a", 0.0, 0.075)

func _apply_overlay_recursive(node: Node, overlay: Material) -> void:
	if node is MeshInstance3D:
		(node as MeshInstance3D).material_overlay = overlay
	for child in node.get_children():
		_apply_overlay_recursive(child, overlay)

func _clear_overlay_recursive(node: Node) -> void:
	if not is_instance_valid(node):
		return
	if node is MeshInstance3D:
		(node as MeshInstance3D).material_overlay = null
	for child in node.get_children():
		_clear_overlay_recursive(child)

func _die() -> void:
	_is_dead = true
	collision_layer = 0
	collision_mask = 0
	var collider := get_node_or_null("CollisionShape3D") as CollisionShape3D
	if collider:
		collider.set_deferred("disabled", true)
	died.emit(self, reward_coins, score_value)
	if enemy_type == EnemyType.INFANTRY or enemy_type == EnemyType.SCOUT:
		queue_free()
		return
	VFX.spawn_explosion(get_parent(), global_position + Vector3(0.0, 1.2, 0.0), 6.5)
	VFX.spawn_burning_wreck(get_parent(), global_position + Vector3(0.0, 1.0, 0.0))
	var charred := StandardMaterial3D.new()
	charred.albedo_color = Color(0.075, 0.07, 0.06)
	charred.roughness = 0.98
	charred.metallic = 0.15
	_apply_overlay_recursive(_visual_root, charred)
	var wreck_tween := create_tween()
	wreck_tween.tween_interval(4.3)
	wreck_tween.set_parallel(true)
	wreck_tween.tween_property(_visual_root, "position:y", -2.0, 0.8)
	wreck_tween.tween_property(_visual_root, "scale", Vector3.ONE * 0.72, 0.8)
	wreck_tween.chain().tween_callback(queue_free)

func get_radar_color() -> Color:
	match enemy_type:
		EnemyType.INFANTRY:
			return Color(1.0, 0.22, 0.22)
		EnemyType.JEEP:
			return Color(1.0, 0.58, 0.18)
		EnemyType.TANK:
			return Color(1.0, 0.85, 0.15)
		EnemyType.HELICOPTER:
			return Color(0.25, 0.88, 1.0)
		EnemyType.SCOUT:
			return Color(0.95, 0.35, 0.55)
		EnemyType.BOSS:
			return Color(0.95, 0.12, 0.08)
	return Color.RED

func _add_box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	return mi

func _mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.85
	return m
