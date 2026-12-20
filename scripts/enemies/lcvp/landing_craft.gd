extends AnimatableBody3D

const EnemyScript = preload("res://scripts/enemy.gd")
const VFX = preload("res://scripts/vfx.gd")
const LcvpVisuals = preload("res://scripts/enemies/lcvp/lcvp_visuals.gd")

enum MotionState { APPROACHING, BEACHING, RAMP_OPENING, DISEMBARKING, RETREATING, DESTROYED }

signal passenger_spawned(enemy: Node3D)
signal died(enemy: Node3D, reward_coins: int, score_value: int)
signal retreated(craft: Node3D)

const MODEL_PATH := "res://assets/models/vehicles/lcvp_24.glb"
const MODEL_SCALE := 1.2
const RAMP_OPEN_DURATION := 1.1
const RAMP_CLOSE_DURATION := 1.1
const TROOP_RELEASE_INTERVAL := 0.62
const APPROACH_SPEED_MIN := 6.5
const APPROACH_SPEED_MAX := 7.5
const RETREAT_SPEED := 10.0
const RETREAT_END_Z := 400.0
const SLOT_NAMES := [
	"Troop_Slot_01", "Troop_Slot_02", "Troop_Slot_03", "Troop_Slot_04",
	"Troop_Slot_05", "Troop_Slot_06", "Troop_Slot_07", "Troop_Slot_08"
]

# Beachhead vessel-only durability tuning. These multipliers never affect enemy units.
const BASE_HULL_HP := 350.0
const HULL_HP_PER_WAVE := 22.0
const HULL_DAMAGE_MULTIPLIERS := {
	"flakvierling_38": 0.030,
	"dual_autocannon": 0.080,
	"flak88_station": 0.300
}
const DEFAULT_HULL_DAMAGE_MULTIPLIER := 0.12
const HULL_ARMOR_FACTOR_MIN := 0.42
const DAMAGE_SMOKE_THRESHOLD := 0.60
const DAMAGE_FIRE_THRESHOLD := 0.30

var motion_state: MotionState = MotionState.APPROACHING
var enemy_type: int = EnemyScript.EnemyType.LANDING_CRAFT
var _is_dead: bool = false
var hp: float = BASE_HULL_HP
var max_hp: float = BASE_HULL_HP
var armor: float = 0.42
var reward_coins: int = 300
var score_value: int = 550

var _terrain: Node3D
var _water_y: float = 0.0
var _shore_z: float = 52.0
var _stop_z: float = 58.2
var _retreat_end_z: float = 380.0
var _bow_clearance_z: float = 10.5
var _lane_x: float = 0.0
var _wave: int = 1
var _approach_speed: float = 7.0
var _time: float = 0.0
var _wake_timer: float = 0.0
var _ramp_time: float = 0.0
var _release_timer: float = 0.0
var _release_index: int = 0
var _post_disembark_hold: float = -1.0
var _destroy_timer: float = 0.0
var _destroyed_at_sea: bool = false
var _ticket_resolved: bool = false
var _model: Node3D
var _ramp: Node3D
var _ramp_exit: Node3D
var _ramp_start: Node3D
var _pulley_left: Node3D
var _pulley_right: Node3D
var _lug_left: Node3D
var _lug_right: Node3D
var _cable_left: MeshInstance3D
var _cable_right: MeshInstance3D
var _slots: Array[Node3D] = []
var _passengers: Array[Node3D] = []
var _passenger_lateral_offsets: Array[float] = []
var _hp_bar_fill: MeshInstance3D
var _smoke_particles: GPUParticles3D
var _fire_particles: GPUParticles3D
var _smoke_started: bool = false
var _fire_started: bool = false
var _flak88_hits_taken: int = 0
var _flak88_hit_events: Array[String] = []

func _ready() -> void:
	# This craft is moved by script every physics tick. Keep its Node3D transform
	# authoritative so launch-time global_position validation reads the assigned spawn.
	sync_to_physics = false
	print("[Stage1_LCVP_DIAG] legacy sync_to_physics=true -> active sync_to_physics=%s" % str(sync_to_physics))
	collision_layer = 2
	collision_mask = 0
	add_to_group("enemies")
	add_to_group("landing_craft")

