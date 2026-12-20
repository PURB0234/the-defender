extends CharacterBody3D

const DEBUG_LOGS: bool = false

const AssetLoader = preload("res://scripts/asset_loader.gd")
const EnemyRegistry = preload("res://scripts/enemy.gd")
const CombatScript = preload("res://scripts/enemies/helicopter/helicopter_combat.gd")
const FlightScript = preload("res://scripts/enemies/helicopter/heli_flight_component.gd")
const HealthScript = preload("res://scripts/components/health_armor_component.gd")
const VFX = preload("res://scripts/vfx.gd")
const SFXScript = preload("res://scripts/sfx_generator.gd")

static var _fuselage_shape_cache: Dictionary = {}
static var _chin_shape_cache: Dictionary = {}

enum State {
	INGRESS,
	TRANSIT,
	BRAKE_TO_HOVER,
	ALIGN_TO_BUNKER,
	ATTACK_HOLD,
	DISENGAGE,
	EVADE_BREAK,
	CRASHING,
	DESTROYED
}

enum FlightPhase {
	INGRESS,
	TRANSIT,
	BRAKE_TO_HOVER,
	ALIGN_TO_BUNKER,
	ATTACK_HOLD,
	DISENGAGE,
	EVADE_BREAK
}

signal died(enemy: Node3D, reward_coins: int, score_value: int)
signal attacked_bunker(damage: float, source_pos: Vector3)

var enemy_type: int = 3
var max_hp: float = 1700.0
var hp: float = 1700.0
var armor: float = 0.56
var armor_tier: String = "light_armor"
var reward_coins: int = 300
var score_value: int = 680
var sfx: Node
var terrain: Node3D
var state: State = State.TRANSIT
var _is_dead: bool = false
var _heli_lane_progress: float = 0.0
var _has_attack_token: bool = false
var _death_emitted: bool = false
var _combat_ready: bool = false
var _state_timer: float = 0.0
var _orbit_timer: float = 0.0
var _evade_cooldown: float = 0.0
var _personality: Dictionary = {}
var _attack_timer: float = 0.0
var _aim_confirm_timer: float = 0.0
var _followthrough_timer: float = -1.0
var _salvo_completed: bool = false
var _attack_weapon_style: int = 0
var _damage_window_timer: float = 0.0
var _damage_window_amount: float = 0.0
var _evade_pending: bool = false
var _damage_fx_timer: float = 0.0
var _flinch_roll: float = 0.0
var _flinch_timer: float = 0.0
var _navigation_strobe_timer: float = 0.0
var _navigation_lights: Array[MeshInstance3D] = []
var _navigation_strobe_material: StandardMaterial3D
var _health: Node
var _flight: Node
var _combat: Node
var _tilt_pivot: Node3D
var _visual_model: Node3D
var _main_rotor: Node3D
var _tail_rotor: Node3D
var _main_rotor_axis_pivot: Node3D
var _tail_rotor_axis_pivot: Node3D
var _rotor_audio: AudioStreamPlayer3D
var _collider: CollisionShape3D
var _health_bar_fill: MeshInstance3D
var _bunker_target_pos: Vector3 = Vector3(0.0, 1.2, 0.0)
var bunker_origin_xz: Vector2 = Vector2.ZERO
var bunker_base_y: float = 0.0
var _has_external_bunker_anchor: bool = false

func set_bunker_position(world_position: Vector3) -> void:
	bunker_origin_xz = Vector2(world_position.x, world_position.z)
	bunker_base_y = world_position.y - 1.85
	_bunker_target_pos = Vector3(world_position.x, bunker_base_y + 1.2, world_position.z)
	_has_external_bunker_anchor = true

func get_bunker_position() -> Vector3:
	return _bunker_target_pos

