@tool
extends RefCounted

# Konfigurasi statis Flakvierling 38.
# Nilai dipertahankan identik dengan registry weapon sebelumnya.

static func create_weapon(fire_type: int) -> Dictionary:
	return {
		"id": "flakvierling_38",
		"key": 1,
		"name": "FLAKVIERLING 38",
		"subtitle": "Meriam Otomatis Quad 20mm",
		"fire_type": fire_type,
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
	}