func launch_manifest(manifest: Dictionary, terrain_ref: Node3D, water_y: float, wave_number: int, bunker_position: Vector3, sfx_ref: Node) -> bool:
	if not is_inside_tree() or not is_instance_valid(terrain_ref):
		return false
	_terrain = terrain_ref
	_water_y = water_y
	_wave = maxi(1, wave_number)
	_lane_x = float(manifest.get("lane_x", 0.0))
	_approach_speed = randf_range(APPROACH_SPEED_MIN, APPROACH_SPEED_MAX)
	_shore_z = float(_terrain.call("get_beachhead_shoreline_z", _lane_x)) if _terrain.has_method("get_beachhead_shoreline_z") else 52.0
	max_hp = BASE_HULL_HP + float(_wave - 1) * HULL_HP_PER_WAVE
	hp = max_hp
	_flak88_hits_taken = 0
	_flak88_hit_events.clear()
	var spawn_z: float = _shore_z + randf_range(350.0, 450.0)
	_retreat_end_z = spawn_z
	global_position = Vector3(_lane_x, _water_y - 0.32, spawn_z)
	rotation = Vector3.ZERO
	var spawn_readback: Vector3 = global_position
	print("[Stage1_LCVP_DIAG] spawn assigned_z=%.2f local_z=%.2f global_z=%.2f sync_to_physics=%s lane_x=%.1f" % [
		spawn_z, position.z, spawn_readback.z, str(sync_to_physics), _lane_x
	])
	if not is_equal_approx(spawn_readback.z, spawn_z):
		push_error("[Stage1_LCVP] Spawn transform did not apply immediately: assigned Z %.2f but global Z read back %.2f (sync_to_physics=%s)." % [
			spawn_z, spawn_readback.z, str(sync_to_physics)
		])
		return false
	if spawn_readback.z < 145.0:
		push_error("[Stage1_LCVP] Spawn point failed ocean-distance validation: global Z %.2f (expected >= 145)." % spawn_readback.z)
		return false

	var packed_model: PackedScene = load(MODEL_PATH) as PackedScene
	if packed_model == null:
		push_warning("[Stage2_LCVP] Unable to load " + MODEL_PATH)
		return false
	_model = packed_model.instantiate() as Node3D
	if not is_instance_valid(_model):
		push_warning("[Stage2_LCVP] LCVP GLB did not instantiate as Node3D.")
		return false
	_model.name = "LCVP24_Model"
	_model.scale = Vector3.ONE * MODEL_SCALE
	add_child(_model)

	_ramp = _model.find_child("Bow_Ramp_Pivot", true, false) as Node3D
	_ramp_start = _model.find_child("Ramp_Start_Point", true, false) as Node3D
	_ramp_exit = _model.find_child("Ramp_Exit_Point", true, false) as Node3D
	_pulley_left = _model.find_child("Cable_Pulley_L", true, false) as Node3D
	_pulley_right = _model.find_child("Cable_Pulley_R", true, false) as Node3D
	_lug_left = _model.find_child("Cable_Lug_L", true, false) as Node3D
	_lug_right = _model.find_child("Cable_Lug_R", true, false) as Node3D
	if not is_instance_valid(_ramp):
		push_warning("[Stage2_LCVP] Bow_Ramp_Pivot missing from LCVP model.")
		_model.queue_free()
		return false

	var bow_marker: Node3D = _ramp_exit if is_instance_valid(_ramp_exit) else _ramp
	var bow_local: Vector3 = to_local(bow_marker.global_position)
	var bow_tip_offset: float = maxf(7.9, -bow_local.z)
	_bow_clearance_z = bow_tip_offset + 20.0
	_stop_z = _shore_z + _bow_clearance_z
	var uses_glb_beachhead: bool = _terrain.get("_uses_glb_beachhead") == true
	print("[Beachhead][LaunchDiag] craft_type=LCVP lane_x=%.2f uses_glb_beachhead=%s shore_z=%.3f clearance=%.3f stop_z=%.3f" % [
		_lane_x, str(uses_glb_beachhead), _shore_z, _bow_clearance_z, _stop_z
	])

	for slot_name in SLOT_NAMES:
		var slot: Node3D = _model.find_child(slot_name, true, false) as Node3D
		if not is_instance_valid(slot):
			push_warning("[Stage2_LCVP] Missing passenger slot: " + slot_name)
			_model.queue_free()
			return false
		_slots.append(slot)
	_ramp.rotation_degrees.x = 0.0
	if is_instance_valid(_pulley_left) and is_instance_valid(_lug_left):
		_cable_left = LcvpVisuals.create_cable(self, "Winch_Cable_L")
	if is_instance_valid(_pulley_right) and is_instance_valid(_lug_right):
		_cable_right = LcvpVisuals.create_cable(self, "Winch_Cable_R")
	_build_primitive_colliders()
	_hp_bar_fill = LcvpVisuals.build_hp_bar(self)
	_update_hp_bar()

	var troops: Array = manifest.get("troops", [])
	if troops.size() < 6 or troops.size() > SLOT_NAMES.size():
		push_warning("[Stage2_LCVP] Invalid manifest troop count (expected 6-8): %d" % troops.size())
		return false
	var created: Array[Node3D] = []
	var lateral_offsets: Array[float] = []
	for i in range(troops.size()):
		var troop_type: int = int(troops[i])
		var soldier: Node3D = EnemyScript.new() as Node3D
		if not is_instance_valid(soldier):
			_cleanup_unannounced_passengers(created)
			return false
		add_child(soldier)
		soldier.set("sfx", sfx_ref)
		soldier.call("set_terrain", _terrain)
		soldier.call("set_bunker_position", bunker_position)
		soldier.call("setup", troop_type, _slots[i].global_position)
		if not bool(soldier.call("set_embarked", self, _slots[i])):
			EnemyScript.unregister_active_enemy(soldier)
			soldier.queue_free()
			_cleanup_unannounced_passengers(created)
			return false
		created.append(soldier)
		lateral_offsets.append(_slots[i].position.x * 0.55)
	_passengers = created
	_passenger_lateral_offsets = lateral_offsets
	EnemyScript.register_external_active_enemy(self)
	for soldier in _passengers:
		passenger_spawned.emit(soldier)
	return true

