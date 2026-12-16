@tool
extends RefCounted

const DEBUG_LOGS: bool = false

const Calibration = preload("res://scripts/model_calibration.gd")

static var _packed_scene_cache: Dictionary = {}
static var _packed_scene_mtime_cache: Dictionary = {}
static var _weapon_mesh_cache: Dictionary = {}
static var _dual_autocannon_mesh_cache: Dictionary = {}
static var _enhanced_material_cache: Dictionary = {}
static var _dual_sight_quad: QuadMesh
static var _dual_sight_material: StandardMaterial3D
static var _dual_sight_texture: Texture2D

static func clear_runtime_caches() -> void:
	_packed_scene_cache.clear()
	_packed_scene_mtime_cache.clear()
	_weapon_mesh_cache.clear()
	_dual_autocannon_mesh_cache.clear()
	_enhanced_material_cache.clear()
	_dual_sight_quad = null
	_dual_sight_material = null
	_dual_sight_texture = null

const WEAPON_ALIASES := {
	"dual_autocannon": ["dual_aa_cannon", "dual-autocannon", "autocannon", "aa_cannon", "bofors"],
	"lmg": ["m249", "m249_saw", "machine_gun"],
	"minigun": ["m134", "gatling"],
	"missile": ["javelin", "launcher", "rocket_launcher"]
}

# Optional external model loader. Missing or invalid assets retain the procedural fallback.
static func try_add_model(parent: Node3D, category: String, asset_id: String, model_scale: float = 1.0) -> bool:
	var resolved_path := _resolve_model_path(category, asset_id)
	if category == "weapons" and not Calibration.is_external_enabled(category, asset_id):
		return false
	if resolved_path.is_empty():
		return false

	var instance: Node3D = null
	var load_reason := ""
	var packed_scene := _get_cached_packed_scene(resolved_path)
	if packed_scene != null:
		instance = packed_scene.instantiate() as Node3D
		if instance == null:
			load_reason = "Cached PackedScene root is not Node3D"
	elif FileAccess.file_exists(resolved_path):
		if category == "enemies" and asset_id == "helicopter":
			load_reason = "helicopter.glb must load from its imported PackedScene; runtime repacking is disabled"
		else:
			# Generic fallback remains available for non-helicopter GLB assets.
			var doc := GLTFDocument.new()
			var state := GLTFState.new()
			var abs_path := ProjectSettings.globalize_path(resolved_path)
			var gltf_error: Error = doc.append_from_file(abs_path, state)
			if gltf_error == OK:
				var generated := doc.generate_scene(state) as Node3D
				if generated != null:
					var generated_pack := PackedScene.new()
					var pack_error: Error = generated_pack.pack(generated)
					if pack_error == OK:
						_packed_scene_cache[resolved_path] = generated_pack
						instance = generated_pack.instantiate() as Node3D
					else:
						load_reason = "PackedScene.pack() failed with Error %d" % pack_error
					generated.free()
				else:
					load_reason = "GLTFDocument.generate_scene() returned no Node3D root"
			else:
				load_reason = "GLTFDocument.append_from_file() failed with Error %d" % gltf_error
	else:
		load_reason = "Model resource does not exist: %s" % resolved_path

	if instance == null:
		if not Engine.is_editor_hint():
			push_warning("[AssetLoader] File model ditemukan tetapi gagal dimuat: %s (%s)" % [resolved_path, load_reason if not load_reason.is_empty() else "unknown load error"])
		return false

	instance.name = "ExternalModel_%s" % asset_id
	parent.add_child(instance)

	if category == "weapons":
		if asset_id == "flakvierling_38":
			# Keep the authored GLB mesh/material resources intact; this model already has four separate barrels.
			_disable_weapon_mesh_shadows(instance)
		else:
			_ensure_weapon_mesh_tangents(instance, resolved_path, asset_id == "dual_autocannon")
			_enhance_weapon_glb_materials(instance)

	var bounds := Calibration.calibrate_instance(instance, category, asset_id, model_scale)
	if category == "weapons" and asset_id == "dual_autocannon":
		var calibrated_bottom_y := instance.position.y + bounds.position.y * instance.scale.y
		print("[DualAA] source AABB min_y=%.5f | fit_scale=%.5f | calibrated local bottom=%.5f" % [
			bounds.position.y, instance.scale.y, calibrated_bottom_y
		])
	if category == "weapons" and asset_id == "flakvierling_38":
		_prepare_flakvierling_viewmodel(instance)
	if category == "weapons" and asset_id == "dual_autocannon":
		_attach_clean_dual_aa_sights(instance)
	if category != "vehicles":
		_fit_parent_collision(parent, bounds, instance)
	if category == "weapons" and bounds.size.length() > 0.001:
		var muzzle := Marker3D.new()
		muzzle.name = "MuzzlePoint"
		var config := Calibration.get_config(category, asset_id)
		var configured_offset: Vector3 = config.get("muzzle_offset", Vector3.ZERO)
		if configured_offset.length() > 0.001:
			muzzle.position = configured_offset
		else:
			muzzle.position = Vector3(
				bounds.position.x + bounds.size.x * 0.5,
				bounds.position.y + bounds.size.y * 0.5,
				bounds.position.z - bounds.size.z * 0.035
			)
		instance.add_child(muzzle)

	if category == "enemies" and asset_id != "helicopter":
		var config := Calibration.get_config(category, asset_id)
		var run_hint := str(config.get("run_anim", "run"))
		play_anim_fuzzy(instance, [run_hint, "walk", "move", "idle", "fly", "hover"])

	if DEBUG_LOGS:
		print("[AssetLoader] Loaded %s/%s from %s (bounds=%s)" % [category, asset_id, resolved_path, bounds.size])
	return true


