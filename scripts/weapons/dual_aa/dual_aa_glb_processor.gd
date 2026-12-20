@tool
extends RefCounted

# ==============================================================================
# DUAL AA-CANNON — GLB MESH SPLITTER (BODY + LEFT/RIGHT BARRELS) & RING SIGHTS
# ==============================================================================

static var _dual_autocannon_mesh_cache: Dictionary = {}
static var _dual_sight_quad: QuadMesh
static var _dual_sight_material: StandardMaterial3D
static var _dual_sight_texture: Texture2D

static func clear_caches() -> void:
	_dual_autocannon_mesh_cache.clear()
	_dual_sight_quad = null
	_dual_sight_material = null
	_dual_sight_texture = null

static func is_damaged_sight_vertex(vertex: Vector3) -> bool:
	return absf(vertex.z) > 0.265 and vertex.y > 0.315

static func split_mesh(mesh_inst: MeshInstance3D, source_mesh: ArrayMesh, source_path: String) -> void:
	var cache_key: String = "%s::%s::%d::dual_split_v2" % [source_path, str(mesh_inst.get_path()), source_mesh.get_surface_count()]
	var cached: Dictionary = _dual_autocannon_mesh_cache.get(cache_key, {})
	var body_mesh: ArrayMesh = cached.get("body") as ArrayMesh
	var left_mesh: ArrayMesh = cached.get("left") as ArrayMesh
	var right_mesh: ArrayMesh = cached.get("right") as ArrayMesh
	var cache_valid: bool = (
		is_instance_valid(body_mesh)
		and is_instance_valid(left_mesh)
		and is_instance_valid(right_mesh)
	)
	if not cache_valid:
		body_mesh = ArrayMesh.new()
		left_mesh = ArrayMesh.new()
		right_mesh = ArrayMesh.new()

		for surface_index in range(source_mesh.get_surface_count()):
			var arrays: Array = source_mesh.surface_get_arrays(surface_index)
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var normal_data: Variant = arrays[Mesh.ARRAY_NORMAL]
			var uv_data: Variant = arrays[Mesh.ARRAY_TEX_UV]
			var tangent_data: Variant = arrays[Mesh.ARRAY_TANGENT]
			var color_data: Variant = arrays[Mesh.ARRAY_COLOR]
			var normals: PackedVector3Array = normal_data if typeof(normal_data) == TYPE_PACKED_VECTOR3_ARRAY else PackedVector3Array()
			var uvs: PackedVector2Array = uv_data if typeof(uv_data) == TYPE_PACKED_VECTOR2_ARRAY else PackedVector2Array()
			var tangents: PackedFloat32Array = tangent_data if typeof(tangent_data) == TYPE_PACKED_FLOAT32_ARRAY else PackedFloat32Array()
			var colors: PackedColorArray = color_data if typeof(color_data) == TYPE_PACKED_COLOR_ARRAY else PackedColorArray()
			var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			var has_normals: bool = normals.size() == verts.size()
			var has_uvs: bool = uvs.size() == verts.size()
			var has_tangents: bool = tangents.size() == verts.size() * 4
			var has_colors: bool = colors.size() == verts.size()

			var body_data: Dictionary = _new_dual_part_data()
			var left_data: Dictionary = _new_dual_part_data()
			var right_data: Dictionary = _new_dual_part_data()
			var body_remap := PackedInt32Array()
			var left_remap := PackedInt32Array()
			var right_remap := PackedInt32Array()
			body_remap.resize(verts.size())
			left_remap.resize(verts.size())
			right_remap.resize(verts.size())
			body_remap.fill(-1)
			left_remap.fill(-1)
			right_remap.fill(-1)
			body_data["remap"] = body_remap
			left_data["remap"] = left_remap
			right_data["remap"] = right_remap

			var triangle_count: int = indices.size() if not indices.is_empty() else verts.size()
			for triangle_start in range(0, triangle_count - 2, 3):
				var i0: int = indices[triangle_start] if not indices.is_empty() else triangle_start
				var i1: int = indices[triangle_start + 1] if not indices.is_empty() else triangle_start + 1
				var i2: int = indices[triangle_start + 2] if not indices.is_empty() else triangle_start + 2
				if i0 < 0 or i1 < 0 or i2 < 0 or i0 >= verts.size() or i1 >= verts.size() or i2 >= verts.size():
					continue

				var v0: Vector3 = verts[i0]
				var v1: Vector3 = verts[i1]
				var v2: Vector3 = verts[i2]
				if is_damaged_sight_vertex(v0) or is_damaged_sight_vertex(v1) or is_damaged_sight_vertex(v2):
					continue

				var tri_center: Vector3 = (v0 + v1 + v2) / 3.0
				var target_data: Dictionary = body_data
				var stretch_body: bool = true
				if tri_center.x < -0.145 and tri_center.y > 0.245 and tri_center.z > 0.03:
					target_data = left_data
					stretch_body = false
				elif tri_center.x < -0.145 and tri_center.y > 0.245 and tri_center.z <= 0.03:
					target_data = right_data
					stretch_body = false

				_append_dual_vertex(target_data, verts, normals, uvs, tangents, colors, i0, stretch_body, has_normals, has_uvs, has_tangents, has_colors)
				_append_dual_vertex(target_data, verts, normals, uvs, tangents, colors, i1, stretch_body, has_normals, has_uvs, has_tangents, has_colors)
				_append_dual_vertex(target_data, verts, normals, uvs, tangents, colors, i2, stretch_body, has_normals, has_uvs, has_tangents, has_colors)
				var target_remap: PackedInt32Array = target_data["remap"]
				var out_indices: PackedInt32Array = target_data["indices"]
				out_indices.append(target_remap[i0])
				out_indices.append(target_remap[i1])
				out_indices.append(target_remap[i2])
				target_data["indices"] = out_indices
				if tri_center.x < -0.145 and tri_center.y > 0.245 and tri_center.z > 0.03:
					left_data = target_data
				elif tri_center.x < -0.145 and tri_center.y > 0.245 and tri_center.z <= 0.03:
					right_data = target_data
				else:
					body_data = target_data

			var src_mat: Material = source_mesh.surface_get_material(surface_index)
			_add_dual_part_surface(body_mesh, body_data, src_mat, has_normals, has_uvs, has_tangents)
			_add_dual_part_surface(left_mesh, left_data, src_mat, has_normals, has_uvs, has_tangents)
			_add_dual_part_surface(right_mesh, right_data, src_mat, has_normals, has_uvs, has_tangents)

		body_mesh.custom_aabb = source_mesh.custom_aabb
		left_mesh.custom_aabb = source_mesh.custom_aabb
		right_mesh.custom_aabb = source_mesh.custom_aabb
		_dual_autocannon_mesh_cache[cache_key] = {
			"body": body_mesh,
			"left": left_mesh,
			"right": right_mesh
		}

	mesh_inst.mesh = body_mesh
	var mesh_parent: Node3D = mesh_inst.get_parent() as Node3D
	if mesh_parent == null:
		return
	_attach_dual_barrel_sibling(mesh_inst, mesh_parent, "DualBarrelLeft", left_mesh)
	_attach_dual_barrel_sibling(mesh_inst, mesh_parent, "DualBarrelRight", right_mesh)