func _build_primitive_colliders() -> void:
	var hull_shape := BoxShape3D.new()
	hull_shape.size = Vector3(8.2, 2.2, 15.8)
	var hull_collider := CollisionShape3D.new()
	hull_collider.name = "HullCollider"
	hull_collider.shape = hull_shape
	hull_collider.position = Vector3(0.0, 0.48, 0.0)
	add_child(hull_collider)

	var aft_shape := BoxShape3D.new()
	aft_shape.size = Vector3(7.2, 2.6, 4.8)
	var aft_collider := CollisionShape3D.new()
	aft_collider.name = "AftDeckCollider"
	aft_collider.shape = aft_shape
	aft_collider.position = Vector3(0.0, 1.15, 5.2)
	add_child(aft_collider)

func _cleanup_unannounced_passengers(created: Array[Node3D]) -> void:
	for soldier in created:
		if is_instance_valid(soldier):
			EnemyScript.unregister_active_enemy(soldier)
			soldier.queue_free()

func is_vehicle() -> bool:
	return true

func get_display_name() -> String:
	return "LCVP-24 LANDING CRAFT"

func take_damage(amount: float, armor_pen: float = 0.5, hit_position: Vector3 = Vector3.ZERO) -> bool:
	return apply_weapon_damage(amount, armor_pen, "unknown", hit_position)

func is_combat_targetable() -> bool:
	return motion_state != MotionState.DESTROYED and not _ticket_resolved and is_inside_tree()

func apply_flak88_hit(shot_token: String, _hit_position: Vector3 = Vector3.ZERO) -> bool:
	if not is_combat_targetable() or shot_token.is_empty() or _flak88_hit_events.has(shot_token):
		return false
	_flak88_hit_events.append(shot_token)
	if _flak88_hit_events.size() > 64:
		_flak88_hit_events.remove_at(0)
	_flak88_hits_taken += 1
	hp = max_hp * (1.0 - float(_flak88_hits_taken) / 2.0)
	_update_hull_damage_state()
	_update_hp_bar()
	if _flak88_hits_taken >= 2:
		_destroy_craft()
		return true
	return false

func apply_weapon_damage(amount: float, armor_pen: float, weapon_id: String, _hit_position: Vector3 = Vector3.ZERO) -> bool:
	if not is_combat_targetable() or amount <= 0.0:
		return false
	var penetration: float = clampf(armor_pen, 0.0, 1.0)
	var armor_factor: float = lerpf(HULL_ARMOR_FACTOR_MIN, 1.0, penetration)
	var weapon_factor: float = float(HULL_DAMAGE_MULTIPLIERS.get(weapon_id, DEFAULT_HULL_DAMAGE_MULTIPLIER))
	var applied_damage: float = amount * armor_factor * weapon_factor
	hp = maxf(0.0, hp - applied_damage)
	print("[Beachhead][ShipDamage] ID=%s State=%s Weapon=%s Damage=%.2f HP=%.1f/%.1f Registry=%s" % [
		name, MotionState.keys()[motion_state], weapon_id, applied_damage, hp, max_hp,
		str(EnemyScript.get_active_enemies().has(self))
	])
	_update_hull_damage_state()
	_update_hp_bar()
	if hp <= 0.0:
		_destroy_craft()
		return true
	return false

