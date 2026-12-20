@tool
extends RefCounted

# Konfigurasi 3 senjata stasiun bunker aktif:
# [1] Flakvierling 38 (Bunker Utama), [2] Dual AA-Cannon (Bunker Dual AA), [3] Flak 88 (155mm BONUS).
# Unit ke-4 adalah Tank Leopard 2A7A1 yang diaktifkan dengan tombol [T].

enum FireType {
	CANNON_SHELL,
	FLAK_AUTOCANNON
}

static func get_weapons() -> Array[Dictionary]:
	return [
		{
			"id": "flakvierling_38",
			"key": 1,
			"name": "FLAKVIERLING 38",
			"subtitle": "Meriam Otomatis Quad 20mm",
			"fire_type": FireType.FLAK_AUTOCANNON,
			"damage": 260.0,
			"fire_rate": 0.105,
			"spread": 0.010,
			"ammo": 320,
			"recoil": 0.0,
			"splash_radius": 0.0,
			"projectile_speed": 310.0,
			"armor_pen": 2.0,
			"projectile_type": "heavy_aa_kinetic",
			"is_explosive": false,
			"use_proximity_fuse": false,
			"color": Color(0.34, 0.39, 0.32),
			"cost_ammo": 300,
			"ammo_pack": 80,
			"sfx": "flakvierling"
		},
		{
			"id": "dual_autocannon",
			"key": 2,
			"name": "DUAL AA-CANNON",
			"subtitle": "Meriam Ganda Anti-Udara & Baja",
			"fire_type": FireType.FLAK_AUTOCANNON,
			"damage": 165.0,
			"fire_rate": 0.21,
			"spread": 0.008,
			"ammo": 200,
			"recoil": 0.024,
			"splash_radius": 12.0,
			"projectile_speed": 375.0,
			"armor_pen": 1.25,
			"color": Color(0.30, 0.36, 0.34),
			"cost_ammo": 240,
			"ammo_pack": 60,
			"sfx": "autocannon"
		},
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
