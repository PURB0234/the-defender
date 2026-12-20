extends RefCounted

# ==============================================================================
# ENEMIES — MESH, COLLIDER, HP BAR & SHERMAN COOK-OFF VISUAL BUILDER
# ==============================================================================

const AssetLoader = preload("res://scripts/asset_loader.gd")
const EnemyMeshes = preload("res://scripts/enemy_meshes.gd")
const VFX = preload("res://scripts/vfx.gd")

static func build_mesh_and_collider(unit: CharacterBody3D) -> void:
	_visual_root = Node3D.new()
	_visual_root.name = "VisualRoot"
	_visual_root.rotation = Vector3.ZERO
	unit.add_child(_visual_root)

	var col := CollisionShape3D.new()
	unit.add_child(col)

	match enemy_type:
		0, 4:
			var box := BoxShape3D.new()
			box.size = Vector3(1.2, 2.2, 1.2)
			col.shape = box
			col.position = Vector3(0.0, 1.1, 0.0)
			var infantry_asset := "paratrooper" if unit.enemy_type == 4 else "infantry"
			if not AssetLoader.try_add_model(_visual_root, "enemies", infantry_asset, 2.2):
				var parts := EnemyMeshes.build_infantry(_visual_root, unit.enemy_type == 4)
				_leg_l = parts.get("leg_l") as Node3D
				_leg_r = parts.get("leg_r") as Node3D
				_arm_l = parts.get("arm_l") as Node3D
				_arm_r = parts.get("arm_r") as Node3D
			if unit.enemy_type == 4:
				_visual_root.scale = Vector3.ONE * 0.90
		1:
			var box := BoxShape3D.new()
			box.size = Vector3(4.4, 4.3, 6.6)
			col.shape = box
			col.position = Vector3(0.0, 2.05, 0.0)
			if not AssetLoader.try_add_model(_visual_root, "vehicles", "Tank_M4_Sherman", 1.0):
				push_warning("[Sherman] Tank_M4_Sherman.glb failed to load; using procedural tank fallback.")
				var parts := EnemyMeshes.build_tank(_visual_root, false)
				_turret_node = parts.get("turret") as Node3D
			else:
				for turret_name in ["Turret_Pivot", "TurretPivot", "Turret", "turret", "MainTurret"]:
					_turret_node = _visual_root.find_child(turret_name, true, false) as Node3D
					if is_instance_valid(_turret_node):
						break
				_exhaust_left = _visual_root.find_child("Engine_Exhaust_L", true, false) as Node3D
				_exhaust_right = _visual_root.find_child("Engine_Exhaust_R", true, false) as Node3D
		7:
			var box := BoxShape3D.new()
			box.size = Vector3(9.8, 4.8, 18.5)
			col.shape = box
			col.position = Vector3(0.0, 1.75, 0.0)
			var parts := EnemyMeshes.build_landing_craft(_visual_root)
			_landing_ramp = parts.get("ramp") as Node3D
			_landing_gun = parts.get("gun") as Node3D
		6:
			var box := BoxShape3D.new()
			box.size = Vector3(11.5, 3.6, 11.5)
			col.shape = box
			col.position = Vector3(0.0, 0.2, 0.0)
			if not AssetLoader.try_add_model(_visual_root, "enemies", "boss_jet", 4.0):
				var parts := EnemyMeshes.build_boss_jet(_visual_root)
				for ab in parts.get("afterburners", []):
					if ab is MeshInstance3D:
						_afterburners.append(ab as MeshInstance3D)
				for n in parts.get("nav_lights", []):
					if n is MeshInstance3D:
						_nav_lights.append(n as MeshInstance3D)

	_calibrate_ground_visual_feet(unit)

static func _calibrate_ground_visual_feet(unit: CharacterBody3D) -> void:
	if not (unit.enemy_type in [0, 4, 1]):
		return
	if not is_instance_valid(_visual_root):
		return
	var min_y: float = INF
	var mesh_nodes: Array[Node] = _visual_root.find_children("*", "MeshInstance3D", true, false)
	for node in mesh_nodes:
		var mesh_inst: MeshInstance3D = node as MeshInstance3D
		if not is_instance_valid(mesh_inst) or mesh_inst.mesh == null or not mesh_inst.visible:
			continue
		var aabb: AABB = mesh_inst.get_aabb()
		if aabb.size.length_squared() <= 0.000001:
			continue
		var rel_xform: Transform3D = _get_transform_relative_to_root(unit, mesh_inst)
		var pos: Vector3 = aabb.position
		var sz: Vector3 = aabb.size
		for ix in range(2):
			for iy in range(2):
				for iz in range(2):
					var corner := Vector3(
						pos.x + (sz.x if ix == 1 else 0.0),
						pos.y + (sz.y if iy == 1 else 0.0),
						pos.z + (sz.z if iz == 1 else 0.0)
					)
					var local_corner: Vector3 = rel_xform * corner
					min_y = minf(min_y, local_corner.y)
	if is_finite(min_y):
		var shift_y: float = clampf(-min_y, -0.5, 1.8)
		_visual_root.position.y += shift_y