func setup(spawn_pos: Vector3) -> void:
	add_to_group("enemies")
	add_to_group("helicopters")
	EnemyRegistry.register_external_active_enemy(self)
	collision_layer = 2
	collision_mask = 0
	var gunship_variant := randf() < 0.55
	max_hp = (340.0 if gunship_variant else 235.0) * 5.0
	hp = max_hp
	armor = 0.56 if gunship_variant else 0.42
	armor_tier = "aircraft_armor"
	reward_coins = 300 if gunship_variant else 260
	score_value = 680 if gunship_variant else 600
	global_position = spawn_pos

	_collider = CollisionShape3D.new()
	_collider.name = "CollisionShape3D"
	var body_shape := BoxShape3D.new()
	body_shape.size = Vector3(4.8, 2.8, 10.5)
	_collider.shape = body_shape
	_collider.position = Vector3.ZERO
	add_child(_collider)

	_tilt_pivot = Node3D.new()
	_tilt_pivot.name = "TiltPivot"
	add_child(_tilt_pivot)
	if AssetLoader.try_add_model(_tilt_pivot, "enemies", "helicopter", 1.0):
		_visual_model = _tilt_pivot.find_child("ExternalModel_helicopter", true, false) as Node3D
		if is_instance_valid(_visual_model):
			_visual_model.name = "VisualModel"
			_stop_model_animations()
			_ensure_visual_meshes_visible()
			_verify_nose_orientation()
			_setup_rotor_axis_pivots()
			_setup_navigation_lights()
			_fit_hitbox_to_fuselage()
			_log_calibrated_visual_bounds()
	else:
		push_warning("[HeliController] helicopter.glb failed to load; visual fallback is unavailable.")

	_health = HealthScript.new()
	_health.name = "HealthArmorComponent"
	add_child(_health)
	_health.call("configure", max_hp, armor_tier)
	_health.connect("damaged", Callable(self, "_on_health_damaged"))
	_health.connect("damage_stage_changed", Callable(self, "_on_damage_stage_changed"))
	_health.connect("depleted", Callable(self, "_on_health_depleted"))

	_flight = FlightScript.new()
	_flight.name = "HeliFlightComponent"
	add_child(_flight)
	if not _has_external_bunker_anchor and is_instance_valid(terrain) and terrain.has_method("get_terrain_height"):
		bunker_base_y = float(terrain.call("get_terrain_height", bunker_origin_xz.x, bunker_origin_xz.y))
	_bunker_target_pos = Vector3(bunker_origin_xz.x, bunker_base_y + 1.2, bunker_origin_xz.y)
	var flight_bunker_pos := Vector3(bunker_origin_xz.x, bunker_base_y + 1.85, bunker_origin_xz.y)
	_flight.call("configure", self, _tilt_pivot, _main_rotor, _tail_rotor, terrain, spawn_pos, flight_bunker_pos)
	_personality = _flight.call("get_personality_profile")
	_flight.call("set_flight_phase", FlightPhase.INGRESS)
	_flight.connect("crash_impact", Callable(self, "_on_crash_impact"))

	_combat = CombatScript.new()
	_combat.name = "HeliCombatComponent"
	add_child(_combat)
	if is_instance_valid(_visual_model):
		_combat.call("setup", self, _tilt_pivot, _visual_model, sfx)
		_combat.call("set_flight_component", _flight)
		_combat.connect("attack_salvo_finished", Callable(self, "_on_attack_salvo_finished"))
		_combat_ready = true

	VFX.prepare_helicopter_damage_pool(get_parent())
	_build_health_bar()
	_start_rotor_audio()
	state = State.INGRESS

func _stop_model_animations() -> void:
	if not is_instance_valid(_visual_model):
		return
	var stopped_count := 0
	for item in _visual_model.find_children("*", "AnimationPlayer", true, false):
		var animation_player := item as AnimationPlayer
		animation_player.stop()
		stopped_count += 1
	if DEBUG_LOGS:
		print("[HeliController] Stopped %d GLB AnimationPlayer(s); rotor motion is script-driven." % stopped_count)

func _ensure_visual_meshes_visible() -> void:
	if not is_instance_valid(_visual_model):
		return
	var visible_count: int = 0
	for item in _visual_model.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := item as MeshInstance3D
		mesh_instance.visible = true
		visible_count += 1
	var fuselage := _visual_model.find_child("Object_5", true, false) as MeshInstance3D
	if not is_instance_valid(fuselage):
		push_error("[HeliController] CRITICAL: Object_5 fuselage MeshInstance3D is missing from helicopter.glb.")
	else:
		fuselage.visible = true
		if DEBUG_LOGS:
			print("[HeliController] Object_5 fuselage found and visible=true; forced visible meshes=%d." % visible_count)

