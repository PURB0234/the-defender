extends RefCounted

# ==============================================================================
# LEOPARD 2A7A1 — SIMULASI BALISTIK 120MM L/55A1 & SHELL POOL
# ==============================================================================

const VFX = preload("res://scripts/vfx.gd")
const EnemyScript = preload("res://scripts/enemy.gd")
const LeopardAmmoData = preload("res://scripts/leopard/config/leopard_ammo_data.gd")
const LeopardConfig = preload("res://scripts/leopard/config/leopard_config.gd")

static var _shell_mesh: CylinderMesh = null

var owner_tank: CharacterBody3D = null
var world_root: Node3D = null
var sfx: Node = null
var terrain_height_cb: Callable
var hit_confirmed_cb: Callable
var feedback_cb: Callable

var _active_shells: Array = []
var _shell_visual_pool: Array[MeshInstance3D] = []

func setup(
	tank_ref: CharacterBody3D,
	world_ref: Node3D,
	sfx_ref: Node,
	terrain_cb: Callable,
	hit_cb: Callable,
	fb_cb: Callable
) -> void:
	owner_tank = tank_ref
	world_root = world_ref
	sfx = sfx_ref
	terrain_height_cb = terrain_cb
	hit_confirmed_cb = hit_cb
	feedback_cb = fb_cb

func destroy() -> void:
	for s in _active_shells:
		var v: Node = (s as Dictionary).get("vis") as Node
		if is_instance_valid(v):
			v.queue_free()
	_active_shells.clear()
	for v in _shell_visual_pool:
		if is_instance_valid(v):
			v.queue_free()
	_shell_visual_pool.clear()

func _acquire_shell_visual(color: Color) -> MeshInstance3D:
	if _shell_mesh == null:
		_shell_mesh = CylinderMesh.new()
		_shell_mesh.top_radius = 0.045
		_shell_mesh.bottom_radius = 0.055
		_shell_mesh.height = 1.65
		_shell_mesh.radial_segments = 8
	var node: MeshInstance3D = null
	while not _shell_visual_pool.is_empty():
		var cand: MeshInstance3D = _shell_visual_pool.pop_back()
		if is_instance_valid(cand) and cand.get_parent() == world_root:
			node = cand
			break
	if node == null:
		node = MeshInstance3D.new()
		node.name = "Leopard120mmTracer"
		node.mesh = _shell_mesh
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.emission_enabled = true
		mat.emission_energy_multiplier = 4.2
		node.material_override = mat
		world_root.add_child(node)
	var m := node.material_override as StandardMaterial3D
	if m != null:
		m.albedo_color = color
		m.emission = color
	node.visible = true
	return node

func _release_shell_visual(node: MeshInstance3D) -> void:
	if not is_instance_valid(node):
		return
	node.visible = false
	if _shell_visual_pool.size() < LeopardConfig.MAX_SHELL_POOL:
		_shell_visual_pool.append(node)
	else:
		node.queue_free()

func spawn_shell(start_pos: Vector3, dir: Vector3, ammo_id: String, spec: Dictionary) -> void:
	if not is_instance_valid(world_root):
		return
	var vis: MeshInstance3D = _acquire_shell_visual(spec["tracer_color"])
	vis.global_position = start_pos
	vis.basis = Basis(Quaternion(Vector3.UP, dir))
	_active_shells.append({
		"pos": start_pos,
		"launch_pos": start_pos,
		"vel": dir * float(spec["speed"]),
		"gravity": float(spec["gravity"]),
		"ammo_id": ammo_id,
		"damage": float(spec["alpha_damage"]),
		"splash": float(spec["soft_splash_radius"]),
		"life": 5.0,
		"vis": vis,
	})

