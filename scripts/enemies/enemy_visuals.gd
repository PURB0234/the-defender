extends RefCounted

# ==============================================================================
# ENEMIES — MESH, COLLIDER, VARIANT MARKER, HP BAR & WRECK / COOK-OFF VISUALS
# ==============================================================================

const VFX = preload("res://scripts/vfx.gd")
const AssetLoader = preload("res://scripts/asset_loader.gd")
const EnemyMeshes = preload("res://scripts/enemies/enemy_meshes.gd")
const EnemyConfig = preload("res://scripts/enemies/enemy_config.gd")

static var _variant_marker_small_mesh: SphereMesh
static var _variant_marker_large_mesh: SphereMesh
static var _variant_marker_materials: Dictionary = {}
static var _hp_bar_mesh_normal: BoxMesh
static var _hp_bar_mesh_boss: BoxMesh
static var _hp_bar_material: StandardMaterial3D
static var _charred_material: StandardMaterial3D

static func build_unit_visuals(
	unit: CharacterBody3D,
	enemy_type: int,
	variant_name: String,
	variant_color: Color
) -> Dictionary:
	var visual_root := Node3D.new()
	visual_root.name = "VisualRoot"
	visual_root.rotation = Vector3.ZERO
	unit.add_child(visual_root)

	var col := CollisionShape3D.new()
	col.name = "CollisionShape3D"
	unit.add_child(col)

	var turret_node: Node3D = null
	var exhaust_left: Node3D = null
	var exhaust_right: Node3D = null
	var leg_l: Node3D = null
	var leg_r: Node3D = null
	var arm_l: Node3D = null
	var arm_r: Node3D = null
	var landing_ramp: Node3D = null
	var landing_gun: Node3D = null
	var afterburners: Array[MeshInstance3D] = []
	var nav_lights: Array[MeshInstance3D] = []

	match enemy_type:
		EnemyConfig.TYPE_INFANTRY, EnemyConfig.TYPE_SCOUT:
			var box := BoxShape3D.new()
			box.size = Vector3(1.2, 2.2, 1.2)
			col.shape = box
			col.position = Vector3(0.0, 1.1, 0.0)
			var infantry_asset: String = "paratrooper" if enemy_type == EnemyConfig.TYPE_SCOUT else "infantry"
			if not AssetLoader.try_add_model(visual_root, "enemies", infantry_asset, 2.2):
				var parts: Dictionary = EnemyMeshes.build_infantry(visual_root, enemy_type == EnemyConfig.TYPE_SCOUT)
				leg_l = parts.get("leg_l") as Node3D
				leg_r = parts.get("leg_r") as Node3D
				arm_l = parts.get("arm_l") as Node3D
				arm_r = parts.get("arm_r") as Node3D
			if enemy_type == EnemyConfig.TYPE_SCOUT:
				visual_root.scale = Vector3.ONE * 0.90
		EnemyConfig.TYPE_SHERMAN:
			var box := BoxShape3D.new()
			box.size = Vector3(4.4, 4.3, 6.6)
			col.shape = box
			col.position = Vector3(0.0, 2.05, 0.0)
			if not AssetLoader.try_add_model(visual_root, "vehicles", "Tank_M4_Sherman", 1.0):
				push_warning("[Sherman] Tank_M4_Sherman.glb failed to load; using procedural tank fallback.")
				var parts: Dictionary = EnemyMeshes.build_tank(visual_root, false)
				turret_node = parts.get("turret") as Node3D
			else:
				for turret_name in ["Turret_Pivot", "TurretPivot", "Turret", "turret", "MainTurret"]:
					turret_node = visual_root.find_child(turret_name, true, false) as Node3D
					if is_instance_valid(turret_node):
						break
				exhaust_left = visual_root.find_child("Engine_Exhaust_L", true, false) as Node3D
				exhaust_right = visual_root.find_child("Engine_Exhaust_R", true, false) as Node3D
		EnemyConfig.TYPE_LANDING_CRAFT:
			var box := BoxShape3D.new()
			box.size = Vector3(9.8, 4.8, 18.5)
			col.shape = box
			col.position = Vector3(0.0, 1.75, 0.0)
			var parts: Dictionary = EnemyMeshes.build_landing_craft(visual_root)
			landing_ramp = parts.get("ramp") as Node3D
			landing_gun = parts.get("gun") as Node3D
		EnemyConfig.TYPE_BOSS_JET:
			var box := BoxShape3D.new()
			box.size = Vector3(11.5, 3.6, 11.5)
			col.shape = box
			col.position = Vector3(0.0, 0.2, 0.0)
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

	var variant_marker: MeshInstance3D = _add_variant_marker(visual_root, enemy_type, variant_name, variant_color)
	var hp_bar_fill: MeshInstance3D = _build_hp_bar(unit, enemy_type)

	var hit_overlay := StandardMaterial3D.new()
	hit_overlay.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	hit_overlay.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	hit_overlay.albedo_color = Color(1.0, 1.0, 1.0, 0.0)
	apply_overlay_recursive(visual_root, hit_overlay)

	return {
		"visual_root": visual_root,
		"turret_node": turret_node,
		"exhaust_left": exhaust_left,
		"exhaust_right": exhaust_right,
		"leg_l": leg_l,
		"leg_r": leg_r,
		"arm_l": arm_l,
		"arm_r": arm_r,
		"landing_ramp": landing_ramp,
		"landing_gun": landing_gun,
		"afterburners": afterburners,
		"nav_lights": nav_lights,
		"variant_marker": variant_marker,
		"hp_bar_fill": hp_bar_fill,
		"hit_overlay_material": hit_overlay,
	}

