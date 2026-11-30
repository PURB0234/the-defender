extends RefCounted
class_name WeaponMeshes

# Pembangun model 3D 7 senjata FPS bergaya militer realistis (non-kotak):
# Menggunakan prisma miring/chamfer, laras tirus, pendingin, stok kayu/komposit,
# tekstur gunmetal & olive usang, serta bagian bergerak (laras berputar, slide recoil, pump shotgun, radar PDA).

const MP = preload("res://scripts/mesh_primitives.gd")

static func build_weapon(parent: Node3D, weapon_id: String) -> Dictionary:
	var parts := {
		"muzzle_pos": Vector3(0.0, 0.04, -1.15),
		"viewmodel_offset": Vector3(0.40, -0.33, -0.66),
		"minigun_barrel": null,
		"minigun_glow": null,
		"recoil_slide": null,
		"pump_slide": null,
		"pda_sweep": null,
		"bolt_carrier": null,
		"ammo_belt": null
	}

	var gunmetal := MP.make_receiver_metal(Color.WHITE)
	var steel_light := MP.make_gunmetal(Color(1.38, 1.40, 1.42), 0.78, 0.34)
	var dark_steel := MP.make_gunmetal(Color(0.58, 0.60, 0.62), 0.65, 0.52)
	var olive := MP.make_olive_armor(Color(1.05, 1.05, 1.0), 0.28, 0.65)
	var olive_dark := MP.make_olive_armor(Color(0.75, 0.76, 0.72), 0.25, 0.72)
	var rubber := MP.make_polymer(Color(0.78, 0.80, 0.76))
	var brass := MP.make_solid(Color(0.76, 0.58, 0.22), 0.28, 0.85)
	var ammo_box_mat := MP.make_ammo_box()
	var belt_link_mat := MP.make_ammo_belt_mat()
	var heatshield := MP.make_heatshield()
	var copper := MP.make_solid(Color(0.72, 0.36, 0.18), 0.32, 0.78)
	var wood := MP.make_wood(Color(1.05, 1.0, 0.95))
	var red_warhead := MP.make_solid(Color(0.68, 0.16, 0.12), 0.52, 0.20)
	var optic_glass := MP.make_emissive(Color(0.12, 0.78, 0.38), 1.4)

	match weapon_id:
		"lmg":
			# M249 SAW / Light Machine Gun
			# Chamfered upper & lower receiver
			MP.add_prism(parent, 0.15, 0.68, 0.12, 0.62, 0.11, Vector3(0.0, 0.03, -0.14), gunmetal)
			MP.add_prism(parent, 0.13, 0.64, 0.15, 0.68, 0.08, Vector3(0.0, -0.055, -0.14), dark_steel)
			# Top feed cover with picatinny rail ridge
			MP.add_prism(parent, 0.11, 0.42, 0.08, 0.38, 0.045, Vector3(0.0, 0.105, -0.12), steel_light)
			# Angled tactical buttstock + rubber buttpad
			MP.add_prism(parent, 0.10, 0.36, 0.08, 0.34, 0.13, Vector3(0.0, -0.04, 0.33), rubber, Vector3(-6.0, 0.0, 0.0))
			# Pistol grip
			MP.add_prism(parent, 0.075, 0.11, 0.085, 0.12, 0.21, Vector3(0.0, -0.17, 0.10), rubber, Vector3(18.0, 0.0, 0.0))
			# Carry handle arch on top
			MP.add_cyl(parent, 0.016, 0.016, 0.24, Vector3(0.03, 0.18, -0.22), dark_steel, Vector3(90.0, 0.0, 0.0), 8)
			MP.add_cyl(parent, 0.014, 0.014, 0.09, Vector3(0.03, 0.14, -0.32), dark_steel, Vector3(0.0, 0.0, 0.0), 8)
			MP.add_cyl(parent, 0.014, 0.014, 0.09, Vector3(0.03, 0.14, -0.11), dark_steel, Vector3(0.0, 0.0, 0.0), 8)
			# Ventilated cylindrical barrel shroud + cooling collar rings
			MP.add_cyl(parent, 0.052, 0.058, 0.42, Vector3(0.0, 0.035, -0.66), heatshield, Vector3(90.0, 0.0, 0.0), 12)
			for i in range(4):
				MP.add_cyl(parent, 0.060, 0.060, 0.025, Vector3(0.0, 0.035, -0.50 - float(i) * 0.10), steel_light, Vector3(90.0, 0.0, 0.0), 12)
			# Tapered heavy barrel + slotted flash hider
			MP.add_cyl(parent, 0.022, 0.028, 0.38, Vector3(0.0, 0.04, -1.00), gunmetal, Vector3(90.0, 0.0, 0.0), 12)
			MP.add_cyl(parent, 0.032, 0.026, 0.11, Vector3(0.0, 0.04, -1.21), dark_steel, Vector3(90.0, 0.0, 0.0), 10)
			# Front & rear iron sights
			MP.add_prism(parent, 0.04, 0.05, 0.018, 0.03, 0.09, Vector3(0.0, 0.10, -1.04), dark_steel)
			MP.add_prism(parent, 0.065, 0.06, 0.05, 0.04, 0.05, Vector3(0.0, 0.14, 0.04), dark_steel)
			# Olive ammo box under-left + gleaming brass bullet belt!
			MP.add_prism(parent, 0.17, 0.22, 0.19, 0.24, 0.22, Vector3(-0.04, -0.18, -0.22), ammo_box_mat)
			MP.add_prism(parent, 0.178, 0.018, 0.184, 0.018, 0.012, Vector3(-0.04, -0.065, -0.22), dark_steel)
			var belt := MP.add_curved_ammo_belt(parent, 12, Vector3(-0.10, -0.06, -0.30), Vector3(-0.12, 0.02, -0.20), Vector3(-0.09, 0.075, -0.12), brass, copper, belt_link_mat)
			parts["ammo_belt"] = belt
			var bolt := Node3D.new()
			bolt.name = "LMGBoltCarrier"
			bolt.position = Vector3(-0.078, 0.035, -0.12)
			parent.add_child(bolt)
			MP.add_prism(bolt, 0.026, 0.15, 0.024, 0.13, 0.038, Vector3.ZERO, steel_light)
			MP.add_cyl(bolt, 0.012, 0.012, 0.09, Vector3(-0.018, 0.0, -0.025), dark_steel, Vector3(90.0, 0.0, 0.0), 8)
			parts["bolt_carrier"] = bolt
			# Folded tubular bipod legs
			MP.add_cyl(parent, 0.014, 0.014, 0.36, Vector3(-0.075, -0.12, -0.68), dark_steel, Vector3(72.0, 0.0, -18.0), 8)
			MP.add_cyl(parent, 0.014, 0.014, 0.36, Vector3(0.075, -0.12, -0.68), dark_steel, Vector3(72.0, 0.0, 18.0), 8)
			parts["muzzle_pos"] = Vector3(0.0, 0.04, -1.28)

		"minigun":
			# M134 Vulcan center-mounted bunker turret; silhouette stays below crosshair.
			parts["viewmodel_offset"] = Vector3(0.0, -0.45, -0.78)
			var housing_mat := MP.make_minigun_housing()
			var chute_mat := MP.make_minigun_chute()
			var barrel_mat := MP.make_minigun_barrel_mat()
			var trigger_mat := MP.make_emissive(Color(0.72, 0.035, 0.018), 0.55)

			# Pintle pedestal and U-yoke.
			MP.add_cyl(parent, 0.075, 0.092, 0.22, Vector3(0.0, -0.245, 0.16), gunmetal, Vector3.ZERO, 12)
			MP.add_cyl(parent, 0.105, 0.105, 0.055, Vector3(0.0, -0.15, 0.16), steel_light, Vector3.ZERO, 16)
			for sx in [-0.115, 0.115]:
				MP.add_cyl(parent, 0.026, 0.032, 0.25, Vector3(sx, -0.205, 0.035), gunmetal, Vector3(0.0, 0.0, sx * 95.0), 10)
				MP.add_cyl(parent, 0.035, 0.035, 0.045, Vector3(sx, -0.095, 0.035), steel_light, Vector3.ZERO, 12)
			MP.add_cyl(parent, 0.022, 0.022, 0.29, Vector3(0.0, -0.31, 0.18), dark_steel, Vector3.ZERO, 10)

			# Main rotor motor housing and flange rings.
			MP.add_cyl(parent, 0.151, 0.151, 0.43, Vector3(0.0, -0.055, 0.035), housing_mat, Vector3(90.0, 0.0, 0.0), 20)
			MP.add_cyl(parent, 0.166, 0.166, 0.052, Vector3(0.0, -0.055, -0.205), steel_light, Vector3(90.0, 0.0, 0.0), 20)
			MP.add_cyl(parent, 0.166, 0.166, 0.052, Vector3(0.0, -0.055, 0.275), steel_light, Vector3(90.0, 0.0, 0.0), 20)
			for rib_i in range(7):
				var rib_z := -0.13 + float(rib_i) * 0.055
				MP.add_cyl(parent, 0.154, 0.154, 0.012, Vector3(0.0, -0.055, rib_z), dark_steel, Vector3(90.0, 0.0, 0.0), 20)

			# Lower-right electric drive motor and gearbox.
			MP.add_prism(parent, 0.14, 0.20, 0.12, 0.17, 0.14, Vector3(0.145, -0.105, 0.025), gunmetal, Vector3(0.0, 0.0, -8.0))
			MP.add_cyl(parent, 0.064, 0.064, 0.27, Vector3(0.165, -0.135, 0.12), housing_mat, Vector3(90.0, 0.0, 0.0), 16)
			for motor_rib in range(5):
				MP.add_cyl(parent, 0.067, 0.067, 0.012, Vector3(0.165, -0.135, 0.015 + float(motor_rib) * 0.047), steel_light, Vector3(90.0, 0.0, 0.0), 16)
			MP.add_cyl(parent, 0.038, 0.038, 0.035, Vector3(0.165, -0.135, -0.025), dark_steel, Vector3(90.0, 0.0, 0.0), 12)

			# Left feeder/delinker housing and bolts.
			MP.add_prism(parent, 0.14, 0.23, 0.11, 0.19, 0.17, Vector3(-0.155, -0.085, 0.035), gunmetal, Vector3(0.0, 0.0, 18.0))
			MP.add_prism(parent, 0.105, 0.12, 0.095, 0.11, 0.035, Vector3(-0.16, 0.005, -0.045), steel_light)
			for bolt_x in [-0.205, -0.115]:
				for bolt_z in [-0.025, 0.095]:
					MP.add_cyl(parent, 0.009, 0.009, 0.012, Vector3(bolt_x, -0.005, bolt_z), brass, Vector3(90.0, 0.0, 0.0), 8)

			# Rear crossbar, twin polymer spade grips and red thumb trigger.
			MP.add_cyl(parent, 0.022, 0.022, 0.43, Vector3(0.0, -0.145, 0.305), gunmetal, Vector3(0.0, 0.0, 90.0), 12)
			for grip_x in [-0.16, 0.16]:
				MP.add_prism(parent, 0.055, 0.075, 0.048, 0.066, 0.22, Vector3(grip_x, -0.255, 0.315), rubber, Vector3(-8.0, 0.0, 0.0))
				MP.add_cyl(parent, 0.035, 0.035, 0.025, Vector3(grip_x, -0.145, 0.315), dark_steel, Vector3.ZERO, 12)
				MP.add_prism(parent, 0.075, 0.035, 0.065, 0.03, 0.018, Vector3(grip_x, -0.16, 0.265), steel_light)
			MP.add_sphere(parent, 0.018, Vector3(0.0, -0.115, 0.295), trigger_mat, Vector3(1.2, 0.65, 0.8))
			MP.add_prism(parent, 0.08, 0.045, 0.07, 0.04, 0.018, Vector3(0.0, -0.145, 0.30), dark_steel)

			# Flexible segmented left ammunition feed chute and live belt.
			for seg_i in range(4):
				var seg_t := float(seg_i) / 3.0
				var seg_pos := Vector3(lerpf(-0.205, -0.31, seg_t), lerpf(-0.10, -0.34, seg_t), lerpf(0.10, 0.22, seg_t))
				MP.add_cyl(parent, 0.043, 0.043, 0.105, seg_pos, chute_mat, Vector3(22.0, 0.0, 24.0), 10)
				MP.add_cyl(parent, 0.047, 0.047, 0.014, seg_pos + Vector3(0.0, -0.012, 0.0), dark_steel, Vector3(22.0, 0.0, 24.0), 10)
			var live_belt := MP.add_curved_ammo_belt(parent, 7, Vector3(-0.205, -0.075, -0.045), Vector3(-0.255, -0.12, 0.005), Vector3(-0.205, -0.12, 0.075), brass, copper, belt_link_mat)
			parts["ammo_belt"] = live_belt
			MP.add_prism(parent, 0.20, 0.22, 0.17, 0.19, 0.19, Vector3(-0.30, -0.40, 0.24), ammo_box_mat, Vector3(0.0, 0.0, -12.0))

			# Right/downward brass ejection funnel.
			MP.add_prism(parent, 0.095, 0.13, 0.07, 0.10, 0.17, Vector3(0.205, -0.12, 0.13), chute_mat, Vector3(0.0, 0.0, -28.0))
			MP.add_cyl(parent, 0.034, 0.048, 0.13, Vector3(0.235, -0.205, 0.16), dark_steel, Vector3(0.0, 0.0, -28.0), 10)
			MP.add_cyl(parent, 0.045, 0.045, 0.025, Vector3(0.255, -0.245, 0.16), steel_light, Vector3(0.0, 0.0, -28.0), 12)

			# Six long tapered barrels with rotating clamp collars.
			var barrel_root := Node3D.new()
			barrel_root.name = "MinigunRotor"
			barrel_root.position = Vector3(0.0, 0.0, -0.78)
			parent.add_child(barrel_root)
			for barrel_i in range(6):
				var barrel_angle := float(barrel_i) / 6.0 * TAU
				var barrel_x := cos(barrel_angle) * 0.088
				var barrel_y := sin(barrel_angle) * 0.088
				MP.add_cyl(barrel_root, 0.020, 0.025, 1.06, Vector3(barrel_x, barrel_y, 0.0), barrel_mat, Vector3(90.0, 0.0, 0.0), 12)
				MP.add_cyl(barrel_root, 0.028, 0.028, 0.055, Vector3(barrel_x, barrel_y, -0.505), steel_light, Vector3(90.0, 0.0, 0.0), 12)
			MP.add_cyl(barrel_root, 0.139, 0.139, 0.045, Vector3(0.0, 0.0, 0.40), steel_light, Vector3(90.0, 0.0, 0.0), 20)
			MP.add_cyl(barrel_root, 0.139, 0.139, 0.045, Vector3(0.0, 0.0, 0.0), steel_light, Vector3(90.0, 0.0, 0.0), 20)
			MP.add_cyl(barrel_root, 0.151, 0.151, 0.075, Vector3(0.0, 0.0, -0.465), steel_light, Vector3(90.0, 0.0, 0.0), 20)
			# Low anti-air sight post.
			MP.add_prism(parent, 0.018, 0.055, 0.014, 0.045, 0.035, Vector3(0.0, 0.055, -0.30), dark_steel)
			MP.add_cyl(parent, 0.009, 0.009, 0.08, Vector3(0.0, 0.055, -0.31), brass, Vector3.ZERO, 8)

			parts["minigun_barrel"] = barrel_root
			parts["minigun_glow"] = barrel_mat
			parts["muzzle_pos"] = Vector3(0.0, 0.03, -1.36)

		"cannon":
			# Center-mounted heavy bunker anti-tank cannon. All upper silhouette stays below crosshair.
			parts["viewmodel_offset"] = Vector3(0.0, -0.46, -0.80)
			var cannon_shield := MP.make_cannon_shield()
			var cannon_barrel := MP.make_cannon_barrel()
			var cannon_hydraulic := MP.make_cannon_hydraulic()
			var frame_dark := MP.make_receiver_metal(Color(0.48, 0.51, 0.52))
			var frame_steel := MP.make_gunmetal(Color(0.88, 0.90, 0.91), 0.72, 0.38)
			var black_rubber := MP.make_polymer(Color(0.22, 0.24, 0.23))

			# Deep lower trunnion cradle and center mounting pedestal.
			MP.add_prism(parent, 0.48, 0.48, 0.40, 0.42, 0.14, Vector3(0.0, -0.285, 0.13), frame_dark)
			MP.add_cyl(parent, 0.105, 0.12, 0.20, Vector3(0.0, -0.36, 0.22), gunmetal, Vector3.ZERO, 16)
			MP.add_cyl(parent, 0.145, 0.145, 0.045, Vector3(0.0, -0.255, 0.18), frame_steel, Vector3.ZERO, 16)
			MP.add_prism(parent, 0.56, 0.24, 0.48, 0.22, 0.09, Vector3(0.0, -0.205, 0.10), frame_dark)

			# Split sloped armored shield wings. The center/top sight line remains open.
			for side in [-1.0, 1.0]:
				var wing := MP.add_prism(
					parent, 0.25, 0.13, 0.21, 0.11, 0.39,
					Vector3(side * 0.34, -0.08, -0.18),
					cannon_shield,
					Vector3(18.0, side * 14.0, side * 7.0),
					Vector2(0.0, -0.025)
				)
				# Raised dark perimeter rails and lower shield hinge.
				MP.add_cyl(parent, 0.012, 0.012, 0.34, Vector3(side * 0.455, -0.075, -0.18), frame_dark, Vector3(18.0, 0.0, side * 8.0), 8)
				MP.add_cyl(parent, 0.022, 0.022, 0.18, Vector3(side * 0.34, -0.275, -0.12), frame_steel, Vector3(90.0, 0.0, 0.0), 10)
				MP.add_prism(parent, 0.075, 0.16, 0.07, 0.15, 0.08, Vector3(side * 0.34, -0.285, 0.06), frame_dark)

			# Central heavy breech block and protected sliding-wedge channel.
			MP.add_prism(parent, 0.43, 0.55, 0.36, 0.49, 0.27, Vector3(0.0, -0.145, 0.105), frame_dark, Vector3(-3.0, 0.0, 0.0), Vector2(0.0, 0.035))
			MP.add_prism(parent, 0.34, 0.34, 0.30, 0.31, 0.055, Vector3(0.0, 0.018, -0.005), cannon_shield)
			MP.add_prism(parent, 0.12, 0.30, 0.10, 0.28, 0.025, Vector3(0.0, 0.052, -0.055), black_rubber)

			# Elevation handwheel on the left side: torus rim, three spokes and a crank knob.
			var wheel_mesh := TorusMesh.new()
			wheel_mesh.inner_radius = 0.035
			wheel_mesh.outer_radius = 0.046
			wheel_mesh.rings = 18
			wheel_mesh.ring_segments = 8
			var handwheel := MeshInstance3D.new()
			handwheel.name = "CannonElevationHandwheel"
			handwheel.mesh = wheel_mesh
			handwheel.material_override = frame_steel
			handwheel.position = Vector3(-0.22, -0.10, 0.08)
			handwheel.rotation_degrees.z = 90.0
			parent.add_child(handwheel)
			MP.add_cyl(parent, 0.007, 0.007, 0.078, Vector3(-0.22, -0.10, 0.08), frame_dark, Vector3.ZERO, 8)
			MP.add_cyl(parent, 0.007, 0.007, 0.078, Vector3(-0.22, -0.10, 0.08), frame_dark, Vector3(90.0, 0.0, 0.0), 8)
			MP.add_cyl(parent, 0.007, 0.007, 0.078, Vector3(-0.22, -0.10, 0.08), frame_dark, Vector3(45.0, 0.0, 0.0), 8)
			MP.add_cyl(parent, 0.010, 0.010, 0.045, Vector3(-0.263, -0.10, 0.08), frame_steel, Vector3(0.0, 0.0, 90.0), 8)

			# Left-offset periscope/telescopic optic; its hood never crosses screen center.
			MP.add_prism(parent, 0.085, 0.13, 0.075, 0.12, 0.065, Vector3(-0.21, 0.105, -0.18), frame_dark)
			MP.add_cyl(parent, 0.032, 0.038, 0.22, Vector3(-0.21, 0.115, -0.245), frame_steel, Vector3(90.0, 0.0, 0.0), 12)
			MP.add_cyl(parent, 0.028, 0.028, 0.018, Vector3(-0.21, 0.115, -0.36), optic_glass, Vector3(90.0, 0.0, 0.0), 12)
			MP.add_cyl(parent, 0.043, 0.043, 0.035, Vector3(-0.21, 0.115, -0.365), frame_dark, Vector3(90.0, 0.0, 0.0), 12)

			# Low twin spade grips and trigger/control bar behind the breech.
			MP.add_cyl(parent, 0.018, 0.018, 0.42, Vector3(0.0, -0.22, 0.29), frame_dark, Vector3(0.0, 0.0, 90.0), 10)
			for grip_side in [-1.0, 1.0]:
				MP.add_prism(parent, 0.065, 0.075, 0.058, 0.068, 0.13, Vector3(grip_side * 0.17, -0.265, 0.30), black_rubber, Vector3(-12.0, 0.0, grip_side * 8.0))
				MP.add_cyl(parent, 0.014, 0.014, 0.09, Vector3(grip_side * 0.17, -0.22, 0.25), frame_steel, Vector3(90.0, 0.0, 0.0), 8)

			# Recoil slide carries the armored barrel, hydraulic piston rods and moving breech wedge.
			var slide := Node3D.new()
			slide.name = "CannonRecoilSlide"
			parent.add_child(slide)
			MP.add_cyl(slide, 0.145, 0.165, 0.42, Vector3(0.0, 0.03, -0.34), cannon_shield, Vector3(90.0, 0.0, 0.0), 20)
			MP.add_cyl(slide, 0.080, 0.120, 1.05, Vector3(0.0, 0.03, -0.96), cannon_barrel, Vector3(-90.0, 0.0, 0.0), 20)
			# Bore evacuator and twin bright clamp rings.
			MP.add_cyl(slide, 0.132, 0.132, 0.24, Vector3(0.0, 0.03, -0.82), cannon_shield, Vector3(90.0, 0.0, 0.0), 20)
			for clamp_z in [-0.70, -0.94]:
				MP.add_cyl(slide, 0.139, 0.139, 0.026, Vector3(0.0, 0.03, clamp_z), frame_steel, Vector3(90.0, 0.0, 0.0), 20)

			# Heavy dual-baffle muzzle brake with dark lateral vents and open bore.
			MP.add_prism(slide, 0.255, 0.24, 0.225, 0.21, 0.22, Vector3(0.0, 0.03, -1.52), frame_dark, Vector3.ZERO, Vector2(0.0, 0.012))
			for vent_side in [-1.0, 1.0]:
				MP.add_prism(slide, 0.018, 0.17, 0.016, 0.15, 0.075, Vector3(vent_side * 0.119, 0.03, -1.52), black_rubber)
			MP.add_cyl(slide, 0.092, 0.092, 0.235, Vector3(0.0, 0.03, -1.52), frame_steel, Vector3(-90.0, 0.0, 0.0), 16)
			MP.add_cyl(slide, 0.067, 0.067, 0.24, Vector3(0.0, 0.03, -1.52), black_rubber, Vector3(-90.0, 0.0, 0.0), 16)

			# Fixed hydraulic cylinders on the cradle; piston rods are children of recoil_slide.
			for hydraulic_side in [-1.0, 1.0]:
				MP.add_cyl(parent, 0.039, 0.039, 0.62, Vector3(hydraulic_side * 0.13, -0.15, -0.42), cannon_hydraulic, Vector3(90.0, 0.0, 0.0), 14)
				MP.add_cyl(parent, 0.047, 0.047, 0.035, Vector3(hydraulic_side * 0.13, -0.15, -0.70), frame_dark, Vector3(90.0, 0.0, 0.0), 12)
				MP.add_cyl(slide, 0.014, 0.014, 0.52, Vector3(hydraulic_side * 0.13, -0.15, -0.54), frame_steel, Vector3(90.0, 0.0, 0.0), 10)
				MP.add_cyl(slide, 0.023, 0.023, 0.035, Vector3(hydraulic_side * 0.13, -0.15, -0.29), brass, Vector3(90.0, 0.0, 0.0), 10)

			# Sliding breech wedge and locking lever on the rear-right side.
			var breech_wedge := Node3D.new()
			breech_wedge.name = "CannonBreechWedge"
			breech_wedge.position = Vector3(0.20, -0.02, 0.12)
			slide.add_child(breech_wedge)
			MP.add_prism(breech_wedge, 0.105, 0.18, 0.09, 0.16, 0.105, Vector3.ZERO, frame_steel)
			MP.add_cyl(breech_wedge, 0.012, 0.012, 0.16, Vector3(0.055, 0.055, 0.015), frame_dark, Vector3(0.0, 0.0, 35.0), 8)
			MP.add_sphere(breech_wedge, 0.022, Vector3(0.10, 0.11, 0.045), black_rubber)
			parts["recoil_slide"] = slide
			parts["bolt_carrier"] = breech_wedge
			parts["muzzle_pos"] = Vector3(0.0, 0.03, -1.68)

		"missile":
			# Single tactical ATGM/SAM launcher with integrated left-side CLU.
			parts["viewmodel_offset"] = Vector3(0.42, -0.34, -0.68)
			var missile_tube_mat := MP.make_missile_tube()
			var clu_body_mat := MP.make_missile_clu_body()
			var clu_screen_mat := MP.make_missile_clu_screen()
			var missile_polymer := MP.make_polymer(Color(0.78, 0.80, 0.72))
			var missile_olive := MP.make_olive_armor(Color(0.82, 0.86, 0.76), 0.26, 0.70)
			var missile_dark := MP.make_gunmetal(Color(0.24, 0.28, 0.27), 0.72, 0.48)
			var missile_steel := MP.make_receiver_metal(Color(0.86, 0.89, 0.84))
			var missile_brass := MP.make_solid(Color(0.78, 0.58, 0.22), 0.28, 0.82)
			var missile_red := MP.make_solid(Color(0.72, 0.12, 0.10), 0.42, 0.24)
			var missile_lens := MP.make_solid(Color(0.035, 0.10, 0.14), 0.16, 0.58)
			var missile_led := MP.make_emissive(Color(0.24, 1.0, 0.48), 1.8)

			# Composite launch tube; the muzzle and yellow HE warning band face -Z.
			MP.add_cyl(parent, 0.105, 0.108, 1.24, Vector3(0.06, 0.02, -0.34), missile_tube_mat, Vector3(90.0, 0.0, 0.0), 20)
			# Thick octagonal shock collars at both ends.
			for cap_z in [-0.94, 0.26]:
				MP.add_cyl(parent, 0.145, 0.145, 0.13, Vector3(0.06, 0.02, cap_z), missile_polymer, Vector3(90.0, 0.0, 0.0), 8)
				MP.add_cyl(parent, 0.119, 0.119, 0.025, Vector3(0.06, 0.02, cap_z - 0.067), missile_dark, Vector3(90.0, 0.0, 0.0), 12)
				for rib_i in range(4):
					var rib_angle := float(rib_i) * PI * 0.5
					var rib_pos := Vector3(0.06 + cos(rib_angle) * 0.132, 0.02 + sin(rib_angle) * 0.132, cap_z)
					MP.add_prism(parent, 0.026, 0.105, 0.022, 0.096, 0.026, rib_pos, missile_dark, Vector3(0.0, 0.0, -rad_to_deg(rib_angle)))
			# Rear flared exhaust venturi and dark thermal baffle.
			MP.add_cyl(parent, 0.095, 0.137, 0.19, Vector3(0.06, 0.02, 0.36), missile_dark, Vector3(90.0, 0.0, 0.0), 16)
			MP.add_cyl(parent, 0.091, 0.091, 0.045, Vector3(0.06, 0.02, 0.455), MP.make_solid(Color(0.035, 0.045, 0.043), 0.88, 0.16), Vector3(90.0, 0.0, 0.0), 16)

			# Red warhead tip and brass HE identification band visible inside the front mouth.
			MP.add_cyl(parent, 0.004, 0.058, 0.17, Vector3(0.06, 0.02, -1.005), missile_red, Vector3(-90.0, 0.0, 0.0), 12)
			MP.add_cyl(parent, 0.061, 0.061, 0.035, Vector3(0.06, 0.02, -0.925), missile_brass, Vector3(90.0, 0.0, 0.0), 16)
			for fin_i in range(4):
				var fin_angle := float(fin_i) * PI * 0.5
				var fin_pos := Vector3(0.06 + cos(fin_angle) * 0.078, 0.02 + sin(fin_angle) * 0.078, -0.865)
				MP.add_prism(parent, 0.012, 0.105, 0.010, 0.088, 0.026, fin_pos, missile_dark, Vector3(0.0, 0.0, -rad_to_deg(fin_angle)))

			# Steel clamp rings and raised top Picatinny rail / carry handle.
			for ring_z in [-0.70, -0.04, 0.20]:
				MP.add_cyl(parent, 0.116, 0.116, 0.035, Vector3(0.06, 0.02, ring_z), missile_steel, Vector3(90.0, 0.0, 0.0), 16)
			MP.add_prism(parent, 0.085, 0.48, 0.075, 0.45, 0.035, Vector3(0.06, 0.153, -0.30), missile_steel)
			MP.add_prism(parent, 0.035, 0.23, 0.032, 0.21, 0.105, Vector3(0.06, 0.215, -0.27), missile_dark)
			MP.add_cyl(parent, 0.012, 0.012, 0.20, Vector3(0.06, 0.245, -0.27), missile_steel, Vector3(90.0, 0.0, 0.0), 8)
			MP.add_prism(parent, 0.045, 0.10, 0.04, 0.09, 0.035, Vector3(0.06, 0.205, -0.88), missile_dark)

			# Battery coolant unit below the forward tube, with brass collars.
			MP.add_cyl(parent, 0.042, 0.042, 0.26, Vector3(0.06, -0.145, -0.64), MP.make_olive_armor(Color(0.58, 0.63, 0.43), 0.20, 0.76), Vector3(90.0, 0.0, 0.0), 12)
			for bcu_z in [-0.75, -0.53]:
				MP.add_cyl(parent, 0.046, 0.046, 0.018, Vector3(0.06, -0.145, bcu_z), missile_brass, Vector3(90.0, 0.0, 0.0), 12)
			# Ergonomic twin lower polymer grips.
			for grip_x in [-0.045, 0.165]:
				MP.add_prism(parent, 0.070, 0.105, 0.062, 0.095, 0.22, Vector3(grip_x, -0.19, 0.02), missile_polymer, Vector3(13.0, 0.0, -5.0))
				MP.add_prism(parent, 0.082, 0.075, 0.076, 0.070, 0.035, Vector3(grip_x, -0.305, 0.025), missile_dark)

			# Left-side Command Launch Unit, tied into the launch tube by steel brackets.
			MP.add_prism(parent, 0.235, 0.35, 0.205, 0.32, 0.25, Vector3(-0.15, 0.03, -0.26), clu_body_mat)
			MP.add_prism(parent, 0.255, 0.055, 0.225, 0.05, 0.045, Vector3(-0.15, 0.17, -0.26), missile_dark)
			for clamp_z in [-0.39, -0.12]:
				MP.add_prism(parent, 0.035, 0.09, 0.03, 0.08, 0.20, Vector3(-0.015, 0.02, clamp_z), missile_steel)
			# Forward thermal optic and smaller laser rangefinder with protective hoods.
			MP.add_cyl(parent, 0.050, 0.050, 0.045, Vector3(-0.205, 0.085, -0.445), missile_dark, Vector3(90.0, 0.0, 0.0), 16)
			MP.add_cyl(parent, 0.034, 0.034, 0.018, Vector3(-0.205, 0.085, -0.472), missile_lens, Vector3(90.0, 0.0, 0.0), 16)
			MP.add_cyl(parent, 0.026, 0.026, 0.035, Vector3(-0.105, 0.015, -0.445), missile_dark, Vector3(90.0, 0.0, 0.0), 12)
			MP.add_cyl(parent, 0.014, 0.014, 0.018, Vector3(-0.105, 0.015, -0.470), missile_led, Vector3(90.0, 0.0, 0.0), 12)
			MP.add_prism(parent, 0.19, 0.035, 0.17, 0.03, 0.025, Vector3(-0.15, 0.145, -0.45), missile_dark)

			# Recessed side display with sun hood; its +X face is angled toward the player's eye.
			MP.add_prism(parent, 0.026, 0.255, 0.024, 0.235, 0.185, Vector3(-0.292, 0.055, -0.105), missile_dark, Vector3(-8.0, 22.0, 0.0))
			MP.add_prism(parent, 0.012, 0.215, 0.010, 0.195, 0.145, Vector3(-0.273, 0.055, -0.105), clu_screen_mat, Vector3(-8.0, 22.0, 0.0))
			MP.add_sphere(parent, 0.009, Vector3(-0.25, 0.145, -0.105), missile_led, Vector3(1.0, 0.7, 0.7))
			# Two tactile controls along the lower screen bezel.
			for button_i in range(2):
				MP.add_cyl(parent, 0.014, 0.014, 0.025, Vector3(-0.252, -0.035 - float(button_i) * 0.045, -0.105), missile_brass, Vector3(0.0, 0.0, 0.0), 10)
			parts["muzzle_pos"] = Vector3(0.06, 0.02, -1.06)

		"mortar":
			# 81mm infantry mortar: right-lower viewmodel, tube axis is local +Y.
			parts["viewmodel_offset"] = Vector3(0.42, -0.40, -0.74)
			var mortar_tube_mat := MP.make_mortar_tube()
			var mortar_base_mat := MP.make_mortar_baseplate()
			var mortar_dark := MP.make_gunmetal(Color(0.38, 0.41, 0.40), 0.68, 0.58)
			var mortar_steel := MP.make_gunmetal(Color(0.92, 0.94, 0.92), 0.78, 0.34)
			var mortar_black := MP.make_solid(Color(0.025, 0.032, 0.028), 0.92, 0.08)
			var mortar_brass := MP.make_solid(Color(0.76, 0.55, 0.20), 0.30, 0.82)

			# Heavy baseplate and central ball socket.
			MP.add_prism(parent, 0.44, 0.42, 0.36, 0.34, 0.07, Vector3(0.0, -0.34, 0.04), mortar_base_mat, Vector3(-5.0, 0.0, 0.0))
			MP.add_sphere(parent, 0.105, Vector3(0.0, -0.28, 0.04), mortar_steel, Vector3(1.12, 0.82, 1.12))
			MP.add_cyl(parent, 0.12, 0.12, 0.055, Vector3(0.0, -0.285, 0.04), mortar_dark, Vector3.ZERO, 16)

			# Twin steel bipod legs brace the forward side of the tube.
			for side in [-1.0, 1.0]:
				MP.add_cyl(parent, 0.022, 0.026, 0.50, Vector3(side * 0.15, -0.16, -0.28), mortar_dark, Vector3(18.4, 0.0, side * 21.3), 10)
				MP.add_cyl(parent, 0.030, 0.030, 0.055, Vector3(side * 0.22, -0.34, -0.34), mortar_steel, Vector3(0.0, 0.0, 90.0), 10)
				MP.add_cyl(parent, 0.032, 0.032, 0.045, Vector3(side * 0.08, 0.02, -0.22), mortar_steel, Vector3.ZERO, 10)
			# Elevation cross-screw, brass crank and left adjustment wheel.
			MP.add_cyl(parent, 0.014, 0.014, 0.34, Vector3(0.0, -0.12, -0.31), mortar_brass, Vector3(0.0, 0.0, 90.0), 10)
			MP.add_cyl(parent, 0.020, 0.020, 0.12, Vector3(-0.19, -0.11, -0.30), mortar_brass, Vector3(0.0, 0.0, 90.0), 10)
			var mortar_wheel_mesh := TorusMesh.new()
			mortar_wheel_mesh.inner_radius = 0.035
			mortar_wheel_mesh.outer_radius = 0.045
			mortar_wheel_mesh.rings = 14
			mortar_wheel_mesh.ring_segments = 8
			var mortar_wheel := MeshInstance3D.new()
			mortar_wheel.name = "MortarElevationWheel"
			mortar_wheel.mesh = mortar_wheel_mesh
			mortar_wheel.material_override = mortar_brass
			mortar_wheel.position = Vector3(-0.22, -0.10, -0.30)
			mortar_wheel.rotation_degrees.z = 90.0
			parent.add_child(mortar_wheel)
			MP.add_cyl(parent, 0.009, 0.009, 0.09, Vector3(-0.22, -0.10, -0.30), mortar_dark, Vector3.ZERO, 8)

			# Elevation pivot: negative X rotation points the tube +Y axis up and forward (-Z).
			var tube_pivot := Node3D.new()
			tube_pivot.name = "MortarPitchPivot"
			tube_pivot.position = Vector3(0.0, -0.26, 0.04)
			tube_pivot.rotation_degrees = Vector3(-30.0, 0.0, 0.0)
			parent.add_child(tube_pivot)

			# The tube and breech recoil downward along local -Y.
			var slide := Node3D.new()
			slide.name = "MortarRecoilSlide"
			tube_pivot.add_child(slide)
			MP.add_cyl(slide, 0.105, 0.118, 0.96, Vector3(0.0, 0.48, 0.0), mortar_tube_mat, Vector3.ZERO, 16)
			MP.add_sphere(slide, 0.115, Vector3(0.0, 0.02, 0.0), mortar_dark, Vector3(1.0, 0.82, 1.0))
			MP.add_cyl(slide, 0.132, 0.132, 0.13, Vector3(0.0, 0.42, 0.0), mortar_steel, Vector3.ZERO, 16)
			# Reinforced muzzle lip and dark bore facing the sky.
			MP.add_cyl(slide, 0.124, 0.124, 0.09, Vector3(0.0, 0.96, 0.0), mortar_dark, Vector3.ZERO, 20)
			MP.add_cyl(slide, 0.088, 0.088, 0.03, Vector3(0.0, 1.005, 0.0), mortar_black, Vector3.ZERO, 20)
			# Small side-mounted optical dial sight, green lens.
			MP.add_prism(tube_pivot, 0.075, 0.12, 0.065, 0.105, 0.065, Vector3(-0.15, 0.56, 0.04), mortar_dark)
			MP.add_cyl(tube_pivot, 0.030, 0.034, 0.11, Vector3(-0.15, 0.56, -0.035), mortar_steel, Vector3(90.0, 0.0, 0.0), 12)
			MP.add_cyl(tube_pivot, 0.022, 0.022, 0.018, Vector3(-0.15, 0.56, -0.095), optic_glass, Vector3(90.0, 0.0, 0.0), 12)

			var muzzle_marker := Marker3D.new()
			muzzle_marker.name = "MortarMuzzleMarker"
			muzzle_marker.position = Vector3(0.0, 1.06, 0.0)
			tube_pivot.add_child(muzzle_marker)
			parts["mortar_pivot"] = tube_pivot
			parts["mortar_slide"] = slide
			parts["recoil_slide"] = slide
			parts["mortar_muzzle_marker"] = muzzle_marker
			parts["muzzle_pos"] = Vector3(0.0, 0.65, -0.50)

		"shotgun":
			# Tactical Pump-Action Combat Shotgun (Walnut wood stock + pump forend!)
			# Chamfered steel receiver
			MP.add_prism(parent, 0.11, 0.42, 0.095, 0.38, 0.13, Vector3(0.0, 0.0, -0.10), gunmetal)
			# Ejection port recess (steel bolt visible)
			MP.add_prism(parent, 0.02, 0.14, 0.02, 0.14, 0.045, Vector3(0.056, 0.02, -0.12), steel_light)
			# Angled walnut wood buttstock
			MP.add_prism(parent, 0.085, 0.42, 0.075, 0.40, 0.14, Vector3(0.0, -0.05, 0.28), wood, Vector3(-9.0, 0.0, 0.0))
			# Upper smoothbore barrel + ventilated rib + under-barrel magazine tube
			MP.add_cyl(parent, 0.024, 0.026, 0.88, Vector3(0.0, 0.042, -0.72), dark_steel, Vector3(90.0, 0.0, 0.0), 14)
			MP.add_cyl(parent, 0.022, 0.022, 0.72, Vector3(0.0, -0.008, -0.64), steel_light, Vector3(90.0, 0.0, 0.0), 12)
			# Barrel clamp band + front bead sight
			MP.add_prism(parent, 0.058, 0.045, 0.054, 0.045, 0.09, Vector3(0.0, 0.018, -0.96), dark_steel)
			MP.add_sphere(parent, 0.012, Vector3(0.0, 0.075, -1.12), brass)
			# Sliding ribbed walnut wood pump forend (animates back & forth on fire!)
			var pump := Node3D.new()
			pump.name = "ShotgunPump"
			pump.position = Vector3(0.0, -0.012, -0.58)
			parent.add_child(pump)
			MP.add_cyl(pump, 0.042, 0.044, 0.30, Vector3.ZERO, wood, Vector3(90.0, 0.0, 0.0), 14)
			for r_i in range(5):
				MP.add_cyl(pump, 0.046, 0.046, 0.016, Vector3(0.0, 0.0, -0.11 + float(r_i) * 0.055), dark_steel, Vector3(90.0, 0.0, 0.0), 12)
			# Side saddle holding 4 red shotgun shells on left side of receiver
			for sh_i in range(4):
				var sz := -0.01 - float(sh_i) * 0.048
				MP.add_cyl(parent, 0.013, 0.013, 0.075, Vector3(-0.068, -0.01, sz), red_warhead, Vector3(0.0, 0.0, 0.0), 8)
				MP.add_cyl(parent, 0.014, 0.014, 0.022, Vector3(-0.068, 0.032, sz), brass, Vector3(0.0, 0.0, 0.0), 8)
			parts["pump_slide"] = pump
			var shotgun_bolt := Node3D.new()
			shotgun_bolt.name = "ShotgunBoltCarrier"
			shotgun_bolt.position = Vector3(0.058, 0.02, -0.12)
			parent.add_child(shotgun_bolt)
			MP.add_prism(shotgun_bolt, 0.018, 0.12, 0.016, 0.11, 0.028, Vector3.ZERO, steel_light)
			parts["bolt_carrier"] = shotgun_bolt
			parts["muzzle_pos"] = Vector3(0.0, 0.042, -1.18)

		"pda":
			# Rugged Military Airstrike Tactical Tablet (PDA)
			var pda_root := Node3D.new()
			pda_root.position = Vector3(-0.14, -0.02, -0.08)
			pda_root.rotation_degrees = Vector3(-16.0, 14.0, 0.0)
			parent.add_child(pda_root)
			# Beveled rugged chassis
			MP.add_prism(pda_root, 0.42, 0.055, 0.39, 0.042, 0.30, Vector3.ZERO, dark_steel)
			# 4 olive armored corner bumpers
			for cx in [-0.185, 0.185]:
				for cy in [-0.125, 0.125]:
					MP.add_prism(pda_root, 0.065, 0.065, 0.060, 0.060, 0.065, Vector3(cx, cy, 0.0), olive)
			# Glowing recessed tactical radar screen
			var screen_m := MP.make_pda_screen()
			MP.add_prism(pda_root, 0.27, 0.01, 0.27, 0.01, 0.22, Vector3(-0.03, 0.0, 0.026), screen_m)
			# Animated sweeping radar arm on the PDA screen!
			var sweep := Node3D.new()
			sweep.position = Vector3(-0.03, 0.0, 0.033)
			pda_root.add_child(sweep)
			var line_m := MP.make_emissive(Color(0.45, 1.0, 0.60), 2.8)
			MP.add_prism(sweep, 0.008, 0.004, 0.008, 0.004, 0.095, Vector3(0.0, 0.045, 0.0), line_m)
			# Side rugged buttons + glowing red strike launch button
			for bi in range(3):
				MP.add_prism(pda_root, 0.045, 0.018, 0.040, 0.014, 0.032, Vector3(0.145, 0.075 - float(bi) * 0.048, 0.028), steel_light)
			var launch_m := MP.make_emissive(Color(0.95, 0.18, 0.12), 2.2)
			MP.add_prism(pda_root, 0.050, 0.022, 0.044, 0.018, 0.046, Vector3(0.145, -0.075, 0.030), launch_m)
			# Telescoping radio antenna
			MP.add_cyl(pda_root, 0.008, 0.014, 0.24, Vector3(0.14, 0.25, -0.01), steel_light, Vector3(0.0, 0.0, 0.0), 8)
			MP.add_sphere(pda_root, 0.014, Vector3(0.14, 0.37, -0.01), rubber)
			parts["pda_sweep"] = sweep
			parts["muzzle_pos"] = Vector3(0.0, 0.0, -0.6)

	return parts
