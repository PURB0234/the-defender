extends RefCounted

# Kriteria jarak dan arc AI untuk Flakvierling 38 pada bunker utama.

static func is_in_range(gunner: Node3D, target: Node3D) -> bool:
	var distance := gunner.global_position.distance_to(target.global_position)
	var is_air := target.is_in_group("helicopters") or int(target.get("enemy_type")) == 6
	return distance >= (18.0 if is_air else 10.0) and distance <= 220.0

static func within_weapon_arc(gunner: Node3D, target: Node3D) -> bool:
	var delta := target.global_position - gunner.global_position
	var elevation := rad_to_deg(atan2(delta.y, Vector2(delta.x, delta.z).length()))
	return elevation >= -16.0 and elevation <= 68.0
