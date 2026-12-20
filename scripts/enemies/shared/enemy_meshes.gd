extends RefCounted
class_name EnemyMeshes

# Pembangun model 3D musuh & kendaraan militer non-kotak (Infantry, Scout, Jeep, Tank,
# Helicopter, Boss Tank, dan Boss Attack Jet) dengan tekstur kamuflase, armor zaitun & rantai tank.

const MP = preload("res://scripts/mesh_primitives.gd")
const PBRMaterials = preload("res://scripts/pbr_materials.gd")

static func build_infantry(root: Node3D, is_scout: bool = false) -> Dictionary:
	var camo := MP.make_camo(Color(0.75, 0.78, 0.72) if is_scout else Color(1.0, 1.0, 1.0))
	var vest := MP.make_solid(Color(0.14, 0.15, 0.13) if is_scout else Color(0.20, 0.22, 0.17), 0.88, 0.08)
	var skin := MP.make_solid(Color(0.74, 0.56, 0.44), 0.78, 0.0)
	var helmet_m := MP.make_olive_armor(Color(0.65, 0.68, 0.65) if is_scout else Color(0.95, 0.95, 0.90), 0.22, 0.72)
	var boot_m := MP.make_solid(Color(0.11, 0.10, 0.09), 0.85, 0.05)
	var gun_m := MP.make_gunmetal(Color(0.85, 0.85, 0.88), 0.70, 0.42)

	# Rounded torso + tactical flak vest
	MP.add_capsule(root, 0.28, 0.88, Vector3(0.0, 1.24, 0.0), camo)
	MP.add_prism(root, 0.54, 0.36, 0.48, 0.32, 0.62, Vector3(0.0, 1.28, -0.02), vest)
	# Backpack
	MP.add_prism(root, 0.40, 0.24, 0.36, 0.20, 0.52, Vector3(0.0, 1.30, 0.25), camo)
	# Head + rounded combat M1 helmet dome
	MP.add_sphere(root, 0.20, Vector3(0.0, 1.88, 0.0), skin)
	var helmet := MeshInstance3D.new()
	helmet.mesh = MP.dome_mesh(0.24, 0.21, 14, 6)
	helmet.material_override = helmet_m
	helmet.position = Vector3(0.0, 1.91, 0.0)
	root.add_child(helmet)
	if is_scout:
		# Tactical dark goggles visor for Scout
		MP.add_prism(root, 0.28, 0.08, 0.26, 0.08, 0.09, Vector3(0.0, 1.90, -0.17), PBRMaterials.get_material("tinted_glass", Color(0.15, 0.28, 0.34)))

	# Arms + assault rifle
	var arm_l := Node3D.new()
	arm_l.position = Vector3(-0.34, 1.56, -0.02)
	root.add_child(arm_l)
	MP.add_capsule(arm_l, 0.095, 0.56, Vector3(0.04, -0.14, -0.20), camo, Vector3(70.0, -14.0, 0.0))

	var arm_r := Node3D.new()
	arm_r.position = Vector3(0.34, 1.56, -0.02)
	root.add_child(arm_r)
	MP.add_capsule(arm_r, 0.095, 0.56, Vector3(-0.04, -0.14, -0.20), camo, Vector3(70.0, 14.0, 0.0))
	# Detailed rifle attached to right arm
	MP.add_prism(arm_r, 0.08, 0.55, 0.07, 0.52, 0.11, Vector3(-0.08, -0.24, -0.42), gun_m)
	MP.add_cyl(arm_r, 0.022, 0.025, 0.52, Vector3(-0.08, -0.22, -0.86), gun_m, Vector3(90.0, 0.0, 0.0), 8)
	MP.add_prism(arm_r, 0.055, 0.09, 0.055, 0.09, 0.22, Vector3(-0.08, -0.36, -0.50), boot_m, Vector3(16.0, 0.0, 0.0))

	# Articulated legs + combat boots
	var leg_l := Node3D.new()
	leg_l.position = Vector3(-0.16, 0.84, 0.0)
	root.add_child(leg_l)
	MP.add_capsule(leg_l, 0.115, 0.72, Vector3(0.0, -0.36, 0.0), camo)
	MP.add_prism(leg_l, 0.18, 0.30, 0.16, 0.24, 0.18, Vector3(0.0, -0.74, -0.04), boot_m)

	var leg_r := Node3D.new()
	leg_r.position = Vector3(0.16, 0.84, 0.0)
	root.add_child(leg_r)
	MP.add_capsule(leg_r, 0.115, 0.72, Vector3(0.0, -0.36, 0.0), camo)
	MP.add_prism(leg_r, 0.18, 0.30, 0.16, 0.24, 0.18, Vector3(0.0, -0.74, -0.04), boot_m)

	return {"leg_l": leg_l, "leg_r": leg_r, "arm_l": arm_l, "arm_r": arm_r}

