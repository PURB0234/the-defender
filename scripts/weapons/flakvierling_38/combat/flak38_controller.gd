extends RefCounted

const PlayerViewmodelBuilder = preload("res://scripts/player/viewmodel/player_viewmodel_builder.gd")

# Runtime helpers khusus Flakvierling 38.
# PlayerBunker tetap menjadi pemilik state; modul ini hanya menjalankan
# operasi barrel recoil, sway, dan pemilihan muzzle yang sudah ada.

static func apply_mouse_motion(player: Variant, relative: Vector2, sens: float) -> void:
	player._aim_target_yaw -= relative.x * sens
	player._aim_target_pitch = clampf(player._aim_target_pitch - relative.y * sens, deg_to_rad(-65.0), deg_to_rad(65.0))
	player._flak_sway_target.y = clampf(-relative.x * 0.00095, deg_to_rad(-2.2), deg_to_rad(2.2))
	player._flak_sway_target.x = clampf(relative.y * 0.00085, deg_to_rad(-2.2), deg_to_rad(2.2))
	player._flak_sway_target.z = clampf(-relative.x * 0.00055, deg_to_rad(-1.5), deg_to_rad(1.5))

static func update_aim(player: Variant, delta: float) -> void:
	var traverse_speed: float = 16.0 if player.is_zoomed else 20.0
	var follow := 1.0 - exp(-traverse_speed * delta)
	var yaw_error := wrapf(player._aim_target_yaw - player.yaw_rad, -PI, PI)
	var pitch_error: float = player._aim_target_pitch - player.pitch_rad
	var previous_yaw: float = player.yaw_rad
	var previous_pitch: float = player.pitch_rad
	player.yaw_rad += yaw_error * follow
	player.pitch_rad = clampf(player.pitch_rad + pitch_error * follow, deg_to_rad(-65.0), deg_to_rad(65.0))
	player._aim_yaw_velocity = wrapf(player.yaw_rad - previous_yaw, -PI, PI) / maxf(delta, 0.0001)
	player._aim_pitch_velocity = (player.pitch_rad - previous_pitch) / maxf(delta, 0.0001)
	if absf(yaw_error) < 0.0008 and absf(player._aim_yaw_velocity) < 0.004:
		player.yaw_rad = player._aim_target_yaw
		player._aim_yaw_velocity = 0.0
	if absf(pitch_error) < 0.0008 and absf(player._aim_pitch_velocity) < 0.004:
		player.pitch_rad = player._aim_target_pitch
		player._aim_pitch_velocity = 0.0
	player.yaw_pivot.rotation.y = player.yaw_rad
	var lag_limit := deg_to_rad(0.35 if player.is_zoomed else 0.8)
	var desired_lag_yaw := clampf(-player._aim_yaw_velocity * 0.0045, -lag_limit, lag_limit)
	var desired_lag_pitch := clampf(player._aim_pitch_velocity * 0.0045, -lag_limit, lag_limit)
	var lag_follow := 1.0 - exp(-18.0 * delta)
	player._visual_lag_yaw = lerpf(player._visual_lag_yaw, desired_lag_yaw, lag_follow)
	player._visual_lag_pitch = lerpf(player._visual_lag_pitch, desired_lag_pitch, lag_follow)

static func update_ads_mount(player: Variant, ads_curve: float) -> void:
	player.weapon_mount.position.x = player._base_mount_pos.x
	player.weapon_mount.position.y = player._base_mount_pos.y + sin(ads_curve * PI) * -0.015
	player.weapon_mount.position.z = player._base_mount_pos.z
	if is_instance_valid(player._dual_aa_sight_point):
		player._dual_aa_sight_local_pos = player.weapon_mount.to_local(player._dual_aa_sight_point.global_position)
		var desired_sight_mount_pos: Vector3 = PlayerViewmodelBuilder.FLAK38_ADS_SIGHT_TARGET - player._dual_aa_sight_local_pos
		player.weapon_mount.position = player._base_mount_pos.lerp(desired_sight_mount_pos, ads_curve)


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
