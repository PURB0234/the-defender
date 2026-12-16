extends AnimatableBody3D
class_name LandingCraft

const AssetLoader = preload("res://scripts/asset_loader.gd")
const EnemyScript = preload("res://scripts/enemy.gd")
const VFX = preload("res://scripts/vfx.gd")

const LCVP_VISUAL_SCALE: float = 1.20
const LCM3_VISUAL_SCALE: float = 1.50
const LCVP_LENGTH: float = 10.15
const LCM3_LENGTH: float = 15.20

enum CraftState { APPROACHING, BEACHING, RAMP_OPENING, DISEMBARKING, RETREATING, DESTROYED }

signal destroyed(craft: Node3D, reward_coins: int, score_value: int)
signal attacked_bunker(damage: float, source_pos: Vector3)

var enemy_type: int = 7
var craft_asset_id: String = "lcvp_24"
var craft_state: CraftState = CraftState.APPROACHING
var terrain: Node3D
var bunker_position: Vector3 = Vector3.ZERO
var hp: float = 380.0
var max_hp: float = 380.0
var reward_coins: int = 180
var score_value: int = 360
var _is_dead: bool = false
var _beached: bool = false
var _visual_root: Node3D
var _ramp: Node3D
var _ramp_exit: Node3D
var _explosion_center: Node3D
var _turrets: Array[Node3D] = []
var _gun_muzzles: Array[Node3D] = []
var _gun_fire_timers: Array[float] = [0.9, 1.7]
var _passengers: Array[Node3D] = []
var _troop_slots: Array[Node3D] = []
var _tank_slot: Node3D
var _cable_nodes: Array[MeshInstance3D] = []
var _cable_pairs: Array[Array] = []
var _base_y: float = 0.0
var _water_y: float = 0.0
var _draft_offset: float = 0.0
var _bow_forward_offset: float = 0.0
var _initial_spawn_pos: Vector3 = Vector3.ZERO
var _setup_complete: bool = false
var _setup_was_called_outside_tree: bool = false
var _stop_z: float = 42.0
var _wave_time: float = 0.0
var _state_time: float = 0.0
var _wake_timer: float = 0.0
var _next_passenger: int = 0
var _disembark_timer: float = 0.0
var _retreat_hold: float = 0.0
var _destroy_timer: float = 0.0
var _visual_scale: float = 1.0

func _ready() -> void:
	# Re-apply a queued spawn transform if setup was invoked before parenting.
	if _setup_complete and _setup_was_called_outside_tree:
		_apply_spawn_transform()

func _apply_spawn_transform() -> void:
	position = _initial_spawn_pos
	if is_inside_tree():
		global_position = _initial_spawn_pos

