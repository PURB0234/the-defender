extends RefCounted

# ==============================================================================
# ENEMIES / INFANTRY — MODEL, COLLIDER & LIMB BINDING (INFANTRY & RECON SCOUT)
# ==============================================================================

const AssetLoader = preload("res://scripts/asset_loader.gd")
const EnemyMeshes = preload("res://scripts/enemies/shared/enemy_meshes.gd")

static func build(visual_root: Node3D, col: CollisionShape3D, is_scout: bool) -> Dictionary:
	var box := BoxShape3D.new()
	box.size = Vector3(1.2, 2.2, 1.2)
	col.shape = box
	col.position = Vector3(0.0, 1.1, 0.0)

	var leg_l: Node3D = null
	var leg_r: Node3D = null
	var arm_l: Node3D = null
	var arm_r: Node3D = null

	var infantry_asset: String = "paratrooper" if is_scout else "infantry"
	if not AssetLoader.try_add_model(visual_root, "enemies", infantry_asset, 2.2):
		var parts: Dictionary = EnemyMeshes.build_infantry(visual_root, is_scout)
		leg_l = parts.get("leg_l") as Node3D
		leg_r = parts.get("leg_r") as Node3D
		arm_l = parts.get("arm_l") as Node3D
		arm_r = parts.get("arm_r") as Node3D
	if is_scout:
		visual_root.scale = Vector3.ONE * 0.90

	return {
		"leg_l": leg_l,
		"leg_r": leg_r,
		"arm_l": arm_l,
		"arm_r": arm_r,
	}
