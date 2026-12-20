extends Node3D

# Proyektil 3D untuk Meriam (Cannon), Rudal Pencari Target (Homing Missile), Mortir (Arc), dan Flak 88 (5 Peluru WoT).

const VFX = preload("res://scripts/vfx.gd")
const GraphicsSettings = preload("res://scripts/graphics_settings.gd")
const EnemyScript = preload("res://scripts/enemy.gd")
const HelicopterControllerScript = preload("res://scripts/enemies/heli_controller.gd")
const Flak88AmmoData = preload("res://scripts/flak88_ammo_data.gd")
const ProjectileVisuals = preload("res://scripts/combat/projectile_visuals.gd")

static var _projectile_pools: Dictionary = {0: [], 1: [], 2: [], 3: [], 4: []}
const MAX_POOL_PER_TYPE: int = 24

signal exploded(pos: Vector3, radius: float, damage: float, armor_pen: float, airburst: bool, direct_target: Node, proximity_trigger: bool)

var velocity: Vector3 = Vector3.ZERO
var gravity_scale: float = 0.0
var damage: float = 100.0
var splash_radius: float = 8.0
var armor_pen: float = 1.0
var is_flak_shell: bool = false
var is_flak_round: bool = false
var is_heavy_aa_kinetic: bool = false
var is_flakvierling_round: bool = false
var is_flak88_round: bool = false
var is_chain_gun: bool = false
var ignore_supply_drops: bool = false
var flak88_ammo_type: String = "AP"
var flak88_launch_pos: Vector3 = Vector3.ZERO
var flak88_last_impact_dir: Vector3 = Vector3.FORWARD
var flak88_last_hit_normal: Vector3 = Vector3.UP
var flak88_last_travel_dist: float = 0.0
var flak88_sherman_hit: Dictionary = {}
var _heavy_aa_tracer: MeshInstance3D = null
var _heavy_aa_tracer_length: float = 2.2
var _heavy_aa_gravity: float = 6.0
var suppress_explosion_shake: bool = false
var airburst_radius: float = 4.5
var homing_target: Node3D = null
var homing_turn_rate: float = 6.5
var speed: float = 60.0
var lifetime: float = 6.0
var _smoke_timer: float = 0.0
var _exploded: bool = false
var _thruster_flame: MeshInstance3D
var _flame_material: StandardMaterial3D
var _tracer_streak: Node3D
var _airburst_scan_timer: float = 0.0
var _airburst_scan_origin: Vector3 = Vector3.ZERO
var _pool_key: int = 0
var _is_pooled: bool = false
var ray_collision_mask: int = 3
var owner_exclude: RID = RID()
var _visual_built: bool = false
var _glow_material: StandardMaterial3D = null
var _tracer_streak_elapsed: float = 0.0
var _flame_clock: float = 0.0

func setup(
	start_pos: Vector3,
	dir: Vector3,
	p_speed: float,
	p_damage: float,
	p_splash: float,
	p_armor_pen: float,
	p_gravity: float = 0.0,
	p_homing_target: Node3D = null,
	p_color: Color = Color(1.0, 0.65, 0.15),
	p_is_flak: bool = false,
	p_airburst_radius: float = 4.5,
	p_heavy_aa_kinetic: bool = false,
	p_is_chain_gun: bool = false,
	p_ignore_supply_drops: bool = false,
	p_is_flakvierling_round: bool = false,
	p_is_flak88_round: bool = false
) -> void:
	if is_in_group("projectile_pool"):
		remove_from_group("projectile_pool")
	add_to_group("projectiles")
	_is_pooled = false
	visible = true
	set_physics_process(true)
	global_position = start_pos
	ray_collision_mask = 3
	owner_exclude = RID()
	rotation = Vector3.ZERO
	speed = p_speed
	velocity = dir.normalized() * speed
	damage = p_damage
	splash_radius = p_splash
	armor_pen = p_armor_pen
	is_heavy_aa_kinetic = p_heavy_aa_kinetic
	is_flakvierling_round = p_is_flakvierling_round and p_heavy_aa_kinetic
	is_flak88_round = p_is_flak88_round
	is_chain_gun = p_is_chain_gun
	ignore_supply_drops = p_ignore_supply_drops
	flak88_ammo_type = "AP"
	flak88_launch_pos = start_pos
	flak88_last_impact_dir = dir.normalized() if dir.length_squared() > 0.001 else Vector3.FORWARD
	flak88_last_hit_normal = Vector3.UP
	flak88_last_travel_dist = 0.0
	flak88_sherman_hit = {}
	is_flak_shell = p_is_flak and not is_heavy_aa_kinetic
	is_flak_round = is_flak_shell
	suppress_explosion_shake = is_heavy_aa_kinetic or is_flak_round or p_airburst_radius > 0.0
	airburst_radius = maxf(0.1, p_airburst_radius) if not is_heavy_aa_kinetic else 0.0
	splash_radius = 0.0 if is_heavy_aa_kinetic else p_splash
	gravity_scale = p_gravity
	lifetime = 2.8 if is_heavy_aa_kinetic else 6.0
	homing_target = p_homing_target if is_instance_valid(p_homing_target) else null
	_exploded = false
	_smoke_timer = 0.0
	_flame_clock = 0.0
	_tracer_streak_elapsed = 0.0
	_airburst_scan_origin = start_pos
	_airburst_scan_timer = randf_range(0.0, 0.045)
	if not _visual_built:
		_build_visual(p_color)
		_visual_built = true
	else:
		_update_reused_visual(p_color)
	for mesh_node in find_children("*", "MeshInstance3D", true, false):
		var projectile_mesh := mesh_node as MeshInstance3D
		projectile_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		projectile_mesh.visible = true
	for particle_node in find_children("*", "GPUParticles3D", true, false):
		var particles := particle_node as GPUParticles3D
		particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		particles.restart()
		particles.emitting = true


