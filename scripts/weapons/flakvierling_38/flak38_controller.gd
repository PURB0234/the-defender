extends RefCounted

# Runtime helpers khusus Flakvierling 38.
# PlayerBunker tetap menjadi pemilik state; modul ini hanya menjalankan
# operasi barrel recoil, sway, dan pemilihan muzzle yang sudah ada.

static func update_recoil_and_sway(player: Variant, delta: float, ads_curve: float) -> void:
	var ads_damping: float = lerpf(1.0, 0.2, ads_curve)
	player._flak_sway = player._flak_sway.lerp(player._flak_sway_target, 1.0 - exp(-17.0 * delta))
	player._flak_sway_target = player._flak_sway_target.lerp(Vector3.ZERO, 1.0 - exp(-8.0 * delta))
	player._flak_sway.x = clampf(player._flak_sway.x, deg_to_rad(-2.2), deg_to_rad(2.2))
	player._flak_sway.y = clampf(player._flak_sway.y, deg_to_rad(-2.2), deg_to_rad(2.2))
	player._flak_sway.z = clampf(player._flak_sway.z, deg_to_rad(-1.5), deg_to_rad(1.5))
	for i in range(player._flak_barrels.size()):
		var barrel_accel: float = -260.0 * player._flak_recoil_offsets[i] - 22.0 * player._flak_barrel_velocities[i]
		player._flak_barrel_velocities[i] += barrel_accel * delta
		player._flak_recoil_offsets[i] += player._flak_barrel_velocities[i] * delta
		if absf(player._flak_recoil_offsets[i]) < 0.0005 and absf(player._flak_barrel_velocities[i]) < 0.005:
			player._flak_recoil_offsets[i] = 0.0
			player._flak_barrel_velocities[i] = 0.0
		if is_instance_valid(player._flak_barrels[i]):
			player._flak_barrels[i].position = player._flak_barrel_base_positions[i] + Vector3(0.0, 0.0, player._flak_recoil_offsets[i])
	if is_instance_valid(player._flak_vm_root):
		player._flak_vm_root.position = player._flak_vm_base_position
		player._flak_vm_root.rotation = player._flak_vm_base_rotation + Vector3(
			player._visual_lag_pitch + player._flak_sway.x * ads_damping,
			player._visual_lag_yaw + player._flak_sway.y * ads_damping,
			player._flak_sway.z * ads_damping
		)

static func settle_sway(player: Variant, delta: float) -> void:
	player._flak_sway = player._flak_sway.lerp(Vector3.ZERO, 1.0 - exp(-16.0 * delta))
	player._flak_sway_target = Vector3.ZERO
	if is_instance_valid(player._flak_vm_root):
		player._flak_vm_root.position = player._flak_vm_base_position
		player._flak_vm_root.rotation = player._flak_vm_base_rotation

static func prepare_shot(player: Variant) -> void:
	if player._flak_barrels.is_empty() or player._flak_muzzles.size() != player._flak_barrels.size():
		return
	var flak_index: int = player._flak_barrel_next_index % player._flak_barrels.size()
	player._flak_last_fired_index = flak_index
	player._flak_recoil_offsets[flak_index] = 0.17
	player._flak_barrel_velocities[flak_index] = 0.0
	player._flak_barrels[flak_index].position = player._flak_barrel_base_positions[flak_index] + Vector3(0.0, 0.0, 0.17)
	var active_muzzle: Node3D = player._flak_muzzles[flak_index]
	player.muzzle_point.global_position = active_muzzle.global_position
	player._flak_barrel_next_index = (player._flak_barrel_next_index + 1) % player._flak_barrels.size()