func _update_hp_bar() -> void:
	LcvpVisuals.update_hp_bar(_hp_bar_fill, hp, max_hp)

func _update_hull_damage_state() -> void:
	var ratio: float = hp / maxf(max_hp, 1.0)
	if ratio <= DAMAGE_SMOKE_THRESHOLD and not _smoke_started:
		_smoke_started = true
		_smoke_particles = LcvpVisuals.create_smoke_particles(self)
	if ratio <= DAMAGE_FIRE_THRESHOLD and not _fire_started:
		_fire_started = true
		_fire_particles = LcvpVisuals.create_fire_particles(self)

func _physics_process(delta: float) -> void:
	_time += delta
	match motion_state:
		MotionState.APPROACHING:
			_update_approach(delta)
		MotionState.BEACHING:
			_update_beaching()
		MotionState.RAMP_OPENING:
			_update_ramp_opening(delta)
		MotionState.DISEMBARKING:
			_update_disembarking(delta)
		MotionState.RETREATING:
			_update_retreating(delta)
		MotionState.DESTROYED:
			_update_destroyed(delta)

func _update_approach(delta: float) -> void:
	global_position.z -= _approach_speed * delta
	global_position.y = _water_y - 0.32 + sin(_time * 2.0) * 0.055
	rotation.z = sin(_time * 1.55) * 0.022
	_wake_timer -= delta
	if _wake_timer <= 0.0:
		_wake_timer = 0.16
		VFX.spawn_boat_wake_puff(get_parent(), global_position + Vector3(0.0, 0.12, 6.0), Vector3.BACK)

	var hit_shallow_sand: bool = false
	if is_instance_valid(_terrain) and _terrain.has_method("get_terrain_height"):
		var bow_check_z: float = global_position.z - _bow_clearance_z
		var bow_ground_y: float = float(_terrain.call("get_terrain_height", global_position.x, bow_check_z))
		if bow_ground_y >= _water_y - 0.25:
			hit_shallow_sand = true
			_shore_z = bow_check_z
			_stop_z = global_position.z

	if hit_shallow_sand or global_position.z <= _stop_z:
		global_position.z = _stop_z
		motion_state = MotionState.BEACHING

func _update_beaching() -> void:
	global_position.z = _stop_z
	rotation.z = 0.0
	rotation.x = deg_to_rad(3.5)
	var bow_sand_y: float = _water_y
	if is_instance_valid(_terrain) and _terrain.has_method("get_terrain_height"):
		bow_sand_y = float(_terrain.call("get_terrain_height", _lane_x, _shore_z))
	global_position.y = maxf(_water_y - 0.25, bow_sand_y - 0.20)
	VFX.spawn_water_splash(get_parent(), _get_ramp_tip_world(), 0.65)
	_ramp_time = 0.0
	motion_state = MotionState.RAMP_OPENING

func _update_ramp_opening(delta: float) -> void:
	_ramp_time = minf(RAMP_OPEN_DURATION, _ramp_time + delta)
	var weight: float = clampf(_ramp_time / RAMP_OPEN_DURATION, 0.0, 1.0)
	var closing: bool = bool(get_meta("closing_ramp", false))
	_ramp.rotation_degrees.x = lerpf(-92.5 if closing else 0.0, 0.0 if closing else -92.5, weight)
	_update_cables()
	if weight >= 1.0:
		if closing:
			remove_meta("closing_ramp")
			motion_state = MotionState.RETREATING
			print("[Beachhead][Ship] ID=%s State=RETREATING HP=%.1f/%.1f Pos=%s Registry=%s" % [
				name, hp, max_hp, str(global_position), str(EnemyScript.get_active_enemies().has(self))
			])
		else:
			motion_state = MotionState.DISEMBARKING
			_release_index = 0
			_release_timer = 0.0
			_post_disembark_hold = -1.0

func _update_disembarking(delta: float) -> void:
	if _release_index < _passengers.size():
		_release_timer -= delta
		if _release_timer <= 0.0:
			var passenger: Node3D = _passengers[_release_index]
			if is_instance_valid(passenger) and int(passenger.get("carrier_state")) == 1:
				var lateral: float = _passenger_lateral_offsets[_release_index]
				var ramp_start: Vector3 = _get_ramp_start_world() + Vector3(lateral, 0.0, 0.0)
				var exit_pos: Vector3 = _get_ramp_exit_world() + Vector3(lateral, 0.0, 0.0)
				passenger.call("begin_disembark", ramp_start, exit_pos)
			_release_index += 1
			_release_timer = TROOP_RELEASE_INTERVAL
		_update_cables()
		return

	if not _all_passengers_clear():
		_update_cables()
		return
	if _post_disembark_hold < 0.0:
		_post_disembark_hold = 2.5
		return
	_post_disembark_hold -= delta
	if _post_disembark_hold > 0.0:
		return
	_ramp_time = 0.0
	motion_state = MotionState.RAMP_OPENING
	set_meta("closing_ramp", true)
	_update_cables()

