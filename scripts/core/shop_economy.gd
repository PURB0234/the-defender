extends RefCounted

# ==============================================================================
# CORE — SHOP ECONOMY (AMMO, FLAK 88, LEOPARD 2A7A1, REPAIR, UPGRADES)
# ==============================================================================

const Flak88AmmoData = preload("res://scripts/weapons/flak_88/config/flak88_ammo_data.gd")
const LeopardAmmoData = preload("res://scripts/leopard/config/leopard_ammo_data.gd")
const UpgradeManager = preload("res://scripts/core/upgrade_manager.gd")

static func buy_standard_ammo(player: Node3D, coins: int, target_idx: int) -> Dictionary:
	var idx: int = int(player.get("current_index")) if target_idx < 0 else target_idx
	var weapons: Array = player.get("weapons")
	if idx < 0 or idx >= weapons.size():
		return {"ok": false, "coins": coins, "banner": ""}
	var w: Dictionary = weapons[idx]
	var cost := int(w.get("cost_ammo", 0))
	if cost <= 0:
		return {"ok": false, "coins": coins, "banner": "AMUNISI SENJATA INI SUDAH TAK TERBATAS!"}
	if coins < cost:
		return {"ok": false, "coins": coins, "banner": "KOIN TIDAK CUKUP! BUTUH %d KOIN" % cost}
	player.call("add_ammo", idx, int(w.get("ammo_pack", 0)))
	return {"ok": true, "coins": coins - cost, "banner": ""}

static func buy_flak88_single(player: Node3D, coins: int, ammo_id: String, quantity: int) -> Dictionary:
	if quantity <= 0:
		return {"ok": false, "coins": coins, "banner": ""}
	var target_id: String = "BONUS_155" if ammo_id.is_empty() else ammo_id
	var total_cost: int = quantity * Flak88AmmoData.get_unit_price(target_id)
	if coins < total_cost:
		return {"ok": false, "coins": coins, "banner": "KOIN TIDAK CUKUP! BUTUH %d KOIN UNTUK %d %s" % [total_cost, quantity, target_id]}
	if is_instance_valid(player) and player.has_method("add_flak88_ammo"):
		player.call("add_flak88_ammo", target_id, quantity)
	return {"ok": true, "coins": coins - total_cost, "banner": "TERBELI +%d PELURU FLAK 88 (%s)!" % [quantity, target_id]}

static func buy_flak88_batch(player: Node3D, coins: int, orders: Dictionary) -> Dictionary:
	var total_cost := 0
	var total_shells := 0
	for ammo_id_var in orders.keys():
		var aid: String = str(ammo_id_var)
		var qty: int = maxi(0, int(orders[ammo_id_var]))
		total_cost += qty * Flak88AmmoData.get_unit_price(aid)
		total_shells += qty
	if total_shells <= 0:
		return {"ok": false, "coins": coins, "banner": ""}
	if coins < total_cost:
		return {"ok": false, "coins": coins, "banner": "KOIN TIDAK CUKUP! TOTAL %d KOIN" % total_cost}
	for ammo_id_var in orders.keys():
		var aid: String = str(ammo_id_var)
		var qty: int = maxi(0, int(orders[ammo_id_var]))
		if qty > 0 and is_instance_valid(player) and player.has_method("add_flak88_ammo"):
			player.call("add_flak88_ammo", aid, qty)
	return {"ok": true, "coins": coins - total_cost, "banner": "TERBELI +%d PELURU 155MM BONUS FLAK 88!" % total_shells}

static func buy_leopard_single(leopard_tank: Node3D, coins: int, ammo_id: String, quantity: int) -> Dictionary:
	if quantity <= 0 or not is_instance_valid(leopard_tank):
		return {"ok": false, "coins": coins, "banner": ""}
	var total_cost: int = quantity * LeopardAmmoData.get_unit_price(ammo_id)
	if coins < total_cost:
		return {"ok": false, "coins": coins, "banner": "KOIN TIDAK CUKUP! BUTUH %d KOIN UNTUK %d %s (120MM)" % [total_cost, quantity, ammo_id]}
	leopard_tank.call("add_ammo", ammo_id, quantity)
	return {"ok": true, "coins": coins - total_cost, "banner": "TERBELI +%d PELURU 120MM %s LEOPARD!" % [quantity, ammo_id]}

static func buy_leopard_batch(leopard_tank: Node3D, coins: int, orders: Dictionary) -> Dictionary:
	if not is_instance_valid(leopard_tank):
		return {"ok": false, "coins": coins, "banner": ""}
	var total_cost := 0
	var total_shells := 0
	for ammo_id_var in orders.keys():
		var aid: String = str(ammo_id_var)
		var qty: int = maxi(0, int(orders[ammo_id_var]))
		total_cost += qty * LeopardAmmoData.get_unit_price(aid)
		total_shells += qty
	if total_shells <= 0:
		return {"ok": false, "coins": coins, "banner": ""}
	if coins < total_cost:
		return {"ok": false, "coins": coins, "banner": "KOIN TIDAK CUKUP! TOTAL %d KOIN" % total_cost}
	for ammo_id_var in orders.keys():
		var aid: String = str(ammo_id_var)
		var qty: int = maxi(0, int(orders[ammo_id_var]))
		if qty > 0:
			leopard_tank.call("add_ammo", aid, qty)
	return {"ok": true, "coins": coins - total_cost, "banner": "TERBELI +%d PELURU 120MM LEOPARD 2A7A1!" % total_shells}

static func get_upgrade_costs(upgrades: Dictionary) -> Dictionary:
	var result := {}
	var ids: Array[String] = ["bunker_armor", "weapon_damage"]
	for upgrade_id: String in ids:
		result[upgrade_id] = UpgradeManager.get_cost(upgrades, upgrade_id)
	return result
