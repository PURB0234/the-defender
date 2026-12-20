extends AnimatableBody3D

const EnemyScript = preload("res://scripts/enemy.gd")
const VFX = preload("res://scripts/vfx.gd")

signal passenger_spawned(enemy: Node3D)
signal died(enemy: Node3D, reward_coins: int, score_value: int)
signal retreated(craft: Node3D)

enum MotionState { APPROACHING, BEACHING, RAMP_OPENING, DISEMBARKING, RETREATING, DESTROYED }

const MODEL_PATH := "res://assets/models/vehicles/lcm_3.glb"
const APPROACH_SPEED := 7.0
const RETREAT_SPEED := 10.0
const RETREAT_END_Z := 400.0
const RAMP_DURATION := 1.25
const BASE_HULL_HP := 620.0
const HULL_HP_PER_WAVE := 28.0
const DAMAGE_MULTIPLIERS := {
	"flakvierling_38": 0.030,
	"dual_autocannon": 0.080,
	"flak88_station": 0.300
}

var motion_state: MotionState = MotionState.APPROACHING
var hp: float = BASE_HULL_HP
var max_hp: float = BASE_HULL_HP
var armor: float = 0.55
var reward_coins: int = 520
var score_value: int = 900
var enemy_type: int = EnemyScript.EnemyType.LANDING_CRAFT
var _is_dead: bool = false

var _terrain: Node3D
var _water_y: float = 0.0
var _shore_z: float = 52.0
var _stop_z: float = 64.5
var _retreat_end_z: float = 380.0
var _bow_clearance_z: float = 18.5
var _lane_x: float = 0.0
var _bunker_position: Vector3 = Vector3.ZERO
var _sfx: Node
var _wave: int = 1
var _elapsed: float = 0.0
var _ramp_elapsed: float = 0.0
var _hold_timer: float = 0.0
var _ticket_resolved: bool = false
var _passenger_released: bool = false
var _passenger: Node3D
var _model: Node3D
var _ramp: Node3D
var _cargo_slot: Node3D
var _ramp_exit: Node3D
var _hp_bar_fill: MeshInstance3D
var _flak88_hits_taken: int = 0
var _flak88_required_hits: int = 2
var _flak88_hit_events: Array[String] = []

func _ready() -> void:
	sync_to_physics = false
	collision_layer = 2
	collision_mask = 0
	add_to_group("enemies")
	add_to_group("landing_craft")

func launch(terrain_ref: Node3D, water_y: float, wave_number: int, lane_x: float, bunker_position: Vector3, sfx_ref: Node) -> bool:
	if not is_inside_tree() or not is_instance_valid(terrain_ref):
		return false
	_terrain = terrain_ref
	_water_y = water_y
	_wave = maxi(1, wave_number)
	_lane_x = lane_x
	_bunker_position = bunker_position
	_sfx = sfx_ref
	_shore_z = float(_terrain.call("get_beachhead_shoreline_z", _lane_x)) if _terrain.has_method("get_beachhead_shoreline_z") else 52.0
	max_hp = BASE_HULL_HP + float(_wave - 1) * HULL_HP_PER_WAVE
	hp = max_hp
	_flak88_hits_taken = 0
	_flak88_required_hits = randi_range(2, 3)
	_flak88_hit_events.clear()
	var spawn_z: float = _shore_z + randf_range(350.0, 450.0)
	_retreat_end_z = spawn_z
	global_position = Vector3(_lane_x, _water_y - 0.30, spawn_z)
	rotation = Vector3.ZERO

	var packed_model := load(MODEL_PATH) as PackedScene
	if packed_model == null:
		push_error("[Beachhead][LCM3] Could not load model: " + MODEL_PATH)
		return false
	_model = packed_model.instantiate() as Node3D
	if not is_instance_valid(_model):
		push_error("[Beachhead][LCM3] Model root is not Node3D.")
		return false
	_model.name = "LCM3_Model"
	add_child(_model)

	_ramp = _model.find_child("Bow_Ramp_Pivot", true, false) as Node3D
	_cargo_slot = _model.find_child("Tank_Cargo_Slot", true, false) as Node3D
	_ramp_exit = _model.find_child("Ramp_Exit_Point", true, false) as Node3D
	if not is_instance_valid(_ramp) or not is_instance_valid(_cargo_slot) or not is_instance_valid(_ramp_exit):
		push_error("[Beachhead][LCM3] Required model markers missing: Bow_Ramp_Pivot, Tank_Cargo_Slot, Ramp_Exit_Point.")
		_model.queue_free()
		return false
		
	var ramp_exit_local: Vector3 = to_local(_ramp_exit.global_position)
	var bow_tip_offset: float = maxf(12.5, -ramp_exit_local.z)
	_bow_clearance_z = bow_tip_offset + 20.0
	_stop_z = _shore_z + _bow_clearance_z
	var uses_glb_beachhead: bool = _terrain.get("_uses_glb_beachhead") == true
	print("[Beachhead][LaunchDiag] craft_type=LCM-3 lane_x=%.2f uses_glb_beachhead=%s shore_z=%.3f clearance=%.3f stop_z=%.3f" % [
		_lane_x, str(uses_glb_beachhead), _shore_z, _bow_clearance_z, _stop_z
	])
	
	_ramp.rotation_degrees.x = 0.0
	_build_hull_collider()
	_build_hp_bar()
	if not _spawn_embarked_sherman():
		_model.queue_free()
		return false
	EnemyScript.register_external_active_enemy(self)
	return true