static func build_jeep(root: Node3D) -> Dictionary:
	# Armored Military Humvee / Technical Jeep with real cylindrical wheels!
	var body_m := MP.make_olive_armor(Color(1.02, 1.0, 0.92), 0.25, 0.70)
	var dark_m := MP.make_gunmetal(Color(0.75, 0.75, 0.75), 0.55, 0.55)
	var tire_m := MP.make_solid(Color(0.09, 0.09, 0.09), 0.92, 0.05)
	var rim_m := MP.make_olive_armor(Color(0.85, 0.85, 0.78), 0.35, 0.62)
	var glass_m := PBRMaterials.get_material("tinted_glass", Color(0.16, 0.26, 0.32))
	var headlight_m := MP.make_emissive(Color(1.0, 0.88, 0.58), 2.4)

	# Lower armored chassis + sloped front hood
	MP.add_prism(root, 2.35, 4.55, 2.20, 4.25, 0.78, Vector3(0.0, 0.82, 0.0), body_m)
	# Sloped hood front
	MP.add_prism(root, 2.18, 1.55, 1.98, 1.25, 0.28, Vector3(0.0, 1.30, -1.45), body_m, Vector3.ZERO, Vector2(0.0, 0.15))
	# Sloped armored windshield & cabin
	MP.add_prism(root, 2.08, 2.15, 1.82, 1.65, 0.82, Vector3(0.0, 1.62, 0.32), body_m, Vector3.ZERO, Vector2(0.0, 0.14))
	MP.add_prism(root, 1.84, 0.14, 1.72, 0.12, 0.62, Vector3(0.0, 1.62, -0.66), glass_m, Vector3(24.0, 0.0, 0.0))
	# Front bullbar bumper + headlights
	MP.add_prism(root, 2.25, 0.28, 2.10, 0.22, 0.32, Vector3(0.0, 0.68, -2.35), dark_m)
	for sx in [-0.78, 0.78]:
		MP.add_cyl(root, 0.16, 0.16, 0.12, Vector3(sx, 1.05, -2.26), headlight_m, Vector3(90.0, 0.0, 0.0), 10)
	# Roof turret ring + pintle HMG
	MP.add_cyl(root, 0.52, 0.56, 0.18, Vector3(0.0, 2.10, 0.25), dark_m, Vector3.ZERO, 14)
	MP.add_prism(root, 0.24, 0.68, 0.20, 0.62, 0.24, Vector3(0.0, 2.34, 0.10), dark_m)
	MP.add_cyl(root, 0.055, 0.065, 1.35, Vector3(0.0, 2.36, -0.82), dark_m, Vector3(90.0, 0.0, 0.0), 10)
	# Rear mounted spare tire
	MP.add_cyl(root, 0.44, 0.44, 0.32, Vector3(0.0, 1.12, 2.32), tire_m, Vector3(90.0, 0.0, 0.0), 14)

	# 4 Cylindrical rolling wheels with hub rims
	var wheels: Array[Node3D] = []
	for wx in [-1.24, 1.24]:
		for wz in [-1.45, 1.45]:
			var w_pivot := Node3D.new()
			w_pivot.position = Vector3(wx, 0.50, wz)
			root.add_child(w_pivot)
			MP.add_cyl(w_pivot, 0.50, 0.50, 0.40, Vector3.ZERO, tire_m, Vector3(0.0, 0.0, 90.0), 14)
			MP.add_cyl(w_pivot, 0.25, 0.25, 0.43, Vector3.ZERO, rim_m, Vector3(0.0, 0.0, 90.0), 10)
			wheels.append(w_pivot)

	return {"wheels": wheels}