func setup(asset_id: String, terrain_node: Node3D, spawn_position: Vector3, lane_x: float, target_bunker: Vector3, wave: int) -> void:
	_setup_was_called_outside_tree = not is_inside_tree()
	craft_asset_id = asset_id
	terrain = terrain_node
	bunker_position = target_bunker
	var is_lcm := craft_asset_id == "lcm_3"
	_visual_scale = LCM3_VISUAL_SCALE if is_lcm else LCVP_VISUAL_SCALE
	scale = Vector3.ONE * _visual_scale
	collision_layer = 2
	collision_mask = 0
	sync_to_physics = true
	add_to_group("enemies")
	add_to_group("landing_craft")
	EnemyScript.register_external_active_enemy(self)
	max_hp = (760.0 if is_lcm else 380.0) + float(wave - 1) * (18.0 if is_lcm else 10.0)
	hp = max_hp
	reward_coins = 260 if is_lcm else 180
	score_value = 520 if is_lcm else 360
	_build_hull_colliders(is_lcm)
	var loaded := AssetLoader.try_add_model(self, "vehicles", craft_asset_id, 1.0)
	if loaded:
		_visual_root = find_child("ExternalModel_" + craft_asset_id, true, false) as Node3D
		if is_instance_valid(_visual_root):
			_visual_root.visible = true
			_set_mesh_visibility(_visual_root, true)
			if _count_mesh_instances(_visual_root) == 0:
				push_warning("[AmphibiousLanding] %s GLB loaded without MeshInstance3D geometry; using procedural hull." % craft_asset_id)
				_visual_root.free()
				_visual_root = null
	if not is_instance_valid(_visual_root):
		_visual_root = Node3D.new()
		_visual_root.name = "LandingCraftFallback"
		add_child(_visual_root)
		_build_fallback_visual(is_lcm)
	_resolve_markers(is_lcm)
	var waterline_y := 0.35 if not is_lcm else 0.42
	var waterline_marker := _find_node3d("Bow_Waterline_Point")
	if is_instance_valid(waterline_marker):
		waterline_y = to_local(waterline_marker.global_position).y
	_water_y = spawn_position.y
	_draft_offset = waterline_y * _visual_scale
	_base_y = _water_y - _draft_offset
	rotation = Vector3.ZERO
	_initial_spawn_pos = Vector3(lane_x, _base_y, spawn_position.z)
	_apply_spawn_transform()
	var hull_length := LCM3_LENGTH if is_lcm else LCVP_LENGTH
	var fallback_bow_offset := hull_length * _visual_scale * 0.5
	var ramp_local := to_local(_ramp.global_position) if is_instance_valid(_ramp) else Vector3(0.0, 0.0, -fallback_bow_offset / _visual_scale)
	_bow_forward_offset = maxf(0.0, -ramp_local.z * _visual_scale)
	if _bow_forward_offset < hull_length * _visual_scale * 0.25:
		_bow_forward_offset = fallback_bow_offset
	var shoreline_z := float(terrain.call("get_beachhead_shoreline_z", lane_x)) if is_instance_valid(terrain) and terrain.has_method("get_beachhead_shoreline_z") else 44.0
	_stop_z = shoreline_z + _bow_forward_offset
	# Hard guard: never allow a craft to start at/inside the beach.
	var minimum_ocean_z := maxf(122.0, _stop_z + 72.0)
	if not is_inside_tree() or global_position.z < _stop_z + 30.0:
		_initial_spawn_pos = Vector3(lane_x, _water_y - _draft_offset, maxf(122.0, minimum_ocean_z))
		_apply_spawn_transform()
	# Final in-tree placement is authoritative before any passenger is attached.
	if is_inside_tree():
		global_position = _initial_spawn_pos
	_setup_complete = true
	_create_winch_cables()

func _build_hull_colliders(is_lcm: bool) -> void:
	var hull := CollisionShape3D.new()
	var hull_shape := BoxShape3D.new()
	hull_shape.size = Vector3(4.05, 2.1, 14.7) if is_lcm else Vector3(3.05, 1.65, 9.8)
	hull.shape = hull_shape
	hull.position.y = 0.55
	add_child(hull)
	var aft := CollisionShape3D.new()
	var aft_shape := BoxShape3D.new()
	aft_shape.size = Vector3(3.45, 2.1, 3.0) if is_lcm else Vector3(2.35, 2.0, 2.4)
	aft.shape = aft_shape
	aft.position = Vector3(0.0, 1.35, 3.9 if is_lcm else 2.9)
	add_child(aft)

func _build_fallback_visual(is_lcm: bool) -> void:
	var hull_mesh := MeshInstance3D.new()
	hull_mesh.name = "ProceduralFallbackHull"
	var box := BoxMesh.new()
	box.size = Vector3(4.25, 1.5, 15.2) if is_lcm else Vector3(3.2, 1.25, 10.15)
	hull_mesh.mesh = box
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.22, 0.27, 0.25)
	mat.roughness = 0.92
	hull_mesh.material_override = mat
	hull_mesh.position.y = 0.05
	_visual_root.add_child(hull_mesh)