func _verify_nose_orientation() -> void:
	if not is_instance_valid(_visual_model) or not is_instance_valid(_tilt_pivot):
		return
	for node_name in ["Object_5", "Object_6", "Object_8"]:
		var mesh_node := _visual_model.find_child(node_name, true, false) as MeshInstance3D
		if not is_instance_valid(mesh_node) or mesh_node.mesh == null:
			push_error("[HeliController] CRITICAL: %s mesh missing from imported helicopter.glb." % node_name)
			continue
		mesh_node.visible = true
		var mesh_aabb: AABB = mesh_node.mesh.get_aabb()
		var center_world: Vector3 = mesh_node.global_transform * mesh_aabb.get_center()
		var center_local: Vector3 = _tilt_pivot.to_local(center_world)
		var world_bounds: AABB = mesh_node.global_transform * mesh_aabb
		if DEBUG_LOGS:
			print("[HeliController] %s visible=%s under_TiltPivot=%s center_local=%s world_size=%s" % [node_name, str(mesh_node.visible), str(_tilt_pivot.is_ancestor_of(mesh_node)), center_local, world_bounds.size])
		if node_name == "Object_8" and center_local.z >= 0.0:
			push_warning("[HeliController] Object_8 chin-gun center is not forward on -Z (local z=%.3f)." % center_local.z)

func _setup_rotor_axis_pivots() -> void:
	if not is_instance_valid(_visual_model) or not is_instance_valid(_tilt_pivot):
		return
	var main_blades := _visual_model.find_child("Object_10", true, false) as MeshInstance3D
	var main_hub := _visual_model.find_child("Object_11", true, false) as MeshInstance3D
	var tail_blades := _visual_model.find_child("Object_13", true, false) as MeshInstance3D

	if is_instance_valid(main_blades) or is_instance_valid(main_hub):
		var hub_ref: MeshInstance3D = main_hub if is_instance_valid(main_hub) and main_hub.mesh != null else main_blades
		if is_instance_valid(hub_ref) and hub_ref.mesh != null:
			var hub_world: Vector3 = hub_ref.global_transform * hub_ref.mesh.get_aabb().get_center()
			var main_pivot := Node3D.new()
			main_pivot.name = "MainRotor_AxisPivot"
			main_pivot.position = _tilt_pivot.to_local(hub_world)
			main_pivot.basis = Basis.IDENTITY
			_tilt_pivot.add_child(main_pivot)
			if is_instance_valid(main_blades):
				main_blades.reparent(main_pivot, true)
			if is_instance_valid(main_hub):
				main_hub.reparent(main_pivot, true)
			_main_rotor_axis_pivot = main_pivot
			_main_rotor = main_pivot
			if DEBUG_LOGS:
				print("[HeliController] MainRotor_AxisPivot local=%s; Object_10=%s Object_11=%s." % [main_pivot.position, str(is_instance_valid(main_blades)), str(is_instance_valid(main_hub))])
		else:
			push_error("[HeliController] CRITICAL: Object_10/Object_11 rotor meshes have no usable mesh resource.")
	else:
		push_error("[HeliController] CRITICAL: Object_10 main rotor blades and Object_11 hub are missing.")

	if is_instance_valid(tail_blades) and tail_blades.mesh != null:
		var tail_hub_world: Vector3 = tail_blades.global_transform * tail_blades.mesh.get_aabb().get_center()
		var tail_pivot := Node3D.new()
		tail_pivot.name = "TailRotor_AxisPivot"
		tail_pivot.position = _tilt_pivot.to_local(tail_hub_world)
		tail_pivot.basis = Basis.IDENTITY
		_tilt_pivot.add_child(tail_pivot)
		tail_blades.reparent(tail_pivot, true)
		_tail_rotor_axis_pivot = tail_pivot
		_tail_rotor = tail_pivot
		if DEBUG_LOGS:
			print("[HeliController] TailRotor_AxisPivot local=%s; Object_13 reparented once." % tail_pivot.position)
	else:
		push_error("[HeliController] CRITICAL: Object_13 tail rotor blade mesh is missing.")

