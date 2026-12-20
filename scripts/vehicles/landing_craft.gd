extends AnimatableBody3D

const EnemyScript = preload("res://scripts/enemy.gd")
const VFX = preload("res://scripts/vfx.gd")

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
const HP_BAR_WIDTH := 4.8
const HP_BAR_HEIGHT := 0.16
const HP_BAR_OFFSET := Vector3(0.0, 4.7, 0.0)
const HP_BAR_BACKGROUND_DEPTH := 0.055
const HP_BAR_FILL_DEPTH := 0.07
const DAMAGE_SMOKE_THRESHOLD := 0.60
const DAMAGE_FIRE_THRESHOLD := 0.30
const DAMAGE_PARTICLE_OFFSET := Vector3(0.0, 2.2, 0.0)
const DAMAGE_PARTICLE_EMISSION_RADIUS := 0.85
const DAMAGE_PARTICLE_SPREAD := 32.0
const DAMAGE_PARTICLE_UPWARD_GRAVITY := 1.5
const SMOKE_PARTICLE_AMOUNT := 10
const SMOKE_PARTICLE_LIFETIME := 2.8
const SMOKE_VELOCITY_MIN := 0.7
const SMOKE_VELOCITY_MAX := 1.4
const SMOKE_SCALE_MIN := 0.55
const SMOKE_SCALE_MAX := 1.25
const FIRE_PARTICLE_AMOUNT := 16
const FIRE_PARTICLE_LIFETIME := 1.1
const FIRE_VELOCITY_MIN := 1.5
const FIRE_VELOCITY_MAX := 3.0
const FIRE_SCALE_MIN := 0.22
const FIRE_SCALE_MAX := 0.72
const DAMAGE_PARTICLE_QUAD_SIZE := 0.8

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
var _smoke_started := false
var _fire_started := false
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
	var spawn_readback := global_position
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

	var packed_model := load(MODEL_PATH) as PackedScene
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
		
	# Prefer the actual ramp exit marker; use the bow pivot if the exit marker is absent.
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
		var slot := _model.find_child(slot_name, true, false) as Node3D
		if not is_instance_valid(slot):
			push_warning("[Stage2_LCVP] Missing passenger slot: " + slot_name)
			_model.queue_free()
			return false
		_slots.append(slot)
	_ramp.rotation_degrees.x = 0.0
	if is_instance_valid(_pulley_left) and is_instance_valid(_lug_left):
		_cable_left = _create_cable("Winch_Cable_L")
	if is_instance_valid(_pulley_right) and is_instance_valid(_lug_right):
		_cable_right = _create_cable("Winch_Cable_R")
	_build_primitive_colliders()
	_build_hp_bar()

	var troops: Array = manifest.get("troops", [])
	if troops.size() < 6 or troops.size() > SLOT_NAMES.size():
		push_warning("[Stage2_LCVP] Invalid manifest troop count (expected 6-8): %d" % troops.size())
		return false
	var created: Array[Node3D] = []
	var lateral_offsets: Array[float] = []
	for i in range(troops.size()):
		var troop_type := int(troops[i])
		var soldier := EnemyScript.new() as Node3D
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


func apply_weapon_damage(amount: float, armor_pen: float, weapon_id: String, hit_position: Vector3 = Vector3.ZERO) -> bool:
	if not is_combat_targetable() or amount <= 0.0:
		return false
	var penetration := clampf(armor_pen, 0.0, 1.0)
	var armor_factor := lerpf(HULL_ARMOR_FACTOR_MIN, 1.0, penetration)
	var weapon_factor := float(HULL_DAMAGE_MULTIPLIERS.get(weapon_id, DEFAULT_HULL_DAMAGE_MULTIPLIER))
	var applied_damage := amount * armor_factor * weapon_factor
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
	if not is_instance_valid(_hp_bar_fill):
		return
	var ratio := clampf(hp / maxf(max_hp, 1.0), 0.0, 1.0)
	_hp_bar_fill.scale.x = maxf(ratio, 0.001)
	_hp_bar_fill.position.x = -HP_BAR_WIDTH * (1.0 - ratio) * 0.5
	_hp_bar_fill.visible = true

