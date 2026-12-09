extends RefCounted

const Calibration = preload("res://scripts/model_calibration.gd")

const WEAPON_ALIASES := {
	"dual_autocannon": ["dual_aa_cannon", "dual-autocannon", "autocannon", "aa_cannon", "bofors"],
	"lmg": ["m249", "m249_saw", "machine_gun"],
	"minigun": ["m134", "gatling"],
	"missile": ["javelin", "launcher", "rocket_launcher"]
}

# Optional external model loader. Missing or invalid assets retain the procedural fallback.
static func try_add_model(parent: Node3D, category: String, asset_id: String, model_scale: float = 1.0) -> bool:
	var resolved_path := _resolve_model_path(category, asset_id)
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
		var fallback_material := StandardMaterial3D.new()
		fallback_material.albedo_color = Color(0.28, 0.30, 0.32)
		fallback_material.metallic = 0.65
		fallback_material.roughness = 0.42
		for mesh_inst in _get_mesh_instances(instance):
			mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if mesh_inst.get_active_material(0) == null:
				mesh_inst.material_override = fallback_material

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
