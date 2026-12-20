extends RefCounted

# ==============================================================================
# LEOPARD 2A7A1 — DRIVE PHYSICS, TERRAIN SAMPLING & HULL ALIGNMENT CONTROLLER
# ==============================================================================

const LeopardConfig = preload("res://scripts/leopard/config/leopard_config.gd")
const VFX = preload("res://scripts/vfx.gd")

static func sample_terrain_height(tank: CharacterBody3D, x: float, z: float, allow_high_search: bool = false) -> float:
	var fallback_y: float = 0.0
	if is_instance_valid(tank.terrain) and tank.terrain.has_method("get_terrain_height"):
		fallback_y = float(tank.terrain.call("get_terrain_height", x, z))
	if is_instance_valid(tank.terrain) and tank.terrain.has_method("get_terrain_normal"):
		tank._cached_ground_normal = tank.terrain.call("get_terrain_normal", x, z) as Vector3
	else:
		tank._cached_ground_normal = Vector3.UP

	if not tank.is_inside_tree():
		return fallback_y
	var world: World3D = tank.get_world_3d()
	if world == null:
		return fallback_y
	var space_state: PhysicsDirectSpaceState3D = world.direct_space_state
	if space_state == null:
		return fallback_y

	var ref_y: float = maxf(tank.global_position.y, fallback_y)
	# 1. Raycast pendek dari atas tank ke bawah (collision layer 1 = terrain/ground)
	if not allow_high_search:
		var q := PhysicsRayQueryParameters3D.create(Vector3(x, ref_y + 4.5, z), Vector3(x, minf(tank.global_position.y, fallback_y) - 8.0, z), 1)
		q.exclude = [tank.get_rid()]
		q.collide_with_areas = false
		q.collide_with_bodies = true
		var hit: Dictionary = space_state.intersect_ray(q)
		if not hit.is_empty():
			var hn: Vector3 = hit["normal"]
			if hn.y >= 0.30:
				tank._cached_ground_normal = hn
				return (hit["position"] as Vector3).y

	# 2. Recovery raycast dari langit (+120m ke -40m) agar tidak pernah tenggelam di bawah mesh terrain
	var hq := PhysicsRayQueryParameters3D.create(Vector3(x, maxf(ref_y + 80.0, 120.0), z), Vector3(x, -40.0, z), 1)
	hq.exclude = [tank.get_rid()]
	hq.collide_with_areas = false
	hq.collide_with_bodies = true
	var hhit: Dictionary = space_state.intersect_ray(hq)
	if not hhit.is_empty():
		var hhn: Vector3 = hhit["normal"]
		if hhn.y >= 0.30:
			tank._cached_ground_normal = hhn
			return (hhit["position"] as Vector3).y

	return fallback_y

static func sample_terrain_normal(tank: CharacterBody3D, _x: float, _z: float) -> Vector3:
	return tank._cached_ground_normal

static func snap_to_terrain_immediate(tank: CharacterBody3D) -> void:
	tank.global_position.y = sample_terrain_height(tank, tank.global_position.x, tank.global_position.z, true)