func configure_flak88_shell(ammo_id: String, launch_pos: Vector3) -> void:
	flak88_ammo_type = ammo_id
	flak88_launch_pos = launch_pos
	flak88_last_impact_dir = velocity.normalized() if velocity.length_squared() > 0.001 else Vector3.FORWARD
	flak88_last_hit_normal = Vector3.UP
	flak88_last_travel_dist = 0.0
	flak88_sherman_hit = {}


static func clear_pool() -> void:
	for pool_key in [0, 1, 2, 3, 4]:
		var pool: Array = _projectile_pools.get(pool_key, [])
		for projectile in pool:
			if is_instance_valid(projectile) and projectile is Node:
				(projectile as Node).queue_free()
		pool.clear()
		_projectile_pools[pool_key] = pool


static func acquire(parent: Node, p_is_flak: bool = false, p_is_heavy_kinetic: bool = false, p_is_chain_gun: bool = false, p_is_flak88: bool = false) -> Node3D:
	if not is_instance_valid(parent):
		return null
	var pool_key := 4 if p_is_flak88 else (3 if p_is_chain_gun else (2 if p_is_heavy_kinetic else (1 if p_is_flak else 0)))
	var pool: Array = _projectile_pools.get(pool_key, [])
	var projectile: Node3D = null
	while not pool.is_empty():
		var candidate: Variant = pool.pop_back()
		if is_instance_valid(candidate) and (candidate as Node).get_parent() == parent:
			projectile = candidate as Node3D
			break
		if is_instance_valid(candidate):
			(candidate as Node).queue_free()
	_projectile_pools[pool_key] = pool
	if projectile == null:
		var projectile_script := load("res://scripts/projectile.gd") as Script
		projectile = projectile_script.new() as Node3D
		parent.add_child(projectile)
	projectile.set("_pool_key", pool_key)
	projectile.set("_is_pooled", false)
	projectile.visible = true
	projectile.set_physics_process(true)
	return projectile


func _update_reused_visual(color: Color) -> void:
	if is_instance_valid(_glow_material):
		_glow_material.albedo_color = color
		_glow_material.emission = color
	if is_instance_valid(_tracer_streak):
		_tracer_streak.scale = Vector3.ONE
		_tracer_streak.scale.z = 0.15
	if is_instance_valid(_thruster_flame):
		_thruster_flame.scale = Vector3.ONE
	for particle_node in find_children("*", "GPUParticles3D", true, false):
		var particles := particle_node as GPUParticles3D
		particles.restart()
		particles.emitting = true