static func _add_variant_marker(visual_root: Node3D, enemy_type: int, variant_name: String, variant_color: Color) -> MeshInstance3D:
	if enemy_type in [EnemyConfig.TYPE_INFANTRY, EnemyConfig.TYPE_SCOUT, EnemyConfig.TYPE_BOSS_JET]:
		return null
	var marker := MeshInstance3D.new()
	if _variant_marker_small_mesh == null:
		_variant_marker_small_mesh = SphereMesh.new()
		_variant_marker_small_mesh.radius = 0.16
		_variant_marker_small_mesh.height = 0.32
	if _variant_marker_large_mesh == null:
		_variant_marker_large_mesh = SphereMesh.new()
		_variant_marker_large_mesh.radius = 0.22
		_variant_marker_large_mesh.height = 0.44
	if not _variant_marker_materials.has(variant_name):
		var marker_material := StandardMaterial3D.new()
		marker_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		marker_material.albedo_color = variant_color
		marker_material.emission_enabled = true
		marker_material.emission = variant_color
		marker_material.emission_energy_multiplier = 0.75
		_variant_marker_materials[variant_name] = marker_material
	marker.mesh = _variant_marker_large_mesh if enemy_type == EnemyConfig.TYPE_LANDING_CRAFT else _variant_marker_small_mesh
	marker.material_override = _variant_marker_materials[variant_name] as StandardMaterial3D
	marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	match enemy_type:
		EnemyConfig.TYPE_SHERMAN:
			marker.position = Vector3(0.0, 3.1, 0.0)
		EnemyConfig.TYPE_LANDING_CRAFT:
			marker.position = Vector3(0.0, 2.25, 0.0)
	visual_root.add_child(marker)
	return marker

static func _build_hp_bar(unit: CharacterBody3D, enemy_type: int) -> MeshInstance3D:
	var bar_y: float = 2.75
	if enemy_type == EnemyConfig.TYPE_BOSS_JET:
		bar_y = 3.6
	elif enemy_type == EnemyConfig.TYPE_SHERMAN:
		bar_y = 4.6
	elif enemy_type == EnemyConfig.TYPE_LANDING_CRAFT:
		bar_y = 5.0

	var fill := MeshInstance3D.new()
	if EnemyConfig.is_boss(enemy_type):
		if _hp_bar_mesh_boss == null:
			_hp_bar_mesh_boss = BoxMesh.new()
			_hp_bar_mesh_boss.size = Vector3(3.4, 0.28, 0.08)
		fill.mesh = _hp_bar_mesh_boss
	else:
		if _hp_bar_mesh_normal == null:
			_hp_bar_mesh_normal = BoxMesh.new()
			_hp_bar_mesh_normal.size = Vector3(2.2, 0.22, 0.08)
		fill.mesh = _hp_bar_mesh_normal
	if _hp_bar_material == null:
		_hp_bar_material = StandardMaterial3D.new()
		_hp_bar_material.albedo_color = Color(0.95, 0.22, 0.18)
		_hp_bar_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fill.material_override = _hp_bar_material
	fill.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fill.position = Vector3(0.0, bar_y, 0.0)
	fill.visible = false
	unit.add_child(fill)
	return fill

static func apply_overlay_recursive(node: Node, overlay: Material) -> void:
	if not is_instance_valid(node):
		return
	if node is MeshInstance3D:
		(node as MeshInstance3D).material_overlay = overlay
	for child in node.get_children():
		apply_overlay_recursive(child, overlay)

static func launch_sherman_turret_cookoff(turret: Node3D, parent_world: Node) -> bool:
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

static func play_vehicle_wreck_dissolve(unit: Node, visual_root: Node3D) -> void:
	if not is_instance_valid(unit) or not is_instance_valid(visual_root):
		if is_instance_valid(unit):
			unit.queue_free()
		return
	if _charred_material == null:
		_charred_material = StandardMaterial3D.new()
		_charred_material.albedo_color = Color(0.075, 0.07, 0.06)
		_charred_material.roughness = 0.98
		_charred_material.metallic = 0.15
	apply_overlay_recursive(visual_root, _charred_material)
	var wreck_tween: Tween = unit.create_tween()
	wreck_tween.tween_interval(3.0)
	wreck_tween.set_parallel(true)
	wreck_tween.tween_property(visual_root, "position:y", -1.8, 1.2)
	wreck_tween.tween_property(visual_root, "scale", Vector3.ONE * 0.72, 1.2)
	for mesh_node in visual_root.find_children("*", "MeshInstance3D", true, false):
		var wreck_mesh: MeshInstance3D = mesh_node as MeshInstance3D
		wreck_tween.parallel().tween_property(wreck_mesh, "transparency", 1.0, 1.2)
	wreck_tween.chain().tween_callback(unit.queue_free)
