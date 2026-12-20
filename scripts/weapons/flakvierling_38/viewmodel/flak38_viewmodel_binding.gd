extends RefCounted

# Flakvierling-only cached viewmodel binding.
# PlayerBunker remains the coordinator; the shared builder still constructs
# both Flakvierling and Dual AA viewmodels.

static func bind_cached_entry(player: Variant, entry: Dictionary, vm_root: Node3D, weapon_id: String) -> void:
	player._flak_barrels.assign(entry.get("flak_barrels", []))
	player._flak_muzzles.assign(entry.get("flak_muzzles", []))
	player._flak_flash_rigs.assign(entry.get("flak_flash_rigs", []))
	player._flak_barrel_base_positions.assign(entry.get("flak_barrel_base_positions", []))
	player._flak_recoil_offsets.assign(entry.get("flak_recoil_offsets", []))
	player._flak_barrel_velocities.assign(entry.get("flak_barrel_velocities", []))
	player._flak_vm_root = vm_root if weapon_id == "flakvierling_38" else null
	player._flak_vm_base_position = vm_root.position
	player._flak_vm_base_rotation = vm_root.rotation
	player._flak_barrel_next_index = 0
	if weapon_id == "flakvierling_38" and not player._flak_muzzles.is_empty():
		player.muzzle_point.global_position = player._flak_muzzles[0].global_position
