extends RefCounted

# Runtime helpers khusus Dual AA-Cannon.
# Damage/proximity/splash tetap ditangani resolver bersama yang sudah ada.

static func update_recoil(player: Variant, delta: float) -> void:
	player._dual_left_recoil = lerpf(player._dual_left_recoil, 0.0, clampf(delta * 13.5, 0.0, 1.0))
	player._dual_right_recoil = lerpf(player._dual_right_recoil, 0.0, clampf(delta * 13.5, 0.0, 1.0))
	if is_instance_valid(player._dual_barrel_left):
		player._dual_barrel_left.position = player._dual_barrel_left_base_pos + player._dual_barrel_recoil_axis * player._dual_left_recoil
	if is_instance_valid(player._dual_barrel_right):
		player._dual_barrel_right.position = player._dual_barrel_right_base_pos + player._dual_barrel_recoil_axis * player._dual_right_recoil

static func prepare_shot(player: Variant) -> void:
	var fired_left: bool = player._dual_barrel_next_left
	var selected_muzzle_pos: Vector3 = player._muzzle_left_pos if fired_left else player._muzzle_right_pos
	player.muzzle_point.global_position = player.weapon_mount.to_global(selected_muzzle_pos)
	if fired_left:
		player._dual_left_recoil = player._dual_barrel_kick_amount
	else:
		player._dual_right_recoil = player._dual_barrel_kick_amount
	player._dual_barrel_next_left = not player._dual_barrel_next_left
