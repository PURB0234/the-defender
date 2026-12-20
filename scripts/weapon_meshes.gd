@tool
extends RefCounted
class_name WeaponMeshes

# Dispatcher model fallback. Implementasi visual tiap senjata berada di modulnya.
const DualAAMeshBuilder = preload("res://scripts/weapons/dual_aa/dual_aa_mesh_builder.gd")
const Flak38MeshBuilder = preload("res://scripts/weapons/flakvierling_38/viewmodel/flak38_mesh_builder.gd")

static func build_weapon(parent: Node3D, weapon_id: String) -> Dictionary:
	var parts := {
		"muzzle_pos": Vector3(0.0, 0.04, -1.15),
		"viewmodel_offset": Vector3(0.0, -0.43, -0.84),
		"dual_barrel_left": null,
		"dual_barrel_right": null,
		"aa_sight_point": null
	}
	match weapon_id:
		"dual_autocannon":
			DualAAMeshBuilder.build(parent, parts)
		"flakvierling_38":
			Flak38MeshBuilder.build(parent, parts)
	return parts