func _all_passengers_clear() -> bool:
	for passenger in _passengers:
		if is_instance_valid(passenger) and int(passenger.get("carrier_state")) != 0:
			return false
	return true

func _update_retreating(delta: float) -> void:
	global_position.z = move_toward(global_position.z, _retreat_end_z, RETREAT_SPEED * delta)
	global_position.y = _water_y - 0.32 + sin(_time * 1.8) * 0.04
	if global_position.z >= _retreat_end_z - 0.05:
		_complete_retreat()

func _complete_retreat() -> void:
	if _ticket_resolved or motion_state != MotionState.RETREATING:
		return
	_ticket_resolved = true
	remove_from_group("enemies")
	remove_from_group("landing_craft")
	collision_layer = 0
	collision_mask = 0
	for collider in find_children("*", "CollisionShape3D", true, false):
		(collider as CollisionShape3D).set_deferred("disabled", true)
	EnemyScript.unregister_active_enemy(self)
	print("[Beachhead][Ship] ID=%s State=LEFT_PLAYABLE_AREA HP=%.1f/%.1f Pos=%s Registry=%s" % [
		name, hp, max_hp, str(global_position), str(EnemyScript.get_active_enemies().has(self))
	])
	retreated.emit(self)
	queue_free()

func _update_destroyed(delta: float) -> void:
	_destroy_timer += delta
	if _destroyed_at_sea:
		global_position.y -= delta * 0.42
		rotation.z = move_toward(rotation.z, deg_to_rad(12.0), delta * 0.08)
		if _destroy_timer >= 2.4:
			queue_free()
	elif _destroy_timer >= 4.5:
		queue_free()

func _destroy_craft() -> void:
	if _ticket_resolved or motion_state == MotionState.DESTROYED:
		return
	_ticket_resolved = true
	_is_dead = true
	motion_state = MotionState.DESTROYED
	remove_from_group("enemies")
	remove_from_group("landing_craft")
	collision_layer = 0
	collision_mask = 0
	EnemyScript.unregister_active_enemy(self)
	for collider in find_children("*", "CollisionShape3D", true, false):
		(collider as CollisionShape3D).set_deferred("disabled", true)
	for passenger in _passengers:
		if is_instance_valid(passenger) and int(passenger.get("carrier_state")) in [1, 2]:
			passenger.call("resolve_embarked_casualty")
	_destroyed_at_sea = global_position.z > _shore_z + 7.0
	VFX.spawn_explosion(get_parent(), global_position + Vector3.UP * 2.0, 8.5)
	if _destroyed_at_sea:
		VFX.spawn_water_splash(get_parent(), Vector3(global_position.x, _water_y, global_position.z), 1.15)
	else:
		VFX.spawn_burning_wreck(get_parent(), global_position + Vector3.UP * 0.6)
	LcvpVisuals.spawn_jolt_debris(get_parent(), get_tree(), global_position)
	died.emit(self, reward_coins, score_value)
	_destroy_timer = 0.0

func _get_ramp_start_world() -> Vector3:
	if is_instance_valid(_ramp_start):
		return _ramp_start.global_position
	return global_position + Vector3(0.0, 1.0, -5.4)

func _get_ramp_exit_world() -> Vector3:
	var exit_pos: Vector3 = _ramp_exit.global_position if is_instance_valid(_ramp_exit) else Vector3(_lane_x, _water_y, _shore_z - 1.0)
	exit_pos.z = minf(exit_pos.z, _shore_z - 2.0)
	var ground_y: float = _water_y
	if is_instance_valid(_terrain) and _terrain.has_method("get_terrain_height"):
		ground_y = float(_terrain.call("get_terrain_height", exit_pos.x, exit_pos.z))
	exit_pos.y = maxf(_water_y, ground_y)
	return exit_pos

func _get_ramp_tip_world() -> Vector3:
	if is_instance_valid(_ramp_exit):
		return _ramp_exit.global_position
	return global_position + Vector3(0.0, 0.1, -6.0)

func _update_cables() -> void:
	LcvpVisuals.update_cable(_cable_left, _pulley_left, _lug_left)
	LcvpVisuals.update_cable(_cable_right, _pulley_right, _lug_right)

func _exit_tree() -> void:
	EnemyScript.unregister_active_enemy(self)
