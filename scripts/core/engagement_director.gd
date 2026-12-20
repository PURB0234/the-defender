extends RefCounted

# ==============================================================================
# CORE — AI ENGAGEMENT DIRECTOR (ROTASI ATTACK TOKEN PER KATEGORI MUSUH)
# ==============================================================================

const EnemyScript = preload("res://scripts/enemy.gd")

var _enemy_refs: Array[WeakRef] = []
var _rotation_timer: float = 0.0
var _poll_timer: float = 0.0
var _cursors: Dictionary = {}

func reset() -> void:
	_enemy_refs.clear()
	_rotation_timer = 0.0
	_poll_timer = 0.0
	_cursors.clear()

func register_enemy(enemy: Node3D) -> void:
	if not is_instance_valid(enemy):
		return
	_enemy_refs.append(weakref(enemy))
	if enemy.has_method("set_attack_token"):
		enemy.call("set_attack_token", false)

func unregister_enemy(enemy: Node3D) -> void:
	if not is_instance_valid(enemy):
		return
	if enemy.has_method("set_attack_token"):
		enemy.call("set_attack_token", false)
	for i in range(_enemy_refs.size() - 1, -1, -1):
		var target: Object = _enemy_refs[i].get_ref()
		if target == null or target == enemy:
			_enemy_refs.remove_at(i)
	_rotation_timer = 0.0

func update(delta: float) -> void:
	_poll_timer -= delta
	if _poll_timer > 0.0:
		return
	_poll_timer = 0.30
	_rotation_timer -= 0.30
	if _rotation_timer > 0.0:
		return
	_rotation_timer = randf_range(1.6, 2.8)

	var groups: Dictionary = {
		"infantry": [],
		"ground": [],
		"air": [],
		"boat": []
	}
	for i in range(_enemy_refs.size() - 1, -1, -1):
		var enemy_obj: Object = _enemy_refs[i].get_ref()
		if not is_instance_valid(enemy_obj) or not (enemy_obj is Node3D):
			_enemy_refs.remove_at(i)
			continue
		var enemy := enemy_obj as Node3D
		if enemy.get("_is_dead") == true:
			continue
		var enemy_type_value: Variant = enemy.get("enemy_type")
		var category := "infantry"
		match int(enemy_type_value):
			EnemyScript.EnemyType.SHERMAN:
				category = "ground"
			EnemyScript.EnemyType.HELICOPTER, EnemyScript.EnemyType.BOSS_JET:
				category = "air"
			EnemyScript.EnemyType.LANDING_CRAFT:
				category = "boat"
			_:
				category = "infantry"
		var category_group: Array = groups[category]
		category_group.append(enemy)
		groups[category] = category_group

	var quotas: Dictionary = {"infantry": 5, "ground": 2, "air": 2, "boat": 1}
	var cat_names: Array[String] = ["infantry", "ground", "air", "boat"]
	for category_name: String in cat_names:
		var category_enemies: Array = groups[category_name]
		var group_size := category_enemies.size()
		if group_size == 0:
			continue
		var cursor := posmod(int(_cursors.get(category_name, 0)), group_size)
		var allowed_count: int = mini(int(quotas[category_name]), group_size)
		if category_name == "air":
			var reserved: Dictionary = {}
			var reserved_count := 0
			for candidate_value in category_enemies:
				var candidate := candidate_value as Node3D
				if candidate.has_method("is_in_attack_state") and candidate.call("is_in_attack_state") == true:
					reserved[candidate.get_instance_id()] = true
					reserved_count += 1
					candidate.call("set_attack_token", true)
			var free_slots := maxi(0, allowed_count - reserved_count)
			for offset in range(group_size):
				var enemy := category_enemies[(cursor + offset) % group_size] as Node3D
				if reserved.has(enemy.get_instance_id()):
					continue
				var eligible: bool = not enemy.has_method("can_receive_attack_token") or enemy.call("can_receive_attack_token") == true
				var allowed := free_slots > 0 and eligible
				if enemy.has_method("set_attack_token"):
					enemy.call("set_attack_token", allowed)
				if allowed:
					free_slots -= 1
		else:
			for offset in range(group_size):
				var enemy := category_enemies[(cursor + offset) % group_size] as Node3D
				var allowed := offset < allowed_count
				if enemy.has_method("set_attack_token"):
					enemy.call("set_attack_token", allowed)
		_cursors[category_name] = (cursor + allowed_count) % group_size
