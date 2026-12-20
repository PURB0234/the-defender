@tool
extends RefCounted

# ==============================================================================
# ASSET LOADER — MODEL RESOLUTION, PACKED SCENE CACHE, MARKERS & AUDIO LOADER
# ==============================================================================

const DEBUG_LOGS: bool = false

const Calibration = preload("res://scripts/model_calibration.gd")
const WeaponGlbEnhancer = preload("res://scripts/assets/weapon_glb_enhancer.gd")
const DualAAGlbProcessor = preload("res://scripts/weapons/dual_aa/dual_aa_glb_processor.gd")

static var _packed_scene_cache: Dictionary = {}
static var _packed_scene_mtime_cache: Dictionary = {}

const WEAPON_ALIASES := {
	"dual_autocannon": ["dual_aa_cannon", "dual-autocannon", "autocannon", "aa_cannon", "bofors"]
}

static func clear_runtime_caches() -> void:
	_packed_scene_cache.clear()
	_packed_scene_mtime_cache.clear()
	WeaponGlbEnhancer.clear_caches()

# Optional external model loader. Missing or invalid assets retain the procedural fallback.
static func try_add_model(parent: Node3D, category: String, asset_id: String, model_scale: float = 1.0) -> bool:
	var resolved_path: String = _resolve_model_path(category, asset_id)
	if category == "weapons" and not Calibration.is_external_enabled(category, asset_id):
		return false
	if resolved_path.is_empty():
		return false

	var instance: Node3D = null
	var load_reason: String = ""
	var packed_scene: PackedScene = _get_cached_packed_scene(resolved_path)
	if packed_scene != null:
		instance = packed_scene.instantiate() as Node3D
		if instance == null:
			load_reason = "Cached PackedScene root is not Node3D"
	elif FileAccess.file_exists(resolved_path):
		if category == "enemies" and asset_id == "helicopter":
			load_reason = "helicopter.glb must load from its imported PackedScene; runtime repacking is disabled"
		else:
			var doc := GLTFDocument.new()
			var state := GLTFState.new()
			var abs_path: String = ProjectSettings.globalize_path(resolved_path)
			var gltf_error: Error = doc.append_from_file(abs_path, state)
			if gltf_error == OK:
				var generated: Node3D = doc.generate_scene(state) as Node3D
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
			WeaponGlbEnhancer.disable_weapon_mesh_shadows(instance)
		else:
			WeaponGlbEnhancer.ensure_weapon_mesh_tangents(instance, resolved_path, asset_id == "dual_autocannon", DEBUG_LOGS)
			WeaponGlbEnhancer.enhance_weapon_glb_materials(instance)

	var bounds: AABB = Calibration.calibrate_instance(instance, category, asset_id, model_scale)
	if category == "weapons" and asset_id == "dual_autocannon":
		var calibrated_bottom_y: float = instance.position.y + bounds.position.y * instance.scale.y
		print("[DualAA] source AABB min_y=%.5f | fit_scale=%.5f | calibrated local bottom=%.5f" % [
			bounds.position.y, instance.scale.y, calibrated_bottom_y
		])
	if category == "weapons" and asset_id == "flakvierling_38":
		WeaponGlbEnhancer.prepare_flakvierling_viewmodel(instance)
	if category == "weapons" and asset_id == "dual_autocannon":
		DualAAGlbProcessor.attach_clean_sights(instance)
	if category != "vehicles":
		_fit_parent_collision(parent, bounds, instance)
	if category == "weapons" and bounds.size.length() > 0.001:
		var muzzle := Marker3D.new()
		muzzle.name = "MuzzlePoint"
		var config: Dictionary = Calibration.get_config(category, asset_id)
		var configured_offset: Vector3 = config.get("muzzle_offset", Vector3.ZERO) as Vector3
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
		var config: Dictionary = Calibration.get_config(category, asset_id)
		var run_hint: String = str(config.get("run_anim", "run"))
		play_anim_fuzzy(instance, [run_hint, "walk", "move", "idle", "fly", "hover"])

	if DEBUG_LOGS:
		print("[AssetLoader] Loaded %s/%s from %s (bounds=%s)" % [category, asset_id, resolved_path, bounds.size])
	return true

static func set_flakvierling_first_person_mode(model_root: Node, is_first_person: bool) -> void:
	WeaponGlbEnhancer.set_flakvierling_first_person_mode(model_root, is_first_person)