func _count_mesh_instances(root: Node) -> int:
	var count := 1 if root is MeshInstance3D and (root as MeshInstance3D).mesh != null else 0
	for child in root.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := child as MeshInstance3D
		if is_instance_valid(mesh_instance) and mesh_instance.mesh != null:
			count += 1
	return count

func _set_mesh_visibility(root: Node, is_visible: bool) -> void:
	if root is Node3D:
		(root as Node3D).visible = is_visible
	if root is GeometryInstance3D:
		(root as GeometryInstance3D).visible = is_visible
	for child in root.get_children():
		_set_mesh_visibility(child, is_visible)

func get_visible_mesh_count() -> int:
	return _count_mesh_instances(_visual_root) if is_instance_valid(_visual_root) else 0

func get_passenger_count() -> int:
	return _passengers.size()

func get_shore_stop_z() -> float:
	return _stop_z

func get_water_height() -> float:
	return _water_y

func _resolve_markers(is_lcm: bool) -> void:
	_ramp = _find_node3d("Bow_Ramp_Pivot")
	_ramp_exit = _find_node3d("Ramp_Exit_Point")
	_explosion_center = _find_node3d("Explosion_Center")
	_tank_slot = _find_node3d("Tank_Cargo_Slot")
	for i in range(8):
		var troop_slot := _find_node3d("Troop_Slot_%02d" % (i + 1))
		if is_instance_valid(troop_slot):
			_troop_slots.append(troop_slot)
	for turret_name in ["MG_Turret_Left", "MG_Turret_Right"]:
		var turret := _find_node3d(turret_name)
		if is_instance_valid(turret):
			_turrets.append(turret)
	for muzzle_name in ["Muzzle_MG_Left", "Muzzle_MG_Right"]:
		var muzzle := _find_node3d(muzzle_name)
		if not is_instance_valid(muzzle):
			var fallback_muzzle := Marker3D.new()
			fallback_muzzle.name = muzzle_name + "_Fallback"
			fallback_muzzle.position = Vector3(0.0, 0.0, -1.85)
			var turret_index := _gun_muzzles.size()
			if turret_index < _turrets.size():
				_turrets[turret_index].add_child(fallback_muzzle)
			else:
				_visual_root.add_child(fallback_muzzle)
			muzzle = fallback_muzzle
		_gun_muzzles.append(muzzle)
	if not is_instance_valid(_ramp):
		_ramp = Node3D.new()
		_ramp.name = "Bow_Ramp_Pivot_Fallback"
		_visual_root.add_child(_ramp)
	if not is_instance_valid(_ramp_exit):
		_ramp_exit = Marker3D.new()
		_ramp_exit.name = "Ramp_Exit_Point_Fallback"
		_ramp_exit.position = Vector3(0.0, 0.2, -5.2 if not is_lcm else -7.8)
		_visual_root.add_child(_ramp_exit)
	if not is_instance_valid(_tank_slot):
		_tank_slot = Marker3D.new()
		_tank_slot.name = "Tank_Cargo_Slot_Fallback"
		_tank_slot.position = Vector3(0.0, 1.35, 0.2)
		_visual_root.add_child(_tank_slot)
	if _troop_slots.is_empty():
		for i in range(8 if not is_lcm else 4):
			var fallback_slot := Marker3D.new()
			fallback_slot.name = "Troop_Slot_Fallback_%02d" % (i + 1)
			fallback_slot.position = Vector3(-0.62 if i % 2 == 0 else 0.62, 1.25, 2.8 - float(i) * 0.78)
			_visual_root.add_child(fallback_slot)
			_troop_slots.append(fallback_slot)

func _find_node3d(node_name: String) -> Node3D:
	return find_child(node_name, true, false) as Node3D

func get_passenger_slot(index: int, cargo: bool = false) -> Node3D:
	if cargo and is_instance_valid(_tank_slot):
		return _tank_slot
	if index >= 0 and index < _troop_slots.size():
		return _troop_slots[index]
	return null