static func build_tank(root: Node3D, is_boss: bool = false) -> Dictionary:
	# Sloped Heavy MBT (Main Battle Tank) / Armored Commander Boss Tank
	var armor_tint := Color(0.76, 0.72, 0.66) if is_boss else Color(1.06, 1.02, 0.88)
	var hull_m := MP.make_olive_armor(armor_tint, 0.32, 0.64)
	var turret_m := MP.make_olive_armor(armor_tint.darkened(0.08), 0.35, 0.60)
	var tread_m := MP.make_tread()
	var steel_m := MP.make_gunmetal(Color(0.85, 0.86, 0.86), 0.72, 0.44)
	var accent_m := MP.make_solid(Color(0.62, 0.14, 0.11), 0.65, 0.20)
	var headlight_m := MP.make_emissive(Color(1.0, 0.85, 0.48), 2.5)

	# Sloped glacis main hull
	MP.add_prism(root, 3.65, 6.10, 3.25, 4.95, 1.08, Vector3(0.0, 1.02, 0.05), hull_m, Vector3.ZERO, Vector2(0.0, 0.25))
	# Side reactive armor skirts
	for sx in [-2.02, 2.02]:
		MP.add_prism(root, 0.30, 5.85, 0.24, 5.45, 0.58, Vector3(sx, 1.04, 0.0), hull_m)
		# Textured caterpillar tracks
		MP.add_prism(root, 0.68, 6.25, 0.68, 5.55, 0.92, Vector3(sx * 0.96, 0.52, 0.0), tread_m)
		# 6 detailed road wheels + drive sprockets
		for wi in range(6):
			var wz := -2.40 + float(wi) * 0.96
			MP.add_cyl(root, 0.34, 0.34, 0.22, Vector3(sx * 1.12, 0.44, wz), steel_m, Vector3(0.0, 0.0, 90.0), 12)
	# Rear engine exhaust grilles
	MP.add_prism(root, 2.45, 1.20, 2.35, 1.10, 0.16, Vector3(0.0, 1.60, 2.05), steel_m)
	# Front headlights
	for sx in [-1.25, 1.25]:
		MP.add_cyl(root, 0.16, 0.16, 0.14, Vector3(sx, 1.28, -2.92), headlight_m, Vector3(90.0, 0.0, 0.0), 10)

	# Low-profile sloped turret assembly
	var turret := Node3D.new()
	turret.name = "TankTurret"
	turret.position = Vector3(0.0, 1.56, 0.12)
	root.add_child(turret)
	MP.add_prism(turret, 2.85, 3.35, 2.15, 2.35, 0.96, Vector3(0.0, 0.48, 0.0), turret_m, Vector3.ZERO, Vector2(0.0, 0.18))
	# Rear turret bustle rack
	MP.add_prism(turret, 2.10, 0.85, 1.95, 0.72, 0.62, Vector3(0.0, 0.52, 1.65), steel_m)
	# Commander cupola dome + whip antenna
	var cupola := MeshInstance3D.new()
	cupola.mesh = MP.dome_mesh(0.46, 0.28, 12, 5)
	cupola.material_override = turret_m
	cupola.position = Vector3(0.48, 0.94, 0.38)
	turret.add_child(cupola)
	MP.add_cyl(turret, 0.025, 0.045, 2.15, Vector3(-0.85, 1.92, 0.95), steel_m, Vector3.ZERO, 6)

	if is_boss:
		# Boss Commander Twin Heavy Cannons + Crimson commander armor stripes!
		MP.add_prism(turret, 2.92, 0.42, 2.55, 0.38, 0.28, Vector3(0.0, 0.78, -0.60), accent_m)
		for bx in [-0.42, 0.42]:
			MP.add_cyl(turret, 0.15, 0.20, 4.95, Vector3(bx, 0.52, -3.15), steel_m, Vector3(90.0, 0.0, 0.0), 12)
			MP.add_cyl(turret, 0.22, 0.22, 0.65, Vector3(bx, 0.52, -2.55), turret_m, Vector3(90.0, 0.0, 0.0), 12)
			MP.add_prism(turret, 0.38, 0.42, 0.36, 0.40, 0.36, Vector3(bx, 0.52, -5.68), steel_m)
	else:
		# Single tapered MBT cannon + bore evacuator + muzzle brake
		MP.add_cyl(turret, 0.13, 0.19, 4.45, Vector3(0.0, 0.50, -2.92), steel_m, Vector3(90.0, 0.0, 0.0), 12)
		MP.add_cyl(turret, 0.21, 0.21, 0.68, Vector3(0.0, 0.50, -2.35), turret_m, Vector3(90.0, 0.0, 0.0), 12)
		MP.add_prism(turret, 0.34, 0.38, 0.32, 0.36, 0.34, Vector3(0.0, 0.50, -5.18), steel_m)

	return {"turret": turret}