static func _get_cached_packed_scene(path: String) -> PackedScene:
	if not ResourceLoader.exists(path):
		_packed_scene_cache.erase(path)
		_packed_scene_mtime_cache.erase(path)
		return null

	var current_mtime: int = FileAccess.get_modified_time(path)
	var cached: PackedScene = _packed_scene_cache.get(path) as PackedScene
	if cached != null:
		if not Engine.is_editor_hint():
			return cached
		var cached_mtime: int = int(_packed_scene_mtime_cache.get(path, -1))
		if cached_mtime == current_mtime and current_mtime > 0:
			return cached
		_packed_scene_cache.erase(path)
		_packed_scene_mtime_cache.erase(path)

	var loaded_resource: Resource = ResourceLoader.load(
		path, "", ResourceLoader.CACHE_MODE_REPLACE
	)
	if loaded_resource == null:
		loaded_resource = ResourceLoader.load(path)
	var packed: PackedScene = loaded_resource as PackedScene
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
	var raw_aliases: Array = WEAPON_ALIASES.get(asset_id.to_lower(), [])
	for alias in raw_aliases:
		var alias_str: String = str(alias)
		if not candidates.has(alias_str):
			candidates.append(alias_str)

	for folder in folders:
		for candidate in candidates:
			for extension in [".glb", ".gltf"]:
				var exact_path: String = str(folder) + str(candidate) + str(extension)
				if FileAccess.file_exists(exact_path):
					return exact_path

		var dir: DirAccess = DirAccess.open(folder)
		if dir == null:
			continue
		var files: PackedStringArray = dir.get_files()
		for candidate in candidates:
			for extension in [".glb", ".gltf"]:
				var expected: String = (str(candidate) + str(extension)).to_lower()
				for file_name in files:
					if file_name.to_lower() == expected:
						return folder + file_name
	return ""

static func _fit_parent_collision(model_parent: Node3D, bounds: AABB, instance: Node3D) -> void:
	if bounds.size.length() <= 0.001 or model_parent.get_parent() == null:
		return
	var collider: CollisionShape3D = model_parent.get_parent().get_node_or_null("CollisionShape3D") as CollisionShape3D
	if collider == null:
		return
	var scaled_size: Vector3 = bounds.size * instance.scale.abs()
	var scaled_position: Vector3 = bounds.position * instance.scale + instance.position
	var shape := BoxShape3D.new()
	shape.size = Vector3(maxf(0.25, scaled_size.x * 1.08), maxf(0.25, scaled_size.y * 1.08), maxf(0.25, scaled_size.z * 1.08))
	collider.shape = shape
	collider.position = scaled_position + scaled_size * 0.5

static func play_anim_fuzzy(root: Node, hints: Array[String]) -> bool:
	for node in root.find_children("*", "AnimationPlayer", true, false):
		var player: AnimationPlayer = node as AnimationPlayer
		for animation_name in player.get_animation_list():
			var key: String = str(animation_name).to_lower()
			for hint in hints:
				if key.contains(hint.to_lower()):
					player.play(animation_name)
					return true
	return false

static func rotate_model_components(root: Node, delta: float) -> void:
	for node in root.find_children("*", "Node3D", true, false):
		var key: String = node.name.to_lower()
		if key.contains("rotor") or key.contains("blade") or key.contains("prop"):
			(node as Node3D).rotate_y(delta * 24.0)

static func find_muzzle(root: Node) -> Marker3D:
	# Search newest ExternalModel_* children first; ignore nodes already queued for deletion.
	var children: Array[Node] = root.get_children()
	for index in range(children.size() - 1, -1, -1):
		var child: Node = children[index]
		if not is_instance_valid(child) or child.is_queued_for_deletion():
			continue
		if not str(child.name).begins_with("ExternalModel_"):
			continue
		var found: Node = child.find_child("MuzzlePoint", true, false)
		if found is Marker3D and not found.is_queued_for_deletion():
			return found as Marker3D
	# Compatibility fallback for older/custom model hierarchies.
	for child in children:
		if not is_instance_valid(child) or child.is_queued_for_deletion():
			continue
		var found: Node = child.find_child("MuzzlePoint", true, false)
		if found is Marker3D and not found.is_queued_for_deletion():
			return found as Marker3D
	return null

static func find_named_marker(root: Node, marker_name: String) -> Marker3D:
	if not is_instance_valid(root):
		return null
	var found: Node = root.find_child(marker_name, true, false)
	if found is Marker3D and not found.is_queued_for_deletion():
		return found as Marker3D
	return null

static func load_audio(asset_id: String) -> AudioStream:
	for extension in ["ogg", "wav", "mp3"]:
		var path: String = "res://assets/audio/%s.%s" % [asset_id, extension]
		if ResourceLoader.exists(path):
			return load(path) as AudioStream
	return null
