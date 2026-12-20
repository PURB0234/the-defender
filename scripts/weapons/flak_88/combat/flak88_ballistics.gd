extends RefCounted

# ==============================================================================
# 8.8 CM FLAK 36 — BALISTIK & DAMPAK LEDAKAN 155MM BONUS (TOP-ATTACK / SPLASH)
# ==============================================================================

const Flak88Config = preload("res://scripts/weapons/flak_88/config/flak88_config.gd")
const VFX = preload("res://scripts/vfx.gd")

static func _is_same_or_related(a: Node, b: Node) -> bool:
	if not is_instance_valid(a) or not is_instance_valid(b):
		return false
	return a == b or a.is_ancestor_of(b) or b.is_ancestor_of(a)

static func _get_target_hp(target: Node3D) -> float:
	var hp_props: Array[String] = ["hp", "health", "current_hp"]
	for prop: String in hp_props:
		var val: Variant = target.get(prop)
		if val != null and (val is float or val is int):
			return float(val)
	return -1.0

static func _call_take_damage_safe(target: Node3D, amount: float, armor_pen: float, impact_pos: Vector3) -> void:
	if not target.has_method("take_damage"):
		return
	var arg_count := -1
	for m in target.get_method_list():
		if String(m.get("name", "")) == "take_damage":
			var args: Array = m.get("args", [])
			arg_count = args.size()
			break
	match arg_count:
		1: target.call("take_damage", amount)
		2: target.call("take_damage", amount, armor_pen)
		3: target.call("take_damage", amount, armor_pen, impact_pos)
		4: target.call("take_damage", amount, armor_pen, impact_pos, "flak88")
		_: target.call("take_damage", amount, armor_pen, impact_pos)

# ==============================================================================
# DAMPAK 155MM BONUS: 80-100% PENETRASI SEGALA SUDUT, 1-3 HIT HANCURKAN TANK!
# ==============================================================================
static func _apply_155mm_bonus_on_tank(
	player: Node3D,
	sfx: Node,
	tank: Node3D,
	impact_pos: Vector3,
	is_direct: bool,
	feedback_cb: Callable
) -> void:
	var mult: float = float(player.get("damage_multiplier")) if is_instance_valid(player) else 1.0
	var penetrated: bool = randf() <= Flak88Config.BONUS_TANK_PEN_CHANCE
	var is_one_hit: bool = is_direct and penetrated and (randf() <= Flak88Config.BONUS_TANK_ONE_HIT_CHANCE)

	var final_dmg: float = 0.0
	var mod_crit: String = ""
	if is_one_hit:
		final_dmg = maxf(2700.0, _get_target_hp(tank) + 50.0)
		mod_crit = "AMMO RACK"
	elif penetrated:
		final_dmg = randf_range(Flak88Config.BONUS_TANK_PEN_DMG_MIN, Flak88Config.BONUS_TANK_PEN_DMG_MAX) * mult * (1.0 if is_direct else 0.72)
		if randf() < 0.35:
			mod_crit = "ENGINE"
	else:
		final_dmg = Flak88Config.BONUS_TANK_PARTIAL_DMG * mult * (1.0 if is_direct else 0.65)

	var killed := false
	var ammo_rack_boom := false
	if tank.has_method("apply_flak88_ballistic_damage"):
		var dmg_res: Dictionary = tank.call("apply_flak88_ballistic_damage", final_dmg, impact_pos, mod_crit, "BONUS_155")
		killed = bool(dmg_res.get("killed", false))
		ammo_rack_boom = bool(dmg_res.get("ammo_rack_boom", false)) or is_one_hit
	else:
		_call_take_damage_safe(tank, final_dmg, 1.0, impact_pos)
		killed = _get_target_hp(tank) <= 0.0

	if is_instance_valid(player) and player.has_signal("hit_confirmed"):
		player.hit_confirmed.emit(killed)

	if is_instance_valid(sfx) and sfx.has_method("play"):
		if ammo_rack_boom or is_one_hit:
			sfx.call("play", "ammo_rack", -1.0, 0.04)
		else:
			sfx.call("play", "kill" if killed else "hit", -4.0, 0.05)

	if feedback_cb.is_valid():
		if is_one_hit or ammo_rack_boom:
			feedback_cb.call("155mm BONUS DIRECT KILL! (TOP-ATTACK DETONATION)", Color(1.0, 0.45, 0.14), 2.8)
		elif penetrated:
			feedback_cb.call("155mm BONUS PENETRATION! -%d HP" % int(round(final_dmg)), Color(0.32, 1.0, 0.48), 2.3)
		else:
			feedback_cb.call("155mm BONUS HEAVY BLAST! -%d HP" % int(round(final_dmg)), Color(1.0, 0.80, 0.24), 2.2)