func _return_to_pool() -> void:
	if _is_pooled:
		return
	_is_pooled = true
	_exploded = true
	velocity = Vector3.ZERO
	owner_exclude = RID()
	ray_collision_mask = 3
	ignore_supply_drops = false
	is_flakvierling_round = false
	is_flak88_round = false
	is_flak_shell = false
	is_flak_round = false
	flak88_ammo_type = "AP"
	flak88_launch_pos = Vector3.ZERO
	flak88_last_impact_dir = Vector3.FORWARD
	flak88_last_hit_normal = Vector3.UP
	flak88_last_travel_dist = 0.0
	flak88_sherman_hit = {}
	homing_target = null
	set_physics_process(false)
	visible = false
	if is_in_group("projectiles"):
		remove_from_group("projectiles")
	add_to_group("projectile_pool")
	for connection in exploded.get_connections():
		var callback: Callable = connection.get("callable", Callable())
		if callback.is_valid() and exploded.is_connected(callback):
			exploded.disconnect(callback)
	for particle_node in find_children("*", "GPUParticles3D", true, false):
		(particle_node as GPUParticles3D).emitting = false
	var pool: Array = _projectile_pools.get(_pool_key, [])
	if pool.size() < MAX_POOL_PER_TYPE and is_instance_valid(get_parent()):
		pool.append(self)
		_projectile_pools[_pool_key] = pool
	else:
		queue_free()


func _build_visual(color: Color) -> void:
	if is_heavy_aa_kinetic:
		_build_heavy_aa_kinetic_visual()
		return
	var vis: Dictionary
	if is_flak88_round:
		vis = ProjectileVisuals.build_flak88_visual(self, color)
	elif is_chain_gun:
		vis = ProjectileVisuals.build_chain_gun_visual(self, color)
	else:
		vis = ProjectileVisuals.build_standard_visual(self, color, is_flak_shell, gravity_scale, homing_target)
	_glow_material = vis.get("glow_material") as StandardMaterial3D
	_tracer_streak = vis.get("tracer_streak") as Node3D
	_thruster_flame = vis.get("thruster_flame") as MeshInstance3D
	_flame_material = vis.get("flame_material") as StandardMaterial3D

