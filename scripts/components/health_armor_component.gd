extends Node
class_name HealthArmorComponent

signal damaged(current_hp: float, max_hp: float, amount: float)
signal damage_stage_changed(stage: int)
signal depleted()

@export var max_hp: float = 1700.0
@export var armor_tier: String = "light_armor"

var current_hp: float = 1700.0
var damage_stage: int = 0
var _depleted_emitted: bool = false

func configure(p_max_hp: float, p_armor_tier: String = "light_armor") -> void:
	max_hp = maxf(1.0, p_max_hp)
	current_hp = max_hp
	armor_tier = p_armor_tier
	damage_stage = 0
	_depleted_emitted = false

func apply_damage(raw_damage: float, armor_pen: float = 0.5) -> float:
	if _depleted_emitted or current_hp <= 0.0 or raw_damage <= 0.0:
		return 0.0

	var penetration := clampf(armor_pen, 0.0, 1.0)
	var damage_factor := 1.0
	match armor_tier:
		"light_armor":
			damage_factor = 0.38 if penetration < 0.8 else lerpf(0.82, 0.95, clampf((penetration - 0.8) / 0.2, 0.0, 1.0))
		"heavy_armor":
			damage_factor = 0.20 if penetration < 0.8 else lerpf(0.82, 1.0, clampf((penetration - 0.8) / 0.2, 0.0, 1.0))
		"aircraft_armor":
			damage_factor = 0.18 if penetration >= 0.8 else 0.14

	var applied := minf(current_hp, maxf(raw_damage * damage_factor, raw_damage * 0.05))
	current_hp = maxf(0.0, current_hp - applied)
	damaged.emit(current_hp, max_hp, applied)
	_update_damage_stage()

	if current_hp <= 0.0 and not _depleted_emitted:
		_depleted_emitted = true
		depleted.emit()
	return applied

func restore(amount: float) -> void:
	if _depleted_emitted or amount <= 0.0:
		return
	current_hp = minf(max_hp, current_hp + amount)
	damaged.emit(current_hp, max_hp, -amount)
	_update_damage_stage()

func _update_damage_stage() -> void:
	var ratio := current_hp / maxf(max_hp, 1.0)
	var next_stage := 2 if ratio < 0.40 else (1 if ratio < 0.70 else 0)
	if next_stage == damage_stage:
		return
	damage_stage = next_stage
	damage_stage_changed.emit(damage_stage)