func _log_calibrated_visual_bounds() -> void:
	if not is_instance_valid(_visual_model):
		return
	var world_bounds := AABB()
	var has_bounds: bool = false
	for item in _visual_model.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := item as MeshInstance3D
		if mesh_instance.mesh == null:
			continue
		var mesh_bounds: AABB = mesh_instance.global_transform * mesh_instance.mesh.get_aabb()
		if not has_bounds:
			world_bounds = mesh_bounds
			has_bounds = true
		else:
			world_bounds = world_bounds.merge(mesh_bounds)
	if has_bounds:
		if DEBUG_LOGS:
			print("[HeliController] Final world AABB size=%s (target max extent 13.5 m)." % world_bounds.size)
	if is_instance_valid(_main_rotor_axis_pivot):
		if DEBUG_LOGS:
			print("[HeliController] MainRotor_AxisPivot verification local=%s (expected roof y>0)." % _main_rotor_axis_pivot.position)
	if is_instance_valid(_tail_rotor_axis_pivot):
		if DEBUG_LOGS:
			print("[HeliController] TailRotor_AxisPivot verification local=%s (expected tail z>0)." % _tail_rotor_axis_pivot.position)
func _fit_hitbox_to_fuselage() -> void:
	if not is_instance_valid(_visual_model) or not is_instance_valid(_collider):
		return
	var fuselage := _visual_model.find_child("Object_5", true, false) as MeshInstance3D
	if not is_instance_valid(fuselage) or fuselage.mesh == null:
		push_warning("[HeliController] Fuselage mesh Object_5 unavailable; keeping fallback body hitbox.")
		return
	var convex_shape := _get_cached_convex_shape(fuselage.mesh, _fuselage_shape_cache)
	if convex_shape == null:
		push_warning("[HeliController] Could not create fuselage collision hull; keeping fallback body hitbox.")
		return
	_collider.shape = convex_shape
	_collider.transform = global_transform.affine_inverse() * fuselage.global_transform

	# Object_8 is the physical chin-gun barrel mesh used for the precise hitbox.
	var chin_mesh := _visual_model.find_child("Object_8", true, false) as MeshInstance3D
	if is_instance_valid(chin_mesh) and chin_mesh.mesh != null:
		var chin_shape := _get_cached_convex_shape(chin_mesh.mesh, _chin_shape_cache)
		if chin_shape != null:
			var chin_hitbox := CollisionShape3D.new()
			chin_hitbox.name = "ChinGunHitbox"
			chin_hitbox.shape = chin_shape
			chin_hitbox.transform = global_transform.affine_inverse() * chin_mesh.global_transform
			add_child(chin_hitbox)

func _get_cached_convex_shape(source_mesh: Mesh, cache: Dictionary) -> Shape3D:
	var mesh_id := source_mesh.get_instance_id()
	var cached := cache.get(mesh_id) as Shape3D
	if is_instance_valid(cached):
		return cached
	var generated := source_mesh.create_convex_shape()
	if generated != null:
		cache[mesh_id] = generated
	return generated

func set_terrain(value: Node3D) -> void:
	terrain = value

func set_attack_token(allowed: bool) -> void:
	if _is_dead or state in [State.DISENGAGE, State.EVADE_BREAK, State.CRASHING, State.DESTROYED]:
		_has_attack_token = false
		return
	if state == State.ATTACK_HOLD:
		return
	_has_attack_token = allowed and can_receive_attack_token()

func is_in_attack_state() -> bool:
	return state == State.ATTACK_HOLD

func can_receive_attack_token() -> bool:
	return not _is_dead and state == State.ALIGN_TO_BUNKER and bool(_flight.call("is_aim_ready"))