func add_passenger(passenger: Node3D, slot: Node3D) -> void:
	if not is_instance_valid(passenger) or not is_instance_valid(slot):
		return
	_passengers.append(passenger)
	if passenger.has_method("set_embarked"):
		passenger.call("set_embarked", self, slot)

func _create_winch_cables() -> void:
	var pairs := [["Cable_Pulley_L", "Cable_Lug_L"], ["Cable_Pulley_R", "Cable_Lug_R"]]
	for pair in pairs:
		var from_node := _find_node3d(str(pair[0]))
		var to_node := _find_node3d(str(pair[1]))
		if not is_instance_valid(from_node) or not is_instance_valid(to_node):
			continue
		var cable := MeshInstance3D.new()
		var cylinder := CylinderMesh.new()
		cylinder.top_radius = 0.025
		cylinder.bottom_radius = 0.025
		cylinder.height = 1.0
		cylinder.radial_segments = 6
		cable.mesh = cylinder
		var cable_material := StandardMaterial3D.new()
		cable_material.albedo_color = Color(0.075, 0.082, 0.08)
		cable_material.metallic = 0.72
		cable_material.roughness = 0.78
		cable.material_override = cable_material
		cable.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_visual_root.add_child(cable)
		_cable_nodes.append(cable)
		_cable_pairs.append([from_node, to_node])

func _update_cables() -> void:
	for i in range(_cable_nodes.size()):
		var cable := _cable_nodes[i]
		var pair: Array = _cable_pairs[i]
		var from_node := pair[0] as Node3D
		var to_node := pair[1] as Node3D
		if not is_instance_valid(cable) or not is_instance_valid(from_node) or not is_instance_valid(to_node):
			continue
		var a := from_node.global_position
		var b := to_node.global_position
		var cable_delta := b - a
		var cable_length := cable_delta.length()
		if cable_length < 0.02:
			cable.visible = false
			continue
		cable.visible = true
		cable.global_position = (a + b) * 0.5
		cable.look_at(b, Vector3.UP)
		cable.rotate_object_local(Vector3.RIGHT, -PI * 0.5)
		cable.scale = Vector3(1.0, cable_length / _visual_scale, 1.0)

func _physics_process(delta: float) -> void:
	_wave_time += delta
	if craft_state == CraftState.DESTROYED:
		_destroy_timer -= delta
		if not _beached:
			global_position.y -= delta * 0.48
			rotation_degrees.z = move_toward(rotation_degrees.z, 7.0, delta * 4.0)
		if _destroy_timer <= 0.0:
			queue_free()
		return
	if craft_state == CraftState.APPROACHING:
		var cruise_speed := 6.7 if craft_asset_id == "lcm_3" else 8.2
		var distance_to_stop := maxf(0.0, global_position.z - _stop_z)
		var approach_speed := cruise_speed * clampf(distance_to_stop / 14.0, 0.28, 1.0)
		global_position.z = move_toward(global_position.z, _stop_z, approach_speed * delta)
		_wake_timer -= delta
		if _wake_timer <= 0.0:
			_wake_timer = 0.16
			VFX.spawn_boat_wake_puff(get_parent(), global_position + global_transform.basis.z * 5.2 + Vector3(0.0, -0.05, 0.0), -global_transform.basis.z)
		if global_position.z <= _stop_z + 0.1:
			craft_state = CraftState.BEACHING
			_state_time = 0.0
	elif craft_state == CraftState.BEACHING:
		_state_time += delta
		var bow_z := global_position.z - _bow_forward_offset
		var bow_terrain_y := float(terrain.call("get_terrain_height", global_position.x, bow_z)) if is_instance_valid(terrain) and terrain.has_method("get_terrain_height") else _water_y
		var beach_target_y := maxf(_base_y, bow_terrain_y - 0.15)
		global_position.y = move_toward(global_position.y, beach_target_y, delta * 1.15)
		rotation_degrees.x = lerpf(rotation_degrees.x, 4.0, clampf(delta * 1.8, 0.0, 1.0))
		if _state_time >= 0.65:
			craft_state = CraftState.RAMP_OPENING
			_state_time = 0.0
	elif craft_state == CraftState.RAMP_OPENING:
		_state_time += delta
		var t := clampf(_state_time / 1.05, 0.0, 1.0)
		var eased := 1.0 - pow(1.0 - t, 3.0)
		var bounce := sin(t * PI * 3.0) * (1.0 - t) * 1.6
		if is_instance_valid(_ramp):
			_ramp.rotation_degrees.x = lerpf(0.0, -92.5, eased) + bounce
		if t >= 1.0:
			_beached = true
			VFX.spawn_water_splash(get_parent(), _ramp_exit.global_position, 0.72)
			craft_state = CraftState.DISEMBARKING
			_state_time = 0.0
	elif craft_state == CraftState.DISEMBARKING:
		_update_disembarkation(delta)
	elif craft_state == CraftState.RETREATING:
		global_position.z = move_toward(global_position.z, 155.0, 4.2 * delta)
		global_position.y = lerpf(global_position.y, _base_y, clampf(delta * 1.5, 0.0, 1.0))
		if global_position.z >= 154.9:
			EnemyScript.unregister_active_enemy(self)
			remove_from_group("enemies")
			remove_from_group("landing_craft")
			queue_free()
	_update_cables()
	if craft_state == CraftState.APPROACHING:
		global_position.y = _base_y + sin(_wave_time * 2.1) * 0.11
		rotation_degrees.x = sin(_wave_time * 1.6) * 1.1
		rotation_degrees.z = cos(_wave_time * 1.3) * 1.8
	if craft_state in [CraftState.APPROACHING, CraftState.BEACHING, CraftState.DISEMBARKING]:
		_update_gunners(delta)

