@tool
extends RefCounted

# Registry/facade untuk seluruh senjata stasiun bunker.
# Data Flakvierling 38 dan Dual AA-Cannon didefinisikan pada modul masing-masing.
# Data Flak 88 tetap berada di registry karena implementasinya sudah modular terpisah.

const Flak38WeaponData = preload("res://scripts/weapons/flakvierling_38/config/flak38_weapon_data.gd")
const DualAAWeaponData = preload("res://scripts/weapons/dual_aa/dual_aa_weapon_data.gd")

enum FireType {
	CANNON_SHELL,
	FLAK_AUTOCANNON
}

static func get_weapons() -> Array[Dictionary]:
	return [
		Flak38WeaponData.create_weapon(FireType.FLAK_AUTOCANNON),
		DualAAWeaponData.create_weapon(FireType.FLAK_AUTOCANNON),
		{
			"id": "flak88_station",
			"key": 3,
			"name": "FLAK 88",
			"subtitle": "Artileri Berat 88mm / 155mm BONUS",
			"fire_type": FireType.CANNON_SHELL,
			"damage": 245.0,
			"fire_rate": 1.85,
			"spread": 0.0,
			"ammo": 100,
			"recoil": 0.19,
			"splash_radius": 0.0,
			"projectile_speed": 185.0,
			"armor_pen": 1.0,
			"color": Color(0.42, 0.46, 0.36),
			"cost_ammo": 350,
			"ammo_pack": 8,
			"sfx": "flak88"
		}
	]