func _physics_process(delta: float) -> void:
	if state == State.DESTROYED:
		return
	_update_navigation_strobe(delta)
	if state == State.CRASHING:
		_flight.call("update_crash", delta)
		_update_damage_fx(delta)
		_update_rotor_audio(delta, true)
		return
	_evade_cooldown = maxf(0.0, _evade_cooldown - delta)
	_damage_window_timer -= delta
	if _damage_window_timer <= 0.0:
		_damage_window_amount = 0.0
	_flight.call("set_unstable_modifier", hp / maxf(max_hp, 1.0) < 0.35)
	if _combat_ready:
		_combat.call("update_cooldowns", delta)
	if _evade_pending and _evade_cooldown <= 0.0 and state in [State.ALIGN_TO_BUNKER, State.ATTACK_HOLD]:
		_begin_evade_break()
	var damage_stage: int = int(_health.get("damage_stage"))
	match state:
		State.INGRESS:
			if bool(_flight.call("update_transit", delta, damage_stage, false)):
				state = State.BRAKE_TO_HOVER
				_flight.call("set_flight_phase", FlightPhase.BRAKE_TO_HOVER)
		State.TRANSIT:
			if bool(_flight.call("update_transit", delta, damage_stage, false)):
				state = State.BRAKE_TO_HOVER
				_flight.call("set_flight_phase", FlightPhase.BRAKE_TO_HOVER)
		State.BRAKE_TO_HOVER:
			if bool(_flight.call("update_brake_to_hover", delta, damage_stage)):
				state = State.ALIGN_TO_BUNKER
				_aim_confirm_timer = randf_range(0.25, 0.65)
				_has_attack_token = false
				_flight.call("set_flight_phase", FlightPhase.ALIGN_TO_BUNKER)
		State.ALIGN_TO_BUNKER:
			_flight.call("update_align_to_bunker", delta, damage_stage)
			if bool(_flight.call("is_aim_ready")):
				_aim_confirm_timer = maxf(0.0, _aim_confirm_timer - delta)
				if _aim_confirm_timer <= 0.0 and _has_attack_token:
					_begin_attack()
			else:
				_aim_confirm_timer = randf_range(0.25, 0.65)
		State.ATTACK_HOLD:
			_flight.call("update_attack_hold", delta, damage_stage)
			_combat.call("update_combat", delta, bool(_flight.call("is_combat_firing_allowed")), _bunker_target_pos)
			if _salvo_completed:
				if _followthrough_timer < 0.0:
					_followthrough_timer = randf_range(0.35, 0.8)
				else:
					_followthrough_timer -= delta
					if _followthrough_timer <= 0.0:
						_begin_disengage()
			else:
				_attack_timer -= delta
				if _attack_timer <= 0.0:
					_begin_disengage()
		State.DISENGAGE:
			_flight.call("update_transit", delta, damage_stage, false)
			_state_timer -= delta
			if _state_timer <= 0.0:
				state = State.TRANSIT
				_flight.call("set_flight_phase", FlightPhase.TRANSIT)
		State.EVADE_BREAK:
			_flight.call("update_transit", delta, damage_stage, true)
			_state_timer -= delta
			if _state_timer <= 0.0:
				state = State.TRANSIT
				_flight.call("set_flight_phase", FlightPhase.TRANSIT)
	_update_damage_fx(delta)
	_update_health_bar()
	_update_rotor_audio(delta, false)

func _begin_attack() -> void:
	if not _has_attack_token or _is_dead or not _combat_ready or not bool(_flight.call("is_aim_ready")):
		return
	_has_attack_token = false
	state = State.ATTACK_HOLD
	_flight.call("set_flight_phase", FlightPhase.ATTACK_HOLD)
	_attack_timer = randf_range(float(_personality.get("attack_dwell_min", 2.8)), float(_personality.get("attack_dwell_max", 5.0)))
	_followthrough_timer = -1.0
	_salvo_completed = false
	var distance_to_bunker: float = Vector2(global_position.x - _bunker_target_pos.x, global_position.z - _bunker_target_pos.z).length()
	var preferred_style: int = int(_personality.get("preferred_weapon_style", 0))
	_attack_weapon_style = 0 if distance_to_bunker < 90.0 else (1 if distance_to_bunker > 135.0 else preferred_style)
	_combat.call("begin_attack", _attack_weapon_style)

func _on_attack_salvo_finished() -> void:
	if state == State.ATTACK_HOLD:
		_salvo_completed = true

func _begin_disengage() -> void:
	if state == State.DISENGAGE or state in [State.CRASHING, State.DESTROYED]:
		return
	state = State.DISENGAGE
	_state_timer = randf_range(0.65, 1.05)
	_has_attack_token = false
	_flight.call("set_flight_phase", FlightPhase.DISENGAGE)
	if is_instance_valid(_combat):
		_combat.call("end_attack")
	if is_instance_valid(_flight):
		_flight.call("request_new_maneuver", 3)

func _begin_evade_break() -> void:
	_evade_pending = false
	_evade_cooldown = randf_range(7.0, 11.0)
	_state_timer = randf_range(2.0, 2.8)
	state = State.EVADE_BREAK
	_has_attack_token = false
	_flight.call("set_flight_phase", FlightPhase.EVADE_BREAK)
	if is_instance_valid(_combat):
		_combat.call("end_attack")
	if is_instance_valid(_flight):
		_flight.call("request_new_maneuver", 4)