static func _new_dual_part_data() -> Dictionary:
	return {
		"vertices": PackedVector3Array(),
		"normals": PackedVector3Array(),
		"uvs": PackedVector2Array(),
		"tangents": PackedFloat32Array(),
		"colors": PackedColorArray(),
		"indices": PackedInt32Array(),
		"remap": PackedInt32Array()
	}

static func _append_dual_vertex(
	part_data: Dictionary,
	vertices: PackedVector3Array,
	normals: PackedVector3Array,
	uvs: PackedVector2Array,
	tangents: PackedFloat32Array,
	colors: PackedColorArray,
	source_index: int,
	stretch_body: bool,
	has_normals: bool,
	has_uvs: bool,
	has_tangents: bool,
	has_colors: bool
) -> void:
	var remap: PackedInt32Array = part_data["remap"]
	if remap[source_index] >= 0:
		return
	var out_vertices: PackedVector3Array = part_data["vertices"]
	var out_normals: PackedVector3Array = part_data["normals"]
	var out_uvs: PackedVector2Array = part_data["uvs"]
	var out_tangents: PackedFloat32Array = part_data["tangents"]
	var out_colors: PackedColorArray = part_data["colors"]
	var vertex: Vector3 = vertices[source_index]
	if stretch_body and vertex.z > 0.20:
		vertex.z = 0.20 + (vertex.z - 0.20) * 1.24
	out_vertices.append(vertex)
	if has_normals:
		var normal: Vector3 = normals[source_index]
		if stretch_body:
			normal.z /= 1.24
			normal = normal.normalized()
		out_normals.append(normal)
	if has_uvs:
		out_uvs.append(uvs[source_index])
	if has_tangents:
		var tangent_offset: int = source_index * 4
		out_tangents.append(tangents[tangent_offset])
		out_tangents.append(tangents[tangent_offset + 1])
		out_tangents.append(tangents[tangent_offset + 2])
		out_tangents.append(tangents[tangent_offset + 3])
	if has_colors:
		out_colors.append(colors[source_index])
	part_data["vertices"] = out_vertices
	part_data["normals"] = out_normals
	part_data["uvs"] = out_uvs
	part_data["tangents"] = out_tangents
	part_data["colors"] = out_colors
	remap[source_index] = out_vertices.size() - 1
	part_data["remap"] = remap