static func step_physics(tank: CharacterBody3D, delta: float) -> void:
	if tank._ballistics != null:
		tank._ballistics.step_active_shells(delta, tank.damage_multiplier)
	if not tank._active or tank.get_tree().paused:
		return

	# Timers modul
	if tank._tracks_disabled_timer > 0.0:
		tank._tracks_disabled_timer = maxf(0.0, tank._tracks_disabled_timer - delta)
	if tank._engine_damaged_timer > 0.0:
		tank._engine_damaged_timer = maxf(0.0, tank._engine_damaged_timer - delta)
		tank._engine_smoke_timer -= delta
		if tank._engine_smoke_timer <= 0.0 and is_instance_valid(tank.world_root):
			tank._engine_smoke_timer = 0.20
			if is_instance_valid(tank.exhaust_left):
				VFX.spawn_smoke_puff(tank.world_root, tank.exhaust_left.global_position)
			if is_instance_valid(tank.exhaust_right):
				VFX.spawn_smoke_puff(tank.world_root, tank.exhaust_right.global_position)

	# Gerak WASD (terkunci jika tracks putus atau pemilih ammo sedang terbuka)
	var throttle: float = 0.0
	var steer: float = 0.0
	if tank._tracks_disabled_timer <= 0.0 and not tank._ammo_selector_open:
		if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
			throttle += 1.0
		if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
			throttle -= 1.0
		if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
			steer += 1.0
		if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
			steer -= 1.0

	var eng_mult: float = 0.50 if tank._engine_damaged_timer > 0.0 else 1.0
	var target_speed: float = 0.0
	if throttle > 0.0:
		target_speed = LeopardConfig.MAX_FORWARD_SPEED * eng_mult
	elif throttle < 0.0:
		target_speed = -LeopardConfig.MAX_REVERSE_SPEED * eng_mult

	var accel_rate: float = LeopardConfig.HULL_ACCEL if absf(target_speed) > absf(tank._forward_speed) else LeopardConfig.HULL_BRAKE
	tank._forward_speed = move_toward(tank._forward_speed, target_speed, accel_rate * delta)

	if absf(steer) > 0.01 and tank._tracks_disabled_timer <= 0.0:
		var turn_sign: float = -1.0 if tank._forward_speed < -0.5 else 1.0
		var yaw_delta: float = steer * turn_sign * LeopardConfig.HULL_TURN_SPEED * eng_mult * delta
		tank._hull_yaw = wrapf(tank._hull_yaw + yaw_delta, -PI, PI)
		# Stabilizer turret: saat lambung berbelok, target turret dikompensasi agar tetap mengarah ke bidikan dunia
		tank._yaw_target = wrapf(tank._yaw_target - yaw_delta, -PI, PI)
		tank._yaw_current = wrapf(tank._yaw_current - yaw_delta, -PI, PI)

	var fwd_flat := Vector3(-sin(tank._hull_yaw), 0.0, -cos(tank._hull_yaw))
	var next_x: float = clampf(tank.global_position.x + fwd_flat.x * tank._forward_speed * delta, -LeopardConfig.ARENA_BOUND_XZ, LeopardConfig.ARENA_BOUND_XZ)
	var next_z: float = clampf(tank.global_position.z + fwd_flat.z * tank._forward_speed * delta, -LeopardConfig.ARENA_BOUND_XZ, LeopardConfig.BEACHHEAD_WATER_LIMIT_Z if tank.is_beachhead_map else LeopardConfig.ARENA_BOUND_XZ)
	tank.global_position.x = next_x
	tank.global_position.z = next_z
	tank.global_position.y = sample_terrain_height(tank, next_x, next_z)

	# Align kemiringan lambung terhadap lereng terrain
	tank._terrain_align_timer -= delta
	if tank._terrain_align_timer <= 0.0:
		tank._terrain_align_timer = 0.06
		var n: Vector3 = sample_terrain_normal(tank, next_x, next_z)
		var local_n: Vector3 = Basis(Vector3.UP, -tank._hull_yaw) * n
		tank._target_ground_pitch = clampf(atan2(local_n.z, local_n.y), deg_to_rad(-24.0), deg_to_rad(24.0))
		tank._target_ground_roll = clampf(-atan2(local_n.x, local_n.y), deg_to_rad(-22.0), deg_to_rad(22.0))

	tank.rotation.y = tank._hull_yaw
	tank.rotation.x = lerp_angle(tank.rotation.x, tank._target_ground_pitch, 1.0 - exp(-5.0 * delta))
	tank.rotation.z = lerp_angle(tank.rotation.z, tank._target_ground_roll, 1.0 - exp(-5.0 * delta))

	# Tembak 120mm
	if not tank._ammo_selector_open and tank._ammo_switch_timer <= 0.0:
		if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and tank._fire_cooldown <= 0.0 and not tank._fire_requires_release:
			tank._fire_120mm_shell()
