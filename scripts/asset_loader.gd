extends RefCounted

const Calibration = preload("res://scripts/model_calibration.gd")

static var _weapon_mesh_cache: Dictionary = {}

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
	if ResourceLoader.exists(resolved_path):
		var loaded_resource: Resource = load(resolved_path)
		var packed := loaded_resource as PackedScene
		if packed != null:
			instance = packed.instantiate() as Node3D
			if instance == null:
				load_reason = "PackedScene root is not Node3D"
		else:
			load_reason = "ResourceLoader.load() did not return a PackedScene"

	# GLTFDocument can import a source file directly before the editor creates its .import cache.
	if instance == null and FileAccess.file_exists(resolved_path):
		var doc := GLTFDocument.new()
		var state := GLTFState.new()
		var abs_path := ProjectSettings.globalize_path(resolved_path)
		var gltf_error: Error = doc.append_from_file(abs_path, state)
		if gltf_error == OK:
			instance = doc.generate_scene(state) as Node3D
			if instance == null:
				load_reason = "GLTFDocument.generate_scene() returned no Node3D root"
		else:
			load_reason = "GLTFDocument.append_from_file() failed with Error %d" % gltf_error

	if instance == null:
		push_warning("[AssetLoader] File model ditemukan tetapi gagal dimuat: %s (%s)" % [resolved_path, load_reason if not load_reason.is_empty() else "unknown load error"])
		return false

	instance.name = "ExternalModel_%s" % asset_id
	parent.add_child(instance)

	if category == "weapons":
		_ensure_weapon_mesh_tangents(instance, resolved_path)
		_enhance_weapon_glb_materials(instance)

	var bounds := Calibration.calibrate_instance(instance, category, asset_id, model_scale)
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

	if category == "enemies":
		var config := Calibration.get_config(category, asset_id)
		var run_hint := str(config.get("run_anim", "run"))
		play_anim_fuzzy(instance, [run_hint, "walk", "move", "idle", "fly", "hover"])

	print("[AssetLoader] Loaded %s/%s from %s (bounds=%s)" % [category, asset_id, resolved_path, bounds.size])
	return true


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


static func _ensure_weapon_mesh_tangents(root: Node, source_path: String) -> void:
	for mesh_inst in _get_mesh_instances(root):
		var source_mesh := mesh_inst.mesh as ArrayMesh
		if source_mesh == null:
			continue

		var cache_key := "%s::%d" % [source_path, source_mesh.get_instance_id()]
		var cached_mesh := _weapon_mesh_cache.get(cache_key) as ArrayMesh
		if cached_mesh != null:
			mesh_inst.mesh = cached_mesh
			continue

		var needs_rebuild := false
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
			var surface_arrays: Array = source_mesh.surface_get_arrays(surface_index)
			var normal_data: Variant = surface_arrays[Mesh.ARRAY_NORMAL]
			var uv_data: Variant = surface_arrays[Mesh.ARRAY_TEX_UV]
			var tangent_data: Variant = surface_arrays[Mesh.ARRAY_TANGENT]
			var has_normals: bool = typeof(normal_data) == TYPE_PACKED_VECTOR3_ARRAY and not normal_data.is_empty()
			var has_uvs: bool = typeof(uv_data) == TYPE_PACKED_VECTOR2_ARRAY and not uv_data.is_empty()
			var has_tangents: bool = typeof(tangent_data) == TYPE_PACKED_FLOAT32_ARRAY and not tangent_data.is_empty()

			var surface_tool := SurfaceTool.new()
			surface_tool.create_from(source_mesh, surface_index)
			if not has_normals:
				surface_tool.generate_normals()
			if has_uvs and not has_tangents:
				surface_tool.generate_tangents()
			rebuilt_mesh = surface_tool.commit(rebuilt_mesh)
			var new_surface_index := rebuilt_mesh.get_surface_count() - 1
			rebuilt_mesh.surface_set_material(new_surface_index, source_mesh.surface_get_material(surface_index))

		rebuilt_mesh.custom_aabb = source_mesh.custom_aabb
		_weapon_mesh_cache[cache_key] = rebuilt_mesh
		mesh_inst.mesh = rebuilt_mesh
		print("[AssetLoader] Generated missing normals/tangents: %s surface(s)=%d" % [mesh_inst.name, rebuilt_mesh.get_surface_count()])


static func _enhance_weapon_glb_materials(root: Node) -> void:
	var worn_texture: Texture2D = load("res://assets/textures/weapons/gunmetal_worn.png") as Texture2D if ResourceLoader.exists("res://assets/textures/weapons/gunmetal_worn.png") else null
	var normal_texture: Texture2D = load("res://assets/textures/weapons/gunmetal_normal.png") as Texture2D if ResourceLoader.exists("res://assets/textures/weapons/gunmetal_normal.png") else null

	var fallback_material := StandardMaterial3D.new()
	fallback_material.albedo_color = Color(0.32, 0.34, 0.35)
	fallback_material.albedo_texture = worn_texture
	fallback_material.normal_enabled = normal_texture != null
	fallback_material.normal_texture = normal_texture
	fallback_material.normal_scale = 0.85
	fallback_material.metallic = 0.78
	fallback_material.roughness = 0.48
	fallback_material.uv1_triplanar = true
	fallback_material.uv1_scale = Vector3(2.0, 2.0, 2.0)
	fallback_material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC

	for mesh_inst in _get_mesh_instances(root):
		mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if mesh_inst.mesh == null:
			continue
		for surface_index in range(mesh_inst.mesh.get_surface_count()):
			var active_material := mesh_inst.get_active_material(surface_index)
			if active_material is BaseMaterial3D:
				var source_material := active_material as BaseMaterial3D
				if source_material.albedo_texture != null:
					var enhanced_material := source_material.duplicate() as BaseMaterial3D
					enhanced_material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
					if enhanced_material.normal_texture != null:
						enhanced_material.normal_enabled = true
						enhanced_material.normal_scale = 1.45
					enhanced_material.metallic = clampf(maxf(enhanced_material.metallic, 0.78), 0.0, 1.0)
					enhanced_material.metallic_specular = 0.65
					enhanced_material.roughness = clampf(minf(enhanced_material.roughness, 0.82), 0.35, 0.88)
					if worn_texture != null:
						enhanced_material.detail_enabled = true
						enhanced_material.detail_blend_mode = BaseMaterial3D.DETAIL_BLEND_MODE_MUL
						enhanced_material.detail_uv_layer = BaseMaterial3D.DETAIL_UV_1
						enhanced_material.detail_albedo = worn_texture
						if normal_texture != null:
							enhanced_material.detail_normal = normal_texture
						enhanced_material.albedo_color = Color(1.08, 1.08, 1.06)
					enhanced_material.rim_enabled = true
					enhanced_material.rim = 0.22
					enhanced_material.rim_tint = 0.45
					mesh_inst.set_surface_override_material(surface_index, enhanced_material)
				else:
					mesh_inst.set_surface_override_material(surface_index, fallback_material)
			else:
				mesh_inst.set_surface_override_material(surface_index, fallback_material)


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


static func load_audio(asset_id: String) -> AudioStream:
	for extension in ["ogg", "wav", "mp3"]:
		var path := "res://assets/audio/%s.%s" % [asset_id, extension]
		if ResourceLoader.exists(path):
			return load(path) as AudioStream
	return null
