extends RefCounted
class_name WeaponMeshes

# Pembangun model 3D 9 senjata FPS bergaya militer realistis berdetail tinggi.
# Seluruh kunci `parts` kompatibel penuh dengan scripts/player_bunker.gd.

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
	var dark_steel := MP.make_gunmetal(Color(0.54, 0.56, 0.58), 0.68, 0.50)
	var bore_black := MP.make_solid(Color(0.025, 0.028, 0.030), 0.94, 0.05)
	var olive := MP.make_olive_armor(Color(1.05, 1.05, 1.0), 0.28, 0.65)
	var rubber := MP.make_polymer(Color(0.70, 0.72, 0.68))
	var polymer_dark := MP.make_polymer(Color(0.32, 0.34, 0.33))
	var brass := MP.make_solid(Color(0.78, 0.60, 0.22), 0.26, 0.86)
	var ammo_box_mat := MP.make_ammo_box()
	var belt_link_mat := MP.make_ammo_belt_mat()
	var heatshield := MP.make_heatshield()
	var copper := MP.make_solid(Color(0.74, 0.38, 0.18), 0.30, 0.78)
	var wood := MP.make_wood(Color(1.05, 1.0, 0.95))
	var red_warhead := MP.make_solid(Color(0.68, 0.16, 0.12), 0.52, 0.20)
	var optic_glass := MP.make_emissive(Color(0.12, 0.78, 0.38), 1.4)
	var fiber_red := MP.make_emissive(Color(1.0, 0.18, 0.10), 2.2)

	match weapon_id:
		"lmg":
			# M249 SAW / FN Minimi — proporsi ramping, receiver bertingkat, feed cover + Picatinny rail,
			# upper heatshield berlubang, lower ribbed handguard, gas tube, quick-change handle, dan ammo drum.
			parts["viewmodel_offset"] = Vector3(0.36, -0.31, -0.64)

			# --- RECEIVER UTAMA ---
			MP.add_prism(parent, 0.118, 0.58, 0.110, 0.56, 0.102, Vector3(0.0, 0.015, -0.10), gunmetal)
			MP.add_prism(parent, 0.092, 0.44, 0.106, 0.46, 0.055, Vector3(0.0, -0.055, -0.03), dark_steel)
			for sx in [-0.060, 0.060]:
				MP.add_prism(parent, 0.012, 0.48, 0.010, 0.46, 0.028, Vector3(sx, 0.010, -0.10), dark_steel)
				MP.add_cyl(parent, 0.008, 0.008, 0.014, Vector3(sx, -0.032, 0.11), steel_light, Vector3(0.0, 0.0, 90.0), 8)
				MP.add_cyl(parent, 0.008, 0.008, 0.014, Vector3(sx, -0.032, -0.28), steel_light, Vector3(0.0, 0.0, 90.0), 8)

			# --- FEED TRAY COVER & TOP PICATINNY RAIL ---
			MP.add_prism(parent, 0.108, 0.40, 0.088, 0.37, 0.036, Vector3(0.0, 0.082, -0.08), dark_steel)
			MP.add_cyl(parent, 0.014, 0.014, 0.116, Vector3(0.0, 0.080, -0.275), steel_light, Vector3(0.0, 0.0, 90.0), 10)
			MP.add_prism(parent, 0.048, 0.032, 0.042, 0.028, 0.026, Vector3(0.0, 0.082, 0.135), steel_light)
			MP.add_prism(parent, 0.036, 0.31, 0.036, 0.31, 0.012, Vector3(0.0, 0.105, -0.08), steel_light)
			for r_i in range(8):
				MP.add_prism(parent, 0.040, 0.018, 0.040, 0.018, 0.010, Vector3(0.0, 0.114, -0.21 + float(r_i) * 0.038), dark_steel)

			# --- REAR APERTURE SIGHT ---
			MP.add_prism(parent, 0.056, 0.055, 0.050, 0.048, 0.038, Vector3(0.0, 0.118, 0.11), dark_steel)
			for ear_x in [-0.024, 0.024]:
				MP.add_prism(parent, 0.008, 0.042, 0.006, 0.034, 0.034, Vector3(ear_x, 0.146, 0.11), dark_steel)
			MP.add_cyl(parent, 0.012, 0.012, 0.020, Vector3(0.034, 0.122, 0.11), steel_light, Vector3(0.0, 0.0, 90.0), 10)

			# --- POPOR SAW / TACTICAL SKELETAL BUTTSTOCK ---
			MP.add_prism(parent, 0.088, 0.075, 0.082, 0.070, 0.115, Vector3(0.0, -0.005, 0.21), dark_steel)
			MP.add_prism(parent, 0.055, 0.31, 0.048, 0.30, 0.042, Vector3(0.0, 0.018, 0.38), polymer_dark, Vector3(-3.0, 0.0, 0.0))
			MP.add_prism(parent, 0.046, 0.30, 0.042, 0.29, 0.036, Vector3(0.0, -0.068, 0.37), polymer_dark, Vector3(11.0, 0.0, 0.0))
			MP.add_prism(parent, 0.068, 0.045, 0.064, 0.040, 0.165, Vector3(0.0, -0.028, 0.535), rubber)
			MP.add_prism(parent, 0.052, 0.09, 0.050, 0.085, 0.012, Vector3(0.0, 0.048, 0.48), steel_light)

			# --- PISTOL GRIP, TRIGGER GUARD & TRIGGER ---
			MP.add_prism(parent, 0.058, 0.090, 0.066, 0.098, 0.195, Vector3(0.0, -0.155, 0.105), polymer_dark, Vector3(19.0, 0.0, 0.0))
			MP.add_prism(parent, 0.064, 0.096, 0.060, 0.092, 0.024, Vector3(0.0, -0.252, 0.135), rubber, Vector3(19.0, 0.0, 0.0))
			MP.add_prism(parent, 0.026, 0.115, 0.026, 0.115, 0.010, Vector3(0.0, -0.118, 0.01), dark_steel)
			MP.add_prism(parent, 0.024, 0.012, 0.024, 0.012, 0.045, Vector3(0.0, -0.095, -0.046), dark_steel)
			MP.add_prism(parent, 0.010, 0.018, 0.008, 0.014, 0.042, Vector3(0.0, -0.092, 0.028), steel_light, Vector3(-18.0, 0.0, 0.0))

			# --- FOREEND: LOWER RIBBED HANDGUARD + UPPER PERFORATED HEATSHIELD ---
			MP.add_prism(parent, 0.092, 0.39, 0.098, 0.40, 0.072, Vector3(0.0, -0.032, -0.57), polymer_dark)
			for grip_i in range(6):
				MP.add_prism(parent, 0.102, 0.016, 0.102, 0.016, 0.058, Vector3(0.0, -0.034, -0.43 - float(grip_i) * 0.056), rubber)
			MP.add_cyl(parent, 0.044, 0.046, 0.37, Vector3(0.0, 0.034, -0.565), heatshield, Vector3(90.0, 0.0, 0.0), 14)
			for ring_i in range(3):
				MP.add_cyl(parent, 0.049, 0.049, 0.018, Vector3(0.0, 0.034, -0.42 - float(ring_i) * 0.14), dark_steel, Vector3(90.0, 0.0, 0.0), 14)

			# --- QUICK-CHANGE BARREL CARRY HANDLE ---
			var ch_root := Node3D.new()
			ch_root.position = Vector3(0.042, 0.068, -0.44)
			ch_root.rotation_degrees = Vector3(0.0, 0.0, -34.0)
			parent.add_child(ch_root)
			MP.add_cyl(ch_root, 0.009, 0.009, 0.085, Vector3(0.0, 0.042, 0.0), steel_light, Vector3.ZERO, 8)
			MP.add_cyl(ch_root, 0.018, 0.018, 0.145, Vector3(0.0, 0.092, -0.03), polymer_dark, Vector3(90.0, 0.0, 0.0), 10)

			# --- HEAVY BARREL, GAS TUBE, GAS BLOCK & BIRDCAGE FLASH HIDER ---
			MP.add_cyl(parent, 0.019, 0.024, 0.48, Vector3(0.0, 0.034, -0.96), gunmetal, Vector3(90.0, 0.0, 0.0), 14)
			MP.add_cyl(parent, 0.014, 0.014, 0.25, Vector3(0.0, -0.014, -0.84), dark_steel, Vector3(90.0, 0.0, 0.0), 10)
			MP.add_prism(parent, 0.042, 0.062, 0.034, 0.052, 0.098, Vector3(0.0, 0.025, -0.94), dark_steel)
			MP.add_cyl(parent, 0.016, 0.016, 0.048, Vector3(0.0, -0.018, -0.97), steel_light, Vector3(90.0, 0.0, 0.0), 10)
			for ear_x in [-0.018, 0.018]:
				MP.add_prism(parent, 0.007, 0.032, 0.005, 0.024, 0.052, Vector3(ear_x, 0.098, -0.94), dark_steel)
			MP.add_cyl(parent, 0.004, 0.004, 0.036, Vector3(0.0, 0.092, -0.94), fiber_red, Vector3.ZERO, 8)
			MP.add_cyl(parent, 0.025, 0.022, 0.115, Vector3(0.0, 0.034, -1.23), dark_steel, Vector3(90.0, 0.0, 0.0), 12)
			MP.add_cyl(parent, 0.028, 0.028, 0.018, Vector3(0.0, 0.034, -1.185), steel_light, Vector3(90.0, 0.0, 0.0), 12)
			MP.add_cyl(parent, 0.015, 0.015, 0.020, Vector3(0.0, 0.034, -1.285), bore_black, Vector3(90.0, 0.0, 0.0), 12)

			# --- 200-ROUND SAW AMMO BOX & CURVED BRASS AMMO BELT ---
			MP.add_prism(parent, 0.145, 0.195, 0.158, 0.210, 0.185, Vector3(-0.020, -0.175, -0.19), ammo_box_mat)
			MP.add_prism(parent, 0.162, 0.214, 0.162, 0.214, 0.022, Vector3(-0.020, -0.080, -0.19), dark_steel)
			MP.add_prism(parent, 0.016, 0.055, 0.014, 0.050, 0.075, Vector3(-0.098, -0.145, -0.19), steel_light)
			MP.add_prism(parent, 0.035, 0.125, 0.028, 0.115, 0.022, Vector3(-0.072, 0.042, -0.18), dark_steel, Vector3(0.0, 0.0, 18.0))
			var belt := MP.add_curved_ammo_belt(
				parent, 10,
				Vector3(-0.085, -0.072, -0.21),
				Vector3(-0.115, -0.010, -0.19),
				Vector3(-0.068, 0.055, -0.175),
				brass, copper, belt_link_mat
			)
			parts["ammo_belt"] = belt

			# --- CHARGING HANDLE & BOLT CARRIER ---
			var bolt := Node3D.new()
			bolt.name = "LMGBoltCarrier"
			bolt.position = Vector3(0.065, 0.022, -0.11)
			parent.add_child(bolt)
			MP.add_prism(bolt, 0.020, 0.135, 0.018, 0.120, 0.030, Vector3.ZERO, steel_light)
			MP.add_cyl(bolt, 0.010, 0.010, 0.055, Vector3(0.024, 0.0, -0.02), dark_steel, Vector3(0.0, 0.0, 90.0), 8)
			MP.add_cyl(bolt, 0.014, 0.014, 0.032, Vector3(0.048, 0.0, -0.02), rubber, Vector3(90.0, 0.0, 0.0), 8)
			parts["bolt_carrier"] = bolt

			# --- FOLDED BIPOD ---
			MP.add_prism(parent, 0.082, 0.046, 0.076, 0.042, 0.036, Vector3(0.0, -0.072, -0.74), dark_steel)
			for bside in [-1.0, 1.0]:
				MP.add_cyl(parent, 0.011, 0.012, 0.34, Vector3(bside * 0.055, -0.092, -0.57), dark_steel, Vector3(86.0, bside * 4.0, 0.0), 8)
				MP.add_prism(parent, 0.022, 0.042, 0.018, 0.038, 0.026, Vector3(bside * 0.068, -0.105, -0.40), rubber)

			parts["muzzle_pos"] = Vector3(0.0, 0.034, -1.31)

		"minigun":
			parts["viewmodel_offset"] = Vector3(0.0, -0.45, -0.78)
			var housing_mat := MP.make_minigun_housing()
			var chute_mat := MP.make_minigun_chute()
			var barrel_mat := MP.make_minigun_barrel_mat()
			var trigger_mat := MP.make_emissive(Color(0.85, 0.06, 0.02), 1.1)

			MP.add_cyl(parent, 0.075, 0.095, 0.22, Vector3(0.0, -0.245, 0.16), gunmetal, Vector3.ZERO, 14)
			MP.add_cyl(parent, 0.108, 0.108, 0.055, Vector3(0.0, -0.15, 0.16), steel_light, Vector3.ZERO, 16)
			for sx in [-0.115, 0.115]:
				MP.add_cyl(parent, 0.026, 0.032, 0.25, Vector3(sx, -0.205, 0.035), gunmetal, Vector3(0.0, 0.0, sx * 95.0), 10)
				MP.add_cyl(parent, 0.036, 0.036, 0.048, Vector3(sx, -0.095, 0.035), steel_light, Vector3.ZERO, 12)
			MP.add_cyl(parent, 0.022, 0.022, 0.29, Vector3(0.0, -0.31, 0.18), dark_steel, Vector3.ZERO, 10)

			MP.add_cyl(parent, 0.151, 0.151, 0.43, Vector3(0.0, -0.055, 0.035), housing_mat, Vector3(90.0, 0.0, 0.0), 20)
			MP.add_cyl(parent, 0.168, 0.168, 0.052, Vector3(0.0, -0.055, -0.205), steel_light, Vector3(90.0, 0.0, 0.0), 20)
			MP.add_cyl(parent, 0.168, 0.168, 0.052, Vector3(0.0, -0.055, 0.275), steel_light, Vector3(90.0, 0.0, 0.0), 20)
			for rib_i in range(7):
				var rib_z := -0.13 + float(rib_i) * 0.055
				MP.add_cyl(parent, 0.156, 0.156, 0.012, Vector3(0.0, -0.055, rib_z), dark_steel, Vector3(90.0, 0.0, 0.0), 20)
			for bi in range(8):
				var bang := float(bi) / 8.0 * TAU
				MP.add_cyl(parent, 0.008, 0.008, 0.018, Vector3(cos(bang) * 0.152, -0.055 + sin(bang) * 0.152, -0.232), brass, Vector3(90.0, 0.0, 0.0), 6)

			MP.add_prism(parent, 0.14, 0.20, 0.12, 0.17, 0.14, Vector3(0.145, -0.105, 0.025), gunmetal, Vector3(0.0, 0.0, -8.0))
			MP.add_cyl(parent, 0.064, 0.064, 0.27, Vector3(0.165, -0.135, 0.12), housing_mat, Vector3(90.0, 0.0, 0.0), 16)
			for motor_rib in range(5):
				MP.add_cyl(parent, 0.068, 0.068, 0.012, Vector3(0.165, -0.135, 0.015 + float(motor_rib) * 0.047), steel_light, Vector3(90.0, 0.0, 0.0), 16)
			MP.add_cyl(parent, 0.038, 0.038, 0.035, Vector3(0.165, -0.135, -0.025), dark_steel, Vector3(90.0, 0.0, 0.0), 12)
			MP.add_cyl(parent, 0.014, 0.014, 0.18, Vector3(0.21, -0.18, 0.21), polymer_dark, Vector3(28.0, 0.0, -18.0), 8)

			MP.add_prism(parent, 0.14, 0.23, 0.11, 0.19, 0.17, Vector3(-0.155, -0.085, 0.035), gunmetal, Vector3(0.0, 0.0, 18.0))
			MP.add_prism(parent, 0.105, 0.12, 0.095, 0.11, 0.035, Vector3(-0.16, 0.005, -0.045), steel_light)
			for bolt_x in [-0.205, -0.115]:
				for bolt_z in [-0.025, 0.095]:
					MP.add_cyl(parent, 0.009, 0.009, 0.012, Vector3(bolt_x, -0.005, bolt_z), brass, Vector3(90.0, 0.0, 0.0), 8)

			MP.add_cyl(parent, 0.022, 0.022, 0.43, Vector3(0.0, -0.145, 0.305), gunmetal, Vector3(0.0, 0.0, 90.0), 12)
			for grip_x in [-0.16, 0.16]:
				MP.add_prism(parent, 0.055, 0.075, 0.048, 0.066, 0.22, Vector3(grip_x, -0.255, 0.315), rubber, Vector3(-8.0, 0.0, 0.0))
				MP.add_cyl(parent, 0.035, 0.035, 0.025, Vector3(grip_x, -0.145, 0.315), dark_steel, Vector3.ZERO, 12)
				MP.add_prism(parent, 0.075, 0.035, 0.065, 0.03, 0.018, Vector3(grip_x, -0.16, 0.265), steel_light)
			MP.add_sphere(parent, 0.018, Vector3(0.0, -0.115, 0.295), trigger_mat, Vector3(1.2, 0.65, 0.8))
			MP.add_prism(parent, 0.08, 0.045, 0.07, 0.04, 0.018, Vector3(0.0, -0.145, 0.30), dark_steel)

			for seg_i in range(4):
				var seg_t := float(seg_i) / 3.0
				var seg_pos := Vector3(lerpf(-0.205, -0.31, seg_t), lerpf(-0.10, -0.34, seg_t), lerpf(0.10, 0.22, seg_t))
				MP.add_cyl(parent, 0.043, 0.043, 0.105, seg_pos, chute_mat, Vector3(22.0, 0.0, 24.0), 10)
				MP.add_cyl(parent, 0.047, 0.047, 0.014, seg_pos + Vector3(0.0, -0.012, 0.0), dark_steel, Vector3(22.0, 0.0, 24.0), 10)
			var live_belt := MP.add_curved_ammo_belt(parent, 7, Vector3(-0.205, -0.075, -0.045), Vector3(-0.255, -0.12, 0.005), Vector3(-0.205, -0.12, 0.075), brass, copper, belt_link_mat)
			parts["ammo_belt"] = live_belt
			MP.add_prism(parent, 0.20, 0.22, 0.17, 0.19, 0.19, Vector3(-0.30, -0.40, 0.24), ammo_box_mat, Vector3(0.0, 0.0, -12.0))

			MP.add_prism(parent, 0.095, 0.13, 0.07, 0.10, 0.17, Vector3(0.205, -0.12, 0.13), chute_mat, Vector3(0.0, 0.0, -28.0))
			MP.add_cyl(parent, 0.034, 0.048, 0.13, Vector3(0.235, -0.205, 0.16), dark_steel, Vector3(0.0, 0.0, -28.0), 10)
			MP.add_cyl(parent, 0.045, 0.045, 0.025, Vector3(0.255, -0.245, 0.16), steel_light, Vector3(0.0, 0.0, -28.0), 12)

			var barrel_root := Node3D.new()
			barrel_root.name = "MinigunRotor"
			barrel_root.position = Vector3(0.0, 0.0, -0.78)
			parent.add_child(barrel_root)
			MP.add_cyl(barrel_root, 0.034, 0.034, 0.98, Vector3(0.0, 0.0, 0.0), dark_steel, Vector3(90.0, 0.0, 0.0), 12)
			for barrel_i in range(6):
				var barrel_angle := float(barrel_i) / 6.0 * TAU
				var barrel_x := cos(barrel_angle) * 0.088
				var barrel_y := sin(barrel_angle) * 0.088
				MP.add_cyl(barrel_root, 0.020, 0.025, 1.08, Vector3(barrel_x, barrel_y, 0.0), barrel_mat, Vector3(90.0, 0.0, 0.0), 12)
				MP.add_cyl(barrel_root, 0.028, 0.028, 0.060, Vector3(barrel_x, barrel_y, -0.515), steel_light, Vector3(90.0, 0.0, 0.0), 12)
				MP.add_cyl(barrel_root, 0.014, 0.014, 0.018, Vector3(barrel_x, barrel_y, -0.545), bore_black, Vector3(90.0, 0.0, 0.0), 10)
			for cz in [0.40, 0.08, -0.22]:
				MP.add_cyl(barrel_root, 0.136, 0.136, 0.042, Vector3(0.0, 0.0, cz), steel_light, Vector3(90.0, 0.0, 0.0), 20)
			MP.add_cyl(barrel_root, 0.151, 0.151, 0.075, Vector3(0.0, 0.0, -0.475), dark_steel, Vector3(90.0, 0.0, 0.0), 20)

			MP.add_prism(parent, 0.022, 0.060, 0.016, 0.048, 0.035, Vector3(0.0, 0.055, -0.30), dark_steel)
			MP.add_cyl(parent, 0.008, 0.008, 0.075, Vector3(0.0, 0.055, -0.31), fiber_red, Vector3.ZERO, 8)

			parts["minigun_barrel"] = barrel_root
			parts["minigun_glow"] = barrel_mat
			parts["muzzle_pos"] = Vector3(0.0, 0.03, -1.36)

		"cannon":
			parts["viewmodel_offset"] = Vector3(0.0, -0.46, -0.80)
			var cannon_shield := MP.make_cannon_shield()
			var cannon_barrel := MP.make_cannon_barrel()
			var cannon_hydraulic := MP.make_cannon_hydraulic()
			var frame_dark := MP.make_receiver_metal(Color(0.48, 0.51, 0.52))
			var frame_steel := MP.make_gunmetal(Color(0.88, 0.90, 0.91), 0.72, 0.38)
			var black_rubber := MP.make_polymer(Color(0.22, 0.24, 0.23))

			MP.add_prism(parent, 0.48, 0.48, 0.40, 0.42, 0.14, Vector3(0.0, -0.285, 0.13), frame_dark)
			MP.add_cyl(parent, 0.105, 0.12, 0.20, Vector3(0.0, -0.36, 0.22), gunmetal, Vector3.ZERO, 16)
			MP.add_cyl(parent, 0.145, 0.145, 0.045, Vector3(0.0, -0.255, 0.18), frame_steel, Vector3.ZERO, 16)
			MP.add_prism(parent, 0.56, 0.24, 0.48, 0.22, 0.09, Vector3(0.0, -0.205, 0.10), frame_dark)

			for side in [-1.0, 1.0]:
				MP.add_prism(
					parent, 0.25, 0.13, 0.21, 0.11, 0.39,
					Vector3(side * 0.34, -0.08, -0.18),
					cannon_shield,
					Vector3(18.0, side * 14.0, side * 7.0),
					Vector2(0.0, -0.025)
				)
				MP.add_cyl(parent, 0.012, 0.012, 0.34, Vector3(side * 0.455, -0.075, -0.18), frame_dark, Vector3(18.0, 0.0, side * 8.0), 8)
				MP.add_cyl(parent, 0.022, 0.022, 0.18, Vector3(side * 0.34, -0.275, -0.12), frame_steel, Vector3(90.0, 0.0, 0.0), 10)
				MP.add_prism(parent, 0.075, 0.16, 0.07, 0.15, 0.08, Vector3(side * 0.34, -0.285, 0.06), frame_dark)
				for ry in [-0.18, -0.06, 0.05]:
					MP.add_sphere(parent, 0.011, Vector3(side * 0.38, ry, -0.12), frame_steel)

			MP.add_prism(parent, 0.43, 0.55, 0.36, 0.49, 0.27, Vector3(0.0, -0.145, 0.105), frame_dark, Vector3(-3.0, 0.0, 0.0), Vector2(0.0, 0.035))
			MP.add_prism(parent, 0.34, 0.34, 0.30, 0.31, 0.055, Vector3(0.0, 0.018, -0.005), cannon_shield)
			MP.add_prism(parent, 0.12, 0.30, 0.10, 0.28, 0.025, Vector3(0.0, 0.052, -0.055), black_rubber)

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
			for rot_x in [0.0, 90.0, 45.0]:
				MP.add_cyl(parent, 0.007, 0.007, 0.078, Vector3(-0.22, -0.10, 0.08), frame_dark, Vector3(rot_x, 0.0, 0.0), 8)
			MP.add_cyl(parent, 0.010, 0.010, 0.045, Vector3(-0.263, -0.10, 0.08), frame_steel, Vector3(0.0, 0.0, 90.0), 8)

			MP.add_prism(parent, 0.085, 0.13, 0.075, 0.12, 0.065, Vector3(-0.21, 0.105, -0.18), frame_dark)
			MP.add_cyl(parent, 0.032, 0.038, 0.22, Vector3(-0.21, 0.115, -0.245), frame_steel, Vector3(90.0, 0.0, 0.0), 12)
			MP.add_cyl(parent, 0.028, 0.028, 0.018, Vector3(-0.21, 0.115, -0.36), optic_glass, Vector3(90.0, 0.0, 0.0), 12)
			MP.add_cyl(parent, 0.043, 0.043, 0.035, Vector3(-0.21, 0.115, -0.365), frame_dark, Vector3(90.0, 0.0, 0.0), 12)

			MP.add_cyl(parent, 0.018, 0.018, 0.42, Vector3(0.0, -0.22, 0.29), frame_dark, Vector3(0.0, 0.0, 90.0), 10)
			for grip_side in [-1.0, 1.0]:
				MP.add_prism(parent, 0.065, 0.075, 0.058, 0.068, 0.13, Vector3(grip_side * 0.17, -0.265, 0.30), black_rubber, Vector3(-12.0, 0.0, grip_side * 8.0))
				MP.add_cyl(parent, 0.014, 0.014, 0.09, Vector3(grip_side * 0.17, -0.22, 0.25), frame_steel, Vector3(90.0, 0.0, 0.0), 8)

			var slide := Node3D.new()
			slide.name = "CannonRecoilSlide"
			parent.add_child(slide)
			MP.add_cyl(slide, 0.145, 0.165, 0.42, Vector3(0.0, 0.03, -0.34), cannon_shield, Vector3(90.0, 0.0, 0.0), 20)
			MP.add_cyl(slide, 0.080, 0.120, 1.05, Vector3(0.0, 0.03, -0.96), cannon_barrel, Vector3(-90.0, 0.0, 0.0), 20)
			MP.add_cyl(slide, 0.132, 0.132, 0.24, Vector3(0.0, 0.03, -0.82), cannon_shield, Vector3(90.0, 0.0, 0.0), 20)
			for clamp_z in [-0.70, -0.94, -1.24]:
				var clamp_r := 0.139 if clamp_z > -1.0 else 0.096
				MP.add_cyl(slide, clamp_r, clamp_r, 0.026, Vector3(0.0, 0.03, clamp_z), frame_steel, Vector3(90.0, 0.0, 0.0), 20)

			MP.add_prism(slide, 0.255, 0.24, 0.225, 0.21, 0.22, Vector3(0.0, 0.03, -1.52), frame_dark, Vector3.ZERO, Vector2(0.0, 0.012))
			for vent_side in [-1.0, 1.0]:
				MP.add_prism(slide, 0.018, 0.17, 0.016, 0.15, 0.075, Vector3(vent_side * 0.119, 0.03, -1.52), bore_black)
			MP.add_cyl(slide, 0.092, 0.092, 0.235, Vector3(0.0, 0.03, -1.52), frame_steel, Vector3(-90.0, 0.0, 0.0), 16)
			MP.add_cyl(slide, 0.067, 0.067, 0.242, Vector3(0.0, 0.03, -1.52), bore_black, Vector3(-90.0, 0.0, 0.0), 16)

			for hydraulic_side in [-1.0, 1.0]:
				MP.add_cyl(parent, 0.039, 0.039, 0.62, Vector3(hydraulic_side * 0.13, -0.15, -0.42), cannon_hydraulic, Vector3(90.0, 0.0, 0.0), 14)
				MP.add_cyl(parent, 0.047, 0.047, 0.035, Vector3(hydraulic_side * 0.13, -0.15, -0.70), frame_dark, Vector3(90.0, 0.0, 0.0), 12)
				MP.add_cyl(slide, 0.014, 0.014, 0.52, Vector3(hydraulic_side * 0.13, -0.15, -0.54), frame_steel, Vector3(90.0, 0.0, 0.0), 10)
				MP.add_cyl(slide, 0.023, 0.023, 0.035, Vector3(hydraulic_side * 0.13, -0.15, -0.29), brass, Vector3(90.0, 0.0, 0.0), 10)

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
			parts["viewmodel_offset"] = Vector3(0.42, -0.34, -0.68)
			var missile_tube_mat := MP.make_missile_tube()
			var clu_body_mat := MP.make_missile_clu_body()
			var clu_screen_mat := MP.make_missile_clu_screen()
			var missile_polymer := MP.make_polymer(Color(0.74, 0.76, 0.68))
			var missile_dark := MP.make_gunmetal(Color(0.24, 0.28, 0.27), 0.72, 0.48)
			var missile_steel := MP.make_receiver_metal(Color(0.86, 0.89, 0.84))
			var missile_brass := MP.make_solid(Color(0.78, 0.58, 0.22), 0.28, 0.82)
			var missile_lens := MP.make_solid(Color(0.035, 0.11, 0.16), 0.14, 0.62)
			var missile_led := MP.make_emissive(Color(0.24, 1.0, 0.48), 1.8)

			MP.add_cyl(parent, 0.105, 0.108, 1.24, Vector3(0.06, 0.02, -0.34), missile_tube_mat, Vector3(90.0, 0.0, 0.0), 20)
			for cap_z in [-0.94, 0.26]:
				MP.add_cyl(parent, 0.146, 0.146, 0.135, Vector3(0.06, 0.02, cap_z), missile_polymer, Vector3(90.0, 0.0, 0.0), 8)
				MP.add_cyl(parent, 0.119, 0.119, 0.025, Vector3(0.06, 0.02, cap_z - 0.067), missile_dark, Vector3(90.0, 0.0, 0.0), 12)
				for rib_i in range(4):
					var rib_angle := float(rib_i) * PI * 0.5
					var rib_pos := Vector3(0.06 + cos(rib_angle) * 0.132, 0.02 + sin(rib_angle) * 0.132, cap_z)
					MP.add_prism(parent, 0.026, 0.105, 0.022, 0.096, 0.026, rib_pos, missile_dark, Vector3(0.0, 0.0, -rad_to_deg(rib_angle)))
			MP.add_cyl(parent, 0.095, 0.137, 0.19, Vector3(0.06, 0.02, 0.36), missile_dark, Vector3(90.0, 0.0, 0.0), 16)
			MP.add_cyl(parent, 0.091, 0.091, 0.045, Vector3(0.06, 0.02, 0.455), bore_black, Vector3(90.0, 0.0, 0.0), 16)

			# Seeker dome kaca inframerah & cincin warhead realistis
			MP.add_cyl(parent, 0.088, 0.088, 0.04, Vector3(0.06, 0.02, -0.985), bore_black, Vector3(90.0, 0.0, 0.0), 16)
			MP.add_cyl(parent, 0.052, 0.064, 0.11, Vector3(0.06, 0.02, -0.945), olive, Vector3(-90.0, 0.0, 0.0), 16)
			MP.add_sphere(parent, 0.048, Vector3(0.06, 0.02, -1.005), missile_lens, Vector3(1.0, 1.0, 1.15))
			MP.add_cyl(parent, 0.065, 0.065, 0.028, Vector3(0.06, 0.02, -0.920), missile_brass, Vector3(90.0, 0.0, 0.0), 16)
			for fin_i in range(4):
				var fin_angle := float(fin_i) * PI * 0.5
				var fin_pos := Vector3(0.06 + cos(fin_angle) * 0.078, 0.02 + sin(fin_angle) * 0.078, -0.865)
				MP.add_prism(parent, 0.012, 0.105, 0.010, 0.088, 0.026, fin_pos, missile_dark, Vector3(0.0, 0.0, -rad_to_deg(fin_angle)))

			for ring_z in [-0.70, -0.04, 0.20]:
				MP.add_cyl(parent, 0.116, 0.116, 0.035, Vector3(0.06, 0.02, ring_z), missile_steel, Vector3(90.0, 0.0, 0.0), 16)
			MP.add_prism(parent, 0.085, 0.48, 0.075, 0.45, 0.035, Vector3(0.06, 0.153, -0.30), missile_steel)
			MP.add_prism(parent, 0.035, 0.23, 0.032, 0.21, 0.105, Vector3(0.06, 0.215, -0.27), missile_dark)
			MP.add_cyl(parent, 0.012, 0.012, 0.20, Vector3(0.06, 0.245, -0.27), missile_steel, Vector3(90.0, 0.0, 0.0), 8)
			MP.add_prism(parent, 0.045, 0.10, 0.04, 0.09, 0.035, Vector3(0.06, 0.205, -0.88), missile_dark)

			MP.add_cyl(parent, 0.042, 0.042, 0.26, Vector3(0.06, -0.145, -0.64), MP.make_olive_armor(Color(0.58, 0.63, 0.43), 0.20, 0.76), Vector3(90.0, 0.0, 0.0), 12)
			for bcu_z in [-0.75, -0.53]:
				MP.add_cyl(parent, 0.046, 0.046, 0.018, Vector3(0.06, -0.145, bcu_z), missile_brass, Vector3(90.0, 0.0, 0.0), 12)
			for grip_x in [-0.045, 0.165]:
				MP.add_prism(parent, 0.070, 0.105, 0.062, 0.095, 0.22, Vector3(grip_x, -0.19, 0.02), missile_polymer, Vector3(13.0, 0.0, -5.0))
				MP.add_prism(parent, 0.082, 0.075, 0.076, 0.070, 0.035, Vector3(grip_x, -0.305, 0.025), missile_dark)

			MP.add_prism(parent, 0.235, 0.35, 0.205, 0.32, 0.25, Vector3(-0.15, 0.03, -0.26), clu_body_mat)
			MP.add_prism(parent, 0.255, 0.055, 0.225, 0.05, 0.045, Vector3(-0.15, 0.17, -0.26), missile_dark)
			for clamp_z in [-0.39, -0.12]:
				MP.add_prism(parent, 0.035, 0.09, 0.03, 0.08, 0.20, Vector3(-0.015, 0.02, clamp_z), missile_steel)
			MP.add_cyl(parent, 0.011, 0.011, 0.15, Vector3(-0.04, -0.095, -0.34), polymer_dark, Vector3(20.0, 0.0, 58.0), 8)
			MP.add_cyl(parent, 0.050, 0.050, 0.045, Vector3(-0.205, 0.085, -0.445), missile_dark, Vector3(90.0, 0.0, 0.0), 16)
			MP.add_cyl(parent, 0.034, 0.034, 0.018, Vector3(-0.205, 0.085, -0.472), missile_lens, Vector3(90.0, 0.0, 0.0), 16)
			MP.add_cyl(parent, 0.026, 0.026, 0.035, Vector3(-0.105, 0.015, -0.445), missile_dark, Vector3(90.0, 0.0, 0.0), 12)
			MP.add_cyl(parent, 0.014, 0.014, 0.018, Vector3(-0.105, 0.015, -0.470), missile_led, Vector3(90.0, 0.0, 0.0), 12)
			MP.add_prism(parent, 0.19, 0.035, 0.17, 0.03, 0.025, Vector3(-0.15, 0.145, -0.45), missile_dark)

			MP.add_prism(parent, 0.026, 0.255, 0.024, 0.235, 0.185, Vector3(-0.292, 0.055, -0.105), missile_dark, Vector3(-8.0, 22.0, 0.0))
			MP.add_prism(parent, 0.012, 0.215, 0.010, 0.195, 0.145, Vector3(-0.273, 0.055, -0.105), clu_screen_mat, Vector3(-8.0, 22.0, 0.0))
			MP.add_sphere(parent, 0.009, Vector3(-0.25, 0.145, -0.105), missile_led, Vector3(1.0, 0.7, 0.7))
			for button_i in range(2):
				MP.add_cyl(parent, 0.014, 0.014, 0.025, Vector3(-0.252, -0.035 - float(button_i) * 0.045, -0.105), missile_brass, Vector3.ZERO, 10)
			parts["muzzle_pos"] = Vector3(0.06, 0.02, -1.06)

		"mortar":
			parts["viewmodel_offset"] = Vector3(0.42, -0.40, -0.74)
			var mortar_tube_mat := MP.make_mortar_tube()
			var mortar_base_mat := MP.make_mortar_baseplate()
			var mortar_dark := MP.make_gunmetal(Color(0.38, 0.41, 0.40), 0.68, 0.58)
			var mortar_steel := MP.make_gunmetal(Color(0.92, 0.94, 0.92), 0.78, 0.34)
			var mortar_brass := MP.make_solid(Color(0.76, 0.55, 0.20), 0.30, 0.82)

			MP.add_prism(parent, 0.44, 0.42, 0.36, 0.34, 0.07, Vector3(0.0, -0.34, 0.04), mortar_base_mat, Vector3(-5.0, 0.0, 0.0))
			MP.add_sphere(parent, 0.105, Vector3(0.0, -0.28, 0.04), mortar_steel, Vector3(1.12, 0.82, 1.12))
			MP.add_cyl(parent, 0.12, 0.12, 0.055, Vector3(0.0, -0.285, 0.04), mortar_dark, Vector3.ZERO, 16)

			for side in [-1.0, 1.0]:
				MP.add_cyl(parent, 0.022, 0.026, 0.50, Vector3(side * 0.15, -0.16, -0.28), mortar_dark, Vector3(18.4, 0.0, side * 21.3), 10)
				MP.add_cyl(parent, 0.030, 0.030, 0.055, Vector3(side * 0.22, -0.34, -0.34), mortar_steel, Vector3(0.0, 0.0, 90.0), 10)
				MP.add_cyl(parent, 0.032, 0.032, 0.045, Vector3(side * 0.08, 0.02, -0.22), mortar_steel, Vector3.ZERO, 10)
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

			var tube_pivot := Node3D.new()
			tube_pivot.name = "MortarPitchPivot"
			tube_pivot.position = Vector3(0.0, -0.26, 0.04)
			tube_pivot.rotation_degrees = Vector3(-30.0, 0.0, 0.0)
			parent.add_child(tube_pivot)

			var slide := Node3D.new()
			slide.name = "MortarRecoilSlide"
			tube_pivot.add_child(slide)
			MP.add_cyl(slide, 0.105, 0.118, 0.96, Vector3(0.0, 0.48, 0.0), mortar_tube_mat, Vector3.ZERO, 18)
			MP.add_sphere(slide, 0.115, Vector3(0.0, 0.02, 0.0), mortar_dark, Vector3(1.0, 0.82, 1.0))
			for fin_i in range(6):
				MP.add_cyl(slide, 0.125, 0.125, 0.014, Vector3(0.0, 0.12 + float(fin_i) * 0.042, 0.0), mortar_dark, Vector3.ZERO, 18)
			MP.add_cyl(slide, 0.134, 0.134, 0.13, Vector3(0.0, 0.42, 0.0), mortar_steel, Vector3.ZERO, 18)
			for sh_x in [-0.145, 0.145]:
				MP.add_cyl(slide, 0.022, 0.022, 0.19, Vector3(sh_x, 0.42, -0.05), mortar_brass, Vector3.ZERO, 10)
			MP.add_cyl(slide, 0.124, 0.124, 0.09, Vector3(0.0, 0.96, 0.0), mortar_dark, Vector3.ZERO, 20)
			MP.add_cyl(slide, 0.088, 0.088, 0.03, Vector3(0.0, 1.005, 0.0), bore_black, Vector3.ZERO, 20)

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

		"dual_autocannon":
			parts["viewmodel_offset"] = Vector3(0.0, -0.41, -0.75)
			var receiver_mat := MP.make_receiver_metal(Color(0.78, 0.82, 0.79))
			var dark_receiver := MP.make_receiver_metal(Color(0.34, 0.38, 0.37))
			var olive_armor := MP.make_olive_armor(Color(0.88, 0.91, 0.84), 0.48, 0.72)
			var gunmetal_mat := MP.make_gunmetal(Color(0.66, 0.70, 0.70), 0.82, 0.38)
			var hydraulic_mat := MP.make_cannon_hydraulic()
			var heatshield_mat := MP.make_heatshield()
			var barrel_heat_mat := MP.make_minigun_barrel_mat()
			var bore_mat := MP.make_solid(Color(0.012, 0.015, 0.016), 0.96, 0.06)
			var brass_mat := MP.make_solid(Color(0.76, 0.57, 0.25), 0.72, 0.34)
			var copper_mat := MP.make_solid(Color(0.48, 0.25, 0.14), 0.78, 0.30)

			# Low armored trunnion cradle with angled armor plates.
			MP.add_prism(parent, 0.34, 0.32, 0.29, 0.28, 0.20, Vector3(0.0, -0.105, 0.10), olive_armor, Vector3(-5.0, 0.0, 0.0))
			MP.add_prism(parent, 0.42, 0.25, 0.36, 0.22, 0.075, Vector3(0.0, -0.215, 0.12), dark_receiver)
			MP.add_prism(parent, 0.30, 0.10, 0.25, 0.09, 0.065, Vector3(0.0, 0.015, 0.17), receiver_mat, Vector3(-8.0, 0.0, 0.0))
			for side in [-1.0, 1.0]:
				MP.add_prism(parent, 0.085, 0.23, 0.065, 0.20, 0.22, Vector3(side * 0.205, -0.075, 0.13), olive_armor, Vector3(0.0, side * 8.0, side * 7.0))
				MP.add_prism(parent, 0.018, 0.18, 0.016, 0.16, 0.16, Vector3(side * 0.255, -0.075, 0.13), gunmetal_mat, Vector3(0.0, side * 8.0, 0.0))

			# Twin compact machined breech blocks with top covers, levers and hinge bolts.
			for side in [-1.0, 1.0]:
				var breech_x: float = float(side) * 0.145
				MP.add_prism(parent, 0.15, 0.26, 0.13, 0.22, 0.22, Vector3(breech_x, 0.015, 0.015), receiver_mat, Vector3(0.0, side * 3.0, side * 2.0))
				MP.add_prism(parent, 0.16, 0.22, 0.145, 0.20, 0.045, Vector3(breech_x, 0.145, 0.015), gunmetal_mat)
				MP.add_prism(parent, 0.11, 0.13, 0.095, 0.11, 0.028, Vector3(breech_x, 0.176, -0.015), dark_receiver)
				MP.add_cyl(parent, 0.012, 0.012, 0.11, Vector3(side * 0.235, 0.035, 0.035), gunmetal_mat, Vector3(90.0, 0.0, 90.0), 10)
				MP.add_cyl(parent, 0.018, 0.018, 0.018, Vector3(side * 0.225, 0.035, 0.035), brass_mat, Vector3(90.0, 0.0, 90.0), 10)
				MP.add_cyl(parent, 0.014, 0.014, 0.018, Vector3(side * 0.218, 0.12, 0.12), gunmetal_mat, Vector3.ZERO, 10)
				MP.add_prism(parent, 0.018, 0.10, 0.014, 0.09, 0.025, Vector3(side * 0.245, -0.015, 0.12), dark_receiver, Vector3(0.0, 0.0, side * 18.0))

			# Twin rear spade-grip frames with textured vertical wood handles and thumb triggers.
			for side in [-1.0, 1.0]:
				var grip_x: float = float(side) * 0.145
				var grip_z: float = 0.265
				# Open rectangular steel frame behind each breech.
				MP.add_prism(parent, 0.014, 0.205, 0.012, 0.19, 0.018, Vector3(grip_x - 0.058, -0.045, grip_z), gunmetal_mat)
				MP.add_prism(parent, 0.014, 0.205, 0.012, 0.19, 0.018, Vector3(grip_x + 0.058, -0.045, grip_z), gunmetal_mat)
				MP.add_prism(parent, 0.125, 0.016, 0.12, 0.014, 0.018, Vector3(grip_x, 0.052, grip_z), receiver_mat)
				MP.add_prism(parent, 0.125, 0.016, 0.12, 0.014, 0.018, Vector3(grip_x, -0.145, grip_z), receiver_mat)
				# Wood-stock texture is reused; 16 radial segments keep the grips smooth at FPS distance.
				MP.add_cyl(parent, 0.027, 0.030, 0.17, Vector3(grip_x, -0.045, grip_z + 0.018), wood, Vector3.ZERO, 16)
				MP.add_cyl(parent, 0.032, 0.032, 0.018, Vector3(grip_x, 0.045, grip_z + 0.018), gunmetal_mat, Vector3.ZERO, 16)
				MP.add_cyl(parent, 0.031, 0.031, 0.018, Vector3(grip_x, -0.135, grip_z + 0.018), gunmetal_mat, Vector3.ZERO, 16)
				# Thumb-operated trigger paddle and its short steel pivot.
				MP.add_cyl(parent, 0.009, 0.009, 0.052, Vector3(grip_x + side * 0.038, -0.005, grip_z - 0.018), gunmetal_mat, Vector3(0.0, 0.0, 90.0), 10)
				MP.add_prism(parent, 0.025, 0.018, 0.022, 0.016, 0.048, Vector3(grip_x + side * 0.045, -0.015, grip_z - 0.035), dark_receiver)

			# Low central elevation gearbox and hydraulic trunnion.
			MP.add_prism(parent, 0.13, 0.15, 0.11, 0.13, 0.11, Vector3(0.0, -0.045, 0.22), dark_receiver)
			MP.add_cyl(parent, 0.047, 0.047, 0.12, Vector3(0.0, -0.045, 0.22), gunmetal_mat, Vector3(90.0, 0.0, 0.0), 16)
			MP.add_cyl(parent, 0.023, 0.023, 0.16, Vector3(0.0, -0.13, 0.22), hydraulic_mat, Vector3(90.0, 0.0, 0.0), 12)
			MP.add_cyl(parent, 0.054, 0.054, 0.018, Vector3(0.0, -0.045, 0.145), brass_mat, Vector3(90.0, 0.0, 0.0), 16)
			MP.add_cyl(parent, 0.054, 0.054, 0.018, Vector3(0.0, -0.045, 0.295), brass_mat, Vector3(90.0, 0.0, 0.0), 16)

			# Twin riveted feed hoppers with a visible five-round 40 mm brass stack.
			var brass_round_mat: StandardMaterial3D = hydraulic_mat.duplicate() as StandardMaterial3D
			brass_round_mat.metallic = 0.85
			brass_round_mat.roughness = 0.24
			for side in [-1.0, 1.0]:
				var hopper_x: float = float(side) * 0.255
				var hopper_rot := Vector3(0.0, 0.0, float(side) * 16.0)
				# Tapered, slightly raised hopper shell and reinforced side lips.
				MP.add_prism(parent, 0.112, 0.17, 0.088, 0.145, 0.17, Vector3(hopper_x, 0.16, 0.045), dark_receiver, hopper_rot)
				MP.add_prism(parent, 0.014, 0.17, 0.012, 0.15, 0.19, Vector3(hopper_x - side * 0.052, 0.17, 0.045), receiver_mat, hopper_rot)
				MP.add_prism(parent, 0.014, 0.17, 0.012, 0.15, 0.19, Vector3(hopper_x + side * 0.052, 0.17, 0.045), receiver_mat, hopper_rot)
				MP.add_prism(parent, 0.105, 0.018, 0.085, 0.016, 0.145, Vector3(hopper_x, 0.25, 0.045), gunmetal_mat, hopper_rot)
				# Five raised rivets on the outer hopper cheek.
				for rivet_i in range(5):
					var rivet_y: float = 0.105 + float(rivet_i) * 0.031
					MP.add_cyl(parent, 0.009, 0.009, 0.014, Vector3(hopper_x + side * 0.058, rivet_y, 0.105), gunmetal_mat, Vector3(0.0, 0.0, 90.0), 10)
				# Open rear slot, five visible polished brass cases, and copper-colored projectile tips.
				MP.add_prism(parent, 0.078, 0.012, 0.066, 0.010, 0.13, Vector3(hopper_x, 0.137, 0.045), bore_mat)
				for round_i in range(5):
					var round_z: float = -0.022 + float(round_i) * 0.032
					MP.add_cyl(parent, 0.019, 0.019, 0.112, Vector3(hopper_x, 0.205, round_z), brass_round_mat, Vector3.ZERO, 16)
					MP.add_cyl(parent, 0.012, 0.018, 0.034, Vector3(hopper_x, 0.276, round_z), copper_mat, Vector3.ZERO, 12)
					MP.add_cyl(parent, 0.020, 0.020, 0.012, Vector3(hopper_x, 0.145, round_z), gunmetal_mat, Vector3.ZERO, 12)

				# Olive-drab lower ammunition can under the cradle, with steel straps and fasteners.
				var ammo_can_pos := Vector3(side * 0.35, -0.16, 0.12)
				MP.add_prism(parent, 0.13, 0.18, 0.11, 0.16, 0.11, ammo_can_pos, olive_armor, Vector3(0.0, 0.0, float(side) * 4.0))
				MP.add_prism(parent, 0.14, 0.018, 0.12, 0.016, 0.012, Vector3(side * 0.35, -0.10, 0.12), gunmetal_mat)
				MP.add_prism(parent, 0.014, 0.16, 0.012, 0.14, 0.12, Vector3(side * 0.35, -0.16, 0.12), gunmetal_mat)
				for bolt_i in range(4):
					MP.add_cyl(parent, 0.008, 0.008, 0.012, Vector3(side * 0.35, -0.225, 0.075 + float(bolt_i) * 0.03), brass_mat, Vector3(90.0, 0.0, 0.0), 8)

			# Independent recoil groups for the left and right barrels.
			var barrel_left := Node3D.new()
			barrel_left.name = "DualAutocannonBarrelLeft"
			barrel_left.position = Vector3(-0.145, 0.03, 0.0)
			parent.add_child(barrel_left)
			var barrel_right := Node3D.new()
			barrel_right.name = "DualAutocannonBarrelRight"
			barrel_right.position = Vector3(0.145, 0.03, 0.0)
			parent.add_child(barrel_right)
			for barrel_root in [barrel_left, barrel_right]:
				MP.add_cyl(barrel_root, 0.056, 0.062, 0.28, Vector3(0.0, 0.0, -0.14), receiver_mat, Vector3(90.0, 0.0, 0.0), 28)
				MP.add_cyl(barrel_root, 0.061, 0.061, 0.014, Vector3(0.0, 0.0, -0.275), gunmetal_mat, Vector3(90.0, 0.0, 0.0), 28)
				for buffer_side in [-1.0, 1.0]:
					MP.add_cyl(barrel_root, 0.022, 0.022, 0.30, Vector3(buffer_side * 0.066, -0.066, -0.18), hydraulic_mat, Vector3(90.0, 0.0, 0.0), 12)
					MP.add_cyl(barrel_root, 0.026, 0.026, 0.025, Vector3(buffer_side * 0.066, -0.066, -0.31), gunmetal_mat, Vector3(90.0, 0.0, 0.0), 12)

				MP.add_cyl(barrel_root, 0.048, 0.054, 0.36, Vector3(0.0, 0.0, -0.59), heatshield_mat, Vector3(90.0, 0.0, 0.0), 28)
				MP.add_cyl(barrel_root, 0.055, 0.055, 0.014, Vector3(0.0, 0.0, -0.415), gunmetal_mat, Vector3(90.0, 0.0, 0.0), 28)
				MP.add_cyl(barrel_root, 0.049, 0.049, 0.014, Vector3(0.0, 0.0, -0.765), gunmetal_mat, Vector3(90.0, 0.0, 0.0), 28)

				MP.add_cyl(barrel_root, 0.027, 0.042, 1.05, Vector3(0.0, 0.0, -1.02), barrel_heat_mat, Vector3(90.0, 0.0, 0.0), 28)
				MP.add_cyl(barrel_root, 0.045, 0.027, 0.13, Vector3(0.0, 0.0, -1.52), dark_receiver, Vector3(90.0, 0.0, 0.0), 28)
				MP.add_cyl(barrel_root, 0.025, 0.025, 0.018, Vector3(0.0, 0.0, -1.59), bore_mat, Vector3(90.0, 0.0, 0.0), 24)
			parts["dual_barrel_left"] = barrel_left
			parts["dual_barrel_right"] = barrel_right

			# Keep the existing two AA spider-web reticles and their mounting hardware unchanged.
			var sight_bar := MeshInstance3D.new()
			var sight_bar_mesh := BoxMesh.new()
			sight_bar_mesh.size = Vector3(1.06, 0.028, 0.032)
			sight_bar.mesh = sight_bar_mesh
			sight_bar.position = Vector3(0.0, -0.05, -0.34)
			sight_bar.material_override = receiver_mat
			sight_bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			parent.add_child(sight_bar)

			var sight_texture: Texture2D = null
			var sight_path := "res://assets/textures/weapons/aa_ring_sight.png"
			if ResourceLoader.exists(sight_path):
				sight_texture = load(sight_path) as Texture2D
			else:
				var sight_image := Image.create(128, 128, false, Image.FORMAT_RGBA8)
				sight_image.fill(Color(0.0, 0.0, 0.0, 0.0))
				var sight_center := Vector2(63.5, 63.5)
				for py in range(128):
					for px in range(128):
						var pixel_pos := Vector2(float(px), float(py))
						var delta := pixel_pos - sight_center
						var radius := delta.length()
						var angle := atan2(delta.y, delta.x)
						var outer_ring := absf(radius - 56.0) <= 1.15
						var inner_ring := absf(radius - 28.0) <= 0.85
						var web_ring_a := absf(radius - 42.0) <= 0.75
						var web_ring_b := absf(radius - 14.0) <= 0.70
						var spoke := radius >= 13.0 and radius <= 56.0 and absf(sin(angle * 8.0)) <= 0.026
						if outer_ring or inner_ring or web_ring_a or web_ring_b or spoke:
							sight_image.set_pixel(px, py, Color(0.035, 0.045, 0.040, 0.96))
				sight_texture = ImageTexture.create_from_image(sight_image)

			var sight_material := StandardMaterial3D.new()
			sight_material.albedo_texture = sight_texture
			sight_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			sight_material.cull_mode = BaseMaterial3D.CULL_DISABLED
			sight_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			sight_material.albedo_color = Color(0.95, 0.98, 0.95, 0.88)
			for side in [-1.0, 1.0]:
				var sight_x: float = float(side) * 0.50
				var stem := MeshInstance3D.new()
				var stem_mesh := CylinderMesh.new()
				stem_mesh.top_radius = 0.012
				stem_mesh.bottom_radius = 0.012
				stem_mesh.height = 0.16
				stem_mesh.radial_segments = 12
				stem.mesh = stem_mesh
				stem.position = Vector3(sight_x, 0.045, -0.34)
				stem.material_override = dark_receiver
				stem.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
				parent.add_child(stem)
				# Triangular perforated-style steel brace tying each ring to the sight bar.
				MP.add_prism(parent, 0.018, 0.125, 0.016, 0.115, 0.018, Vector3(sight_x - side * 0.045, 0.015, -0.34), gunmetal_mat, Vector3(0.0, 0.0, float(side) * 24.0))
				MP.add_cyl(parent, 0.009, 0.009, 0.014, Vector3(sight_x, -0.045, -0.34), brass_mat, Vector3(90.0, 0.0, 0.0), 8)

				var sight_quad := MeshInstance3D.new()
				var sight_mesh := QuadMesh.new()
				sight_mesh.size = Vector2(0.24, 0.24)
				sight_quad.mesh = sight_mesh
				sight_quad.position = Vector3(sight_x, 0.14, -0.34)
				sight_quad.material_override = sight_material
				sight_quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				parent.add_child(sight_quad)

			var aa_sight_point := Marker3D.new()
			aa_sight_point.name = "AASightPoint"
			aa_sight_point.position = Vector3(-0.50, 0.14, -0.34)
			parent.add_child(aa_sight_point)
			parts["aa_sight_point"] = aa_sight_point

			parts["muzzle_pos"] = Vector3(0.0, 0.03, -1.60)
			parts["muzzle_left_pos"] = Vector3(-0.145, 0.03, -1.60)
			parts["muzzle_right_pos"] = Vector3(0.145, 0.03, -1.60)

		"flakvierling_38":
			# Lightweight fallback: four independent 20mm barrels, armored cradle and AA sight.
			parts["viewmodel_offset"] = Vector3(0.0, -0.43, -0.84)
			var flak_pivot := Node3D.new()
			flak_pivot.name = "Elevation_Pivot"
			parent.add_child(flak_pivot)
			MP.add_prism(flak_pivot, 0.42, 0.26, 0.36, 0.23, 0.30, Vector3(0.0, -0.08, 0.10), olive)
			MP.add_prism(flak_pivot, 0.62, 0.12, 0.54, 0.10, 0.14, Vector3(0.0, -0.25, 0.12), dark_steel)
			for barrel_index in range(4):
				var barrel_name: String = ["Barrel_TL", "Barrel_BR", "Barrel_TR", "Barrel_BL"][barrel_index]
				var muzzle_name: String = ["Muzzle_TL", "Muzzle_BR", "Muzzle_TR", "Muzzle_BL"][barrel_index]
				var side_x := -0.12 if barrel_index in [0, 3] else 0.12
				var row_y := 0.11 if barrel_index in [0, 2] else -0.11
				var barrel_root := Node3D.new()
				barrel_root.name = barrel_name
				barrel_root.position = Vector3(side_x, row_y, -0.12)
				flak_pivot.add_child(barrel_root)
				MP.add_prism(barrel_root, 0.105, 0.19, 0.095, 0.17, 0.18, Vector3(0.0, 0.0, 0.12), gunmetal)
				MP.add_cyl(barrel_root, 0.035, 0.035, 1.20, Vector3(0.0, 0.0, -0.62), steel_light, Vector3(90.0, 0.0, 0.0), 16)
				MP.add_cyl(barrel_root, 0.045, 0.045, 0.045, Vector3(0.0, 0.0, -1.20), dark_steel, Vector3(90.0, 0.0, 0.0), 16)
				MP.add_cyl(barrel_root, 0.024, 0.024, 0.012, Vector3(0.0, 0.0, -1.225), bore_black, Vector3(90.0, 0.0, 0.0), 16)
				var muzzle_marker := Marker3D.new()
				muzzle_marker.name = muzzle_name
				muzzle_marker.position = Vector3(side_x, row_y, -1.36)
				flak_pivot.add_child(muzzle_marker)
			var aa_sight := Marker3D.new()
			aa_sight.name = "AASightPoint"
			aa_sight.position = Vector3(0.0, 0.32, 0.30)
			flak_pivot.add_child(aa_sight)
			MP.add_prism(flak_pivot, 0.72, 0.34, 0.08, 0.30, 0.07, Vector3(0.0, 0.23, 0.02), olive)
			parts["aa_sight_point"] = aa_sight
			parts["muzzle_pos"] = Vector3(0.0, 0.0, -1.36)

		"shotgun":
			parts["viewmodel_offset"] = Vector3(0.38, -0.32, -0.64)
			MP.add_prism(parent, 0.104, 0.42, 0.090, 0.39, 0.122, Vector3(0.0, 0.004, -0.10), gunmetal)
			MP.add_prism(parent, 0.032, 0.24, 0.030, 0.22, 0.014, Vector3(0.0, 0.070, -0.10), dark_steel)
			MP.add_prism(parent, 0.044, 0.028, 0.040, 0.024, 0.026, Vector3(0.0, 0.088, 0.02), dark_steel)
			MP.add_prism(parent, 0.014, 0.135, 0.014, 0.130, 0.042, Vector3(0.052, 0.018, -0.12), bore_black)
			MP.add_prism(parent, 0.026, 0.11, 0.026, 0.11, 0.010, Vector3(0.0, -0.086, 0.03), dark_steel)
			MP.add_prism(parent, 0.010, 0.016, 0.008, 0.014, 0.038, Vector3(0.0, -0.068, 0.045), steel_light, Vector3(-16.0, 0.0, 0.0))
			MP.add_prism(parent, 0.078, 0.42, 0.068, 0.40, 0.132, Vector3(0.0, -0.052, 0.28), wood, Vector3(-9.0, 0.0, 0.0))
			MP.add_prism(parent, 0.074, 0.036, 0.070, 0.032, 0.140, Vector3(0.0, -0.085, 0.495), rubber, Vector3(-9.0, 0.0, 0.0))
			MP.add_cyl(parent, 0.023, 0.026, 0.88, Vector3(0.0, 0.042, -0.72), dark_steel, Vector3(90.0, 0.0, 0.0), 16)
			MP.add_cyl(parent, 0.017, 0.017, 0.020, Vector3(0.0, 0.042, -1.162), bore_black, Vector3(90.0, 0.0, 0.0), 14)
			MP.add_prism(parent, 0.016, 0.80, 0.014, 0.78, 0.008, Vector3(0.0, 0.070, -0.70), dark_steel)
			for post_i in range(6):
				MP.add_prism(parent, 0.012, 0.020, 0.012, 0.018, 0.014, Vector3(0.0, 0.062, -0.38 - float(post_i) * 0.125), dark_steel)
			MP.add_cyl(parent, 0.021, 0.021, 0.74, Vector3(0.0, -0.008, -0.65), steel_light, Vector3(90.0, 0.0, 0.0), 14)
			MP.add_cyl(parent, 0.025, 0.025, 0.038, Vector3(0.0, -0.008, -1.03), dark_steel, Vector3(90.0, 0.0, 0.0), 12)
			MP.add_prism(parent, 0.056, 0.046, 0.052, 0.044, 0.092, Vector3(0.0, 0.018, -0.96), dark_steel)
			MP.add_prism(parent, 0.016, 0.036, 0.012, 0.028, 0.024, Vector3(0.0, 0.078, -1.11), dark_steel)
			MP.add_sphere(parent, 0.009, Vector3(0.0, 0.092, -1.115), fiber_red)

			var pump := Node3D.new()
			pump.name = "ShotgunPump"
			pump.position = Vector3(0.0, -0.012, -0.58)
			parent.add_child(pump)
			MP.add_cyl(pump, 0.040, 0.043, 0.30, Vector3.ZERO, wood, Vector3(90.0, 0.0, 0.0), 16)
			for r_i in range(6):
				MP.add_cyl(pump, 0.045, 0.045, 0.014, Vector3(0.0, 0.0, -0.115 + float(r_i) * 0.046), dark_steel, Vector3(90.0, 0.0, 0.0), 14)

			MP.add_prism(parent, 0.014, 0.21, 0.012, 0.20, 0.060, Vector3(-0.058, -0.005, -0.085), dark_steel)
			for sh_i in range(4):
				var sz := -0.01 - float(sh_i) * 0.048
				MP.add_cyl(parent, 0.013, 0.013, 0.075, Vector3(-0.070, -0.01, sz), red_warhead, Vector3.ZERO, 10)
				MP.add_cyl(parent, 0.014, 0.014, 0.022, Vector3(-0.070, 0.032, sz), brass, Vector3.ZERO, 10)
			parts["pump_slide"] = pump
			var shotgun_bolt := Node3D.new()
			shotgun_bolt.name = "ShotgunBoltCarrier"
			shotgun_bolt.position = Vector3(0.056, 0.018, -0.12)
			parent.add_child(shotgun_bolt)
			MP.add_prism(shotgun_bolt, 0.014, 0.115, 0.012, 0.108, 0.030, Vector3.ZERO, steel_light)
			parts["bolt_carrier"] = shotgun_bolt
			parts["muzzle_pos"] = Vector3(0.0, 0.042, -1.18)

		"pda":
			var pda_root := Node3D.new()
			pda_root.position = Vector3(-0.14, -0.02, -0.08)
			pda_root.rotation_degrees = Vector3(-16.0, 14.0, 0.0)
			parent.add_child(pda_root)
			MP.add_prism(pda_root, 0.43, 0.058, 0.40, 0.044, 0.31, Vector3.ZERO, dark_steel)
			for cx in [-0.19, 0.19]:
				for cy in [-0.13, 0.13]:
					MP.add_prism(pda_root, 0.068, 0.068, 0.062, 0.062, 0.068, Vector3(cx, cy, 0.0), olive)
				MP.add_prism(pda_root, 0.024, 0.050, 0.022, 0.046, 0.18, Vector3(cx * 1.12, 0.0, 0.0), polymer_dark)
			MP.add_prism(pda_root, 0.295, 0.012, 0.292, 0.012, 0.242, Vector3(-0.03, 0.0, 0.023), polymer_dark)
			var screen_m := MP.make_pda_screen()
			MP.add_prism(pda_root, 0.27, 0.01, 0.27, 0.01, 0.22, Vector3(-0.03, 0.0, 0.027), screen_m)
			var sweep := Node3D.new()
			sweep.position = Vector3(-0.03, 0.0, 0.034)
			pda_root.add_child(sweep)
			var line_m := MP.make_emissive(Color(0.45, 1.0, 0.60), 2.8)
			MP.add_prism(sweep, 0.008, 0.004, 0.008, 0.004, 0.095, Vector3(0.0, 0.045, 0.0), line_m)
			MP.add_sphere(pda_root, 0.008, Vector3(-0.14, 0.132, 0.030), optic_glass)
			MP.add_sphere(pda_root, 0.008, Vector3(-0.115, 0.132, 0.030), fiber_red)
			for bi in range(3):
				MP.add_prism(pda_root, 0.045, 0.018, 0.040, 0.014, 0.032, Vector3(0.145, 0.075 - float(bi) * 0.048, 0.028), steel_light)
			var launch_m := MP.make_emissive(Color(0.95, 0.18, 0.12), 2.2)
			MP.add_prism(pda_root, 0.050, 0.022, 0.044, 0.018, 0.046, Vector3(0.145, -0.075, 0.030), launch_m)
			MP.add_cyl(pda_root, 0.018, 0.018, 0.032, Vector3(0.14, 0.165, -0.01), brass, Vector3.ZERO, 10)
			MP.add_cyl(pda_root, 0.008, 0.013, 0.24, Vector3(0.14, 0.28, -0.01), steel_light, Vector3.ZERO, 8)
			MP.add_sphere(pda_root, 0.014, Vector3(0.14, 0.40, -0.01), rubber)
			parts["pda_sweep"] = sweep
			parts["muzzle_pos"] = Vector3(0.0, 0.0, -0.6)

	return parts
