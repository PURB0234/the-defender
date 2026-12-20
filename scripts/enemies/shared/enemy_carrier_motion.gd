extends RefCounted

# ==============================================================================
# ENEMIES / SHARED — AMPHIBIOUS CARRIER EMBARK & DISEMBARK MOTION (LCVP / LCM-3)
# ==============================================================================

const EnemyTerrainUtils = preload("res://scripts/enemies/shared/enemy_terrain_utils.gd")

var carrier: Node3D = null
var carrier_slot: Node3D = null
var carrier_ramp_start: Vector3 = Vector3.ZERO
var carrier_exit: Vector3 = Vector3.ZERO
var carrier_walk_speed: float = 4.6
var carrier_disembark_segment: int = 0
var carrier_foot_offset: float = 0.06

func clear() -> void:
	carrier = null
	carrier_slot = null
	carrier_disembark_segment = 0

func begin_embark(unit: CharacterBody3D, p_carrier: Node3D, slot: Node3D) -> bool:
	if not unit.is_inside_tree() or not is_instance_valid(p_carrier) or not is_instance_valid(slot):
		return false
	carrier = p_carrier
	carrier_slot = slot
	unit.velocity = Vector3.ZERO
	unit.global_position = slot.global_position + Vector3.UP * carrier_foot_offset
	unit.rotation.y = p_carrier.global_rotation.y
	return true

func begin_disembark(unit: CharacterBody3D, ramp_start_pos: Vector3, exit_world_pos: Vector3) -> void:
	carrier_ramp_start = ramp_start_pos
	carrier_exit = exit_world_pos
	carrier_disembark_segment = 0
	carrier_slot = null
	unit.velocity = Vector3.ZERO

func detach_from_carrier(unit: CharacterBody3D) -> void:
	if not is_instance_valid(carrier):
		return
	var destination: Node = carrier.get_parent()
	if is_instance_valid(destination) and unit.get_parent() != destination:
		unit.reparent(destination, true)

# Returns true if disembark finished and carrier_state should become NONE
func step(unit: CharacterBody3D, carrier_state_val: int, terrain: Node3D, bunker_position: Vector3, delta: float) -> bool:
	if carrier_state_val == 1: # EMBARKED
		if is_instance_valid(carrier) and is_instance_valid(carrier_slot):
			unit.global_position = carrier_slot.global_position + Vector3.UP * carrier_foot_offset
			unit.rotation.y = carrier.global_rotation.y
		return false
	if carrier_state_val != 2: # DISEMBARKING
		return false

	var target: Vector3 = carrier_ramp_start if carrier_disembark_segment == 0 else carrier_exit
	var offset: Vector3 = target - unit.global_position
	var step_dist: float = carrier_walk_speed * delta
	if offset.length() > step_dist:
		unit.global_position += offset.normalized() * step_dist
	else:
		unit.global_position = target
	var terrain_y: float = EnemyTerrainUtils.terrain_height_at(terrain, unit.global_position.x, unit.global_position.z)
	unit.global_position.y = maxf(unit.global_position.y, terrain_y + carrier_foot_offset)
	if unit.global_position.distance_to(target) <= 0.20:
		if carrier_disembark_segment == 0:
			carrier_disembark_segment = 1
		else:
			clear()
			unit.global_position.y = maxf(carrier_exit.y, terrain_y + carrier_foot_offset)
			var to_bunker: Vector3 = bunker_position - unit.global_position
			to_bunker.y = 0.0
			if to_bunker.length_squared() > 0.001:
				unit.rotation.y = atan2(-to_bunker.x, -to_bunker.z)
			return true
	return false
