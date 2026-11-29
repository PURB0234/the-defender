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

enum EnemyType { INFANTRY, JEEP, TANK, HELICOPTER, SCOUT, BOSS }

signal died(enemy: Node3D, reward_coins: int, score_value: int)
signal attacked_bunker(damage: float)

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
var _leg_l: Node3D
var _leg_r: Node3D
var _hp_bar_fill: MeshInstance3D
var _is_dead: bool = false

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

	hp = max_hp
	_attack_timer = randf_range(1.2, attack_interval)
	global_position = spawn_pos
	if enemy_type == EnemyType.HELICOPTER:
		global_position.y = _heli_altitude

	_build_mesh_and_collider()
	_build_hp_bar()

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
	if AssetLoader.try_add_model(_visual_root, "enemies", "infantry", 2.2):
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
	var glass_m := _mat(Color(0.18, 0.26, 0.32))
	var wheel_m := _mat(Color(0.12, 0.12, 0.12))

	_add_box(_visual_root, Vector3(2.4, 1.0, 4.4), Vector3(0.0, 0.9, 0.0), body_m)
	_add_box(_visual_root, Vector3(2.1, 0.85, 2.0), Vector3(0.0, 1.75, 0.2), glass_m)
	_add_box(_visual_root, Vector3(0.24, 0.24, 1.5), Vector3(0.0, 2.3, -0.5), wheel_m)
	for wx in [-1.25, 1.25]:
		for wz in [-1.4, 1.4]:
			_add_box(_visual_root, Vector3(0.45, 0.9, 0.9), Vector3(wx, 0.45, wz), wheel_m)

func _build_tank_visual() -> void:
	if AssetLoader.try_add_model(_visual_root, "enemies", "tank", 3.2):
		return
	var hull_m := _mat(Color(0.28, 0.33, 0.22))
	var track_m := _mat(Color(0.14, 0.14, 0.14))
	var turret_m := _mat(Color(0.32, 0.37, 0.25))

	_add_box(_visual_root, Vector3(3.6, 1.2, 5.8), Vector3(0.0, 0.95, 0.0), hull_m)
	_add_box(_visual_root, Vector3(0.7, 1.0, 6.0), Vector3(-1.95, 0.55, 0.0), track_m)
	_add_box(_visual_root, Vector3(0.7, 1.0, 6.0), Vector3(1.95, 0.55, 0.0), track_m)
	_add_box(_visual_root, Vector3(2.5, 1.05, 2.8), Vector3(0.0, 2.05, 0.15), turret_m)
	_add_box(_visual_root, Vector3(0.34, 0.34, 4.2), Vector3(0.0, 2.08, -2.6), track_m)

func _build_helicopter_visual() -> void:
	if AssetLoader.try_add_model(_visual_root, "enemies", "helicopter", 3):
		return
	var body_m := _mat(Color(0.25, 0.28, 0.26))
	var cockpit_m := _mat(Color(0.16, 0.34, 0.42))
	var rotor_m := _mat(Color(0.10, 0.10, 0.10))

	_add_box(_visual_root, Vector3(2.4, 2.0, 5.2), Vector3(0.0, 0.5, 0.0), body_m)
	_add_box(_visual_root, Vector3(2.0, 1.2, 1.8), Vector3(0.0, 0.65, -2.5), cockpit_m)
	_add_box(_visual_root, Vector3(0.75, 0.75, 4.8), Vector3(0.0, 0.85, 4.6), body_m)
	_add_box(_visual_root, Vector3(4.6, 0.3, 1.1), Vector3(0.0, 0.25, -0.4), body_m)

	_rotor_node = Node3D.new()
	_rotor_node.position = Vector3(0.0, 1.85, 0.0)
	_visual_root.add_child(_rotor_node)
	_add_box(_rotor_node, Vector3(10.5, 0.1, 0.4), Vector3.ZERO, rotor_m)
	_add_box(_rotor_node, Vector3(0.4, 0.1, 10.5), Vector3.ZERO, rotor_m)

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
		global_position.y = 0.0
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
	global_position.y = _heli_altitude + sin(_anim_time * 2.2) * 1.4

	var target_look := Vector3(0.0, global_position.y - 4.0, 0.0)
	if global_position.distance_to(target_look) > 1.0:
		look_at(target_look, Vector3.UP)

func _fire_at_bunker() -> void:
	var muzzle := global_position + Vector3(0.0, 1.5, 0.0)
	var bunker_pos := Vector3(randf_range(-1.8, 1.8), randf_range(0.8, 1.6), randf_range(-1.8, 1.8))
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

	if hp <= 0.0:
		_die()
		return true
	return false

func _die() -> void:
	_is_dead = true
	if enemy_type != EnemyType.INFANTRY:
		VFX.spawn_explosion(get_parent(), global_position + Vector3(0.0, 1.2, 0.0), 6.5)
	died.emit(self, reward_coins, score_value)
	queue_free()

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

func _add_box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)

func _mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.85
	return m