static func build_helicopter(root: Node3D) -> Dictionary:
	# Attack Gunship Helicopter (Apache / Hind silhouette)
	var hull_m := MP.make_olive_armor(Color(0.84, 0.88, 0.82), 0.32, 0.60)
	var dark_m := MP.make_gunmetal(Color(0.75, 0.76, 0.76), 0.65, 0.48)
	var glass_m := PBRMaterials.get_material("tinted_glass", Color(0.16, 0.36, 0.46))

	# Sleek tapered fuselage
	MP.add_capsule(root, 1.15, 5.4, Vector3(0.0, 0.55, -0.15), hull_m, Vector3(90.0, 0.0, 0.0))
	# Armored sloped tandem cockpit canopy
	MP.add_prism(root, 1.65, 2.55, 1.05, 1.45, 0.92, Vector3(0.0, 1.15, -1.65), glass_m, Vector3.ZERO, Vector2(0.0, 0.28))
	# Chin autocannon turret
	MP.add_sphere(root, 0.34, Vector3(0.0, -0.32, -2.15), dark_m)
	MP.add_cyl(root, 0.06, 0.08, 1.35, Vector3(0.0, -0.44, -2.85), dark_m, Vector3(84.0, 0.0, 0.0), 8)
	# Twin turbine engine nacelles
	for sx in [-1.05, 1.05]:
		MP.add_cyl(root, 0.42, 0.48, 2.35, Vector3(sx, 1.12, 0.25), dark_m, Vector3(90.0, 0.0, 0.0), 12)
	# Stub weapon wings + cylindrical rocket pods
	MP.add_prism(root, 5.6, 1.25, 4.8, 0.85, 0.26, Vector3(0.0, 0.32, -0.35), hull_m)
	for sx in [-2.05, 2.05]:
		MP.add_cyl(root, 0.34, 0.34, 1.75, Vector3(sx, -0.04, -0.42), dark_m, Vector3(90.0, 0.0, 0.0), 12)
		MP.add_cyl(root, 0.12, 0.14, 2.25, Vector3(sx * 0.72, -0.18, -0.50), MP.make_solid(Color(0.68, 0.18, 0.14), 0.55), Vector3(90.0, 0.0, 0.0), 8)
	# Tapered tail boom + vertical tail fin + horizontal stabilizer
	MP.add_cyl(root, 0.28, 0.62, 5.2, Vector3(0.0, 0.85, 4.45), hull_m, Vector3(88.0, 0.0, 0.0), 10)
	MP.add_prism(root, 0.22, 1.25, 0.14, 0.72, 1.95, Vector3(0.0, 1.65, 6.75), hull_m, Vector3(-16.0, 0.0, 0.0))
	MP.add_prism(root, 2.4, 0.75, 2.0, 0.55, 0.14, Vector3(0.0, 0.90, 5.85), hull_m)
	# Landing skids
	for sx in [-1.12, 1.12]:
		MP.add_cyl(root, 0.08, 0.08, 4.2, Vector3(sx, -0.95, -0.2), dark_m, Vector3(90.0, 0.0, 0.0), 8)
		for sz in [-1.15, 1.05]:
			MP.add_cyl(root, 0.07, 0.07, 0.92, Vector3(sx * 0.84, -0.52, sz), dark_m, Vector3(0.0, 0.0, -22.0 if sx > 0 else 22.0), 8)

	# 4-Blade Main Rotor
	var rotor := Node3D.new()
	rotor.position = Vector3(0.0, 2.05, -0.10)
	root.add_child(rotor)
	MP.add_cyl(rotor, 0.22, 0.28, 0.55, Vector3(0.0, -0.22, 0.0), dark_m, Vector3.ZERO, 10)
	MP.add_prism(rotor, 11.2, 0.36, 11.2, 0.32, 0.06, Vector3.ZERO, dark_m)
	MP.add_prism(rotor, 0.36, 11.2, 0.32, 11.2, 0.06, Vector3.ZERO, dark_m)

	# Tail Rotor
	var tail_rotor := Node3D.new()
	tail_rotor.position = Vector3(0.24, 1.65, 6.95)
	root.add_child(tail_rotor)
	MP.add_prism(tail_rotor, 0.06, 0.18, 0.06, 0.18, 2.25, Vector3.ZERO, dark_m)
	MP.add_prism(tail_rotor, 0.06, 2.25, 0.06, 2.25, 0.18, Vector3.ZERO, dark_m)

	# Blinking red/green navigation lights
	var nav_lights: Array[MeshInstance3D] = []
	for side in [-1.0, 1.0]:
		var nav_col := Color(1.0, 0.08, 0.05) if side < 0.0 else Color(0.10, 1.0, 0.28)
		var nav := MP.add_sphere(root, 0.14, Vector3(side * 2.85, 0.38, -0.35), MP.make_emissive(nav_col, 3.2))
		nav_lights.append(nav)

	return {"rotor": rotor, "tail_rotor": tail_rotor, "nav_lights": nav_lights}

