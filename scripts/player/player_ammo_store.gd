extends RefCounted

# ==============================================================================
# PLAYER BUNKER — AMMO INVENTORY, FLAK 88 STOCK & SAVE/LOAD MIGRATION
# ==============================================================================

const Flak88AmmoData = preload("res://scripts/weapons/flak_88/config/flak88_ammo_data.gd")

static func get_weapon_index_by_id(weapons: Array[Dictionary], weapon_id: String) -> int:
	for i in range(weapons.size()):
		if str(weapons[i].get("id", "")) == weapon_id:
			return i
	return -1

static func sync_flak88_weapon_slot(weapons: Array[Dictionary], flak88_ammo: Dictionary, active_ammo: String) -> int:
	var f88_idx: int = get_weapon_index_by_id(weapons, "flak88_station")
	if f88_idx >= 0 and typeof(weapons[f88_idx]) == TYPE_DICTIONARY:
		weapons[f88_idx]["ammo"] = get_flak88_ammo_count(flak88_ammo, active_ammo)
		weapons[f88_idx]["active_ammo_type"] = active_ammo
	return f88_idx

static func get_flak88_ammo_count(flak88_ammo: Dictionary, ammo_id: String) -> int:
	return maxi(0, int(flak88_ammo.get(ammo_id, 0)))

static func add_flak88_ammo(weapons: Array[Dictionary], flak88_ammo: Dictionary, active_ammo: String, ammo_id: String, amount: int) -> int:
	if not flak88_ammo.has(ammo_id) or amount <= 0:
		return -1
	flak88_ammo[ammo_id] = maxi(0, int(flak88_ammo[ammo_id]) + amount)
	return sync_flak88_weapon_slot(weapons, flak88_ammo, active_ammo)

static func consume_flak88_ammo(weapons: Array[Dictionary], flak88_ammo: Dictionary, active_ammo: String, ammo_id: String, amount: int = 1) -> Dictionary:
	if not flak88_ammo.has(ammo_id) or amount <= 0:
		return {"ok": false, "slot_index": -1}
	var cur: int = int(flak88_ammo[ammo_id])
	if cur < amount:
		return {"ok": false, "slot_index": -1}
	flak88_ammo[ammo_id] = cur - amount
	var f88_idx: int = sync_flak88_weapon_slot(weapons, flak88_ammo, active_ammo)
	return {"ok": true, "slot_index": f88_idx}

static func add_weapon_ammo(weapons: Array[Dictionary], index: int, amount: int) -> bool:
	if index < 0 or index >= weapons.size() or amount <= 0:
		return false
	var weapon: Dictionary = weapons[index]
	if int(weapon["ammo"]) >= 0:
		weapon["ammo"] = int(weapon["ammo"]) + amount
	return true

static func consume_weapon_ammo(weapons: Array[Dictionary], index: int, amount: int = 1) -> bool:
	if index < 0 or index >= weapons.size() or amount <= 0:
		return false
	var weapon: Dictionary = weapons[index]
	var current_ammo: int = int(weapon.get("ammo", 0))
	if current_ammo == 0:
		return false
	if current_ammo > 0:
		weapon["ammo"] = maxi(0, current_ammo - amount)
		weapons[index] = weapon
	return true

static func serialize_ammo(weapons: Array[Dictionary], flak88_ammo: Dictionary, active_ammo: String) -> Dictionary:
	var ammo_data: Dictionary = {}
	for weapon in weapons:
		ammo_data[str(weapon["id"])] = {"ammo": int(weapon["ammo"])}
	ammo_data["flak88_ammo_types"] = flak88_ammo.duplicate()
	ammo_data["flak88_active_ammo"] = active_ammo
	return ammo_data

static func apply_saved_ammo(weapons: Array[Dictionary], ammo_data: Dictionary) -> Dictionary:
	for weapon in weapons:
		var weapon_id: String = str(weapon["id"])
		if not ammo_data.has(weapon_id) or typeof(ammo_data[weapon_id]) != TYPE_DICTIONARY:
			continue
		var saved_weapon: Dictionary = ammo_data[weapon_id]
		var saved_ammo: int = int(saved_weapon.get("ammo", -999999))
		if saved_ammo == -999999:
			saved_ammo = int(saved_weapon.get("ammo_in_mag", weapon["ammo"]))
			var legacy_reserve: int = int(saved_weapon.get("reserve_ammo", 0))
			if legacy_reserve >= 0:
				saved_ammo += legacy_reserve
		if int(weapon["ammo"]) < 0:
			weapon["ammo"] = -1
		else:
			weapon["ammo"] = maxi(0, saved_ammo)

	var saved_flak: Variant = ammo_data.get("flak88_ammo_types", null)
	var new_flak_ammo: Dictionary = Flak88AmmoData.create_default_stock()
	if typeof(saved_flak) == TYPE_DICTIONARY:
		var saved_flak_dict: Dictionary = saved_flak
		for ammo_id in Flak88AmmoData.AMMO_ORDER:
			if saved_flak_dict.has(ammo_id):
				new_flak_ammo[ammo_id] = maxi(0, int(saved_flak_dict[ammo_id]))
	var saved_active: String = str(ammo_data.get("flak88_active_ammo", "BONUS_155"))
	var resolved_active: String = saved_active if new_flak_ammo.has(saved_active) else "BONUS_155"
	sync_flak88_weapon_slot(weapons, new_flak_ammo, resolved_active)
	return {
		"flak88_ammo": new_flak_ammo,
		"flak88_active_ammo": resolved_active,
	}