func _update_hull_damage_state() -> void:
	var ratio := hp / maxf(max_hp, 1.0)
	if ratio <= DAMAGE_SMOKE_THRESHOLD and not _smoke_started:
		_smoke_started = true
		_smoke_particles = _create_damage_particles("Hull_Damage_Smoke", Color(0.20, 0.22, 0.21, 0.72), SMOKE_PARTICLE_AMOUNT, SMOKE_PARTICLE_LIFETIME, SMOKE_VELOCITY_MIN, SMOKE_VELOCITY_MAX)
	if ratio <= DAMAGE_FIRE_THRESHOLD and not _fire_started:
		_fire_started = true
		_fire_particles = _create_damage_particles("Hull_Damage_Fire", Color(1.0, 0.31, 0.055, 0.95), FIRE_PARTICLE_AMOUNT, FIRE_PARTICLE_LIFETIME, FIRE_VELOCITY_MIN, FIRE_VELOCITY_MAX)

func _create_damage_particles(particle_name: String, particle_color: Color, particle_amount: int, particle_lifetime: float, velocity_min: float, velocity_max: float) -> GPUParticles3D:
	var particles := GPUParticles3D.new()
	particles.name = particle_name
	particles.amount = particle_amount
	particles.lifetime = particle_lifetime
	particles.position = DAMAGE_PARTICLE_OFFSET
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var process_material := ParticleProcessMaterial.new()
	process_material.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	process_material.emission_sphere_radius = DAMAGE_PARTICLE_EMISSION_RADIUS
	process_material.direction = Vector3.UP
	process_material.spread = DAMAGE_PARTICLE_SPREAD
	process_material.initial_velocity_min = velocity_min
	process_material.initial_velocity_max = velocity_max
	process_material.gravity = Vector3(0.0, DAMAGE_PARTICLE_UPWARD_GRAVITY, 0.0)
	process_material.scale_min = SMOKE_SCALE_MIN if particle_name.contains("Smoke") else FIRE_SCALE_MIN
	process_material.scale_max = SMOKE_SCALE_MAX if particle_name.contains("Smoke") else FIRE_SCALE_MAX
	process_material.color = particle_color
	particles.process_material = process_material
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * DAMAGE_PARTICLE_QUAD_SIZE
	var particle_material := StandardMaterial3D.new()
	particle_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	particle_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	particle_material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	particle_material.albedo_color = Color.WHITE
	quad.material = particle_material
	particles.draw_pass_1 = quad
	add_child(particles)
	particles.emitting = true
	return particles

func _build_hp_bar() -> void:
	var bar_root := Node3D.new()
	bar_root.name = "HullHPBar"
	bar_root.position = HP_BAR_OFFSET
	add_child(bar_root)
	var background := MeshInstance3D.new()
	background.name = "Background"
	var background_mesh := BoxMesh.new()
	background_mesh.size = Vector3(HP_BAR_WIDTH, HP_BAR_HEIGHT, HP_BAR_BACKGROUND_DEPTH)
	background.mesh = background_mesh
	var background_material := StandardMaterial3D.new()
	background_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	background_material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	background_material.albedo_color = Color(0.035, 0.045, 0.04, 0.88)
	background_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	background.material_override = background_material
	bar_root.add_child(background)
	_hp_bar_fill = MeshInstance3D.new()
	_hp_bar_fill.name = "Fill"
	var fill_mesh := BoxMesh.new()
	fill_mesh.size = Vector3(HP_BAR_WIDTH, HP_BAR_HEIGHT * 0.72, HP_BAR_FILL_DEPTH)
	_hp_bar_fill.mesh = fill_mesh
	var fill_material := StandardMaterial3D.new()
	fill_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fill_material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	fill_material.albedo_color = Color(0.18, 0.88, 0.30, 0.96)
	fill_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_hp_bar_fill.material_override = fill_material
	bar_root.add_child(_hp_bar_fill)
	_update_hp_bar()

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

	# Sensor real-time: hentikan kapal tepat saat dasar pasir di depan haluan menyentuh batas dangkal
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
	var bow_sand_y := _water_y
	if is_instance_valid(_terrain) and _terrain.has_method("get_terrain_height"):
		bow_sand_y = float(_terrain.call("get_terrain_height", _lane_x, _shore_z))
	global_position.y = maxf(_water_y - 0.25, bow_sand_y - 0.20)
	VFX.spawn_water_splash(get_parent(), _get_ramp_tip_world(), 0.65)
	_ramp_time = 0.0
	motion_state = MotionState.RAMP_OPENING

