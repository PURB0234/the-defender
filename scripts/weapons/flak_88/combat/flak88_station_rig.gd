extends RefCounted

# ==============================================================================
# 8.8 CM FLAK 36 — MODEL NODE RESOLVER, RANGEFINDER, PLAYER SYNC & CASING EJECT
# ==============================================================================

static func resolve_model_nodes(emplacement: Node3D) -> Dictionary:
	var result: Dictionary = {
		"turret_pivot": null,
		"elevation_pivot": null,
		"recoil_pivot": null,
		"muzzle_marker": null,
		"sight_anchor": null,
		"turret_base_rotation": Vector3.ZERO,
		"elevation_base_rotation": Vector3.ZERO,
		"recoil_base_position": Vector3.ZERO,
	}
	if not is_instance_valid(emplacement):
		return result
	var model_root: Node3D = emplacement.find_child("Flak88ModelRoot", true, false) as Node3D
	if not is_instance_valid(model_root):
		return result

	var turret_pivot: Node3D = model_root.find_child("Turret_Pivot", true, false) as Node3D
	var elevation_pivot: Node3D = model_root.find_child("Gun_Elevation_Pivot", true, false) as Node3D
	var recoil_pivot: Node3D = model_root.find_child("Barrel_Recoil_Pivot", true, false) as Node3D
	var muzzle_marker: Node3D = model_root.find_child("Muzzle_88mm", true, false) as Node3D
	var sight_anchor: Node3D = model_root.find_child("Aim_Sight_Camera", true, false) as Node3D

	if is_instance_valid(sight_anchor) and is_instance_valid(elevation_pivot) and not elevation_pivot.is_ancestor_of(sight_anchor):
		sight_anchor.reparent(elevation_pivot, true)

	for mesh_node in model_root.find_children("*", "MeshInstance3D", true, false):
		(mesh_node as MeshInstance3D).layers = 2

	result["turret_pivot"] = turret_pivot
	result["elevation_pivot"] = elevation_pivot
	result["recoil_pivot"] = recoil_pivot
	result["muzzle_marker"] = muzzle_marker
	result["sight_anchor"] = sight_anchor
	if is_instance_valid(turret_pivot):
		result["turret_base_rotation"] = turret_pivot.rotation
	if is_instance_valid(elevation_pivot):
		result["elevation_base_rotation"] = elevation_pivot.rotation
	if is_instance_valid(recoil_pivot):
		result["recoil_base_position"] = recoil_pivot.position
	return result

static func query_rangefinder_m(world: World3D, muzzle_marker: Node3D) -> float:
	if world == null or not is_instance_valid(muzzle_marker):
		return 0.0
	var space_state: PhysicsDirectSpaceState3D = world.direct_space_state
	if space_state == null:
		return 0.0
	var origin: Vector3 = muzzle_marker.global_position
	var fwd: Vector3 = (-muzzle_marker.global_transform.basis.z).normalized()
	var ray_to: Vector3 = origin + fwd * 500.0
	var q := PhysicsRayQueryParameters3D.create(origin, ray_to, 3)
	var res: Dictionary = space_state.intersect_ray(q)
	return origin.distance_to(res["position"] as Vector3) if not res.is_empty() else 0.0

static func sync_player_pose(
	player: Node3D,
	turret_pivot: Node3D,
	elevation_pivot: Node3D,
	scoped: bool,
	recoil_offset: Vector3,
	shake_angles: Vector3
) -> void:
	if not is_instance_valid(player) or not is_instance_valid(turret_pivot):
		return
	var hip_kick_yaw: float = 0.0 if scoped else (recoil_offset.y + shake_angles.y) * 0.45
	var hip_kick_pitch: float = 0.0 if scoped else (recoil_offset.x + shake_angles.x) * 0.45
	var player_yaw: float = turret_pivot.global_rotation.y + hip_kick_yaw
	player.set("yaw_rad", player_yaw)
	player.set("_aim_target_yaw", player_yaw)
	var player_yaw_pivot: Node3D = player.get("yaw_pivot") as Node3D
	if is_instance_valid(player_yaw_pivot):
		player_yaw_pivot.rotation.y = player_yaw
	if is_instance_valid(elevation_pivot):
		var player_pitch: float = elevation_pivot.global_rotation.x + hip_kick_pitch
		player.set("pitch_rad", player_pitch)
		player.set("_aim_target_pitch", player_pitch)
		var player_pitch_pivot: Node3D = player.get("pitch_pivot") as Node3D
		if is_instance_valid(player_pitch_pivot):
			player_pitch_pivot.rotation.x = player_pitch

static func eject_brass_casing(
	owner_node: Node,
	shell_pool: Node,
	recoil_pivot: Node3D,
	elevation_pivot: Node3D,
	barrel_dir: Vector3
) -> void:
	if not is_instance_valid(owner_node) or not is_instance_valid(shell_pool) or not shell_pool.has_method("eject"):
		return
	var anchor: Node3D = recoil_pivot if is_instance_valid(recoil_pivot) else elevation_pivot
	if not is_instance_valid(anchor):
		return
	var right_axis: Vector3 = barrel_dir.cross(Vector3.UP).normalized()
	if right_axis.length_squared() < 0.001:
		right_axis = Vector3.RIGHT
	var eject_pos: Vector3 = anchor.global_position - barrel_dir * 0.55 + right_axis * 0.25
	var eject_dir: Vector3 = (-barrel_dir * 0.65 + right_axis * 0.65 + Vector3.UP * 0.25).normalized()
	var sp: Node = shell_pool
	var on_eject: Callable = func() -> void:
		if is_instance_valid(owner_node) and is_instance_valid(sp):
			sp.call("eject", eject_pos, eject_dir, true)
	var tw: Tween = owner_node.create_tween()
	tw.tween_interval(0.18)
	tw.tween_callback(on_eject)