static func build_boss_jet(root: Node3D) -> Dictionary:
	# Strike Attack Jet Boss (A-10 / Su-25 / Fighter-Bomber hybrid — sleek swept delta wings & twin afterburners!)
	var fuse_m := MP.make_gunmetal(Color(0.95, 0.98, 1.05), 0.55, 0.45)
	var wing_m := MP.make_olive_armor(Color(0.76, 0.80, 0.84), 0.42, 0.52)
	var dark_m := MP.make_gunmetal(Color(0.55, 0.58, 0.62), 0.72, 0.42)
	var stripe_m := MP.make_solid(Color(0.76, 0.16, 0.12), 0.55, 0.25)
	var glass_m := PBRMaterials.get_material("tinted_glass", Color(0.18, 0.45, 0.62))
	var flame_m := MP.make_emissive(Color(1.0, 0.52, 0.12), 5.5)

	# Sleek aerodynamic fuselage + pointed radome nose cone
	MP.add_cyl(root, 0.82, 1.02, 7.2, Vector3(0.0, 0.0, 0.4), fuse_m, Vector3(90.0, 0.0, 0.0), 14)
	MP.add_cyl(root, 0.06, 0.82, 3.2, Vector3(0.0, -0.05, -4.8), dark_m, Vector3(-90.0, 0.0, 0.0), 14)
	# Bubble fighter cockpit canopy
	MP.add_capsule(root, 0.58, 2.55, Vector3(0.0, 0.62, -2.0), glass_m, Vector3(90.0, 0.0, 0.0))
	# Red commander nose stripe
	MP.add_cyl(root, 0.88, 0.88, 0.55, Vector3(0.0, 0.0, -3.1), stripe_m, Vector3(90.0, 0.0, 0.0), 14)

	# Swept Delta Wings (left & right angled airfoil prisms)
	for side in [-1.0, 1.0]:
		MP.add_prism(root, 5.2, 2.6, 4.6, 1.15, 0.22, Vector3(side * 3.1, -0.08, 0.55), wing_m, Vector3(0.0, side * -24.0, side * -3.5))
		# Wingtip missile rails
		MP.add_cyl(root, 0.11, 0.12, 2.1, Vector3(side * 5.65, -0.25, 1.55), stripe_m, Vector3(90.0, 0.0, 0.0), 8)
		# Underwing bomb/rocket pods
		MP.add_cyl(root, 0.26, 0.26, 1.9, Vector3(side * 2.45, -0.46, 0.45), dark_m, Vector3(90.0, 0.0, 0.0), 10)
		# Twin side air intakes
		MP.add_prism(root, 0.85, 2.4, 0.75, 2.1, 0.78, Vector3(side * 1.05, -0.10, -0.75), dark_m)
		# Twin vertical canted tail fins
		MP.add_prism(root, 0.18, 1.85, 0.12, 1.05, 2.15, Vector3(side * 1.12, 1.15, 3.35), wing_m, Vector3(-22.0, 0.0, side * -14.0))
		# Horizontal tail elevators
		MP.add_prism(root, 2.2, 1.2, 1.9, 0.7, 0.14, Vector3(side * 1.85, 0.05, 3.65), wing_m, Vector3(0.0, side * -22.0, 0.0))

	# Twin jet engine nozzles + glowing afterburner cones
	var afterburners: Array[MeshInstance3D] = []
	for sx in [-0.62, 0.62]:
		MP.add_cyl(root, 0.44, 0.52, 1.35, Vector3(sx, -0.04, 4.15), dark_m, Vector3(90.0, 0.0, 0.0), 12)
		var ab := MP.add_cyl(root, 0.05, 0.36, 2.25, Vector3(sx, -0.04, 5.75), flame_m, Vector3(90.0, 0.0, 0.0), 10)
		afterburners.append(ab)

	var nav_lights: Array[MeshInstance3D] = []
	for side in [-1.0, 1.0]:
		var nav_col := Color(1.0, 0.08, 0.05) if side < 0.0 else Color(0.10, 1.0, 0.28)
		nav_lights.append(MP.add_sphere(root, 0.18, Vector3(side * 5.75, -0.22, 1.65), MP.make_emissive(nav_col, 3.6)))

	return {"afterburners": afterburners, "nav_lights": nav_lights}

