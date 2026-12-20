extends StaticBody3D

# Friendly Supply Airdrop berparasut (mirip fitur klasik The Last Defender):
# Jatuh perlahan dari langit dengan lampu suar hijau berkedip.
# Tembak peti atau parasutnya untuk langsung klaim bonus Koin, HP Bunker, atau Amunisi!

const MP = preload("res://scripts/mesh_primitives.gd")
const VFX = preload("res://scripts/vfx.gd")

signal claimed(reward_type: String, amount: int, label_text: String)

var fall_speed: float = 5.4
var sway_time: float = 0.0
var _beacon_light: MeshInstance3D
var _beacon_mat: StandardMaterial3D
var _claimed: bool = false
var _terrain: Node3D = null
var _ground_timer: float = 16.0
var _landed: bool = false
var _parachute_root: Node3D

func setup(spawn_pos: Vector3, terrain_ref: Node3D = null) -> void:
	_terrain = terrain_ref
	global_position = spawn_pos
	# Layer 2 agar bisa ditembak oleh hitscan & proyektil pemain, TAPI bukan grup "enemies"
	collision_layer = 2
	collision_mask = 0
	add_to_group("airdrops")

	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	# One lightweight body hitbox covers both the crate and the full parachute canopy.
	# Layer 2 is included in the player hitscan mask (3) and projectile sweeps.
	shape.size = Vector3(6.6, 8.0, 6.6)
	col.shape = shape
	col.position = Vector3(0.0, 3.6, 0.0)
	add_child(col)

	_build_visual()

func _build_visual() -> void:
	# Peti suplai militer hijau terang + pita biru-kuning kawan
	var crate_m := StandardMaterial3D.new()
	crate_m.albedo_texture = MP.load_tex("res://assets/textures/terrain/crate_wood_military.png")
	crate_m.albedo_color = Color(0.82, 1.15, 0.85)
	crate_m.roughness = 0.75
	var band_m := MP.make_emissive(Color(0.22, 0.92, 0.42), 1.6)
	var rope_m := MP.make_solid(Color(0.75, 0.72, 0.62), 0.9, 0.0)

	MP.add_prism(self, 2.2, 2.2, 2.1, 2.1, 1.85, Vector3(0.0, 0.92, 0.0), crate_m)
	MP.add_prism(self, 2.28, 0.34, 2.28, 0.34, 1.92, Vector3(0.0, 0.92, 0.0), band_m)
	MP.add_prism(self, 0.34, 2.28, 0.34, 2.28, 1.92, Vector3(0.0, 0.92, 0.0), band_m)

	# Lampu suar hijau berkedip di atas peti
	_beacon_mat = MP.make_emissive(Color(0.25, 1.0, 0.45), 4.0)
	_beacon_light = MP.add_sphere(self, 0.24, Vector3(0.0, 2.02, 0.0), _beacon_mat)

	# Parasut kubah putih-zaitun + 4 tali suspensi
	_parachute_root = Node3D.new()
	_parachute_root.position = Vector3(0.0, 1.85, 0.0)
	add_child(_parachute_root)

	var chute_m := StandardMaterial3D.new()
	chute_m.albedo_color = Color(0.86, 0.88, 0.80)
	chute_m.roughness = 0.88
	chute_m.cull_mode = BaseMaterial3D.CULL_DISABLED

	var chute := MeshInstance3D.new()
	chute.mesh = MP.dome_mesh(3.2, 2.0, 16, 6)
	chute.material_override = chute_m
	chute.position = Vector3(0.0, 3.2, 0.0)
	_parachute_root.add_child(chute)

	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var cord := MP.add_cyl(_parachute_root, 0.03, 0.03, 3.6, Vector3(sx * 1.15, 1.7, sz * 1.15), rope_m, Vector3(sz * 22.0, 0.0, -sx * 22.0), 6)
			cord.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _physics_process(delta: float) -> void:
	if _claimed:
		return
	sway_time += delta
	if _beacon_mat:
		_beacon_mat.emission_energy_multiplier = 2.0 + absf(sin(sway_time * 6.0)) * 4.5

	var ground_y := 0.0
	if is_instance_valid(_terrain) and _terrain.has_method("get_terrain_height"):
		ground_y = float(_terrain.call("get_terrain_height", global_position.x, global_position.z))

	if not _landed:
		global_position.y -= fall_speed * delta
		rotation.z = sin(sway_time * 2.1) * 0.14
		rotation.x = cos(sway_time * 1.7) * 0.10
		if global_position.y <= ground_y + 0.05:
			global_position.y = ground_y
			rotation = Vector3.ZERO
			_landed = true
			if is_instance_valid(_parachute_root):
				_parachute_root.visible = false
	else:
		_ground_timer -= delta
		if _ground_timer <= 0.0:
			queue_free()

func take_damage(_raw_damage: float, _armor_pen: float = 0.5) -> bool:
	if _claimed:
		return false
	_claimed = true
	collision_layer = 0
	var roll := randf()
	if roll < 0.36:
		claimed.emit("coins", 220, "SUPPLY AIRDROP: +220 KOIN!")
	elif roll < 0.68:
		claimed.emit("repair", 25, "SUPPLY AIRDROP: +25 HP BUNKER!")
	else:
		claimed.emit("ammo", 1, "SUPPLY AIRDROP: AMUNISI BERAT TERISI!")
	VFX.spawn_smoke_puff(get_parent(), global_position + Vector3(0.0, 1.2, 0.0))
	queue_free()
	return true