func _physics_process(delta: float) -> void:
	if _exploded:
		return
	if is_heavy_aa_kinetic:
		_physics_process_heavy_kinetic(delta)
		return
	_flame_clock += delta
	if is_instance_valid(_tracer_streak) and _tracer_streak_elapsed < 0.035:
		_tracer_streak_elapsed = minf(0.035, _tracer_streak_elapsed + delta)
		var tracer_t := _tracer_streak_elapsed / 0.035
		_tracer_streak.scale.z = lerpf(0.15, 1.0, tracer_t)
	if is_instance_valid(_thruster_flame) and is_instance_valid(_flame_material):
		var flicker := randf_range(0.86, 1.14)
		_thruster_flame.scale = Vector3(1.0, 1.0, flicker)
		_flame_material.emission_energy_multiplier = 4.0 + flicker * 1.8
	lifetime -= delta
	if lifetime <= 0.0:
		if is_flak88_round:
			_return_to_pool()
		else:
			_detonate(global_position)
		return

	if is_instance_valid(homing_target):
		var target_pos: Vector3 = homing_target.global_position + Vector3(0.0, 1.2, 0.0)
		var desired_dir := (target_pos - global_position).normalized()
		var cur_dir := velocity.normalized()
		var new_dir := cur_dir.lerp(desired_dir, clampf(homing_turn_rate * delta, 0.0, 1.0)).normalized()
		velocity = new_dir * speed
		if global_position.distance_to(target_pos) < 2.4:
			_detonate(target_pos, false, homing_target, true)
			return

	if gravity_scale > 0.0:
		velocity.y -= 26.0 * gravity_scale * delta

	var prev_pos: Vector3 = global_position
	var next_pos: Vector3 = prev_pos + velocity * delta

	if is_flak88_round:
		if velocity.length_squared() > 0.001:
			flak88_last_impact_dir = velocity.normalized()
		var flak88_hit := _find_flak88_swept_hit(prev_pos, next_pos)
		if not flak88_hit.is_empty():
			flak88_last_travel_dist = flak88_launch_pos.distance_to(flak88_hit["position"])
			_detonate(flak88_hit["position"], false, flak88_hit["enemy"], false)
			return

	if is_flak_shell and airburst_radius > 0.0 and not _exploded:
		_airburst_scan_timer -= delta
		if _airburst_scan_timer <= 0.0:
			_airburst_scan_timer = 0.05
			var seg: Vector3 = next_pos - _airburst_scan_origin
			var seg_len_sq: float = seg.length_squared()
			var scan_origin := _airburst_scan_origin
			_airburst_scan_origin = next_pos
			for enemy_node in EnemyScript.get_active_enemies():
				if not is_instance_valid(enemy_node) or enemy_node.is_in_group("airdrops") or enemy_node.is_in_group("supply_airdrop"):
					continue
				var hp_value: Variant = enemy_node.get("hp")
				if hp_value == null or float(hp_value) <= 0.0:
					continue
				var enemy_type_value: Variant = enemy_node.get("enemy_type")
				var is_air_target: bool = int(enemy_type_value) == 3 or int(enemy_type_value) == 6 or enemy_node.global_position.y > 6.0
				var target_center: Vector3 = enemy_node.global_position if is_air_target else enemy_node.global_position + Vector3(0.0, 1.3, 0.0)
				var t: float = 0.0 if seg_len_sq <= 0.0001 else clampf((target_center - scan_origin).dot(seg) / seg_len_sq, 0.0, 1.0)
				var closest_pt: Vector3 = scan_origin + seg * t
				var trigger_r: float = airburst_radius * 0.50
				if is_air_target or target_center.y > 6.0:
					trigger_r = airburst_radius
				elif enemy_node.has_method("is_vehicle") and enemy_node.call("is_vehicle") == true:
					trigger_r = airburst_radius * 0.72
				if closest_pt.distance_to(target_center) <= trigger_r:
					_detonate(closest_pt, true, enemy_node, true)
					return

	var query := PhysicsRayQueryParameters3D.create(prev_pos, next_pos, ray_collision_mask)
	if is_flak88_round:
		query.collide_with_areas = true
		query.collide_with_bodies = true
	if owner_exclude.is_valid():
		query.exclude = [owner_exclude]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		var hit_collider: Object = hit.get("collider")
		var hit_supply := resolve_supply_node(hit_collider)
		var hit_enemy := resolve_enemy_node(hit_collider)
		if is_flak88_round:
			flak88_last_hit_normal = hit.get("normal", Vector3.UP)
			flak88_last_travel_dist = flak88_launch_pos.distance_to(hit.position)
		VFX.spawn_impact(get_parent(), hit.position, hit.get("normal", Vector3.UP), hit_enemy != null)
		if is_instance_valid(hit_supply):
			if not ignore_supply_drops:
				hit_supply.call("take_damage", damage, armor_pen)
			_detonate(hit.position, false, null, false)
		else:
			_detonate(hit.position, is_flak_shell, hit_enemy, false)
		return

	if is_flak88_round:
		var terrain_node := get_parent().find_child("TerrainSystem", true, false) if is_instance_valid(get_parent()) else null
		var ground_y := 0.05
		if is_instance_valid(terrain_node) and terrain_node.has_method("get_terrain_height"):
			ground_y = maxf(ground_y, float(terrain_node.call("get_terrain_height", next_pos.x, next_pos.z)))
		if next_pos.y <= ground_y:
			flak88_last_hit_normal = Vector3.UP
			flak88_last_travel_dist = flak88_launch_pos.distance_to(Vector3(next_pos.x, ground_y, next_pos.z))
			_detonate(Vector3(next_pos.x, ground_y, next_pos.z))
			return
	elif next_pos.y <= 0.05:
		_detonate(Vector3(next_pos.x, 0.1, next_pos.z), is_flak_shell)
		return

	global_position = next_pos
	if velocity.length_squared() > 0.1:
		var look_target := global_position + velocity
		if absf(velocity.normalized().dot(Vector3.UP)) < 0.99:
			look_at(look_target, Vector3.UP)
	_smoke_timer -= delta


func _find_flak88_sherman_armor_hit(from_pos: Vector3, to_pos: Vector3) -> Dictionary:
	var best_enemy: Node3D = null
	var best_data: Dictionary = {}
	var best_t := INF
	for candidate in EnemyScript.get_active_enemies():
		if not is_instance_valid(candidate) or not candidate.is_inside_tree() or candidate.is_queued_for_deletion():
			continue
		if not candidate.is_in_group("enemies") or candidate.get("_is_dead") == true:
			continue
		var enemy_type_value: Variant = candidate.get("enemy_type")
		if enemy_type_value == null or int(enemy_type_value) != 1:
			continue
		var hp_value: Variant = candidate.get("hp")
		if hp_value != null and float(hp_value) <= 0.0:
			continue
		var hit_data := Flak88AmmoData.evaluate_sherman_ray_hit(candidate, from_pos, to_pos)
		if not hit_data.is_empty() and float(hit_data["t_enter"]) < best_t:
			best_t = float(hit_data["t_enter"])
			best_enemy = candidate
			best_data = hit_data
	if not is_instance_valid(best_enemy):
		return {}
	return {"enemy": best_enemy, "position": best_data["world_pos"], "hit_data": best_data}