func _spawn_embarked_sherman() -> bool:
	var tank := EnemyScript.new() as Node3D
	if not is_instance_valid(tank):
		return false
	tank.name = "LCM3_Cargo_Sherman"
	tank.set("sfx", _sfx)
	add_child(tank)
	tank.call("set_terrain", _terrain)
	tank.call("set_bunker_position", _bunker_position)
	tank.call("setup", EnemyScript.EnemyType.SHERMAN, _cargo_slot.global_position)
	if not bool(tank.call("set_embarked", self, _cargo_slot)):
		EnemyScript.unregister_active_enemy(tank)
		tank.queue_free()
		return false
	# Embarked Sherman is represented by the carrier's wave ticket and must not be targetable yet.
	EnemyScript.unregister_active_enemy(tank)
	tank.set("collision_layer", 0)
	tank.set("collision_mask", 0)
	_passenger = tank
	return true

func _build_hull_collider() -> void:
	var hull_shape := BoxShape3D.new()
	hull_shape.size = Vector3(8.6, 3.6, 20.0)
	var hull_collider := CollisionShape3D.new()
	hull_collider.name = "HullCollider"
	hull_collider.shape = hull_shape
	hull_collider.position = Vector3(0.0, 1.2, 0.0)
	add_child(hull_collider)

func _build_hp_bar() -> void:
	var root := Node3D.new()
	root.name = "HullHPBar"
	root.position = Vector3(0.0, 5.2, 0.0)
	add_child(root)
	var bg := MeshInstance3D.new()
	var bg_mesh := BoxMesh.new()
	bg_mesh.size = Vector3(5.0, 0.16, 0.06)
	bg.mesh = bg_mesh
	var bg_mat := StandardMaterial3D.new()
	bg_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bg_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	bg_mat.albedo_color = Color(0.025, 0.035, 0.03, 0.88)
	bg_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bg.material_override = bg_mat
	root.add_child(bg)
	_hp_bar_fill = MeshInstance3D.new()
	var fill_mesh := BoxMesh.new()
	fill_mesh.size = Vector3(5.0, 0.12, 0.07)
	_hp_bar_fill.mesh = fill_mesh
	var fill_mat := StandardMaterial3D.new()
	fill_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fill_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	fill_mat.albedo_color = Color(0.18, 0.88, 0.30, 0.96)
	fill_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_hp_bar_fill.material_override = fill_mat
	root.add_child(_hp_bar_fill)

func _physics_process(delta: float) -> void:
	_elapsed += delta
	match motion_state:
		MotionState.APPROACHING:
			global_position.z = move_toward(global_position.z, _stop_z, APPROACH_SPEED * delta)
			global_position.y = _water_y - 0.30 + sin(_elapsed * 1.8) * 0.045
			rotation.z = sin(_elapsed * 1.3) * 0.015
			var hit_shallow_sand: bool = false
			if is_instance_valid(_terrain) and _terrain.has_method("get_terrain_height"):
				var bow_check_z: float = global_position.z - _bow_clearance_z
				var bow_ground_y: float = float(_terrain.call("get_terrain_height", global_position.x, bow_check_z))
				if bow_ground_y >= _water_y - 0.25:
					hit_shallow_sand = true
					_shore_z = bow_check_z
					_stop_z = global_position.z
			if hit_shallow_sand or global_position.z <= _stop_z + 0.01:
				motion_state = MotionState.BEACHING
		MotionState.BEACHING:
			global_position.z = _stop_z
			rotation = Vector3.ZERO
			_ramp_elapsed = 0.0
			motion_state = MotionState.RAMP_OPENING
		MotionState.RAMP_OPENING:
			_ramp_elapsed = minf(RAMP_DURATION, _ramp_elapsed + delta)
			var t := _ramp_elapsed / RAMP_DURATION
			_ramp.rotation_degrees.x = lerpf(0.0, -92.0, t)
			if t >= 1.0:
				motion_state = MotionState.DISEMBARKING
				if is_instance_valid(_passenger):
					var ramp_start := _ramp.global_position + Vector3(0.0, 0.7, -1.0)
					var exit_position: Vector3 = _ramp_exit.global_position
					exit_position.z = minf(exit_position.z, _shore_z - 2.0)
					var ground_y: float = _water_y
					if _terrain.has_method("get_terrain_height"):
						ground_y = float(_terrain.call("get_terrain_height", exit_position.x, exit_position.z))
					exit_position.y = maxf(_water_y, ground_y) + 0.08
					_passenger.call("begin_disembark", ramp_start, exit_position)
		MotionState.DISEMBARKING:
			if not _passenger_released and is_instance_valid(_passenger) and int(_passenger.get("carrier_state")) == 0:
				_passenger_released = true
				_passenger.set("collision_layer", 2)
				_passenger.set("collision_mask", 0)
				EnemyScript.register_external_active_enemy(_passenger)
				passenger_spawned.emit(_passenger)
				_hold_timer = 2.5
			if _passenger_released:
				_hold_timer -= delta
				if _hold_timer <= 0.0:
					_ramp_elapsed = 0.0
					motion_state = MotionState.RETREATING
		MotionState.RETREATING:
			_ramp.rotation_degrees.x = move_toward(_ramp.rotation_degrees.x, 0.0, 75.0 * delta)
			global_position.z = move_toward(global_position.z, _retreat_end_z, RETREAT_SPEED * delta)
			global_position.y = _water_y - 0.30 + sin(_elapsed * 1.7) * 0.04
			if global_position.z >= _retreat_end_z - 0.05:
				_complete_retreat()
		MotionState.DESTROYED:
			global_position.y -= delta * 0.35
			if _elapsed > 3.0:
				queue_free()
	_update_hp_bar()

