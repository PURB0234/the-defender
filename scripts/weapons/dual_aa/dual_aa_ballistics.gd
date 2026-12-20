extends RefCounted

# Aturan damage khusus Dual AA-Cannon.
# Diletakkan terpisah agar balancing senjata ini tidak bercampur dengan
# resolver damage umum milik player.

const DUAL_AA_ARMOR_PEN: float = 1.25

static func compute_target_damage(enemy: Node, base_damage: float, falloff: float, is_primary_hit: bool) -> float:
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
