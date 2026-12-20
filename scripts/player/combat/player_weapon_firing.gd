extends RefCounted

# ==============================================================================
# PLAYER BUNKER — PROJECTILE LAUNCH, CONVERGENCE, EXPLOSION FX & RANGEFINDER
# ==============================================================================

const ProjectileScript = preload("res://scripts/projectile.gd")
const VFX = preload("res://scripts/vfx.gd")

static func spawn_projectile(
	world_3d: World3D,
	world_root: Node3D,
	camera: Camera3D,
	muzzle_point: Marker3D,
	w: Dictionary,
	damage_multiplier: float,
	is_zoomed: bool,
	grav: float,
	is_flak: bool,
	p_flak_radius: float,
	is_heavy_kinetic: bool,
	on_exploded: Callable
) -> void:
	if world_root == null:
		return
	var launch_pos: Vector3 = muzzle_point.global_position
	var forward: Vector3 = -camera.global_transform.basis.z
	var launch_speed: float = float(w["projectile_speed"])
	if is_heavy_kinetic:
		var aim_origin: Vector3 = camera.global_position
		var aim_forward: Vector3 = -camera.global_transform.basis.z
		var aim_query := PhysicsRayQueryParameters3D.create(aim_origin, aim_origin + aim_forward * 900.0, 0xFFFFFFFF)
		aim_query.collide_with_areas = true
		var aim_hit: Dictionary = world_3d.direct_space_state.intersect_ray(aim_query)
		var aim_point: Vector3 = (aim_hit["position"] as Vector3) if not aim_hit.is_empty() else aim_origin + aim_forward * 900.0
		var converged_dir: Vector3 = (aim_point - launch_pos).normalized()
		var right_axis: Vector3 = camera.global_transform.basis.x.normalized()
		var up_axis: Vector3 = camera.global_transform.basis.y.normalized()
		var dispersion_deg: float = randf_range(0.60, 0.68) if is_zoomed else randf_range(0.72, 0.84)
		var dispersion: float = tan(deg_to_rad(dispersion_deg)) * sqrt(randf())
		var dispersion_angle: float = randf_range(0.0, TAU)
		forward = (converged_dir + right_axis * cos(dispersion_angle) * dispersion + up_axis * sin(dispersion_angle) * dispersion).normalized()
		launch_speed *= randf_range(0.96, 1.04)

	var proj: Node3D = ProjectileScript.acquire(world_root, is_flak, is_heavy_kinetic)
	if not is_instance_valid(proj):
		return
	var weapon_id: String = str(w.get("id", ""))
	proj.call(
		"setup",
		launch_pos,
		forward,
		launch_speed,
		float(w["damage"]) * damage_multiplier,
		float(w["splash_radius"]),
		float(w["armor_pen"]),
		grav,
		null,
		w.get("color", Color(1.0, 0.65, 0.15)),
		is_flak,
		p_flak_radius if is_flak else 0.0,
		is_heavy_kinetic,
		false,
		false,
		weapon_id == "flakvierling_38"
	)
	var suppress_shake: bool = bool(proj.get("suppress_explosion_shake"))
	proj.connect("exploded", on_exploded.bind(suppress_shake, weapon_id == "dual_autocannon", weapon_id))

static func emit_shot_world_fx(
	world_root: Node3D,
	camera: Camera3D,
	weapon_mount: Node3D,
	muzzle_point: Marker3D,
	shell_pool: Node,
	sfx: Node,
	w: Dictionary,
	wid: String
) -> void:
	if is_instance_valid(shell_pool):
		var eject_pos: Vector3 = weapon_mount.global_position + camera.global_transform.basis.x * 0.20 + camera.global_transform.basis.y * 0.04
		shell_pool.call("eject", eject_pos, camera.global_transform.basis.x, false)
	if is_instance_valid(world_root):
		VFX.spawn_muzzle_sparks(world_root, muzzle_point.global_position, -camera.global_transform.basis.z, wid)
	if is_instance_valid(sfx):
		sfx.call("play", str(w["sfx"]), -5.0, 0.09)
	if is_instance_valid(world_root) and float(w["fire_rate"]) <= 0.12 and randf() < 0.22:
		VFX.spawn_muzzle_smoke(world_root, muzzle_point.global_position)

static func play_explosion_side_effects(
	world_root: Node3D,
	sfx: Node,
	pos: Vector3,
	radius: float
) -> void:
	if is_instance_valid(sfx) and radius > 0.001:
		sfx.call("play", "explosion", -3.0, 0.12)
	if is_instance_valid(world_root) and radius > 0.001 and pos.y <= 1.2 and pos.z > 44.0:
		var terrain_node: Node = world_root.find_child("TerrainSystem", true, false)
		if is_instance_valid(terrain_node) and bool(terrain_node.get("_has_ocean")):
			VFX.spawn_water_splash(world_root, Vector3(pos.x, 0.05, pos.z), clampf(radius / 6.0, 0.75, 1.6))

static func query_aim_distance(world_3d: World3D, camera: Camera3D) -> float:
	if camera == null or world_3d == null:
		return 0.0
	var origin: Vector3 = camera.global_position
	var forward: Vector3 = -camera.global_transform.basis.z
	var query := PhysicsRayQueryParameters3D.create(origin, origin + forward * 300.0, 3)
	var hit: Dictionary = world_3d.direct_space_state.intersect_ray(query)
	return origin.distance_to(hit["position"] as Vector3) if not hit.is_empty() else 180.0
