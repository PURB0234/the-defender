extends RefCounted

# ==============================================================================
# ENEMIES / BOSS JET — STRIKE JET OVERLORD MODEL, AFTERBURNERS & NAV LIGHTS
# ==============================================================================

const AssetLoader = preload("res://scripts/asset_loader.gd")
const EnemyMeshes = preload("res://scripts/enemies/shared/enemy_meshes.gd")

static func build(visual_root: Node3D, col: CollisionShape3D) -> Dictionary:
	var box := BoxShape3D.new()
	box.size = Vector3(11.5, 3.6, 11.5)
	col.shape = box
	col.position = Vector3(0.0, 0.2, 0.0)

	var afterburners: Array[MeshInstance3D] = []
	var nav_lights: Array[MeshInstance3D] = []

	if not AssetLoader.try_add_model(visual_root, "enemies", "boss_jet", 4.0):
		var parts: Dictionary = EnemyMeshes.build_boss_jet(visual_root)
		var raw_ab: Variant = parts.get("afterburners", [])
		if raw_ab is Array:
			for ab in raw_ab:
				if ab is MeshInstance3D:
					afterburners.append(ab as MeshInstance3D)
		var raw_nl: Variant = parts.get("nav_lights", [])
		if raw_nl is Array:
			for n in raw_nl:
				if n is MeshInstance3D:
					nav_lights.append(n as MeshInstance3D)

	return {
		"afterburners": afterburners,
		"nav_lights": nav_lights,
	}
