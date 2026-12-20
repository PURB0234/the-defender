extends RefCounted

# Kriteria target dan arc AI khusus Dual AA-Cannon.
# Dual AA hanya boleh mengunci helicopter controller dengan kontrak target yang valid.

static func is_valid_target(candidate: Variant, helicopter_controller_script: Script) -> bool:
	# Accept Variant so a freed Object reference can be rejected before Node3D checks.
	if not is_instance_valid(candidate) or not candidate is Node3D:
		return false
	if not candidate.is_inside_tree() or candidate.is_queued_for_deletion():
		return false
	if candidate.get_script() != helicopter_controller_script:
		return false
	if not candidate.is_in_group("enemies") or not candidate.is_in_group("helicopters"):
		return false
	var enemy_type_value: Variant = candidate.get("enemy_type")
	if enemy_type_value == null or int(enemy_type_value) != 3:
		return false
	if bool(candidate.get("_is_dead")):
		return false
	var hp_value: Variant = candidate.get("hp")
	return hp_value != null and float(hp_value) > 0.0

static func is_in_range(gunner: Node3D, target: Node3D, helicopter_controller_script: Script) -> bool:
	var distance := gunner.global_position.distance_to(target.global_position)
	return is_valid_target(target, helicopter_controller_script) and distance >= 25.0 and distance <= 360.0

static func within_helicopter_arc(gunner: Node3D, target: Node3D) -> bool:
	var delta := target.global_position - gunner.global_position
	var elevation := rad_to_deg(atan2(delta.y, Vector2(delta.x, delta.z).length()))
	return elevation >= -14.0 and elevation <= 78.0
