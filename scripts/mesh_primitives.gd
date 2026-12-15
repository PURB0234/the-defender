@tool
extends RefCounted
class_name MeshPrimitives

# Generator mesh 3D berprofil miring/chamfer/tapered/dome ringan untuk senjata, kendaraan & parasut
# Semua winding segitiga terverifikasi searah jarum jam (CW) agar normal menghadap keluar.

static var _mat_cache: Dictionary = {}
static var _tex_cache: Dictionary = {}

static func load_tex(path: String) -> Texture2D:
	if _tex_cache.has(path):
		return _tex_cache[path] as Texture2D
	if ResourceLoader.exists(path):
		var tex := load(path) as Texture2D
		_tex_cache[path] = tex
		return tex
	return null

static func make_gunmetal(tint: Color = Color.WHITE, metallic: float = 0.72, roughness: float = 0.42) -> StandardMaterial3D:
	var key := "gm_%s_%.2f_%.2f" % [tint.to_html(false), metallic, roughness]
	if _mat_cache.has(key):
		return _mat_cache[key] as StandardMaterial3D
	var m := StandardMaterial3D.new()
	m.albedo_color = tint
	m.albedo_texture = load_tex("res://assets/textures/weapons/gunmetal_worn.png")
	m.normal_enabled = true
	m.normal_texture = load_tex("res://assets/textures/weapons/gunmetal_normal.png")
	m.normal_scale = 0.45
	m.metallic = metallic
	m.roughness = roughness
	m.uv1_scale = Vector3(2.0, 2.0, 2.0)
	_mat_cache[key] = m
	return m

static func make_olive_armor(tint: Color = Color.WHITE, metallic: float = 0.25, roughness: float = 0.68) -> StandardMaterial3D:
	var key := "ol_%s_%.2f_%.2f" % [tint.to_html(false), metallic, roughness]
	if _mat_cache.has(key):
		return _mat_cache[key] as StandardMaterial3D
	var m := StandardMaterial3D.new()
	m.albedo_color = tint
	m.albedo_texture = load_tex("res://assets/textures/weapons/olive_painted_metal.png")
	m.normal_enabled = true
	m.normal_texture = load_tex("res://assets/textures/weapons/gunmetal_normal.png")
	m.normal_scale = 0.22
	m.metallic = metallic
	m.roughness = roughness
	_mat_cache[key] = m
	return m

static func make_wood(tint: Color = Color.WHITE) -> StandardMaterial3D:
	var key := "wd_%s" % tint.to_html(false)
	if _mat_cache.has(key):
		return _mat_cache[key] as StandardMaterial3D
	var m := StandardMaterial3D.new()
	m.albedo_color = tint
	m.albedo_texture = load_tex("res://assets/textures/weapons/wood_stock.png")
	m.roughness = 0.56
	m.metallic = 0.05
	_mat_cache[key] = m
	return m

static func make_tread() -> StandardMaterial3D:
	if _mat_cache.has("tread"):
		return _mat_cache["tread"] as StandardMaterial3D
	var m := StandardMaterial3D.new()
	m.albedo_texture = load_tex("res://assets/textures/weapons/tank_tread.png")
	m.roughness = 0.85
	m.metallic = 0.30
	m.uv1_scale = Vector3(1.0, 3.0, 1.0)
	_mat_cache["tread"] = m
	return m

static func make_camo(tint: Color = Color.WHITE) -> StandardMaterial3D:
	var key := "cm_%s" % tint.to_html(false)
	if _mat_cache.has(key):
		return _mat_cache[key] as StandardMaterial3D
	var m := StandardMaterial3D.new()
	m.albedo_color = tint
	m.albedo_texture = load_tex("res://assets/textures/weapons/soldier_camo.png")
	m.roughness = 0.90
	m.metallic = 0.0
	_mat_cache[key] = m
	return m

static func make_solid(color: Color, roughness: float = 0.72, metallic: float = 0.15) -> StandardMaterial3D:
	var key := "sol_%s_%.2f_%.2f" % [color.to_html(false), roughness, metallic]
	if _mat_cache.has(key):
		return _mat_cache[key] as StandardMaterial3D
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	m.metallic = metallic
	_mat_cache[key] = m
	return m

static func make_emissive(color: Color, energy: float = 2.6) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	m.roughness = 0.3
	return m


