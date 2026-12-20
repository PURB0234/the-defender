extends RefCounted

# ==============================================================================
# ENEMIES / SHARED — VARIANT MARKER, HP BAR, HIT OVERLAY & WRECK DISSOLVE
# ==============================================================================

const EnemyConfig = preload("res://scripts/enemies/shared/enemy_config.gd")

static var _variant_marker_small_mesh: SphereMesh
static var _variant_marker_large_mesh: SphereMesh
static var _variant_marker_materials: Dictionary = {}
static var _hp_bar_mesh_normal: BoxMesh
static var _hp_bar_mesh_boss: BoxMesh
static var _hp_bar_material: StandardMaterial3D
static var _charred_material: StandardMaterial3D

static func add_variant_marker(visual_root: Node3D, enemy_type: int, variant_name: String, variant_color: Color) -> MeshInstance3D:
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

static func build_hp_bar(unit: CharacterBody3D, enemy_type: int) -> MeshInstance3D:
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

static func create_and_apply_hit_overlay(visual_root: Node3D) -> StandardMaterial3D:
	var hit_overlay := StandardMaterial3D.new()
	hit_overlay.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	hit_overlay.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	hit_overlay.albedo_color = Color(1.0, 1.0, 1.0, 0.0)
	apply_overlay_recursive(visual_root, hit_overlay)
	return hit_overlay

static func apply_overlay_recursive(node: Node, overlay: Material) -> void:
	if not is_instance_valid(node):
		return
	if node is MeshInstance3D:
		(node as MeshInstance3D).material_overlay = overlay
	for child in node.get_children():
		apply_overlay_recursive(child, overlay)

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
