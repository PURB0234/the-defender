@tool
extends RefCounted

# ==============================================================================
# ASSETS — WEAPON GLB TANGENTS, PBR MATERIAL ENHANCER & FLAKVIERLING VIEWMODEL
# ==============================================================================

const DualAAGlbProcessor = preload("res://scripts/weapons/dual_aa/dual_aa_glb_processor.gd")

static var _weapon_mesh_cache: Dictionary = {}
static var _enhanced_material_cache: Dictionary = {}

static func clear_caches() -> void:
	_weapon_mesh_cache.clear()
	_enhanced_material_cache.clear()
	DualAAGlbProcessor.clear_caches()

static func get_mesh_instances(root: Node) -> Array[MeshInstance3D]:
	var result: Array[MeshInstance3D] = []
	if root is MeshInstance3D:
		result.append(root as MeshInstance3D)
	for item in root.find_children("*", "MeshInstance3D", true, false):
		result.append(item as MeshInstance3D)
	return result

static func disable_weapon_mesh_shadows(root: Node) -> void:
	for mesh_inst in get_mesh_instances(root):
		mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

static func prepare_flakvierling_viewmodel(root: Node3D) -> void:
	var elevation_pivot: Node3D = root.find_child("Elevation_Pivot", true, false) as Node3D
	var pedestal_group: Node3D = root.find_child("Pedestal_Group", true, false) as Node3D
	var deck_group: Node3D = root.find_child("Turret_Deck_Group", true, false) as Node3D
	var gunner_mesh: Node3D = root.find_child("Gunner_Operator_Mesh", true, false) as Node3D
	var stray_rotor: Node = root.find_child("MainRotor_Pivot", true, false)

	# Reparent while preserving the complete global transform. Do not zero the
	# authored rotation: the GLB's trunnion placement/orientation is authoritative.
	if is_instance_valid(elevation_pivot):
		if is_instance_valid(pedestal_group) and pedestal_group.is_ancestor_of(elevation_pivot):
			elevation_pivot.reparent(root, true)
		elif is_instance_valid(deck_group) and deck_group.is_ancestor_of(elevation_pivot):
			elevation_pivot.reparent(root, true)
		elevation_pivot.visible = true
	else:
		push_warning("[AssetLoader] Flakvierling38: Elevation_Pivot node not found.")

	if is_instance_valid(pedestal_group):
		pedestal_group.visible = true
	if is_instance_valid(deck_group):
		deck_group.visible = true
	if is_instance_valid(gunner_mesh):
		gunner_mesh.visible = true
	if is_instance_valid(stray_rotor) and stray_rotor is Node3D:
		(stray_rotor as Node3D).visible = false

	disable_weapon_mesh_shadows(root)

static func set_flakvierling_first_person_mode(model_root: Node, is_first_person: bool) -> void:
	if not is_instance_valid(model_root):
		return
	var pedestal_group: Node3D = model_root.find_child("Pedestal_Group", true, false) as Node3D
	var deck_group: Node3D = model_root.find_child("Turret_Deck_Group", true, false) as Node3D
	var gunner_mesh: Node3D = model_root.find_child("Gunner_Operator_Mesh", true, false) as Node3D
	var elevation_pivot: Node3D = model_root.find_child("Elevation_Pivot", true, false) as Node3D
	var stray_rotor: Node = model_root.find_child("MainRotor_Pivot", true, false)
	if is_instance_valid(pedestal_group):
		pedestal_group.visible = not is_first_person
	if is_instance_valid(deck_group):
		deck_group.visible = not is_first_person
	if is_instance_valid(gunner_mesh):
		gunner_mesh.visible = not is_first_person
	if is_instance_valid(elevation_pivot):
		elevation_pivot.visible = true
	if is_instance_valid(stray_rotor) and stray_rotor is Node3D:
		(stray_rotor as Node3D).visible = false