static func _cached_weapon_material(key: String, albedo_path: String, normal_path: String, tint: Color, metallic: float, roughness: float) -> StandardMaterial3D:
	if _mat_cache.has(key):
		return _mat_cache[key] as StandardMaterial3D
	var mat := StandardMaterial3D.new()
	mat.albedo_color = tint
	mat.albedo_texture = load_tex(albedo_path)
	var normal_tex := load_tex(normal_path) if not normal_path.is_empty() else null
	if normal_tex != null:
		mat.normal_enabled = true
		mat.normal_texture = normal_tex
		mat.normal_scale = 0.55
	mat.metallic = metallic
	mat.roughness = roughness
	_mat_cache[key] = mat
	return mat

static func make_receiver_metal(tint: Color = Color.WHITE) -> StandardMaterial3D:
	return _cached_weapon_material("receiver_%s" % tint.to_html(false), "res://assets/textures/weapons/receiver_detail.png", "res://assets/textures/weapons/gunmetal_normal.png", tint, 0.72, 0.42)

static func make_heatshield() -> StandardMaterial3D:
	var mat := _cached_weapon_material("heatshield", "res://assets/textures/weapons/heatshield_perforated.png", "res://assets/textures/weapons/heatshield_normal.png", Color.WHITE, 0.65, 0.46)
	mat.uv1_scale = Vector3(1.6, 1.0, 1.0)
	return mat

static func make_polymer(tint: Color = Color.WHITE) -> StandardMaterial3D:
	return _cached_weapon_material("polymer_%s" % tint.to_html(false), "res://assets/textures/weapons/polymer_grip.png", "res://assets/textures/weapons/polymer_grip_normal.png", tint, 0.08, 0.86)

static func make_ammo_box() -> StandardMaterial3D:
	return _cached_weapon_material("ammo_box", "res://assets/textures/weapons/ammo_box_m249.png", "", Color.WHITE, 0.12, 0.78)

static func make_pda_screen() -> StandardMaterial3D:
	if _mat_cache.has("pda_screen"):
		return _mat_cache["pda_screen"] as StandardMaterial3D
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = load_tex("res://assets/textures/weapons/pda_tactical_screen.png")
	mat.emission_enabled = mat.albedo_texture != null
	mat.emission_texture = mat.albedo_texture
	mat.emission = Color.WHITE
	mat.emission_energy_multiplier = 1.45
	mat.roughness = 0.20
	_mat_cache["pda_screen"] = mat
	return mat

static func make_ammo_belt_mat() -> StandardMaterial3D:
	return _cached_weapon_material("ammo_belt", "res://assets/textures/weapons/ammo_belt_strip.png", "", Color.WHITE, 0.55, 0.35)

static func make_minigun_housing() -> StandardMaterial3D:
	var key := "minigun_housing"
	if _mat_cache.has(key):
		return _mat_cache[key] as StandardMaterial3D
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = load_tex("res://assets/textures/weapons/minigun_motor_housing.png")
	mat.normal_texture = load_tex("res://assets/textures/weapons/minigun_motor_normal.png")
	mat.normal_enabled = mat.normal_texture != null
	mat.normal_scale = 0.55
	mat.metallic = 0.68
	mat.roughness = 0.44
	_mat_cache[key] = mat
	return mat

static func make_minigun_chute() -> StandardMaterial3D:
	var key := "minigun_chute"
	if _mat_cache.has(key):
		return _mat_cache[key] as StandardMaterial3D
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = load_tex("res://assets/textures/weapons/minigun_ammo_chute.png")
	mat.metallic = 0.60
	mat.roughness = 0.40
	mat.uv1_scale = Vector3(1.0, 2.2, 1.0)
	_mat_cache[key] = mat
	return mat

static func make_minigun_barrel_mat() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = load_tex("res://assets/textures/weapons/minigun_barrel_heat.png")
	mat.normal_texture = load_tex("res://assets/textures/weapons/gunmetal_normal.png")
	mat.normal_enabled = mat.normal_texture != null
	mat.normal_scale = 0.55
	mat.metallic = 0.78
	mat.roughness = 0.34
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.14, 0.02)
	mat.emission_energy_multiplier = 0.0
	return mat


static func make_cannon_shield(tint: Color = Color.WHITE) -> StandardMaterial3D:
	var key := "cannon_shield_%s" % tint.to_html(false)
	if _mat_cache.has(key):
		return _mat_cache[key] as StandardMaterial3D
	var mat := StandardMaterial3D.new()
	mat.albedo_color = tint
	mat.albedo_texture = load_tex("res://assets/textures/weapons/cannon_armor_shield.png")
	mat.normal_texture = load_tex("res://assets/textures/weapons/cannon_armor_normal.png")
	mat.normal_enabled = mat.normal_texture != null
	mat.normal_scale = 0.65
	mat.metallic = 0.38
	mat.roughness = 0.62
	_mat_cache[key] = mat
	return mat

