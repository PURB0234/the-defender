@tool
extends RefCounted

# Konfigurasi statis Dual AA-Cannon.
# Nilai dipertahankan identik dengan registry weapon sebelumnya.

static func create_weapon(fire_type: int) -> Dictionary:
	return {
		"id": "dual_autocannon",
		"key": 2,
		"name": "DUAL AA-CANNON",
		"subtitle": "Meriam Ganda Anti-Udara & Baja",
		"fire_type": fire_type,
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
	}