static func ensure_weapon_mesh_tangents(root: Node, source_path: String, strip_dual_sights: bool = false, debug_logs: bool = false) -> void:
	for mesh_inst in get_mesh_instances(root):
		var source_mesh: ArrayMesh = mesh_inst.mesh as ArrayMesh
		if source_mesh == null:
			continue
		if strip_dual_sights:
			DualAAGlbProcessor.split_mesh(mesh_inst, source_mesh, source_path)
			continue

		var cache_key: String = "%s::%d::strip=%s" % [source_path, source_mesh.get_instance_id(), str(strip_dual_sights)]
		var cached_mesh: ArrayMesh = _weapon_mesh_cache.get(cache_key) as ArrayMesh
		if cached_mesh != null:
			mesh_inst.mesh = cached_mesh
			continue

		var needs_rebuild: bool = strip_dual_sights
		for surface_index in range(source_mesh.get_surface_count()):
			var surface_arrays: Array = source_mesh.surface_get_arrays(surface_index)
			var normal_data: Variant = surface_arrays[Mesh.ARRAY_NORMAL]
			var uv_data: Variant = surface_arrays[Mesh.ARRAY_TEX_UV]
			var tangent_data: Variant = surface_arrays[Mesh.ARRAY_TANGENT]
			var has_normals: bool = typeof(normal_data) == TYPE_PACKED_VECTOR3_ARRAY and not normal_data.is_empty()
			var has_uvs: bool = typeof(uv_data) == TYPE_PACKED_VECTOR2_ARRAY and not uv_data.is_empty()
			var has_tangents: bool = typeof(tangent_data) == TYPE_PACKED_FLOAT32_ARRAY and not tangent_data.is_empty()
			if not has_normals or (has_uvs and not has_tangents):
				needs_rebuild = true
				break

		if not needs_rebuild:
			continue

		var rebuilt_mesh := ArrayMesh.new()
		for surface_index in range(source_mesh.get_surface_count()):
			var arrays: Array = source_mesh.surface_get_arrays(surface_index)
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
			var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
			var color_data: Variant = arrays[Mesh.ARRAY_COLOR]
			var colors: PackedColorArray = color_data if typeof(color_data) == TYPE_PACKED_COLOR_ARRAY else PackedColorArray()
			var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			var has_normals: bool = normals.size() == verts.size()
			var has_uvs: bool = uvs.size() == verts.size()
			var has_colors: bool = colors.size() == verts.size()
			var surface_tool := SurfaceTool.new()
			surface_tool.begin(Mesh.PRIMITIVE_TRIANGLES)
			surface_tool.set_material(source_mesh.surface_get_material(surface_index))

			var triangle_count: int = indices.size() if not indices.is_empty() else verts.size()
			var rebuilt_vertex_count: int = 0
			for triangle_start in range(0, triangle_count - 2, 3):
				var i0: int = indices[triangle_start] if not indices.is_empty() else triangle_start
				var i1: int = indices[triangle_start + 1] if not indices.is_empty() else triangle_start + 1
				var i2: int = indices[triangle_start + 2] if not indices.is_empty() else triangle_start + 2
				if i0 < 0 or i1 < 0 or i2 < 0 or i0 >= verts.size() or i1 >= verts.size() or i2 >= verts.size():
					continue
				if strip_dual_sights:
					if DualAAGlbProcessor.is_damaged_sight_vertex(verts[i0]) or DualAAGlbProcessor.is_damaged_sight_vertex(verts[i1]) or DualAAGlbProcessor.is_damaged_sight_vertex(verts[i2]):
						continue
				_append_mesh_vertex(surface_tool, verts, normals, uvs, colors, i0, has_normals, has_uvs, has_colors)
				_append_mesh_vertex(surface_tool, verts, normals, uvs, colors, i1, has_normals, has_uvs, has_colors)
				_append_mesh_vertex(surface_tool, verts, normals, uvs, colors, i2, has_normals, has_uvs, has_colors)
				rebuilt_vertex_count += 3

			if rebuilt_vertex_count == 0:
				continue
			if not has_normals:
				surface_tool.generate_normals()
			if has_uvs:
				surface_tool.generate_tangents()
			rebuilt_mesh = surface_tool.commit(rebuilt_mesh)
			if rebuilt_mesh.get_surface_count() > 0:
				rebuilt_mesh.surface_set_material(rebuilt_mesh.get_surface_count() - 1, source_mesh.surface_get_material(surface_index))

		rebuilt_mesh.custom_aabb = source_mesh.custom_aabb
		_weapon_mesh_cache[cache_key] = rebuilt_mesh
		mesh_inst.mesh = rebuilt_mesh
		if debug_logs:
			print("[AssetLoader] Rebuilt weapon mesh: %s surfaces=%d strip_sights=%s" % [mesh_inst.name, rebuilt_mesh.get_surface_count(), str(strip_dual_sights)])