static func make_cannon_barrel() -> StandardMaterial3D:
	var key := "cannon_barrel"
	if _mat_cache.has(key):
		return _mat_cache[key] as StandardMaterial3D
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = load_tex("res://assets/textures/weapons/cannon_barrel_worn.png")
	mat.normal_texture = load_tex("res://assets/textures/weapons/gunmetal_normal.png")
	mat.normal_enabled = mat.normal_texture != null
	mat.normal_scale = 0.25
	mat.metallic = 0.45
	mat.roughness = 0.54
	_mat_cache[key] = mat
	return mat

static func make_cannon_hydraulic() -> StandardMaterial3D:
	var key := "cannon_hydraulic"
	if _mat_cache.has(key):
		return _mat_cache[key] as StandardMaterial3D
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = load_tex("res://assets/textures/weapons/cannon_hydraulic_brass.png")
	mat.metallic = 0.78
	mat.roughness = 0.30
	_mat_cache[key] = mat
	return mat


static func make_mortar_tube() -> StandardMaterial3D:
	var key := "mortar_tube"
	if _mat_cache.has(key):
		return _mat_cache[key] as StandardMaterial3D
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = load_tex("res://assets/textures/weapons/mortar_tube_finned.png")
	mat.normal_texture = load_tex("res://assets/textures/weapons/mortar_tube_normal.png")
	mat.normal_enabled = mat.normal_texture != null
	mat.normal_scale = 0.65
	mat.metallic = 0.42
	mat.roughness = 0.56
	_mat_cache[key] = mat
	return mat

static func make_mortar_baseplate() -> StandardMaterial3D:
	var key := "mortar_baseplate"
	if _mat_cache.has(key):
		return _mat_cache[key] as StandardMaterial3D
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = load_tex("res://assets/textures/weapons/mortar_baseplate.png")
	mat.metallic = 0.52
	mat.roughness = 0.68
	_mat_cache[key] = mat
	return mat

static func make_mortar_target_ring() -> StandardMaterial3D:
	var key := "mortar_target_ring"
	if _mat_cache.has(key):
		return _mat_cache[key] as StandardMaterial3D
	var mat := StandardMaterial3D.new()
	var ring_texture := load_tex("res://assets/textures/weapons/mortar_target_ring.png")
	if ring_texture == null:
		var ring_image := Image.create(128, 128, false, Image.FORMAT_RGBA8)
		ring_image.fill(Color(0.0, 0.0, 0.0, 0.0))
		for py in range(128):
			for px in range(128):
				var radial_dist := Vector2(float(px) - 63.5, float(py) - 63.5).length()
				if absf(radial_dist - 54.0) < 2.0 or absf(radial_dist - 47.0) < 1.0:
					ring_image.set_pixel(px, py, Color(1.0, 0.88, 0.48, 0.94))
		ring_texture = ImageTexture.create_from_image(ring_image)
	mat.albedo_texture = ring_texture
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = Color(1.0, 0.95, 0.85, 0.92)
	_mat_cache[key] = mat
	return mat

static func make_mortar_laser_mat() -> StandardMaterial3D:
	var key := "mortar_laser"
	if _mat_cache.has(key):
		return _mat_cache[key] as StandardMaterial3D
	var mat := StandardMaterial3D.new()
	var laser_texture := load_tex("res://assets/textures/weapons/mortar_laser_beam.png")
	if laser_texture == null:
		var laser_image := Image.create(64, 16, false, Image.FORMAT_RGBA8)
		laser_image.fill(Color(1.0, 1.0, 1.0, 0.0))
		for py in range(16):
			var vertical_alpha := clampf(1.0 - absf(float(py) - 7.5) / 8.0, 0.0, 1.0)
			for px in range(64):
				var pulse_alpha := 0.72 + 0.28 * sin(float(px) / 63.0 * PI)
				laser_image.set_pixel(px, py, Color(1.0, 1.0, 1.0, vertical_alpha * pulse_alpha))
		laser_texture = ImageTexture.create_from_image(laser_image)
	mat.albedo_texture = laser_texture
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.uv1_scale = Vector3(6.0, 1.0, 1.0)
	mat.albedo_color = Color(0.65, 1.0, 0.36, 0.92)
	_mat_cache[key] = mat
	return mat