func take_damage(raw_damage: float, armor_pen: float = 0.5, _hit_position: Vector3 = Vector3.ZERO) -> bool:
	if _is_dead or not is_instance_valid(_health):
		return false
	var applied := float(_health.call("apply_damage", raw_damage, armor_pen))
	if applied <= 0.0:
		return false
	hp = float(_health.get("current_hp"))
	return hp <= 0.0

func _on_health_damaged(current_hp: float, maximum_hp: float, amount: float) -> void:
	hp = current_hp
	max_hp = maximum_hp
	_update_health_bar()
	_flinch_roll = deg_to_rad(randf_range(-2.0, 2.0))
	_flinch_timer = 0.22
	if is_instance_valid(_flight):
		_flight.call("add_flinch_impulse", _flinch_roll)
	if is_instance_valid(_tilt_pivot):
		var hit_origin := _tilt_pivot.global_position + Vector3(randf_range(-2.0, 2.0), randf_range(-0.4, 0.8), randf_range(-2.8, 2.8))
		VFX.spawn_muzzle_sparks(get_parent(), hit_origin, Vector3.UP, "minigun")
	if _damage_window_timer <= 0.0:
		_damage_window_amount = 0.0
	_damage_window_timer = 0.58
	_damage_window_amount += amount
	var burst_threshold := maxf(72.0, maximum_hp * 0.085)
	if _damage_window_amount >= burst_threshold and _evade_cooldown <= 0.0 and state in [State.ALIGN_TO_BUNKER, State.ATTACK_HOLD]:
		_evade_pending = true

func _on_damage_stage_changed(stage: int) -> void:
	if stage == 0:
		_damage_fx_timer = 0.0

func _update_damage_fx(delta: float) -> void:
	if _flinch_timer > 0.0:
		_flinch_timer = maxf(0.0, _flinch_timer - delta)
	if int(_health.get("damage_stage")) <= 0:
		return
	_damage_fx_timer -= delta
	if _damage_fx_timer > 0.0:
		return
	_damage_fx_timer = 0.085 if int(_health.get("damage_stage")) >= 2 else 0.105
	if is_instance_valid(_combat):
		var origin: Vector3 = _combat.call("get_damage_origin", int(_health.get("damage_stage")) >= 2)
		VFX.spawn_helicopter_damage_puff(get_parent(), origin, int(_health.get("damage_stage")) >= 2)

func _on_health_depleted() -> void:
	if _death_emitted:
		return
	_death_emitted = true
	_is_dead = true
	EnemyRegistry.unregister_active_enemy(self)
	_has_attack_token = false
	collision_layer = 0
	collision_mask = 0
	if is_instance_valid(_collider):
		_collider.set_deferred("disabled", true)
	if is_instance_valid(_combat):
		_combat.call("end_attack")
		_combat.set_process(false)
		_combat.set_physics_process(false)
	died.emit(self, reward_coins, score_value)
	if is_instance_valid(sfx):
		sfx.call("play", "explosion", -7.0, 0.08)
	# Catastrophic fuel detonation is an immediate kill; otherwise the damaged
	# aircraft keeps its established spiral-crash flight and detonates on impact.
	if randf() < 0.32:
		state = State.DESTROYED
		_stop_audio()
		VFX.spawn_helicopter_explosion(get_parent(), global_position + Vector3(0.0, 0.8, 0.0), 1.15, true, velocity)
		queue_free()
		return
	state = State.CRASHING
	if is_instance_valid(_flight):
		_flight.call("begin_crash")
	VFX.spawn_helicopter_explosion(get_parent(), global_position + Vector3(0.0, 0.8, 0.0), 0.65, true, velocity)

func _on_crash_impact(impact_pos: Vector3, _hit_water: bool) -> void:
	if state != State.CRASHING:
		return
	state = State.DESTROYED
	_stop_audio()
	VFX.spawn_helicopter_crash(get_parent(), impact_pos, 10.5, velocity)
	queue_free()