func _update_disembarkation(delta: float) -> void:
	if _next_passenger < _passengers.size():
		_disembark_timer -= delta
		if _disembark_timer <= 0.0:
			var passenger := _passengers[_next_passenger]
			_next_passenger += 1
			_disembark_timer = 0.28
			if is_instance_valid(passenger) and int(passenger.get("carrier_state")) == EnemyScript.CarrierState.EMBARKED:
				var ramp_start := _ramp.global_position + Vector3(0.0, 0.15, -0.4)
				var exit_pos := _ramp_exit.global_position
				var water_floor := _water_y
				if passenger.has_method("get_disembark_foot_offset"):
					water_floor += float(passenger.call("get_disembark_foot_offset"))
				if is_instance_valid(terrain) and terrain.has_method("get_terrain_height"):
					exit_pos.y = maxf(_water_y, float(terrain.call("get_terrain_height", exit_pos.x, exit_pos.z))) + (float(passenger.call("get_disembark_foot_offset")) if passenger.has_method("get_disembark_foot_offset") else 0.0)
				else:
					exit_pos.y = maxf(exit_pos.y, water_floor)
				passenger.call("begin_disembark", ramp_start, exit_pos)
		return
	var passengers_clear := true
	for passenger in _passengers:
		if is_instance_valid(passenger) and int(passenger.get("carrier_state")) != EnemyScript.CarrierState.NONE:
			passengers_clear = false
			break
	if passengers_clear:
		_retreat_hold += delta
		if _retreat_hold >= 3.0:
			if is_instance_valid(_ramp):
				_ramp.rotation_degrees.x = move_toward(_ramp.rotation_degrees.x, 0.0, 105.0 * delta)
				if absf(_ramp.rotation_degrees.x) > 1.0:
					return
			craft_state = CraftState.RETREATING
			EnemyScript.unregister_active_enemy(self)
			remove_from_group("enemies")

