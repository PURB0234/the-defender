extends RefCounted

# Optional external asset loader. Procedural visuals/audio remain the fallback.
# Expected folders:
#   res://assets/models/enemies/<asset_id>.glb
#   res://assets/models/weapons/<asset_id>.glb
#   res://assets/audio/<sound_id>.(ogg|wav|mp3)

static func try_add_model(parent: Node3D, category: String, asset_id: String, model_scale: float = 1.0) -> bool:
	var path := "res://assets/models/%s/%s.glb" % [category, asset_id]
	if not ResourceLoader.exists(path):
		return false
	var packed := load(path) as PackedScene
	if packed == null:
		push_warning("Model asset gagal dimuat: %s" % path)
		return false
	var instance := packed.instantiate()
	if instance == null:
		return false
	parent.add_child(instance)
	instance.scale = Vector3.ONE * model_scale
	_play_first_animation(instance)
	return true

static func load_audio(asset_id: String) -> AudioStream:
	for extension in ["ogg", "wav", "mp3"]:
		var path := "res://assets/audio/%s.%s" % [asset_id, extension]
		if ResourceLoader.exists(path):
			return load(path) as AudioStream
	return null

static func _play_first_animation(root: Node) -> void:
	var pending: Array[Node] = [root]
	while not pending.is_empty():
		var current: Node = pending.pop_back()
		if current is AnimationPlayer:
			var player := current as AnimationPlayer
			var animations := player.get_animation_list()
			if not animations.is_empty():
				player.play(animations[0])
		for child in current.get_children():
			pending.append(child)