static func _get_cached_packed_scene(path: String) -> PackedScene:
	if not ResourceLoader.exists(path):
		_packed_scene_cache.erase(path)
		_packed_scene_mtime_cache.erase(path)
		return null

	var current_mtime: int = FileAccess.get_modified_time(path)
	var cached := _packed_scene_cache.get(path) as PackedScene
	if cached != null:
		if not Engine.is_editor_hint():
			return cached
		var cached_mtime := int(_packed_scene_mtime_cache.get(path, -1))
		if cached_mtime == current_mtime and current_mtime > 0:
			return cached
		_packed_scene_cache.erase(path)
		_packed_scene_mtime_cache.erase(path)

	var loaded_resource: Resource = ResourceLoader.load(
		path, "", ResourceLoader.CACHE_MODE_REPLACE
	)
	if loaded_resource == null:
		loaded_resource = ResourceLoader.load(path)
	var packed := loaded_resource as PackedScene
	if packed != null:
		_packed_scene_cache[path] = packed
		_packed_scene_mtime_cache[path] = current_mtime
	return packed


static func _resolve_model_path(category: String, asset_id: String) -> String:
	var folders: Array[String] = []
	if category == "weapons":
		folders.append("res://assets/models/weapons/")
		folders.append("res://assets/models/")
	else:
		folders.append("res://assets/models/%s/" % category)

	var candidates: Array[String] = [asset_id]
	for alias in WEAPON_ALIASES.get(asset_id.to_lower(), []):
		if not candidates.has(str(alias)):
			candidates.append(str(alias))

	for folder in folders:
		# First try exact paths in candidate and extension priority order.
		for candidate in candidates:
			for extension in [".glb", ".gltf"]:
				var exact_path: String = str(folder) + str(candidate) + str(extension)
				if FileAccess.file_exists(exact_path):
					return exact_path

		# Then resolve case-insensitively for Windows/Linux filename differences.
		var dir := DirAccess.open(folder)
		if dir == null:
			continue
		var files := dir.get_files()
		for candidate in candidates:
			for extension in [".glb", ".gltf"]:
				var expected: String = (str(candidate) + str(extension)).to_lower()
				for file_name in files:
					if file_name.to_lower() == expected:
						return folder + file_name
	return ""


static func _get_mesh_instances(root: Node) -> Array[MeshInstance3D]:
	var result: Array[MeshInstance3D] = []
	if root is MeshInstance3D:
		result.append(root as MeshInstance3D)
	for item in root.find_children("*", "MeshInstance3D", true, false):
		result.append(item as MeshInstance3D)
	return result


