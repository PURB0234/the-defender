extends RefCounted

const Calibration = preload("res://scripts/model_calibration.gd")

# Optional GLB loader. Missing/invalid assets safely retain the procedural fallback.
static func try_add_model(parent: Node3D, category: String, asset_id: String, model_scale: float = 1.0) -> bool:
	var path := "res://assets/models/%s/%s.glb" % [category, asset_id]
	if not ResourceLoader.exists(path):
		path = "res://assets/models/%s/%s.gltf" % [category, asset_id]
	if not ResourceLoader.exists(path):
		return false
	var packed := load(path) as PackedScene
	if packed == null:
		push_warning("Model asset gagal dimuat: %s" % path)
		return false
	var instance := packed.instantiate() as Node3D
	if instance == null:
		push_warning("Root model harus Node3D: %s" % path)
		return false
	instance.name = "ExternalModel_%s" % asset_id
	parent.add_child(instance)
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
			muzzle.position = Vector3(bounds.position.x + bounds.size.x * 0.5, bounds.position.y + bounds.size.y * 0.5, bounds.position.z - bounds.size.z * 0.035)
		instance.add_child(muzzle)
	if category == "enemies":
		var config := Calibration.get_config(category, asset_id)
		var run_hint := str(config.get("run_anim", "run"))
		play_anim_fuzzy(instance, [run_hint, "walk", "move", "idle", "fly", "hover"])
	return true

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
	var found := root.find_child("MuzzlePoint", true, false)
	return found as Marker3D if found is Marker3D else null

static func load_audio(asset_id: String) -> AudioStream:
	for extension in ["ogg", "wav", "mp3"]:
		var path := "res://assets/audio/%s.%s" % [asset_id, extension]
		if ResourceLoader.exists(path):
			return load(path) as AudioStream
	return null
