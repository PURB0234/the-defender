extends RefCounted

# ==============================================================================
# ENEMIES / TANK — M4 SHERMAN MODEL, TURRET/EXHAUST BINDING & TURRET COOK-OFF
# ==============================================================================

const VFX = preload("res://scripts/vfx.gd")
const AssetLoader = preload("res://scripts/asset_loader.gd")
const EnemyMeshes = preload("res://scripts/enemies/shared/enemy_meshes.gd")

static func build(visual_root: Node3D, col: CollisionShape3D) -> Dictionary:
	var box := BoxShape3D.new()
	box.size = Vector3(4.4, 4.3, 6.6)
	col.shape = box
	col.position = Vector3(0.0, 2.05, 0.0)

	var turret_node: Node3D = null
	var exhaust_left: Node3D = null
	var exhaust_right: Node3D = null
	var wheels: Array[Node3D] = []

	if not AssetLoader.try_add_model(visual_root, "vehicles", "Tank_M4_Sherman", 1.0):
		push_warning("[Sherman] Tank_M4_Sherman.glb failed to load; using procedural tank fallback.")
		var parts: Dictionary = EnemyMeshes.build_tank(visual_root, false)
		turret_node = parts.get("turret") as Node3D
		var raw_wheels: Variant = parts.get("wheels", [])
		if raw_wheels is Array:
			for w in raw_wheels:
				if w is Node3D:
					wheels.append(w as Node3D)
	else:
		for turret_name in ["Turret_Pivot", "TurretPivot", "Turret", "turret", "MainTurret"]:
			turret_node = visual_root.find_child(turret_name, true, false) as Node3D
			if is_instance_valid(turret_node):
				break
		exhaust_left = visual_root.find_child("Engine_Exhaust_L", true, false) as Node3D
		exhaust_right = visual_root.find_child("Engine_Exhaust_R", true, false) as Node3D

	return {
		"turret_node": turret_node,
		"exhaust_left": exhaust_left,
		"exhaust_right": exhaust_right,
		"wheels": wheels,
	}

static func launch_turret_cookoff(turret: Node3D, parent_world: Node) -> bool:
	if not is_instance_valid(turret) or not is_instance_valid(parent_world):
		return false
	var start_xf: Transform3D = turret.global_transform
	if turret.get_parent() != null:
		turret.get_parent().remove_child(turret)
	parent_world.add_child(turret)
	turret.global_transform = start_xf

	var drift := Vector3(randf_range(-4.5, 4.5), 0.0, randf_range(-4.5, 4.5))
	var spin := Vector3(randf_range(-4.2, 4.2), randf_range(-5.0, 5.0), randf_range(-4.2, 4.2))
	var turret_tween: Tween = turret.create_tween()
	turret_tween.set_parallel(true)
	turret_tween.tween_property(turret, "global_position:y", start_xf.origin.y + 8.8, 0.52).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	turret_tween.tween_property(turret, "global_position:x", start_xf.origin.x + drift.x, 1.35)
	turret_tween.tween_property(turret, "global_position:z", start_xf.origin.z + drift.z, 1.35)
	turret_tween.tween_property(turret, "rotation", turret.rotation + spin, 1.35)
	turret_tween.chain().tween_property(turret, "global_position:y", maxf(0.25, start_xf.origin.y - 1.2), 0.72).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	turret_tween.chain().tween_callback(func() -> void:
		if is_instance_valid(parent_world):
			VFX.spawn_explosion(parent_world, turret.global_position, 5.8)
		if is_instance_valid(turret):
			turret.queue_free()
	)
	return true