static func _disable_weapon_mesh_shadows(root: Node) -> void:
	for mesh_inst in _get_mesh_instances(root):
		mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


static func _prepare_flakvierling_viewmodel(root: Node3D) -> void:
	var elevation_pivot := root.find_child("Elevation_Pivot", true, false) as Node3D
	var pedestal_group := root.find_child("Pedestal_Group", true, false) as Node3D
	var deck_group := root.find_child("Turret_Deck_Group", true, false) as Node3D
	var gunner_mesh := root.find_child("Gunner_Operator_Mesh", true, false) as Node3D
	var stray_rotor := root.find_child("MainRotor_Pivot", true, false)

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
	if is_instance_valid(stray_rotor):
		stray_rotor.visible = false

	_disable_weapon_mesh_shadows(root)


static func set_flakvierling_first_person_mode(model_root: Node, is_first_person: bool) -> void:
	if not is_instance_valid(model_root):
		return
	var pedestal_group := model_root.find_child("Pedestal_Group", true, false) as Node3D
	var deck_group := model_root.find_child("Turret_Deck_Group", true, false) as Node3D
	var gunner_mesh := model_root.find_child("Gunner_Operator_Mesh", true, false) as Node3D
	var elevation_pivot := model_root.find_child("Elevation_Pivot", true, false) as Node3D
	var stray_rotor := model_root.find_child("MainRotor_Pivot", true, false)
	if is_instance_valid(pedestal_group):
		pedestal_group.visible = not is_first_person
	if is_instance_valid(deck_group):
		deck_group.visible = not is_first_person
	if is_instance_valid(gunner_mesh):
		gunner_mesh.visible = not is_first_person
	if is_instance_valid(elevation_pivot):
		elevation_pivot.visible = true
	if is_instance_valid(stray_rotor):
		stray_rotor.visible = false


static func _ensure_weapon_mesh_tangents(root: Node, source_path: String, strip_dual_sights: bool = false) -> void:
	for mesh_inst in _get_mesh_instances(root):
		var source_mesh := mesh_inst.mesh as ArrayMesh
		if source_mesh == null:
			continue
		if strip_dual_sights:
			_split_dual_autocannon_mesh(mesh_inst, source_mesh, source_path)
			continue

		var cache_key := "%s::%d::strip=%s" % [source_path, source_mesh.get_instance_id(), str(strip_dual_sights)]
		var cached_mesh := _weapon_mesh_cache.get(cache_key) as ArrayMesh
		if cached_mesh != null:
			mesh_inst.mesh = cached_mesh
			continue

		var needs_rebuild := strip_dual_sights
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
			var has_normals := normals.size() == verts.size()
			var has_uvs := uvs.size() == verts.size()
			var has_colors := colors.size() == verts.size()
			var surface_tool := SurfaceTool.new()
			surface_tool.begin(Mesh.PRIMITIVE_TRIANGLES)
			surface_tool.set_material(source_mesh.surface_get_material(surface_index))

			var triangle_count := indices.size() if not indices.is_empty() else verts.size()
			var rebuilt_vertex_count := 0
			for triangle_start in range(0, triangle_count - 2, 3):
				var i0 := indices[triangle_start] if not indices.is_empty() else triangle_start
				var i1 := indices[triangle_start + 1] if not indices.is_empty() else triangle_start + 1
				var i2 := indices[triangle_start + 2] if not indices.is_empty() else triangle_start + 2
				if i0 < 0 or i1 < 0 or i2 < 0 or i0 >= verts.size() or i1 >= verts.size() or i2 >= verts.size():
					continue
				if strip_dual_sights:
					var v0: Vector3 = verts[i0]
					var v1: Vector3 = verts[i1]
					var v2: Vector3 = verts[i2]
					if _is_damaged_dual_sight_vertex(v0) or _is_damaged_dual_sight_vertex(v1) or _is_damaged_dual_sight_vertex(v2):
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
		if DEBUG_LOGS:
			print("[AssetLoader] Rebuilt weapon mesh: %s surfaces=%d strip_sights=%s" % [mesh_inst.name, rebuilt_mesh.get_surface_count(), str(strip_dual_sights)])


