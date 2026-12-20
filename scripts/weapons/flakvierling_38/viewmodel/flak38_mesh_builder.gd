@tool
extends RefCounted

# Procedural fallback model khusus Flakvierling 38.
const MP = preload("res://scripts/mesh_primitives.gd")

static func build(parent: Node3D, parts: Dictionary) -> void:
	var gunmetal := MP.make_receiver_metal(Color.WHITE)
	var steel_light := MP.make_gunmetal(Color(1.38, 1.40, 1.42), 0.78, 0.34)
	var dark_steel := MP.make_gunmetal(Color(0.54, 0.56, 0.58), 0.68, 0.50)
	var bore_black := MP.make_solid(Color(0.025, 0.028, 0.030), 0.94, 0.05)
	var olive := MP.make_olive_armor(Color(1.05, 1.05, 1.0), 0.28, 0.65)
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
