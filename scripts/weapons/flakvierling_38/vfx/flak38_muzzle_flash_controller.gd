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
	for flak_flash in player._flak_flash_rigs:
		if is_instance_valid(flak_flash):
			flak_flash.visible = false