static func _split_dual_autocannon_mesh(mesh_inst: MeshInstance3D, source_mesh: ArrayMesh, source_path: String) -> void:
	var cache_key := "%s::%s::%d::dual_split_v2" % [source_path, str(mesh_inst.get_path()), source_mesh.get_surface_count()]
	var cached: Dictionary = _dual_autocannon_mesh_cache.get(cache_key, {})
	var body_mesh: ArrayMesh = cached.get("body") as ArrayMesh
	var left_mesh: ArrayMesh = cached.get("left") as ArrayMesh
	var right_mesh: ArrayMesh = cached.get("right") as ArrayMesh
	var cache_valid := (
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
			var has_normals := normals.size() == verts.size()
			var has_uvs := uvs.size() == verts.size()
			var has_tangents := tangents.size() == verts.size() * 4
			var has_colors := colors.size() == verts.size()

			var body_data := _new_dual_part_data()
			var left_data := _new_dual_part_data()
			var right_data := _new_dual_part_data()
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
				if _is_damaged_dual_sight_vertex(v0) or _is_damaged_dual_sight_vertex(v1) or _is_damaged_dual_sight_vertex(v2):
					continue

				var tri_center: Vector3 = (v0 + v1 + v2) / 3.0
				var target_data: Dictionary = body_data
				var stretch_body := true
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

			_add_dual_part_surface(body_mesh, body_data, source_mesh.surface_get_material(surface_index), has_normals, has_uvs, has_tangents)
			_add_dual_part_surface(left_mesh, left_data, source_mesh.surface_get_material(surface_index), has_normals, has_uvs, has_tangents)
			_add_dual_part_surface(right_mesh, right_data, source_mesh.surface_get_material(surface_index), has_normals, has_uvs, has_tangents)

		body_mesh.custom_aabb = source_mesh.custom_aabb
		left_mesh.custom_aabb = source_mesh.custom_aabb
		right_mesh.custom_aabb = source_mesh.custom_aabb
		_dual_autocannon_mesh_cache[cache_key] = {
			"body": body_mesh,
			"left": left_mesh,
			"right": right_mesh
		}

	mesh_inst.mesh = body_mesh
	var mesh_parent := mesh_inst.get_parent() as Node3D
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


static func _append_dual_vertex(part_data: Dictionary, vertices: PackedVector3Array, normals: PackedVector3Array, uvs: PackedVector2Array, tangents: PackedFloat32Array, colors: PackedColorArray, source_index: int, stretch_body: bool, has_normals: bool, has_uvs: bool, has_tangents: bool, has_colors: bool) -> void:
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
		var tangent_offset := source_index * 4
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


static func _add_dual_part_surface(target_mesh: ArrayMesh, part_data: Dictionary, source_material: Material, has_normals: bool, has_uvs: bool, has_tangents: bool) -> void:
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
	var existing := mesh_parent.get_node_or_null(NodePath(node_name)) as MeshInstance3D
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


static func _is_damaged_dual_sight_vertex(vertex: Vector3) -> bool:
	return absf(vertex.z) > 0.265 and vertex.y > 0.315


static func _append_mesh_vertex(surface_tool: SurfaceTool, vertices: PackedVector3Array, normals: PackedVector3Array, uvs: PackedVector2Array, colors: PackedColorArray, index: int, has_normals: bool, has_uvs: bool, has_colors: bool) -> void:
	if has_normals:
		surface_tool.set_normal(normals[index])
	if has_uvs:
		surface_tool.set_uv(uvs[index])
	if has_colors:
		surface_tool.set_color(colors[index])
	surface_tool.add_vertex(vertices[index])


static func _attach_clean_dual_aa_sights(instance: Node3D) -> void:
	_ensure_dual_sight_resources()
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


static func _ensure_dual_sight_resources() -> void:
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
				var delta := pixel_pos - sight_center
				var radius := delta.length()
				var angle := atan2(delta.y, delta.x)
				var outer_ring := absf(radius - 56.0) <= 1.15
				var inner_ring := absf(radius - 28.0) <= 0.85
				var web_ring_a := absf(radius - 42.0) <= 0.75
				var web_ring_b := absf(radius - 14.0) <= 0.70
				var spoke := radius >= 13.0 and radius <= 56.0 and absf(sin(angle * 8.0)) <= 0.026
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


static func _enhance_weapon_glb_materials(root: Node) -> void:
	var worn_texture: Texture2D = load("res://assets/textures/weapons/gunmetal_worn.png") as Texture2D if ResourceLoader.exists("res://assets/textures/weapons/gunmetal_worn.png") else null
	var normal_texture: Texture2D = load("res://assets/textures/weapons/gunmetal_normal.png") as Texture2D if ResourceLoader.exists("res://assets/textures/weapons/gunmetal_normal.png") else null
	var fallback_material := _get_cached_fallback_weapon_material(worn_texture, normal_texture)

	for mesh_inst in _get_mesh_instances(root):
		mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if mesh_inst.mesh == null:
			continue
		for surface_index in range(mesh_inst.mesh.get_surface_count()):
			var active_material := mesh_inst.get_active_material(surface_index)
			if active_material is BaseMaterial3D:
				var source_material := active_material as BaseMaterial3D
				if source_material.albedo_texture != null:
					var cache_key := "enhanced::%d" % source_material.get_instance_id()
					var enhanced_material := _enhanced_material_cache.get(cache_key) as BaseMaterial3D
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
	var cache_key := "fallback::weapon_glb"
	var fallback_material := _enhanced_material_cache.get(cache_key) as StandardMaterial3D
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


static func _fit_parent_collision(model_parent: Node3D, bounds: AABB, instance: Node3D) -> void:
	if bounds.size.length() <= 0.001 or model_parent.get_parent() == null:
		return
	var collider := model_parent.get_parent().get_node_or_null("CollisionShape3D") as CollisionShape3D
	if collider == null:
		return
	var scaled_size := bounds.size * instance.scale.abs()
	var scaled_position := bounds.position * instance.scale + instance.position
	var shape := BoxShape3D.new()
	shape.size = Vector3(maxf(0.25, scaled_size.x * 1.08), maxf(0.25, scaled_size.y * 1.08), maxf(0.25, scaled_size.z * 1.08))
	collider.shape = shape
	collider.position = scaled_position + scaled_size * 0.5


static func play_anim_fuzzy(root: Node, hints: Array[String]) -> bool:
	for node in root.find_children("*", "AnimationPlayer", true, false):
		var player := node as AnimationPlayer
		for animation_name in player.get_animation_list():
			var key := str(animation_name).to_lower()
			for hint in hints:
				if key.contains(hint.to_lower()):
					player.play(animation_name)
					return true
	return false


static func rotate_model_components(root: Node, delta: float) -> void:
	for node in root.find_children("*", "Node3D", true, false):
		var key := node.name.to_lower()
		if key.contains("rotor") or key.contains("blade") or key.contains("prop"):
			(node as Node3D).rotate_y(delta * 24.0)


static func find_muzzle(root: Node) -> Marker3D:
	# Search newest ExternalModel_* children first; ignore nodes already queued for deletion.
	var children := root.get_children()
	for index in range(children.size() - 1, -1, -1):
		var child := children[index]
		if not is_instance_valid(child) or child.is_queued_for_deletion():
			continue
		if not str(child.name).begins_with("ExternalModel_"):
			continue
		var found := child.find_child("MuzzlePoint", true, false)
		if found is Marker3D and not found.is_queued_for_deletion():
			return found as Marker3D
	# Compatibility fallback for older/custom model hierarchies.
	for child in children:
		if not is_instance_valid(child) or child.is_queued_for_deletion():
			continue
		var found := child.find_child("MuzzlePoint", true, false)
		if found is Marker3D and not found.is_queued_for_deletion():
			return found as Marker3D
	return null


static func find_named_marker(root: Node, marker_name: String) -> Marker3D:
	if not is_instance_valid(root):
		return null
	var found := root.find_child(marker_name, true, false)
	if found is Marker3D and not found.is_queued_for_deletion():
		return found as Marker3D
	return null


static func load_audio(asset_id: String) -> AudioStream:
	for extension in ["ogg", "wav", "mp3"]:
		var path := "res://assets/audio/%s.%s" % [asset_id, extension]
		if ResourceLoader.exists(path):
			return load(path) as AudioStream
	return null