func step_active_shells(delta: float, damage_multiplier: float) -> void:
	if _active_shells.is_empty():
		return
	var space_state := owner_tank.get_world_3d().direct_space_state if (is_instance_valid(owner_tank) and owner_tank.is_inside_tree()) else null
	for i in range(_active_shells.size() - 1, -1, -1):
		var s: Dictionary = _active_shells[i]
		s["life"] = float(s["life"]) - delta
		var vis: MeshInstance3D = s.get("vis") as MeshInstance3D
		if float(s["life"]) <= 0.0:
			_release_shell_visual(vis)
			_active_shells.remove_at(i)
			continue

		var vel: Vector3 = s["vel"]
		vel.y -= 26.0 * float(s["gravity"]) * delta
		s["vel"] = vel
		var prev_pos: Vector3 = s["pos"]
		var next_pos: Vector3 = prev_pos + vel * delta
		var dir: Vector3 = vel.normalized() if vel.length_squared() > 0.001 else Vector3.FORWARD

		# 1. Cek hit armor analitik M4A3 Sherman
		var best_sherman: Node3D = null
		var best_hit: Dictionary = {}
		var best_t: float = INF
		for cand in EnemyScript.get_active_enemies():
			if not is_instance_valid(cand) or cand.get("_is_dead") == true:
				continue
			var et: Variant = cand.get("enemy_type")
			if et == null or int(et) != 1:
				continue
			var h: Dictionary = LeopardAmmoData.evaluate_sherman_ray_hit(cand, prev_pos, next_pos)
			if not h.is_empty() and float(h["t_enter"]) < best_t:
				best_t = float(h["t_enter"])
				best_sherman = cand
				best_hit = h

		if is_instance_valid(best_sherman):
			var impact_p: Vector3 = best_hit["world_pos"]
			var dist_m: float = (s["launch_pos"] as Vector3).distance_to(impact_p)
			_resolve_sherman_impact(best_sherman, str(s["ammo_id"]), impact_p, dir, dist_m, best_hit, damage_multiplier)
			_release_shell_visual(vis)
			_active_shells.remove_at(i)
			continue

		# 2. Cek swept hit musuh non-Sherman (Infanteri / Helikopter / Landing Craft / Boss Jet)
		var swept := _find_swept_enemy_hit(prev_pos, next_pos)
		if not swept.is_empty():
			_resolve_non_sherman_impact(swept["position"], str(s["ammo_id"]), float(s["damage"]), float(s["splash"]), swept["enemy"], Vector3.UP, damage_multiplier)
			_release_shell_visual(vis)
			_active_shells.remove_at(i)
			continue

		# 3. Raycast dunia / terrain
		if space_state != null:
			var q := PhysicsRayQueryParameters3D.create(prev_pos, next_pos, 3)
			if is_instance_valid(owner_tank):
				q.exclude = [owner_tank.get_rid()]
			var r := space_state.intersect_ray(q)
			if not r.is_empty():
				var hit_p: Vector3 = r["position"]
				var hit_n: Vector3 = r.get("normal", Vector3.UP)
				_resolve_non_sherman_impact(hit_p, str(s["ammo_id"]), float(s["damage"]), float(s["splash"]), null, hit_n, damage_multiplier)
				_release_shell_visual(vis)
				_active_shells.remove_at(i)
				continue

		var ground_y: float = float(terrain_height_cb.call(next_pos.x, next_pos.z))
		if next_pos.y <= ground_y + 0.05:
			var g_pos := Vector3(next_pos.x, ground_y + 0.05, next_pos.z)
			_resolve_non_sherman_impact(g_pos, str(s["ammo_id"]), float(s["damage"]), float(s["splash"]), null, Vector3.UP, damage_multiplier)
			_release_shell_visual(vis)
			_active_shells.remove_at(i)
			continue

		s["pos"] = next_pos
		if is_instance_valid(vis):
			vis.global_position = next_pos
			vis.basis = Basis(Quaternion(Vector3.UP, dir))
		_active_shells[i] = s

func _find_swept_enemy_hit(from_pos: Vector3, to_pos: Vector3) -> Dictionary:
	var seg: Vector3 = to_pos - from_pos
	var seg_len_sq: float = seg.length_squared()
	if seg_len_sq <= 0.000001:
		return {}
	var best_enemy: Node3D = null
	var best_pt: Vector3 = Vector3.ZERO
	var best_d2: float = INF
	for cand in EnemyScript.get_active_enemies():
		if not is_instance_valid(cand) or cand.get("_is_dead") == true:
			continue
		var et_val: Variant = cand.get("enemy_type")
		var et: int = int(et_val) if et_val != null else -1
		if et == 1:
			continue
		var center: Vector3 = cand.global_position + (Vector3.ZERO if et in [3, 6] else Vector3(0.0, 1.25, 0.0))
		var t: float = clampf((center - from_pos).dot(seg) / seg_len_sq, 0.0, 1.0)
		var pt: Vector3 = from_pos + seg * t
		var rad: float = 4.0 if et == 7 else (2.4 if et in [3, 6] else 1.4)
		var d2: float = pt.distance_squared_to(center)
		if d2 <= rad * rad and d2 < best_d2:
			best_d2 = d2
			best_enemy = cand
			best_pt = pt
	if not is_instance_valid(best_enemy):
		return {}
	return {"enemy": best_enemy, "position": best_pt}