static func make_missile_tube() -> StandardMaterial3D:
	var key := "missile_tube"
	if _mat_cache.has(key):
		return _mat_cache[key] as StandardMaterial3D
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.92, 0.94, 0.88)
	mat.albedo_texture = load_tex("res://assets/textures/weapons/missile_tube_body.png")
	mat.normal_texture = load_tex("res://assets/textures/weapons/missile_tube_normal.png")
	mat.normal_enabled = mat.normal_texture != null
	mat.normal_scale = 0.55
	mat.metallic = 0.28
	mat.roughness = 0.64
	_mat_cache[key] = mat
	return mat

static func make_missile_clu_body() -> StandardMaterial3D:
	var key := "missile_clu_body"
	if _mat_cache.has(key):
		return _mat_cache[key] as StandardMaterial3D
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.82, 0.86, 0.76)
	mat.albedo_texture = load_tex("res://assets/textures/weapons/missile_clu_body.png")
	mat.metallic = 0.35
	mat.roughness = 0.68
	_mat_cache[key] = mat
	return mat

static func make_missile_clu_screen() -> StandardMaterial3D:
	var key := "missile_clu_screen"
	if _mat_cache.has(key):
		return _mat_cache[key] as StandardMaterial3D
	var mat := StandardMaterial3D.new()
	var screen_tex := load_tex("res://assets/textures/weapons/missile_clu_screen.png")
	mat.albedo_color = Color(0.28, 0.72, 0.40) if screen_tex == null else Color.WHITE
	mat.albedo_texture = screen_tex
	mat.emission_enabled = true
	mat.emission_texture = screen_tex
	mat.emission = Color(0.75, 1.0, 0.80)
	mat.emission_energy_multiplier = 1.65
	mat.roughness = 0.18
	_mat_cache[key] = mat
	return mat

static func add_curved_ammo_belt(parent: Node3D, count: int, start_pos: Vector3, mid_pos: Vector3, end_pos: Vector3, brass_mat: Material, tip_mat: Material, link_mat: Material) -> Node3D:
	var root := Node3D.new()
	root.name = "CurvedAmmoBelt"
	parent.add_child(root)
	var safe_count: int = clampi(count, 2, 32)
	for i in range(safe_count):
		var t: float = float(i) / float(safe_count - 1)
		var omt: float = 1.0 - t
		var pos: Vector3 = start_pos * omt * omt + mid_pos * 2.0 * omt * t + end_pos * t * t
		var tangent: Vector3 = (mid_pos - start_pos) * (2.0 * omt) + (end_pos - mid_pos) * (2.0 * t)
		if tangent.length_squared() < 0.0001:
			tangent = Vector3.FORWARD
		tangent = tangent.normalized()
		var bullet := Node3D.new()
		bullet.position = pos
		bullet.basis = Basis().looking_at(tangent, Vector3.UP)
		root.add_child(bullet)
		add_cyl(bullet, 0.010, 0.010, 0.064, Vector3.ZERO, brass_mat, Vector3(90.0, 0.0, 0.0), 8)
		add_cyl(bullet, 0.0015, 0.009, 0.026, Vector3(0.0, 0.0, -0.043), tip_mat, Vector3(90.0, 0.0, 0.0), 8)
		var link := add_prism(bullet, 0.026, 0.018, 0.026, 0.018, 0.010, Vector3(0.0, -0.010, 0.0), link_mat)
		link.rotation_degrees.z = 90.0
	return root

static func tapered_prism(
	bottom_w: float,
	bottom_d: float,
	top_w: float,
	top_d: float,
	height: float,
	top_offset: Vector2 = Vector2.ZERO
) -> ArrayMesh:
	# Prisma miring (frustum) berpusat di Y=0 (alas di -h/2, atas di +h/2)
	var hy := height * 0.5
	var bw := bottom_w * 0.5
	var bd := bottom_d * 0.5
	var tw := top_w * 0.5
	var td := top_d * 0.5
	var ox := top_offset.x
	var oz := top_offset.y

	var b: Array[Vector3] = [
		Vector3(-bw, -hy, -bd),
		Vector3(bw, -hy, -bd),
		Vector3(bw, -hy, bd),
		Vector3(-bw, -hy, bd)
	]
	var t: Array[Vector3] = [
		Vector3(-tw + ox, hy, -td + oz),
		Vector3(tw + ox, hy, -td + oz),
		Vector3(tw + ox, hy, td + oz),
		Vector3(-tw + ox, hy, td + oz)
	]

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# TOP (+Y)
	_add_quad(st, t[0], t[1], t[2], t[3])
	# BOTTOM (-Y)
	_add_quad(st, b[0], b[3], b[2], b[1])
	# BACK (-Z)
	_add_quad(st, b[0], b[1], t[1], t[0])
	# RIGHT (+X)
	_add_quad(st, b[1], b[2], t[2], t[1])
	# FRONT (+Z)
	_add_quad(st, b[2], b[3], t[3], t[2])
	# LEFT (-X)
	_add_quad(st, b[3], b[0], t[0], t[3])

	st.generate_normals()
	st.generate_tangents()
	return st.commit()