static func build_landing_craft(root: Node3D) -> Dictionary:
	# Armored LCVP-style landing craft with bow ramp and deck gun.
	var hull_mat := MP.make_olive_armor(Color(0.72, 0.76, 0.67), 0.30, 0.66)
	var deck_mat := MP.make_solid(Color(0.24, 0.28, 0.23), 0.88, 0.12)
	var steel_mat := MP.make_gunmetal(Color(0.62, 0.65, 0.61), 0.72, 0.48)
	var dark_mat := MP.make_solid(Color(0.10, 0.12, 0.11), 0.88, 0.10)
	var accent_mat := MP.make_solid(Color(0.56, 0.18, 0.12), 0.78, 0.08)

	MP.add_prism(root, 8.8, 15.8, 7.8, 14.4, 1.45, Vector3(0.0, 0.95, 0.15), hull_mat)
	MP.add_prism(root, 7.8, 12.8, 7.4, 12.4, 0.32, Vector3(0.0, 1.82, 0.35), deck_mat)
	for side in [-1.0, 1.0]:
		MP.add_prism(root, 0.58, 14.2, 0.52, 13.6, 1.65, Vector3(side * 4.05, 2.05, 0.25), hull_mat)
		MP.add_prism(root, 0.72, 4.8, 0.62, 4.2, 1.2, Vector3(side * 3.75, 1.95, -5.25), steel_mat)
		MP.add_cyl(root, 0.16, 0.16, 0.65, Vector3(side * 4.32, 1.55, 4.8), dark_mat, Vector3(0.0, 0.0, 90.0), 8)

	MP.add_prism(root, 6.4, 3.0, 6.0, 2.7, 1.15, Vector3(0.0, 2.18, 5.35), hull_mat)
	for side in [-1.0, 1.0]:
		MP.add_cyl(root, 0.20, 0.24, 1.25, Vector3(side * 2.25, 3.0, 5.2), steel_mat, Vector3.ZERO, 8)

	var ramp_pivot := Node3D.new()
	ramp_pivot.name = "LandingRampPivot"
	ramp_pivot.position = Vector3(0.0, 1.78, -7.15)
	ramp_pivot.rotation.x = PI * 0.5
	root.add_child(ramp_pivot)
	MP.add_prism(ramp_pivot, 7.1, 5.1, 6.7, 4.8, 0.38, Vector3(0.0, 0.0, -2.45), hull_mat)
	for side in [-1.0, 1.0]:
		MP.add_prism(ramp_pivot, 0.32, 4.9, 0.30, 4.7, 0.50, Vector3(side * 3.35, 0.28, -2.45), accent_mat)

	var gun_pivot := Node3D.new()
	gun_pivot.name = "DeckGunPivot"
	gun_pivot.position = Vector3(0.0, 2.95, 2.15)
	root.add_child(gun_pivot)
	MP.add_cyl(gun_pivot, 0.78, 0.88, 0.30, Vector3.ZERO, steel_mat, Vector3.ZERO, 12)
	MP.add_prism(gun_pivot, 1.45, 1.0, 1.30, 0.82, 0.62, Vector3(0.0, 0.48, 0.10), hull_mat)
	MP.add_cyl(gun_pivot, 0.15, 0.19, 2.6, Vector3(0.0, 0.72, -1.42), steel_mat, Vector3(90.0, 0.0, 0.0), 12)
	MP.add_cyl(gun_pivot, 0.23, 0.23, 0.52, Vector3(0.0, 0.72, -0.38), dark_mat, Vector3(90.0, 0.0, 0.0), 12)
	return {"ramp": ramp_pivot, "gun": gun_pivot}