func _find_flak88_swept_hit(from_pos: Vector3, to_pos: Vector3) -> Dictionary:
	var segment := to_pos - from_pos
	var segment_length_sq := segment.length_squared()
	if segment_length_sq <= 0.000001:
		return {}
	var best_enemy: Node3D = null
	var best_point := Vector3.ZERO
	var best_distance_sq := INF
	for candidate in EnemyScript.get_active_enemies():
		if not is_instance_valid(candidate) or not candidate.is_inside_tree() or candidate.is_queued_for_deletion():
			continue
		if not candidate.is_in_group("enemies") or candidate.get("_is_dead") == true:
			continue
		var hp_value: Variant = candidate.get("hp")
		if hp_value != null and float(hp_value) <= 0.0:
			continue
		var enemy_type_value: Variant = candidate.get("enemy_type")
		var enemy_type := int(enemy_type_value) if enemy_type_value != null else -1
		var target_center := candidate.global_position
		if enemy_type not in [3, 6]:
			target_center += Vector3(0.0, 1.65 if enemy_type == 1 else 1.25, 0.0)
		var t := clampf((target_center - from_pos).dot(segment) / segment_length_sq, 0.0, 1.0)
		var closest_point := from_pos + segment * t
		var hit_radius := 1.35
		if enemy_type == 1:
			hit_radius = 3.2
		elif enemy_type == 7:
			hit_radius = 4.0
		elif enemy_type in [3, 6]:
			hit_radius = 2.2
		var distance_sq := closest_point.distance_squared_to(target_center)
		if distance_sq <= hit_radius * hit_radius and distance_sq < best_distance_sq:
			best_distance_sq = distance_sq
			best_enemy = candidate
			best_point = closest_point
	if not is_instance_valid(best_enemy):
		return {}
	return {"enemy": best_enemy, "position": best_point}


static func resolve_enemy_node(collider: Object) -> Node:
	var cur := collider as Node
	var depth := 0
	while cur != null and depth < 6:
		if cur.is_in_group("enemies"):
			return cur
		cur = cur.get_parent()
		depth += 1
	return null

static func resolve_supply_node(collider: Object) -> Node:
	var cur := collider as Node
	var depth := 0
	while cur != null and depth < 6:
		if cur.is_in_group("airdrops") or cur.is_in_group("supply_airdrop"):
			return cur
		cur = cur.get_parent()
		depth += 1
	return null


func _is_air_enemy(enemy: Object) -> bool:
	if enemy == null or not is_instance_valid(enemy) or not enemy is Node:
		return false
	var enemy_node := enemy as Node
	if not enemy_node.is_in_group("enemies"):
		return false
	var enemy_type_value: Variant = enemy_node.get("enemy_type")
	return int(enemy_type_value) == 3 or int(enemy_type_value) == 6


func _build_heavy_aa_kinetic_visual() -> void:
	var res := ProjectileVisuals.build_heavy_aa_kinetic_visual(self, velocity)
	_heavy_aa_tracer = res["tracer"] as MeshInstance3D
	_heavy_aa_tracer_length = float(res["length"])

func _update_heavy_aa_tracer_orientation() -> void:
	ProjectileVisuals.update_heavy_aa_tracer_orientation(_heavy_aa_tracer, velocity, _heavy_aa_tracer_length)