func _update_hp_bar() -> void:
	if not is_instance_valid(_hp_bar_fill):
		return
	var ratio := clampf(hp / maxf(max_hp, 1.0), 0.0, 1.0)
	_hp_bar_fill.scale.x = maxf(ratio, 0.001)
	_hp_bar_fill.position.x = -2.5 * (1.0 - ratio)

func _complete_retreat() -> void:
	if _ticket_resolved:
		return
	_ticket_resolved = true
	remove_from_group("enemies")
	remove_from_group("landing_craft")
	collision_layer = 0
	for collider in find_children("*", "CollisionShape3D", true, false):
		(collider as CollisionShape3D).set_deferred("disabled", true)
	EnemyScript.unregister_active_enemy(self)
	retreated.emit(self)
	queue_free()

func is_vehicle() -> bool:
	return true

func get_display_name() -> String:
	return "LCM-3 SHERMAN TRANSPORT"

func is_combat_targetable() -> bool:
	return not _ticket_resolved and motion_state != MotionState.DESTROYED and is_inside_tree()

func take_damage(amount: float, armor_pen: float = 0.5, hit_position: Vector3 = Vector3.ZERO) -> bool:
	return apply_weapon_damage(amount, armor_pen, "unknown", hit_position)

func apply_flak88_hit(shot_token: String, _hit_position: Vector3 = Vector3.ZERO) -> bool:
	if not is_combat_targetable() or shot_token.is_empty() or _flak88_hit_events.has(shot_token):
		return false
	_flak88_hit_events.append(shot_token)
	if _flak88_hit_events.size() > 64:
		_flak88_hit_events.remove_at(0)
	_flak88_hits_taken += 1
	hp = max_hp * (1.0 - float(_flak88_hits_taken) / float(_flak88_required_hits))
	_update_hp_bar()
	if _flak88_hits_taken >= _flak88_required_hits:
		_destroy_craft()
		return true
	return false


func apply_weapon_damage(amount: float, armor_pen: float, weapon_id: String, hit_position: Vector3 = Vector3.ZERO) -> bool:
	if not is_combat_targetable() or amount <= 0.0:
		return false
	var armor_factor := lerpf(0.42, 1.0, clampf(armor_pen, 0.0, 1.0))
	var weapon_factor := float(DAMAGE_MULTIPLIERS.get(weapon_id, 0.12))
	hp = maxf(0.0, hp - amount * armor_factor * weapon_factor)
	if hp <= 0.0:
		_destroy_craft()
		return true
	return false

func _destroy_craft() -> void:
	if _ticket_resolved:
		return
	_ticket_resolved = true
	_is_dead = true
	motion_state = MotionState.DESTROYED
	remove_from_group("enemies")
	remove_from_group("landing_craft")
	collision_layer = 0
	EnemyScript.unregister_active_enemy(self)
	if is_instance_valid(_passenger) and not _passenger_released:
		if int(_passenger.get("carrier_state")) == 0:
			# The passenger may have completed its final step on this physics frame;
			# preserve the handoff ticket rather than orphaning an uncounted Sherman.
			_passenger.set("collision_layer", 2)
			_passenger.set("collision_mask", 0)
			EnemyScript.register_external_active_enemy(_passenger)
			_passenger_released = true
			passenger_spawned.emit(_passenger)
		else:
			_passenger.call("resolve_embarked_casualty")
	VFX.spawn_explosion(get_parent(), global_position + Vector3.UP * 2.0, 9.0)
	VFX.spawn_water_splash(get_parent(), Vector3(global_position.x, _water_y, global_position.z), 1.2)
	died.emit(self, reward_coins, score_value)
	_elapsed = 0.0

func _exit_tree() -> void:
	EnemyScript.unregister_active_enemy(self)