func _update_gunners(delta: float) -> void:
	var target := get_tree().get_first_node_in_group("player_bunker") as Node3D
	if not is_instance_valid(target):
		return
	for i in range(_turrets.size()):
		var turret := _turrets[i]
		if not is_instance_valid(turret):
			continue
		var to_target := target.global_position - turret.global_position
		to_target.y = 0.0
		if to_target.length_squared() > 0.01:
			var local_dir := global_transform.basis.inverse() * to_target.normalized()
			turret.rotation.y = rotate_toward(turret.rotation.y, atan2(-local_dir.x, -local_dir.z), delta * 0.8)
		if i >= _gun_muzzles.size():
			continue
		_gun_fire_timers[i] -= delta
		if _gun_fire_timers[i] <= 0.0:
			_gun_fire_timers[i] = randf_range(2.4, 3.2)
			var muzzle := _gun_muzzles[i]
			if is_instance_valid(muzzle):
				var shot_target := target.global_position + Vector3(0.0, 1.15, 0.0)
				for _burst_index in range(3):
					var burst_target := shot_target + Vector3(randf_range(-0.55, 0.55), randf_range(-0.28, 0.28), 0.0)
					VFX.spawn_tracer(get_parent(), muzzle.global_position, burst_target, Color(1.0, 0.78, 0.42))
				attacked_bunker.emit(1.1, muzzle.global_position)

func take_damage(raw_damage: float, armor_pen: float = 0.5, _hit_position: Vector3 = Vector3.ZERO) -> bool:
	if _is_dead or craft_state == CraftState.DESTROYED:
		return false
	var mitigation := 0.62 if armor_pen < 0.8 else 1.0
	hp -= maxf(1.0, raw_damage * mitigation)
	if hp <= 0.0:
		_destroy_craft()
		return true
	return false

func _destroy_craft() -> void:
	if _is_dead:
		return
	_is_dead = true
	craft_state = CraftState.DESTROYED
	collision_layer = 0
	collision_mask = 0
	for shape_node in find_children("*", "CollisionShape3D", true, false):
		(shape_node as CollisionShape3D).set_deferred("disabled", true)
	EnemyScript.unregister_active_enemy(self)
	remove_from_group("enemies")
	remove_from_group("landing_craft")
	for passenger in _passengers:
		if is_instance_valid(passenger) and passenger.has_method("resolve_embarked_casualty"):
			passenger.call("resolve_embarked_casualty", true)
	var impact_pos := _explosion_center.global_position if is_instance_valid(_explosion_center) else global_position
	VFX.spawn_explosion(get_parent(), impact_pos, 9.0 if craft_asset_id == "lcm_3" else 6.5)
	if _beached:
		VFX.spawn_burning_wreck(get_parent(), impact_pos)
	else:
		VFX.spawn_water_splash(get_parent(), impact_pos, 1.2)
	_spawn_debris()
	destroyed.emit(self, reward_coins, score_value)
	_destroy_timer = 5.0

func _spawn_debris() -> void:
	for i in range(10):
		var debris := RigidBody3D.new()
		debris.collision_layer = 0
		debris.collision_mask = 1
		debris.mass = 2.0
		var shape_node := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = Vector3(randf_range(0.25, 0.7), randf_range(0.18, 0.42), randf_range(0.35, 0.9))
		shape_node.shape = shape
		debris.add_child(shape_node)
		var visual := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = shape.size
		visual.mesh = mesh
		var material := StandardMaterial3D.new()
		material.albedo_color = Color(0.12, 0.14, 0.14)
		material.roughness = 0.94
		visual.material_override = material
		debris.add_child(visual)
		get_parent().add_child(debris)
		debris.global_position = global_position + Vector3(randf_range(-2.5, 2.5), randf_range(0.6, 2.4), randf_range(-3.0, 3.0))
		debris.apply_central_impulse(Vector3(randf_range(-5.0, 5.0), randf_range(2.0, 7.0), randf_range(-5.0, 5.0)))
		get_tree().create_timer(4.5).timeout.connect(debris.queue_free)

func get_display_name() -> String:
	return "LCM-3 TANK CARRIER" if craft_asset_id == "lcm_3" else "LCVP-24 TROOP CARRIER"

func is_vehicle() -> bool:
	return true

func _exit_tree() -> void:
	EnemyScript.unregister_active_enemy(self)