func _physics_process_heavy_kinetic(delta: float) -> void:
	lifetime -= delta
	if lifetime <= 0.0:
		_return_to_pool()
		return
	velocity.y -= _heavy_aa_gravity * delta
	var previous_position := global_position
	var next_position := previous_position + velocity * delta

	if is_flakvierling_round:
		var segment := next_position - previous_position
		var segment_length_sq := segment.length_squared()
		for enemy_variant in EnemyScript.get_active_enemies():
			if not _is_valid_flak_heli_target(enemy_variant):
				continue
			var heli := enemy_variant as Node3D
			var collider_node := heli.get("_collider") as CollisionShape3D
			var target_center := collider_node.global_position if is_instance_valid(collider_node) else heli.global_position
			var t := 0.0 if segment_length_sq <= 0.000001 else clampf((target_center - previous_position).dot(segment) / segment_length_sq, 0.0, 1.0)
			var closest_point := previous_position + segment * t
			if closest_point.distance_squared_to(target_center) <= 2.5 * 2.5:
				VFX.spawn_flak_heli_hit_puff(get_parent(), closest_point)
				_exploded = true
				exploded.emit(closest_point, 0.0, damage, armor_pen, false, heli, true)
				_return_to_pool()
				return

	var query := PhysicsRayQueryParameters3D.create(previous_position, next_position, 0xFFFFFFFF)
	query.collide_with_areas = true
	query.collide_with_bodies = true
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		var collider: Object = hit.get("collider")
		var supply := resolve_supply_node(collider)
		var enemy := resolve_enemy_node(collider)
		var hit_position: Vector3 = hit.get("position", next_position)
		var hit_normal: Vector3 = hit.get("normal", Vector3.UP)
		if is_instance_valid(supply) and not ignore_supply_drops:
			supply.call("take_damage", damage, armor_pen)
		var armored_hit := false
		if is_instance_valid(enemy):
			var enemy_type_value: Variant = enemy.get("enemy_type")
			armored_hit = enemy_type_value != null and int(enemy_type_value) not in [0, 4]
		var is_flak_heli_hit := is_flakvierling_round and _is_valid_flak_heli_target(enemy)
		var is_water := false
		var terrain := get_parent().find_child("TerrainSystem", true, false) if is_instance_valid(get_parent()) else null
		if is_instance_valid(terrain):
			if terrain.has_method("is_water_position"):
				is_water = terrain.call("is_water_position", hit_position) == true
			else:
				is_water = terrain.get("_has_ocean") == true and hit_position.z > 44.0 and hit_position.y <= 1.5
		if is_flak_heli_hit:
			VFX.spawn_flak_heli_hit_puff(get_parent(), hit_position)
		else:
			VFX.spawn_kinetic_impact(get_parent(), hit_position, hit_normal, armored_hit, is_water)
		_exploded = true
		exploded.emit(hit_position, 0.0, damage, armor_pen, false, enemy, false)
		_return_to_pool()
		return
	if next_position.y <= 0.05:
		var ground_position := Vector3(next_position.x, 0.05, next_position.z)
		var terrain_node := get_parent().find_child("TerrainSystem", true, false) if is_instance_valid(get_parent()) else null
		var water_hit: bool = false
		if is_instance_valid(terrain_node):
			if terrain_node.has_method("is_water_position"):
				water_hit = terrain_node.call("is_water_position", ground_position) == true
			else:
				water_hit = terrain_node.get("_has_ocean") == true and ground_position.z > 44.0
		VFX.spawn_kinetic_impact(get_parent(), ground_position, Vector3.UP, false, water_hit)
		_exploded = true
		exploded.emit(ground_position, 0.0, damage, armor_pen, false, null, false)
		_return_to_pool()
		return
	global_position = next_position
	_update_heavy_aa_tracer_orientation()


func _is_valid_flak_heli_target(candidate: Variant) -> bool:
	if not is_flakvierling_round or not is_instance_valid(candidate) or not candidate is Node3D:
		return false
	var heli := candidate as Node3D
	if not heli.is_inside_tree() or heli.is_queued_for_deletion():
		return false
	if heli.get_script() != HelicopterControllerScript:
		return false
	if not heli.is_in_group("enemies") or not heli.is_in_group("helicopters"):
		return false
	var enemy_type_value: Variant = heli.get("enemy_type")
	if enemy_type_value == null or int(enemy_type_value) != 3:
		return false
	if heli.get("_is_dead") == true:
		return false
	var hp_value: Variant = heli.get("hp")
	return hp_value != null and float(hp_value) > 0.0

func _detonate(pos: Vector3, airburst: bool = false, direct_target: Node = null, proximity_trigger: bool = false) -> void:
	if _exploded:
		return
	_exploded = true
	var effect_parent := get_parent()
	if is_instance_valid(effect_parent):
		if is_flak88_round:
			pass
		elif is_flak_shell:
			VFX.spawn_flak_burst(effect_parent, pos, splash_radius)
		elif splash_radius > 0.1:
			VFX.spawn_explosion(effect_parent, pos, splash_radius)
		else:
			VFX.spawn_impact(effect_parent, pos, Vector3.UP, false)
	exploded.emit(pos, splash_radius, damage, armor_pen, airburst, direct_target, proximity_trigger)
	_return_to_pool()