static func _add_quad(st: SurfaceTool, v0: Vector3, v1: Vector3, v2: Vector3, v3: Vector3) -> void:
	# 2 segitiga CW: (v0, v1, v2) dan (v0, v2, v3)
	st.set_uv(Vector2(0.0, 1.0)); st.add_vertex(v0)
	st.set_uv(Vector2(1.0, 1.0)); st.add_vertex(v1)
	st.set_uv(Vector2(1.0, 0.0)); st.add_vertex(v2)

	st.set_uv(Vector2(0.0, 1.0)); st.add_vertex(v0)
	st.set_uv(Vector2(1.0, 0.0)); st.add_vertex(v2)
	st.set_uv(Vector2(0.0, 0.0)); st.add_vertex(v3)

static func dome_mesh(radius: float, height: float, segments: int = 16, rings: int = 7) -> ArrayMesh:
	# Kubah setengah bola (untuk helm, kubah parasut, cupola tank) dengan winding CW keluar
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for r in range(rings + 1):
		var phi := float(r) / float(rings) * (PI * 0.5)
		var y := sin(phi) * height
		var ring_r := cos(phi) * radius
		for s in range(segments + 1):
			var theta := float(s) / float(segments) * TAU
			var x := cos(theta) * ring_r
			var z := sin(theta) * ring_r
			st.set_uv(Vector2(float(s) / float(segments), float(r) / float(rings)))
			st.add_vertex(Vector3(x, y, z))
	for r in range(rings):
		for s in range(segments):
			var a := r * (segments + 1) + s
			var b := a + 1
			var c := a + segments + 1
			var d := c + 1
			# CW outward: (a, b, c) dan (b, d, c)
			st.add_index(a); st.add_index(b); st.add_index(c)
			st.add_index(b); st.add_index(d); st.add_index(c)
	st.generate_normals()
	return st.commit()

static func add_prism(
	parent: Node3D,
	bw: float,
	bd: float,
	tw: float,
	td: float,
	h: float,
	pos: Vector3,
	mat: Material,
	rot_deg: Vector3 = Vector3.ZERO,
	top_off: Vector2 = Vector2.ZERO
) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = tapered_prism(bw, bd, tw, td, h, top_off)
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot_deg
	parent.add_child(mi)
	return mi

static func add_cyl(
	parent: Node3D,
	top_r: float,
	bot_r: float,
	height: float,
	pos: Vector3,
	mat: Material,
	rot_deg: Vector3 = Vector3(90.0, 0.0, 0.0),
	segs: int = 12
) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = top_r
	cm.bottom_radius = bot_r
	cm.height = height
	cm.radial_segments = segs
	mi.mesh = cm
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot_deg
	parent.add_child(mi)
	return mi

static func add_capsule(
	parent: Node3D,
	radius: float,
	height: float,
	pos: Vector3,
	mat: Material,
	rot_deg: Vector3 = Vector3.ZERO
) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cap := CapsuleMesh.new()
	cap.radius = radius
	cap.height = height
	cap.radial_segments = 10
	cap.rings = 4
	mi.mesh = cap
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot_deg
	parent.add_child(mi)
	return mi

static func add_sphere(
	parent: Node3D,
	radius: float,
	pos: Vector3,
	mat: Material,
	scale_vec: Vector3 = Vector3.ONE
) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var sp := SphereMesh.new()
	sp.radius = radius
	sp.height = radius * 2.0
	sp.radial_segments = 12
	sp.rings = 6
	mi.mesh = sp
	mi.material_override = mat
	mi.position = pos
	mi.scale = scale_vec
	parent.add_child(mi)
	return mi