static func _append_mesh_vertex(
	surface_tool: SurfaceTool,
	vertices: PackedVector3Array,
	normals: PackedVector3Array,
	uvs: PackedVector2Array,
	colors: PackedColorArray,
	index: int,
	has_normals: bool,
	has_uvs: bool,
	has_colors: bool
) -> void:
	if has_normals:
		surface_tool.set_normal(normals[index])
	if has_uvs:
		surface_tool.set_uv(uvs[index])
	if has_colors:
		surface_tool.set_color(colors[index])
	surface_tool.add_vertex(vertices[index])

static func enhance_weapon_glb_materials(root: Node) -> void:
	var worn_texture: Texture2D = load("res://assets/textures/weapons/gunmetal_worn.png") as Texture2D if ResourceLoader.exists("res://assets/textures/weapons/gunmetal_worn.png") else null
	var normal_texture: Texture2D = load("res://assets/textures/weapons/gunmetal_normal.png") as Texture2D if ResourceLoader.exists("res://assets/textures/weapons/gunmetal_normal.png") else null
	var fallback_material: StandardMaterial3D = _get_cached_fallback_weapon_material(worn_texture, normal_texture)

	for mesh_inst in get_mesh_instances(root):
		mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if mesh_inst.mesh == null:
			continue
		for surface_index in range(mesh_inst.mesh.get_surface_count()):
			var active_material: Material = mesh_inst.get_active_material(surface_index)
			if active_material is BaseMaterial3D:
				var source_material: BaseMaterial3D = active_material as BaseMaterial3D
				if source_material.albedo_texture != null:
					var cache_key: String = "enhanced::%d" % source_material.get_instance_id()
					var enhanced_material: BaseMaterial3D = _enhanced_material_cache.get(cache_key) as BaseMaterial3D
					if not is_instance_valid(enhanced_material):
						enhanced_material = source_material.duplicate() as BaseMaterial3D
						enhanced_material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
						enhanced_material.albedo_color = Color(0.68, 0.67, 0.63)
						enhanced_material.metallic = 0.32
						enhanced_material.metallic_specular = 0.38
						enhanced_material.roughness = 0.78
						enhanced_material.detail_enabled = false
						if enhanced_material.normal_texture != null:
							enhanced_material.normal_enabled = true
							enhanced_material.normal_scale = 1.6
						enhanced_material.rim_enabled = false
						_enhanced_material_cache[cache_key] = enhanced_material
					mesh_inst.set_surface_override_material(surface_index, enhanced_material)
				else:
					mesh_inst.set_surface_override_material(surface_index, fallback_material)
			else:
				mesh_inst.set_surface_override_material(surface_index, fallback_material)

static func _get_cached_fallback_weapon_material(worn_texture: Texture2D, normal_texture: Texture2D) -> StandardMaterial3D:
	var cache_key: String = "fallback::weapon_glb"
	var fallback_material: StandardMaterial3D = _enhanced_material_cache.get(cache_key) as StandardMaterial3D
	if is_instance_valid(fallback_material):
		return fallback_material
	fallback_material = StandardMaterial3D.new()
	fallback_material.albedo_color = Color(0.42, 0.44, 0.40)
	fallback_material.albedo_texture = worn_texture
	fallback_material.normal_enabled = normal_texture != null
	fallback_material.normal_texture = normal_texture
	fallback_material.normal_scale = 1.0
	fallback_material.metallic = 0.45
	fallback_material.roughness = 0.68
	fallback_material.uv1_triplanar = true
	fallback_material.uv1_scale = Vector3(2.0, 2.0, 2.0)
	fallback_material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	fallback_material.rim_enabled = true
	fallback_material.rim = 0.32
	fallback_material.rim_tint = 0.35
	_enhanced_material_cache[cache_key] = fallback_material
	return fallback_material