func _resolve_sherman_impact(sherman: Node3D, ammo_id: String, impact_pos: Vector3, impact_dir: Vector3, travel_dist: float, pre_hit: Dictionary, damage_multiplier: float) -> void:
	var ray_from: Vector3 = impact_pos - impact_dir * 4.0
	var ray_to: Vector3 = impact_pos + impact_dir * 4.0
	var res: Dictionary = LeopardAmmoData.resolve_sherman_ballistics(ammo_id, sherman, ray_from, ray_to, travel_dist, true, pre_hit)
	if not res.get("hit", false):
		return

	var outcome: String = str(res["outcome"])
	var hit_p: Vector3 = res["impact_pos"]
	var hit_n: Vector3 = res["impact_normal"]
	var zone: String = str(res["zone_name"])
	var overmatch: int = int(res["overmatch_level"])
	var mod_crit: String = str(res["module_crit"])
	var final_dmg: float = float(res["damage"]) * damage_multiplier

	match outcome:
		"PENETRATION":
			if ammo_id in ["HE", "HESH", "HEAT"]:
				VFX.spawn_flak88_explosion(world_root, hit_p, 5.2 if ammo_id != "HEAT" else 3.2)
			else:
				VFX.spawn_kinetic_impact(world_root, hit_p, hit_n, true, false)
				VFX.spawn_muzzle_sparks(world_root, hit_p, hit_n, "cannon")
			var killed: bool = false
			var ammo_rack_boom: bool = false
			if sherman.has_method("apply_flak88_ballistic_damage"):
				var dmg_res: Dictionary = sherman.call("apply_flak88_ballistic_damage", final_dmg, hit_p, mod_crit, ammo_id)
				killed = bool(dmg_res.get("killed", false))
				ammo_rack_boom = bool(dmg_res.get("ammo_rack_boom", false))
			elif sherman.has_method("take_damage"):
				killed = bool(sherman.call("take_damage", final_dmg, 1.0, hit_p))
			if hit_confirmed_cb.is_valid(): hit_confirmed_cb.call(killed)
			if is_instance_valid(sfx) and sfx.has_method("play"):
				sfx.call("play", "ammo_rack" if ammo_rack_boom else ("kill" if killed else "hit"), -4.0, 0.05)
			if ammo_rack_boom:
				if feedback_cb.is_valid(): feedback_cb.call("120MM AMMO RACK DETONATION! COOK-OFF!", Color(1.0, 0.45, 0.14), 3.0)
			else:
				var prefix: String = "TRIPLE OVERMATCH! " if overmatch == 3 else ("OVERMATCH! " if overmatch == 2 else "PENETRATION! ")
				var crit_txt: String = (" [%s CRIT]" % mod_crit) if not mod_crit.is_empty() else ""
				if feedback_cb.is_valid(): feedback_cb.call("%s-%d HP (%s)%s" % [prefix, int(round(final_dmg)), zone, crit_txt], Color(0.32, 1.0, 0.48), 2.5)
		"HE_NON_PEN":
			VFX.spawn_flak88_explosion(world_root, hit_p, 5.5 if ammo_id == "HE" else 4.2)
			if final_dmg >= 1.0:
				var killed: bool = false
				if sherman.has_method("apply_flak88_ballistic_damage"):
					var dmg_res: Dictionary = sherman.call("apply_flak88_ballistic_damage", final_dmg, hit_p, "", ammo_id)
					killed = bool(dmg_res.get("killed", false))
				elif sherman.has_method("take_damage"):
					killed = bool(sherman.call("take_damage", final_dmg, 1.0, hit_p))
				if hit_confirmed_cb.is_valid(): hit_confirmed_cb.call(killed)
				if feedback_cb.is_valid(): feedback_cb.call("%s NON-PEN -%d HP (%s)" % [ammo_id, int(round(final_dmg)), zone], Color(1.0, 0.80, 0.24), 2.3)
			else:
				if feedback_cb.is_valid(): feedback_cb.call("%s BLOCKED BY ARMOR (%s)" % [ammo_id, zone], Color(0.95, 0.56, 0.22), 2.2)
		"RICOCHET":
			VFX.spawn_kinetic_impact(world_root, hit_p, hit_n, true, false)
			var bounce_dir: Vector3 = res["ricochet_dir"]
			if bounce_dir.length_squared() > 0.1:
				VFX.spawn_tracer(world_root, hit_p, hit_p + bounce_dir * 42.0)
			if is_instance_valid(sfx) and sfx.has_method("play"):
				sfx.call("play", "ricochet", -2.0, 0.08)
			if feedback_cb.is_valid(): feedback_cb.call("RICOCHET! (%d° %s)" % [int(round(float(res["impact_angle_deg"]))), zone], Color(0.95, 0.34, 0.26), 2.3)
		"TRACK_STOPPED", "TRACK_NO_HULL":
			VFX.spawn_kinetic_impact(world_root, hit_p, hit_n, true, false)
			if sherman.has_method("apply_flak88_track_crit"):
				sherman.call("apply_flak88_track_crit", hit_p, 5.5)
			if is_instance_valid(sfx) and sfx.has_method("play"):
				sfx.call("play", "hit", -6.0, 0.08)
			if feedback_cb.is_valid(): feedback_cb.call("TRACKS PUTUS (5.5s)! (0 HP)", Color(1.0, 0.68, 0.20), 2.3)
		_:
			VFX.spawn_kinetic_impact(world_root, hit_p, hit_n, true, false)
			if is_instance_valid(sfx) and sfx.has_method("play"):
				sfx.call("play", "ricochet", -6.0, 0.06)
			if feedback_cb.is_valid(): feedback_cb.call("NON-PENETRATION! (%s EFF %dmm)" % [zone, int(round(float(res["effective_mm"])))], Color(0.98, 0.42, 0.28), 2.3)

