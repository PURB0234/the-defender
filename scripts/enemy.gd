extends RefCounted

# ==============================================================================
# ENEMIES — MESH, COLLIDER, HP BAR & SHERMAN COOK-OFF VISUAL BUILDER
# ==============================================================================

const AssetLoader = preload("res://scripts/asset_loader.gd")
const EnemyMeshes = preload("res://scripts/enemy_meshes.gd")
const VFX = preload("res://scripts/vfx.gd")

static func build_mesh_and_collider(unit: CharacterBody3D) -> void:
	var visual_root := Node3D.new()
	visual_root.name = "VisualRoot"
	unit.add_child(visual_root)
	unit.set("_visual_root", visual_root)

	var col := CollisionShape3D.new()
	col.name = "CollisionShape3D"
	var etype: int = int(unit.get("enemy_type"))

	match etype:
		0, 4:
			var box := BoxShape3D.new()
			box.size = Vector3(1.1, 2.0, 1.1)
			col.shape = box
			col.position.y = 1.0
			var infantry_asset := "paratrooper" if etype == 4 else "infantry"
			var parts: Dictionary = {}
			if not AssetLoader.try_add_model(visual_root, "enemies", infantry_asset, 1.0):
				parts = EnemyMeshes.build_infantry(visual_root, etype == 4)
			unit.set("_leg_l", parts.get("leg_l"))
			unit.set("_leg_r", parts.get("leg_r"))
			unit.set("_arm_l", parts.get("arm_l"))
			unit.set("_arm_r", parts.get("arm_r"))
		1:
			var box := BoxShape3D.new()
			box.size = Vector3(3.8, 2.6, 5.8)
			col.shape = box
			col.position.y = 1.3
			var parts: Dictionary = {}
			if not AssetLoader.try_add_model(visual_root, "vehicles", "Tank_M4_Sherman", 1.0):
				parts = EnemyMeshes.build_tank(visual_root, false)
			unit.set("_turret_node", parts.get("turret"))
			var wheels_arr: Array[Node3D] = []
			var raw_wheels: Variant = parts.get("wheels", [])
			if raw_wheels is Array:
				for w in raw_wheels:
					if w is Node3D:
						wheels_arr.append(w as Node3D)
			unit.set("_wheels", wheels_arr)
			unit.set("_exhaust_left", visual_root.find_child("Engine_Exhaust_L", true, false))
			unit.set("_exhaust_right", visual_root.find_child("Engine_Exhaust_R", true, false))
		7:
			var box := BoxShape3D.new()
			box.size = Vector3(4.6, 2.5, 10.2)
			col.shape = box
			col.position.y = 1.25
			var parts: Dictionary = EnemyMeshes.build_landing_craft(visual_root)
			unit.set("_landing_ramp", parts.get("ramp"))
			unit.set("_landing_gun", parts.get("gun"))
		6:
			var box := BoxShape3D.new()
			box.size = Vector3(7.5, 2.8, 9.5)
			col.shape = box
			var parts: Dictionary = {}
			if not AssetLoader.try_add_model(visual_root, "enemies", "boss_jet", 1.0):
				parts = EnemyMeshes.build_boss_jet(visual_root)
			var ab_arr: Array[MeshInstance3D] = []
			var raw_ab: Variant = parts.get("afterburners", [])
			if raw_ab is Array:
				for ab in raw_ab:
					if ab is MeshInstance3D:
						ab_arr.append(ab as MeshInstance3D)
			var nl_arr: Array[MeshInstance3D] = []
			var raw_nl: Variant = parts.get("nav_lights", [])
			if raw_nl is Array:
				for nl in raw_nl:
					if nl is MeshInstance3D:
						nl_arr.append(nl as MeshInstance3D)
			unit.set("_afterburners", ab_arr)
			unit.set("_nav_lights", nl_arr)
		_:
			var box := BoxShape3D.new()
			box.size = Vector3(1.2, 2.0, 1.2)
			col.shape = box
			col.position.y = 1.0
			EnemyMeshes.build_infantry(visual_root, false)

	unit.add_child(col)
	_calibrate_ground_visual_feet(unit, visual_root, etype)

static func _calibrate_ground_visual_feet(unit: CharacterBody3D, visual_root: Node3D, etype: int) -> void:
	if not is_instance_valid(visual_root):
		return
	if etype == 6 or etype == 7:
		return
	var has_bounds := false
	var combined := AABB()
	for node in visual_root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if not is_instance_valid(mi) or mi.mesh == null:
			continue
		var rel: Transform3D = _get_transform_relative_to_root(visual_root, mi)
		var b: AABB = mi.get_aabb() * rel
		combined = b if not has_bounds else combined.merge(b)
		has_bounds = true
	if not has_bounds:
		return
	var min_y: float = combined.position.y
	if absf(min_y) > 0.001:
		visual_root.position.y -= min_y
		unit.set("_cached_ground_height", float(unit.get("_cached_ground_height")) + min_y)

static func _get_transform_relative_to_root(root: Node3D, node: Node3D) -> Transform3D:
	var rel := Transform3D.IDENTITY
	var cur: Node = node
	while cur != null and cur != root:
		if cur is Node3D:
			rel = (cur as Node3D).transform * rel
		cur = cur.get_parent()
	return rel

static func build_hp_bar(unit: CharacterBody3D) -> void:
	var etype: int = int(unit.get("enemy_type"))
	var is_boss_unit: bool = etype == 6
	var bar_y := 2.75
	if etype == 1:
		bar_y = 3.8
	elif etype == 7:
		bar_y = 5.4
	elif is_boss_unit:
		bar_y = 5.2

	var fill := MeshInstance3D.new()
	var fill_mesh := BoxMesh.new()
	fill_mesh.size = Vector3(2.8 if is_boss_unit else 1.5, 0.22 if is_boss_unit else 0.14, 0.08)
	fill.mesh = fill_mesh
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.95, 0.22, 0.18)
	fill.material_override = mat
	fill.position = Vector3(0.0, bar_y, 0.0)
	fill.visible = false
	unit.add_child(fill)
	unit.set("_hp_bar_fill", fill)

static func launch_sherman_turret_cookoff(unit: CharacterBody3D) -> void:
	if bool(unit.get("_turret_tossed")):
		return
	unit.set("_turret_tossed", true)
	var turret_val: Variant = unit.get("_turret_node")
	if not (turret_val is Node3D) or not is_instance_valid(turret_val):
		return
	var turret := turret_val as Node3D
	var parent_world := unit.get_parent()
	if not is_instance_valid(parent_world):
		return
	var start_xf := turret.global_transform
	if turret.get_parent() != null:
		turret.get_parent().remove_child(turret)
	parent_world.add_child(turret)
	turret.global_transform = start_xf

	var drift := Vector3(randf_range(-4.5, 4.5), 0.0, randf_range(-4.5, 4.5))
	var spin := Vector3(randf_range(-4.2, 4.2), randf_range(-5.0, 5.0), randf_range(-4.2, 4.2))
	var turret_tween := turret.create_tween()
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
