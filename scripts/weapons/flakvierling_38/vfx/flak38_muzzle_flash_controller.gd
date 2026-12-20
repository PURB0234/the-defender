extends RefCounted

# Flakvierling-only muzzle flash routing.
# Shared muzzle light/timer and non-Flak weapon effects remain owned by PlayerBunker.

static func show_shot_flash(player: Variant, weapon_id: String, flash_roll: float) -> bool:
	if weapon_id != "flakvierling_38":
		return false

	if player._flak_flash_rigs.size() == 4:
		player.muzzle_flash.visible = false
		if is_instance_valid(player._heavy_aa_muzzle_flash):
			player._heavy_aa_muzzle_flash.visible = false
		var active_flash: Node3D = player._flak_flash_rigs[player._flak_last_fired_index]
		if is_instance_valid(active_flash):
			active_flash.visible = true
			active_flash.scale = Vector3(randf_range(0.85, 1.15), randf_range(0.85, 1.15), randf_range(0.85, 1.25))
			active_flash.rotation.z = flash_roll
		return true

	if is_instance_valid(player._heavy_aa_muzzle_flash):
		player.muzzle_flash.visible = false
		player._heavy_aa_muzzle_flash.visible = true
		player._heavy_aa_flash_base_scale = Vector3.ONE * randf_range(0.85, 1.25)
		player._heavy_aa_muzzle_flash.scale = player._heavy_aa_flash_base_scale
		player._heavy_aa_muzzle_flash.rotation.z = flash_roll
		return true

	return false

static func hide_flash_rigs(player: Variant) -> void:
	var hidden: Dictionary = {}
	# Hide the active array and every cached Flakvierling rig. The active array
	# is reassigned during weapon changes, while cached viewmodels stay alive.
	for flak_flash in player._flak_flash_rigs:
		_hide_flash_node(flak_flash, hidden)
	for entry_variant in player._viewmodel_cache.values():
		if typeof(entry_variant) != TYPE_DICTIONARY:
			continue
		var entry: Dictionary = entry_variant
		var cached_rigs: Array = entry.get("flak_flash_rigs", [])
		for flak_flash in cached_rigs:
			_hide_flash_node(flak_flash, hidden)

static func _hide_flash_node(flak_flash: Variant, hidden: Dictionary) -> void:
	if not is_instance_valid(flak_flash):
		return
	var instance_id: int = flak_flash.get_instance_id()
	if hidden.has(instance_id):
		return
	hidden[instance_id] = true
	flak_flash.visible = false
	flak_flash.scale = Vector3.ONE

static func clear_all_flash(player: Variant) -> void:
	hide_flash_rigs(player)
	if is_instance_valid(player.muzzle_flash):
		player.muzzle_flash.visible = false
	if is_instance_valid(player._heavy_aa_muzzle_flash):
		player._heavy_aa_muzzle_flash.visible = false
	if is_instance_valid(player.muzzle_light):
		player.muzzle_light.light_energy = 0.0
	player._muzzle_flash_timer = 0.0