func _resolve_non_sherman_impact(impact_pos: Vector3, ammo_id: String, base_dmg: float, splash_r: float, direct_target: Node3D, hit_normal: Vector3, damage_multiplier: float) -> void:
	if is_instance_valid(world_root):
		if ammo_id in ["HE", "HESH", "HEAT"]:
			VFX.spawn_flak88_explosion(world_root, impact_pos, maxf(splash_r, 4.0))
			if is_instance_valid(sfx) and sfx.has_method("play"):
				sfx.call("play", "explosion", -4.0, 0.12)
		else:
			VFX.spawn_kinetic_impact(world_root, impact_pos, hit_normal, is_instance_valid(direct_target), false)

	var any_hit: bool = false
	var any_kill: bool = false
	for cand in EnemyScript.get_active_enemies():
		if not is_instance_valid(cand) or cand.get("_is_dead") == true:
			continue
		var et_val: Variant = cand.get("enemy_type")
		var et: int = int(et_val) if et_val != null else -1
		if et == 1:
			continue
		var is_direct: bool = cand == direct_target
		var is_heli: bool = cand.is_in_group("helicopters") or et == 3
		var center: Vector3 = cand.global_position + (Vector3.ZERO if is_heli else Vector3(0.0, 1.0, 0.0))
		var dist: float = 0.0 if is_direct else center.distance_to(impact_pos)
		if not is_direct and dist > splash_r:
			continue
		var falloff: float = 1.0 if is_direct else lerpf(0.22, 0.80, 1.0 - clampf(dist / maxf(splash_r, 0.1), 0.0, 1.0))
		var dmg: float = base_dmg * damage_multiplier * falloff
		if is_heli and (is_direct or (ammo_id in ["HE", "HESH"] and dist <= LeopardConfig.LEO_HELI_KILL_RADIUS)):
			dmg = maxf(dmg, 12000.0)
		var killed: bool = false
		if cand.has_method("take_damage"):
			killed = bool(cand.call("take_damage", dmg, 1.0, impact_pos))
		any_hit = true
		any_kill = any_kill or killed

	if any_hit:
		if hit_confirmed_cb.is_valid(): hit_confirmed_cb.call(any_kill)
		if is_instance_valid(sfx) and sfx.has_method("play"):
			sfx.call("play", "kill" if any_kill else "hit", -6.0, 0.06)