func _update_ramp_opening(delta: float) -> void:
	_ramp_time = minf(RAMP_OPEN_DURATION, _ramp_time + delta)
	var weight := clampf(_ramp_time / RAMP_OPEN_DURATION, 0.0, 1.0)
	var closing := bool(get_meta("closing_ramp", false))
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
			var passenger := _passengers[_release_index]
			if is_instance_valid(passenger) and int(passenger.get("carrier_state")) == 1:
				var lateral := _passenger_lateral_offsets[_release_index]
				var ramp_start := _get_ramp_start_world() + Vector3(lateral, 0.0, 0.0)
				var exit_pos := _get_ramp_exit_world() + Vector3(lateral, 0.0, 0.0)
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
	# The ramp close phase shares RAMP_OPENING's physics-tick interpolation.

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
	# Combat registration is retained until the hull has crossed the exit boundary.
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
	_spawn_jolt_debris()
	died.emit(self, reward_coins, score_value)
	_destroy_timer = 0.0

func _spawn_jolt_debris() -> void:
	var debris_material := StandardMaterial3D.new()
	debris_material.albedo_color = Color(0.20, 0.23, 0.21)
	debris_material.metallic = 0.52
	debris_material.roughness = 0.78
	for i in range(9):
		var chunk := RigidBody3D.new()
		chunk.name = "LCVP_Debris_%02d" % i
		chunk.collision_layer = 0
		chunk.collision_mask = 1
		chunk.mass = 0.8
		var sx := randf_range(0.35, 0.85)
		var sy := randf_range(0.18, 0.48)
		var sz := randf_range(0.35, 0.95)
		var shape := BoxShape3D.new()
		shape.size = Vector3(sx, sy, sz)
		var collider := CollisionShape3D.new()
		collider.shape = shape
		chunk.add_child(collider)
		var mesh_node := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = shape.size
		mesh.material = debris_material
		mesh_node.mesh = mesh
		chunk.add_child(mesh_node)
		get_parent().add_child(chunk)
		chunk.global_position = global_position + Vector3(randf_range(-3.5, 3.5), randf_range(0.5, 2.6), randf_range(-5.0, 5.0))
		var impulse := Vector3(randf_range(-1.0, 1.0), randf_range(0.45, 1.5), randf_range(-1.0, 1.0)).normalized() * randf_range(3.0, 7.0)
		chunk.apply_central_impulse(impulse)
		var cleanup_timer := get_tree().create_timer(4.5)
		cleanup_timer.timeout.connect(chunk.queue_free)

func _get_ramp_start_world() -> Vector3:
	if is_instance_valid(_ramp_start):
		return _ramp_start.global_position
	return global_position + Vector3(0.0, 1.0, -5.4)

func _get_ramp_exit_world() -> Vector3:
	var exit_pos := _ramp_exit.global_position if is_instance_valid(_ramp_exit) else Vector3(_lane_x, _water_y, _shore_z - 1.0)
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

func _create_cable(cable_name: String) -> MeshInstance3D:
	var cable := MeshInstance3D.new()
	cable.name = cable_name
	var cylinder := CylinderMesh.new()
	cylinder.top_radius = 0.018
	cylinder.bottom_radius = 0.018
	cylinder.height = 1.0
	cylinder.radial_segments = 6
	cable.mesh = cylinder
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.12, 0.13, 0.13)
	material.metallic = 0.78
	material.roughness = 0.72
	cable.material_override = material
	cable.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(cable)
	return cable

func _update_cables() -> void:
	_update_cable(_cable_left, _pulley_left, _lug_left)
	_update_cable(_cable_right, _pulley_right, _lug_right)

func _update_cable(cable: MeshInstance3D, start: Node3D, finish: Node3D) -> void:
	if not is_instance_valid(cable) or not is_instance_valid(start) or not is_instance_valid(finish):
		return
	var start_pos := start.global_position
	var end_pos := finish.global_position
	var delta_pos := end_pos - start_pos
	var cable_length := delta_pos.length()
	if cable_length <= 0.01:
		cable.visible = false
		return
	cable.visible = true
	cable.global_position = (start_pos + end_pos) * 0.5
	cable.look_at(end_pos, Vector3.UP)
	cable.rotate_object_local(Vector3.RIGHT, -PI * 0.5)
	cable.scale = Vector3(1.0, cable_length, 1.0)

func _exit_tree() -> void:
	EnemyScript.unregister_active_enemy(self)