static func _add_dual_part_surface(
	target_mesh: ArrayMesh,
	part_data: Dictionary,
	source_material: Material,
	has_normals: bool,
	has_uvs: bool,
	has_tangents: bool
) -> void:
	var vertices: PackedVector3Array = part_data["vertices"]
	var indices: PackedInt32Array = part_data["indices"]
	if vertices.is_empty() or indices.is_empty():
		return
	var normals: PackedVector3Array = part_data["normals"]
	var uvs: PackedVector2Array = part_data["uvs"]
	var tangents: PackedFloat32Array = part_data["tangents"]
	var colors: PackedColorArray = part_data["colors"]
	if (not has_normals and not vertices.is_empty()) or (has_uvs and not has_tangents):
		var surface_tool := SurfaceTool.new()
		surface_tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		surface_tool.set_material(source_material)
		for index in indices:
			var vertex_index: int = index
			if has_normals and normals.size() == vertices.size():
				surface_tool.set_normal(normals[vertex_index])
			if has_uvs and uvs.size() == vertices.size():
				surface_tool.set_uv(uvs[vertex_index])
			if colors.size() == vertices.size():
				surface_tool.set_color(colors[vertex_index])
			surface_tool.add_vertex(vertices[vertex_index])
		if not has_normals:
			surface_tool.generate_normals()
		if has_uvs and not has_tangents:
			surface_tool.generate_tangents()
		var generated_arrays: Array = surface_tool.commit_to_arrays()
		if not has_normals:
			normals = generated_arrays[Mesh.ARRAY_NORMAL]
		if has_uvs and not has_tangents:
			tangents = generated_arrays[Mesh.ARRAY_TANGENT]

	var out_arrays: Array = []
	out_arrays.resize(Mesh.ARRAY_MAX)
	out_arrays[Mesh.ARRAY_VERTEX] = vertices
	if (has_normals and normals.size() == vertices.size()) or not normals.is_empty():
		out_arrays[Mesh.ARRAY_NORMAL] = normals
	if has_uvs and uvs.size() == vertices.size():
		out_arrays[Mesh.ARRAY_TEX_UV] = uvs
	if not tangents.is_empty():
		out_arrays[Mesh.ARRAY_TANGENT] = tangents
	if not colors.is_empty():
		out_arrays[Mesh.ARRAY_COLOR] = colors
	out_arrays[Mesh.ARRAY_INDEX] = indices
	target_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out_arrays)
	if target_mesh.get_surface_count() > 0:
		target_mesh.surface_set_material(target_mesh.get_surface_count() - 1, source_material)