static func resolve_projectile_explosion(
	tree: SceneTree,
	player: Node3D,
	world_root: Node3D,
	sfx: Node,
	impact_pos: Vector3,
	radius: float,
	damage: float,
	armor_pen: float,
	direct_target: Node,
	shot_token: String,
	feedback_cb: Callable
) -> void:
	if is_instance_valid(world_root):
		VFX.spawn_flak88_explosion(world_root, impact_pos, maxf(radius, Flak88Config.BONUS_SPLASH_RADIUS))
		if is_instance_valid(sfx) and sfx.has_method("play"):
			sfx.call("play", "explosion", -3.0, 0.10)

	if tree == null:
		return

	var blast_radius := maxf(radius, Flak88Config.BONUS_SPLASH_RADIUS)
	var seen_ids := {}
	var candidates: Array[Node] = []
	var target_groups: Array[String] = ["enemies", "helicopters"]
	for group_name: String in target_groups:
		for node in tree.get_nodes_in_group(group_name):
			if not is_instance_valid(node):
				continue
			var nid := node.get_instance_id()
			if not seen_ids.has(nid):
				seen_ids[nid] = true
				candidates.append(node)

	var mult: float = float(player.get("damage_multiplier")) if is_instance_valid(player) else 1.0
	var any_soft_hit := false
	var any_soft_kill := false

	for candidate in candidates:
		if not is_instance_valid(candidate) or not (candidate is Node3D):
			continue
		var target := candidate as Node3D
		if not target.is_inside_tree() or target.is_queued_for_deletion():
			continue
		if target.has_method("is_combat_targetable") and target.call("is_combat_targetable") != true:
			continue
		var hp_before := _get_target_hp(target)
		if hp_before >= 0.0 and hp_before <= 0.0:
			continue

		var enemy_type_value: Variant = target.get("enemy_type")
		var is_direct := _is_same_or_related(target, direct_target)
		var is_tank := enemy_type_value != null and int(enemy_type_value) == 1
		var is_helicopter := target.is_in_group("helicopters") or (enemy_type_value != null and int(enemy_type_value) == 3)
		var target_center := target.global_position + (Vector3.ZERO if is_helicopter else Vector3(0.0, 1.2, 0.0))
		var distance := 0.0 if is_direct else target_center.distance_to(impact_pos)

		if is_tank:
			if is_direct or distance <= 6.0:
				_apply_155mm_bonus_on_tank(player, sfx, target, impact_pos, is_direct, feedback_cb)
			continue

		if not is_direct and distance > blast_radius:
			continue

		var falloff := 1.0 if is_direct else lerpf(0.25, 0.85, 1.0 - clampf(distance / maxf(blast_radius, 0.1), 0.0, 1.0))

		if target.has_method("apply_flak88_hit"):
			if is_direct or falloff >= Flak88Config.FLAK88_EFFECTIVE_SPLASH_FALLOFF:
				target.call("apply_flak88_hit", shot_token, impact_pos)
			continue

		var applied_damage := damage * mult * falloff
		var is_heli_lethal := is_helicopter and (is_direct or distance <= Flak88Config.FLAK88_HELI_KILL_RADIUS)
		var effective_hp := maxf(hp_before, 1000.0)
		if is_heli_lethal:
			applied_damage = maxf(applied_damage, effective_hp * 25.0)

		if target.has_method("apply_weapon_damage"):
			target.call("apply_weapon_damage", applied_damage, armor_pen, "flak88_station", impact_pos)
			if is_heli_lethal and is_instance_valid(target) and not target.is_queued_for_deletion() and _get_target_hp(target) > 0.0:
				_call_take_damage_safe(target, applied_damage, 1.0, impact_pos)
		elif target.has_method("take_damage"):
			_call_take_damage_safe(target, applied_damage, armor_pen, impact_pos)

		any_soft_hit = true
		if not is_instance_valid(target) or target.is_queued_for_deletion() or _get_target_hp(target) <= 0.0:
			any_soft_kill = true

	if any_soft_hit and is_instance_valid(player) and player.has_signal("hit_confirmed"):
		player.hit_confirmed.emit(any_soft_kill)
