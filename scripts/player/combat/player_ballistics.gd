extends RefCounted

# ==============================================================================
# PLAYER BUNKER — BALISTIK & SPLASH DAMAGE (FLAKVIERLING 38 & DUAL AA-CANNON)
# ==============================================================================

const EnemyScript = preload("res://scripts/enemy.gd")
const DUAL_AA_ARMOR_PEN: float = 1.25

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
		if cur.is_in_group("airdrops"):
			return cur
		cur = cur.get_parent()
		depth += 1
	return null

static func compute_dual_aa_target_damage(enemy: Node, base_damage: float, falloff: float, is_primary_hit: bool) -> float:
	if not is_instance_valid(enemy):
		return base_damage * falloff
	var enemy_type_value: Variant = enemy.get("enemy_type")
	var target_max_hp_value: Variant = enemy.get("max_hp")
	var target_armor_value: Variant = enemy.get("armor")
	if target_max_hp_value == null:
		return base_damage * falloff
	var target_max_hp: float = maxf(1.0, float(target_max_hp_value))
	var target_armor: float = maxf(0.0, float(target_armor_value)) if target_armor_value != null else 0.0
	var effective_damage_factor: float = maxf(1.0 - maxf(0.0, target_armor - DUAL_AA_ARMOR_PEN * 0.65), 0.15)
	var guaranteed_actual_damage: float = 0.0
	match int(enemy_type_value):
		0, 4:
			if is_primary_hit or falloff >= 0.35:
				guaranteed_actual_damage = target_max_hp * 1.15
		3:
			if is_primary_hit or falloff >= 0.55:
				guaranteed_actual_damage = target_max_hp * 1.15
		2, 7:
			if is_primary_hit or falloff >= 0.65:
				guaranteed_actual_damage = target_max_hp * 0.57
	if guaranteed_actual_damage > 0.0:
		return guaranteed_actual_damage / effective_damage_factor
	return base_damage * falloff

static func apply_weapon_damage_to_target(target: Node, amount: float, armor_pen: float, hit_pos: Vector3, weapon_id: String) -> bool:
	if not is_instance_valid(target):
		return false
	if target.is_in_group("landing_craft") and target.has_method("apply_weapon_damage"):
		return bool(target.call("apply_weapon_damage", amount, armor_pen, weapon_id, hit_pos))
	if target.has_method("take_damage"):
		return bool(target.call("take_damage", amount, armor_pen, hit_pos))
	return false

static func apply_splash_damage(
	tree: SceneTree,
	sfx: Node,
	pos: Vector3,
	radius: float,
	damage: float,
	armor_pen: float,
	airburst: bool = false,
	direct_target: Node = null,
	proximity_trigger: bool = false,
	is_dual_aa: bool = false,
	weapon_id: String = ""
) -> Dictionary:
	var any_hit := false
	var any_kill := false
	var direct_enemy: Node = direct_target if is_instance_valid(direct_target) and direct_target.has_method("take_damage") else null
	if direct_enemy != null:
		var direct_type: Variant = direct_enemy.get("enemy_type")
		var direct_multiplier := 0.90 if proximity_trigger else 1.0
		if airburst and (direct_type == 3 or direct_type == 6):
			direct_multiplier *= 1.35
		var direct_damage: float = damage * direct_multiplier
		if is_dual_aa:
			direct_damage = compute_dual_aa_target_damage(direct_enemy, damage, 1.0, true)
			if airburst and direct_type == 6:
				direct_damage *= 1.35
		var direct_killed := apply_weapon_damage_to_target(direct_enemy, direct_damage, armor_pen, pos, weapon_id)
		any_hit = true
		any_kill = any_kill or direct_killed

	if radius <= 0.001:
		if any_hit and is_instance_valid(sfx):
			sfx.play("kill" if any_kill else "hit", -6.0, 0.06)
		return {"hit": any_hit, "kill": any_kill}

	if tree != null:
		for supply in tree.get_nodes_in_group("airdrops"):
			if not is_instance_valid(supply) or not (supply is Node3D):
				continue
			var supply_node := supply as Node3D
			var supply_center := supply_node.global_position + Vector3(0.0, 2.2, 0.0)
			if supply_center.distance_to(pos) <= radius + 2.0 and supply_node.has_method("take_damage"):
				supply_node.call("take_damage", damage, armor_pen)
				any_hit = true

	var safe_radius := maxf(radius, 0.001)
	for enemy in EnemyScript.get_active_enemies():
		if not is_instance_valid(enemy) or enemy == direct_enemy or not enemy.has_method("take_damage"):
			continue
		var enemy_node := enemy as Node3D
		if enemy_node == null:
			continue
		var enemy_type: Variant = enemy_node.get("enemy_type")
		var is_air_target: bool = enemy_type == 3 or enemy_type == 6
		var center := enemy_node.global_position if is_air_target else enemy_node.global_position + Vector3(0.0, 1.2, 0.0)
		var raw_dist := pos.distance_to(center)
		var body_pad := 0.6
		if enemy_type in [7, 5]:
			body_pad = 4.5
		elif enemy_type in [1, 2, 3, 6]:
			body_pad = 2.5
		var eff_dist := maxf(0.0, raw_dist - body_pad)
		if eff_dist <= radius:
			var falloff := 1.0 - (eff_dist / safe_radius) * 0.55
			var air_multiplier := 1.35 if airburst and is_air_target else 1.0
			var splash_damage: float = damage * falloff * air_multiplier
			if is_dual_aa:
				splash_damage = compute_dual_aa_target_damage(enemy_node, damage, falloff, false)
				if enemy_type == 6 and airburst:
					splash_damage *= 1.35
			var killed := apply_weapon_damage_to_target(enemy_node, splash_damage, armor_pen, pos, weapon_id)
			any_hit = true
			any_kill = any_kill or killed

	if any_hit and is_instance_valid(sfx):
		sfx.play("kill" if any_kill else "hit", -6.0, 0.06)
	return {"hit": any_hit, "kill": any_kill}