static func _attach_dual_barrel_sibling(source_inst: MeshInstance3D, mesh_parent: Node3D, node_name: String, barrel_mesh: ArrayMesh) -> void:
	if barrel_mesh == null or barrel_mesh.get_surface_count() == 0:
		return
	var existing: MeshInstance3D = mesh_parent.get_node_or_null(NodePath(node_name)) as MeshInstance3D
	if existing != null:
		existing.mesh = barrel_mesh
		existing.transform = source_inst.transform
		return
	var barrel_node := MeshInstance3D.new()
	barrel_node.name = node_name
	barrel_node.mesh = barrel_mesh
	barrel_node.transform = source_inst.transform
	barrel_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mesh_parent.add_child(barrel_node)

static func attach_clean_sights(instance: Node3D) -> void:
	_ensure_sight_resources()
	for side in [-1.0, 1.0]:
		var sight := MeshInstance3D.new()
		sight.name = "CleanAARingSight_%s" % ("Left" if side > 0.0 else "Right")
		sight.mesh = _dual_sight_quad
		sight.material_override = _dual_sight_material
		sight.position = Vector3(0.142, 0.374, 0.390 if side > 0.0 else -0.330)
		sight.rotation_degrees = Vector3(0.0, 90.0, 0.0)
		sight.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		instance.add_child(sight)

	var sight_point := Marker3D.new()
	sight_point.name = "AASightPoint"
	sight_point.position = Vector3(0.142, 0.374, 0.390)
	instance.add_child(sight_point)

static func _ensure_sight_resources() -> void:
	if is_instance_valid(_dual_sight_quad) and is_instance_valid(_dual_sight_material):
		return
	const SIGHT_PATH := "res://assets/textures/weapons/aa_ring_sight.png"
	_dual_sight_texture = load(SIGHT_PATH) as Texture2D if ResourceLoader.exists(SIGHT_PATH) else null
	if _dual_sight_texture == null:
		var sight_image := Image.create(128, 128, false, Image.FORMAT_RGBA8)
		sight_image.fill(Color(0.0, 0.0, 0.0, 0.0))
		var sight_center := Vector2(63.5, 63.5)
		for py in range(128):
			for px in range(128):
				var pixel_pos := Vector2(float(px), float(py))
				var delta: Vector2 = pixel_pos - sight_center
				var radius: float = delta.length()
				var angle: float = atan2(delta.y, delta.x)
				var outer_ring: bool = absf(radius - 56.0) <= 1.15
				var inner_ring: bool = absf(radius - 28.0) <= 0.85
				var web_ring_a: bool = absf(radius - 42.0) <= 0.75
				var web_ring_b: bool = absf(radius - 14.0) <= 0.70
				var spoke: bool = radius >= 13.0 and radius <= 56.0 and absf(sin(angle * 8.0)) <= 0.026
				if outer_ring or inner_ring or web_ring_a or web_ring_b or spoke:
					sight_image.set_pixel(px, py, Color(0.035, 0.045, 0.040, 0.96))
		_dual_sight_texture = ImageTexture.create_from_image(sight_image)

	_dual_sight_quad = QuadMesh.new()
	_dual_sight_quad.size = Vector2(0.144, 0.144)
	_dual_sight_material = StandardMaterial3D.new()
	_dual_sight_material.albedo_texture = _dual_sight_texture
	_dual_sight_material.albedo_color = Color(0.86, 0.89, 0.87, 0.94)
	_dual_sight_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_dual_sight_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_dual_sight_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_dual_sight_material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
