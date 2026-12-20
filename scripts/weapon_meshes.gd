@tool
extends RefCounted
class_name WeaponMeshes

# Pembangun model 3D prosedural fallback khusus Dual AA-Cannon & Flakvierling 38.

const MP = preload("res://scripts/mesh_primitives.gd")

static func build_weapon(parent: Node3D, weapon_id: String) -> Dictionary:
	var parts := {
		"muzzle_pos": Vector3(0.0, 0.04, -1.15),
		"viewmodel_offset": Vector3(0.0, -0.43, -0.84),
		"dual_barrel_left": null,
		"dual_barrel_right": null,
		"aa_sight_point": null
	}

	var gunmetal := MP.make_receiver_metal(Color.WHITE)
	var steel_light := MP.make_gunmetal(Color(1.38, 1.40, 1.42), 0.78, 0.34)
	var dark_steel := MP.make_gunmetal(Color(0.54, 0.56, 0.58), 0.68, 0.50)
	var bore_black := MP.make_solid(Color(0.025, 0.028, 0.030), 0.94, 0.05)
	var olive := MP.make_olive_armor(Color(1.05, 1.05, 1.0), 0.28, 0.65)
	var brass := MP.make_solid(Color(0.78, 0.60, 0.22), 0.26, 0.86)
	var heatshield := MP.make_heatshield()
	var copper := MP.make_solid(Color(0.74, 0.38, 0.18), 0.30, 0.78)
	var wood := MP.make_wood(Color(1.05, 1.0, 0.95))

	match weapon_id:
		"dual_autocannon":
			parts["viewmodel_offset"] = Vector3(0.0, -0.41, -0.75)
			var receiver_mat := MP.make_receiver_metal(Color(0.78, 0.82, 0.79))
			var dark_receiver := MP.make_receiver_metal(Color(0.34, 0.38, 0.37))
			var olive_armor := MP.make_olive_armor(Color(0.88, 0.91, 0.84), 0.48, 0.72)
			var gunmetal_mat := MP.make_gunmetal(Color(0.66, 0.70, 0.70), 0.82, 0.38)
			var hydraulic_mat := MP.make_cannon_hydraulic()
			var heatshield_mat := MP.make_heatshield()
			var barrel_heat_mat := MP.make_gunmetal(Color(0.50, 0.48, 0.46), 0.84, 0.34)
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


	return parts