static func _get_transform_relative_to_root(unit: CharacterBody3D, node: Node3D) -> Transform3D:
	var result: Transform3D = Transform3D.IDENTITY
	var current: Node = node
	while is_instance_valid(current) and current != self:
		if current is Node3D:
			result = (current as Node3D).transform * result
		current = current.get_parent()
	return result

static func _add_variant_marker(unit: CharacterBody3D) -> void:
	if unit.enemy_type in [0, 4, 6]:
		return
	_variant_marker = MeshInstance3D.new()
	if _variant_marker_small_mesh == null:
		_variant_marker_small_mesh = SphereMesh.new()
		_variant_marker_small_mesh.radius = 0.16
		_variant_marker_small_mesh.height = 0.32
	if _variant_marker_large_mesh == null:
		_variant_marker_large_mesh = SphereMesh.new()
		_variant_marker_large_mesh.radius = 0.22
		_variant_marker_large_mesh.height = 0.44
	if not _variant_marker_materials.has(_variant_name):
		var marker_material := StandardMaterial3D.new()
		marker_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		marker_material.albedo_color = _variant_color
		marker_material.emission_enabled = true
		marker_material.emission = _variant_color
		marker_material.emission_energy_multiplier = 0.75
		_variant_marker_materials[_variant_name] = marker_material
	_variant_marker.mesh = _variant_marker_large_mesh if unit.enemy_type == 7 else _variant_marker_small_mesh
	_variant_marker.material_override = _variant_marker_materials[_variant_name] as StandardMaterial3D
	_variant_marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	match enemy_type:
		1:
			_variant_marker.position = Vector3(0.0, 3.1, 0.0)
		7:
			_variant_marker.position = Vector3(0.0, 2.25, 0.0)
	_visual_root.add_child(_variant_marker)


static func build_hp_bar(unit: CharacterBody3D) -> void:
	var bar_y := 2.75
	if unit.enemy_type == 6:
		bar_y = 3.6
	elif unit.enemy_type == 1:
		bar_y = 4.6
	elif unit.enemy_type == 7:
		bar_y = 5.0

	_hp_bar_fill = MeshInstance3D.new()
	if is_boss():
		if _hp_bar_mesh_boss == null:
			_hp_bar_mesh_boss = BoxMesh.new()
			_hp_bar_mesh_boss.size = Vector3(3.4, 0.28, 0.08)
		_hp_bar_fill.mesh = _hp_bar_mesh_boss
	else:
		if _hp_bar_mesh_normal == null:
			_hp_bar_mesh_normal = BoxMesh.new()
			_hp_bar_mesh_normal.size = Vector3(2.2, 0.22, 0.08)
		_hp_bar_fill.mesh = _hp_bar_mesh_normal
	if _hp_bar_material == null:
		_hp_bar_material = StandardMaterial3D.new()
		_hp_bar_material.albedo_color = Color(0.95, 0.22, 0.18)
		_hp_bar_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_hp_bar_fill.material_override = _hp_bar_material
	_hp_bar_fill.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_hp_bar_fill.position = Vector3(0.0, bar_y, 0.0)
	_hp_bar_fill.visible = false
	unit.add_child(_hp_bar_fill)


static func launch_sherman_turret_cookoff(unit: CharacterBody3D) -> void:
	if _turret_tossed or not is_instance_valid(unit.get_parent()):
		return
	_turret_tossed = true
	var parent_world := unit.get_parent()
	VFX.spawn_explosion(parent_world, unit.global_position + Vector3(0.0, 2.2, 0.0), 10.5)
	VFX.spawn_smoke_puff(parent_world, unit.global_position + Vector3(0.0, 2.6, 0.0))
	if not is_instance_valid(_turret_node):
		return
	var turret := _turret_node
	_turret_node = null
	turret.reparent(parent_world, true)
	var start_pos: Vector3 = turret.global_position
	var start_rot: Vector3 = turret.global_rotation
	var drift := Vector3(randf_range(-4.5, 4.5), 0.0, randf_range(-4.5, 4.5))
	var launch_vy: float = randf_range(12.5, 16.5)
	var spin := Vector3(randf_range(-4.2, 4.2), randf_range(-5.0, 5.0), randf_range(-4.2, 4.2))
	var duration: float = 2.1
	var turret_tween := turret.create_tween()
	turret_tween.tween_method(func(t: float) -> void:
		if not is_instance_valid(turret):
			return
		var sec: float = t * duration
		var next_p := start_pos + drift * sec
		next_p.y = maxf(start_pos.y - 1.75, start_pos.y + launch_vy * sec - 0.5 * 19.6 * sec * sec)
		turret.global_position = next_p
		turret.global_rotation = start_rot + spin * sec
	, 0.0, 1.0, duration)
	turret_tween.tween_interval(1.6)
	turret_tween.tween_callback(turret.queue_free)