func _setup_navigation_lights() -> void:
	if not is_instance_valid(_tilt_pivot):
		return
	_navigation_lights.clear()
	var light_specs: Array[Dictionary] = [
		{"name": "NavLight_Left_Red", "position": Vector3(-5.25, 0.72, -0.15), "color": Color(1.0, 0.12, 0.08)},
		{"name": "NavLight_Right_Green", "position": Vector3(5.25, 0.72, -0.15), "color": Color(0.12, 1.0, 0.25)},
		{"name": "NavLight_Tail_Strobe", "position": Vector3(0.0, 1.72, 5.55), "color": Color(1.0, 0.12, 0.08)}
	]
	for spec in light_specs:
		var lamp := MeshInstance3D.new()
		lamp.name = str(spec["name"])
		var sphere := SphereMesh.new()
		sphere.radius = 0.11
		sphere.height = 0.22
		lamp.mesh = sphere
		lamp.position = spec["position"]
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.albedo_color = spec["color"]
		material.emission_enabled = true
		material.emission = spec["color"]
		material.emission_energy_multiplier = 2.4
		lamp.material_override = material
		_tilt_pivot.add_child(lamp)
		_navigation_lights.append(lamp)
		if spec["name"] == "NavLight_Tail_Strobe":
			_navigation_strobe_material = material

func _update_navigation_strobe(delta: float) -> void:
	if not is_instance_valid(_navigation_strobe_material):
		return
	_navigation_strobe_timer = fposmod(_navigation_strobe_timer + delta, 1.4)
	var phase := _navigation_strobe_timer
	var flash_on := phase < 0.10 or (phase >= 0.19 and phase < 0.29)
	var strobe_color := Color(1.0, 0.96, 0.82) if flash_on else Color(1.0, 0.08, 0.035)
	_navigation_strobe_material.albedo_color = strobe_color
	_navigation_strobe_material.emission = strobe_color

func _build_health_bar() -> void:
	var bar_mesh := BoxMesh.new()
	bar_mesh.size = Vector3(2.2, 0.18, 0.07)
	_health_bar_fill = MeshInstance3D.new()
	_health_bar_fill.name = "HealthBar3D"
	_health_bar_fill.mesh = bar_mesh
	_health_bar_fill.position = Vector3(0.0, 4.2, 0.0)
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color(0.20, 0.92, 0.30)
	_health_bar_fill.material_override = material
	add_child(_health_bar_fill)

func _update_health_bar() -> void:
	if not is_instance_valid(_health_bar_fill):
		return
	var ratio := clampf(hp / maxf(max_hp, 1.0), 0.0, 1.0)
	_health_bar_fill.scale.x = ratio
	_health_bar_fill.position.x = -1.1 * (1.0 - ratio)
	_health_bar_fill.visible = ratio < 1.0

func _start_rotor_audio() -> void:
	_rotor_audio = AudioStreamPlayer3D.new()
	_rotor_audio.name = "RotorAudio3D"
	_rotor_audio.process_mode = Node.PROCESS_MODE_PAUSABLE
	_rotor_audio.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	_rotor_audio.unit_size = 34.0
	_rotor_audio.max_distance = 195.0
	_rotor_audio.max_db = 1.0
	_rotor_audio.volume_db = -2.5
	_rotor_audio.bus = "CombatSFX"
	_rotor_audio.stream = SFXScript.get_helicopter_loop_stream()
	add_child(_rotor_audio)
	_rotor_audio.play(randf() * maxf(0.0, _rotor_audio.stream.get_length()))

func _update_rotor_audio(delta: float, crashing: bool) -> void:
	if not is_instance_valid(_rotor_audio) or not _rotor_audio.playing:
		return
	if crashing:
		_rotor_audio.pitch_scale = lerpf(_rotor_audio.pitch_scale, 0.45, 1.0 - exp(-2.4 * delta))
		_rotor_audio.volume_db = lerpf(_rotor_audio.volume_db, -18.0, 1.0 - exp(-1.8 * delta))

func _stop_audio() -> void:
	if is_instance_valid(_rotor_audio):
		_rotor_audio.stop()

func stop_audio() -> void:
	_stop_audio()

func is_boss() -> bool:
	return false

func get_display_name() -> String:
	return "AH-64 APACHE"

func get_radar_color() -> Color:
	return Color(0.25, 0.88, 1.0)

func _exit_tree() -> void:
	_stop_audio()
	EnemyRegistry.unregister_active_enemy(self)
	if is_instance_valid(_flight):
		_flight.call("release_lane")
