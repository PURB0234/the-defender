extends RefCounted

const MAX_LEVEL := 5
const COSTS := {
	"bunker_armor": [250, 450, 700, 1000, 1400],
	"weapon_damage": [300, 550, 850, 1200, 1650],
	"reload_speed": [250, 450, 700, 1000, 1400]
}
const LABELS := {
	"bunker_armor": "BUNKER ARMOR",
	"weapon_damage": "WEAPON DAMAGE",
	"reload_speed": "RELOAD SPEED"
}

static func get_level(upgrades: Dictionary, upgrade_id: String) -> int:
	return clampi(int(upgrades.get(upgrade_id, 0)), 0, MAX_LEVEL)

static func get_cost(upgrades: Dictionary, upgrade_id: String) -> int:
	if not COSTS.has(upgrade_id):
		return -1
	var level := get_level(upgrades, upgrade_id)
	if level >= MAX_LEVEL:
		return -1
	return COSTS[upgrade_id][level]

static func purchase(upgrades: Dictionary, upgrade_id: String, coins: int) -> Dictionary:
	var cost := get_cost(upgrades, upgrade_id)
	if cost < 0:
		return {"success": false, "coins": coins, "reason": "MAX"}
	if coins < cost:
		return {"success": false, "coins": coins, "reason": "COINS"}
	upgrades[upgrade_id] = get_level(upgrades, upgrade_id) + 1
	return {"success": true, "coins": coins - cost, "reason": "OK"}

static func get_bunker_multiplier(upgrades: Dictionary) -> float:
	return 1.0 + get_level(upgrades, "bunker_armor") * 0.12

static func get_weapon_multiplier(upgrades: Dictionary) -> float:
	return 1.0 + get_level(upgrades, "weapon_damage") * 0.08

static func get_reload_multiplier(upgrades: Dictionary) -> float:
	return maxf(0.65, 1.0 - get_level(upgrades, "reload_speed") * 0.07)
