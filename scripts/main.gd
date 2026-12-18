extends Node3D

# Pengendali utama game The Last Defender 3D:
# Wave, M4 Sherman ground armor, Boss Attack Jet (Wave 10/20/..), Friendly Supply Airdrop,
# Combo Multiplier, Killfeed, Directional Damage Indicator, Upgrade, & Multi-Map!

const EnvironmentBuilder = preload("res://scripts/environment_builder.gd")
const MapPresetsScript = preload("res://scripts/map_presets.gd")
const PlayerBunkerScript = preload("res://scripts/player_bunker.gd")
const EnemyScript = preload("res://scripts/enemy.gd")
const HelicopterControllerScript = preload("res://scripts/enemies/heli_controller.gd")
const HelicopterFlightLanes = preload("res://scripts/helicopter_flight_lanes.gd")
const SupplyAirdropScript = preload("res://scripts/supply_airdrop.gd")
const HUDScript = preload("res://scripts/hud.gd")
const SFXScript = preload("res://scripts/sfx_generator.gd")
const VFX = preload("res://scripts/vfx.gd")
const SaveManager = preload("res://scripts/save_manager.gd")
const UpgradeManager = preload("res://scripts/upgrade_manager.gd")
const DayNightScript = preload("res://scripts/day_night_manager.gd")
const TacticalData = preload("res://scripts/tactical_data.gd")
const ShellPoolScript = preload("res://scripts/shell_pool.gd")
const ProjectileScript = preload("res://scripts/projectile.gd")
const GraphicsSettings = preload("res://scripts/graphics_settings.gd")
const MainMenuScript = preload("res://scripts/main_menu.gd")
const AIBunkerGunnerScript = preload("res://scripts/ai_bunker_gunner.gd")
const LCM3CarrierScript = preload("res://scripts/vehicles/lcm3_sherman_carrier.gd")
const Flak88StationScript = preload("res://scripts/flak88_station.gd")

const MAX_ACTIVE_ENEMIES := 48
const REPAIR_COST := 250

var world_node: Node3D
var env_builder: Node3D
var map_layout: Node3D
var bunker_origin_xz: Vector2 = Vector2.ZERO
var bunker_initial_yaw: float = 0.0
var bunker_anchor_y: float = 0.0
var auto_snap_bunker_to_terrain: bool = true
var has_dual_aa_bunker: bool = false
var dual_aa_origin_xz: Vector2 = Vector2.ZERO
var dual_aa_initial_yaw: float = 0.0
var dual_aa_anchor_y: float = 0.0
var dual_aa_ground_y: float = 0.0
var has_flak88_bunker: bool = false
var flak88_origin_xz: Vector2 = Vector2.ZERO
var flak88_initial_yaw: float = 0.0
var flak88_anchor_y: float = 0.0
var flak88_emplacement: Node3D
var ai_main_gunner: Node3D
var ai_dual_gunner: Node3D
var player: Node3D
var hud: CanvasLayer
var main_menu: CanvasLayer
var sfx: Node
var day_night: Node
var shell_pool: Node3D
var save_data: Dictionary = {}
var upgrades: Dictionary = {}

var max_bunker_hp: float = 100.0
var bunker_hp: float = 100.0
var coins: int = 350
var score: int = 0
var total_kills: int = 0
var saved_session_kills: int = 0
var elapsed_time: float = 0.0
var _hud_refresh_timer: float = 0.0
var _last_timer_second: int = -1

# Combo & Supply Airdrop timers
var combo_count: int = 0
var combo_timer: float = 0.0
var airdrop_timer: float = 28.0
var active_boss: Node3D = null

var current_wave: int = 0
var enemies_to_spawn: Array[int] = []
var beachhead_boat_manifests: Array[Dictionary] = []
var beachhead_lcm_manifests: Array[Dictionary] = []
var _beachhead_launch_timer: float = 0.0
var _beachhead_lcm_launch_timer: float = 2.5
var _beachhead_lane_cursor: int = 0
const BEACHHEAD_LANDING_LANES := [-49.0, -35.0, -21.0, -7.0, 7.0, 21.0, 35.0, 49.0]
var _beachhead_landing_lanes: Array[Vector3] = []
var active_enemies: int = 0
var active_wave_tickets: Dictionary = {}
var _wave_watchdog_timer: float = 0.0
var _wave_watchdog_reported: bool = false
var spawn_timer: float = 0.0
var next_wave_delay: float = 0.0

var is_main_menu_open: bool = true
var is_weapon_menu_open: bool = false
var is_paused: bool = false
var is_game_over: bool = false
var _has_active_session: bool = false
var _auto_repair_cooldown: float = 0.0
var _auto_repair_warning_timer: float = 0.0

# Lightweight staggered attack director: weak references avoid per-frame scene-tree scans.
var _director_enemy_refs: Array[WeakRef] = []
var _director_rotation_timer: float = 0.0
var _director_poll_timer: float = 0.0
var _director_cursors: Dictionary = {}

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		_save_progress()

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	VFX.prewarm_helicopter_explosion()
	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	save_data = SaveManager.load_data()
	upgrades = save_data.get("upgrades", {}).duplicate(true)
	_setup_scene()
	if is_instance_valid(player):
		player.call_deferred("warmup_weapons")
	_setup_main_menu()
	if get_tree().has_meta("restart_gameplay"):
		get_tree().remove_meta("restart_gameplay")
		is_main_menu_open = false
		main_menu.visible = false
		hud.visible = true
		_start_new_game()
	else:
		player.controls_enabled = false
		hud.visible = false
		get_tree().paused = true
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _setup_scene() -> void:
	world_node = Node3D.new()
	world_node.name = "World"
	world_node.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(world_node)

	sfx = SFXScript.new()
	sfx.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(sfx)

	var selected_map_id := str(save_data.get("selected_map", "AIRFIELD"))
	_load_map_layout(selected_map_id)
	env_builder = EnvironmentBuilder.new()
	world_node.add_child(env_builder)
	var extra_pads: Array[Vector2] = []
	var extra_pad_anchor_y: Array[float] = []
	var extra_pad_yaw: Array[float] = []
	if has_dual_aa_bunker:
		extra_pads.append(dual_aa_origin_xz)
		extra_pad_anchor_y.append(dual_aa_anchor_y)
		extra_pad_yaw.append(dual_aa_initial_yaw)
	var layout_terrain: Node3D = null
	if MapPresetsScript.normalize_id(selected_map_id) == "BEACHHEAD" and is_instance_valid(map_layout) and map_layout.has_method("get_terrain_instance"):
		layout_terrain = map_layout.call("get_terrain_instance") as Node3D
	env_builder.build_arena(selected_map_id, bunker_origin_xz, extra_pads, flak88_origin_xz if has_flak88_bunker else Vector2(-99999.0, -99999.0), layout_terrain, bunker_anchor_y, auto_snap_bunker_to_terrain, extra_pad_anchor_y, extra_pad_yaw)
	if MapPresetsScript.normalize_id(selected_map_id) == "BEACHHEAD" and is_instance_valid(map_layout):
		var built_terrain: Node3D = env_builder.get("terrain") as Node3D
		if map_layout.has_method("sync_landing_lanes_to_shoreline"):
			map_layout.call("sync_landing_lanes_to_shoreline", built_terrain)
		_beachhead_landing_lanes.clear()
		if map_layout.has_method("get_landing_lanes"):
			var synced_lane_result: Variant = map_layout.call("get_landing_lanes")
			if synced_lane_result is Array:
				for synced_lane_value in synced_lane_result:
					if synced_lane_value is Vector3:
						_beachhead_landing_lanes.append(synced_lane_value)
	if has_flak88_bunker and is_instance_valid(env_builder):
		var terrain_for_flak88 := env_builder.get("terrain") as Node3D
		var flak88_ground_y := flak88_anchor_y
		if auto_snap_bunker_to_terrain and is_instance_valid(terrain_for_flak88) and terrain_for_flak88.has_method("get_terrain_height"):
			flak88_ground_y = float(terrain_for_flak88.call("get_terrain_height", flak88_origin_xz.x, flak88_origin_xz.y))
		flak88_emplacement = env_builder.call("build_flak88_emplacement", Vector3(flak88_origin_xz.x, flak88_ground_y, flak88_origin_xz.y), flak88_initial_yaw) as Node3D
	_mount_layout_custom_props()
	GraphicsSettings.apply(str(save_data.get("graphics_quality", "MEDIUM")), env_builder)

	shell_pool = ShellPoolScript.new()
	world_node.add_child(shell_pool)

	day_night = DayNightScript.new()
	day_night.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(day_night)
	day_night.setup(env_builder, str(save_data.get("selected_time", "DAY")))
	day_night.add_to_group("day_night_manager")
	day_night.phase_changed.connect(hud_phase_changed)

	player = PlayerBunkerScript.new()
	player.call("set_bunker_anchor", bunker_origin_xz, bunker_initial_yaw, bunker_anchor_y, auto_snap_bunker_to_terrain)
	player.sfx = sfx
	player.shell_pool = shell_pool
	player.world_root = world_node
	world_node.add_child(player)
	player.add_to_group("player_bunker")
	player.sync_aim_targets()
	if is_instance_valid(flak88_emplacement):
		var flak88_operator := flak88_emplacement.get_node_or_null("Flak88OperatorStand") as Marker3D
		if is_instance_valid(flak88_operator):
			player.call("configure_flak88_station", flak88_operator.global_position + Vector3(0.0, 1.85, 0.0), flak88_operator.global_rotation.y, true)
	if is_instance_valid(flak88_emplacement):
		var flak88_station := Flak88StationScript.new() as Node3D
		flak88_station.name = "Flak88StationController"
		flak88_station.call("configure", player, world_node, sfx)
		flak88_emplacement.add_child(flak88_station)
	player.station_changed.connect(_on_player_station_changed)
	_configure_dual_bunker_system()

	hud = HUDScript.new()
	hud.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(hud)
	hud.radar.set("bunker_position", player.call("get_bunker_position"))

	player.weapon_changed.connect(_on_weapon_changed)
	player.ammo_changed.connect(_on_ammo_changed)
	player.hit_confirmed.connect(hud.show_hitmarker)
	player.ads_blend_changed.connect(hud.set_dual_aa_ads_blend)
	player.zoom_changed.connect(hud.set_zoomed)
	player.airstrike_requested.connect(_on_airstrike_requested)

	hud.weapon_button_selected.connect(_on_menu_weapon_selected)
	hud.buy_ammo_requested.connect(_on_buy_ammo)
	hud.repair_bunker_requested.connect(_on_repair_bunker)
	hud.upgrade_requested.connect(_on_upgrade_requested)
	hud.graphics_quality_requested.connect(_on_graphics_quality_requested)
	hud.restart_requested.connect(_restart_scene)
	hud.resume_requested.connect(_toggle_pause)
	hud.main_menu_requested.connect(_show_main_menu_from_pause)
	hud.quit_requested.connect(func(): get_tree().quit())
	hud.game_over_main_menu_requested.connect(_show_main_menu_after_game_over)

func _load_map_layout(map_id: String) -> void:
	if is_instance_valid(map_layout):
		map_layout.queue_free()
	map_layout = null
	var normalized_map_id := MapPresetsScript.normalize_id(map_id)
	_beachhead_landing_lanes.clear()
	bunker_origin_xz = Vector2.ZERO
	bunker_initial_yaw = PI if normalized_map_id == "BEACHHEAD" else 0.0
	bunker_anchor_y = 0.0
	has_dual_aa_bunker = false
	dual_aa_origin_xz = Vector2.ZERO
	dual_aa_initial_yaw = 0.0
	dual_aa_anchor_y = 0.0
	dual_aa_ground_y = 0.0
	has_flak88_bunker = false
	flak88_origin_xz = Vector2.ZERO
	flak88_initial_yaw = 0.0
	flak88_anchor_y = 0.0
	flak88_emplacement = null
	auto_snap_bunker_to_terrain = true
	var preset: Dictionary = MapPresetsScript.get_preset(normalized_map_id)
	var layout_path := str(preset.get("layout_scene", ""))
	if layout_path.is_empty() or not ResourceLoader.exists(layout_path):
		return
	var packed := load(layout_path) as PackedScene
	if packed == null:
		push_warning("[Main] Map layout scene could not be loaded: " + layout_path)
		return
	map_layout = packed.instantiate() as Node3D
	if not is_instance_valid(map_layout):
		return
	world_node.add_child(map_layout)
	if normalized_map_id == "BEACHHEAD" and map_layout.has_method("get_landing_lanes"):
		var lane_result: Variant = map_layout.call("get_landing_lanes")
		if lane_result is Array:
			for lane_value in lane_result:
				if lane_value is Vector3:
					_beachhead_landing_lanes.append(lane_value)
	var layout_anchor := map_layout.get_node_or_null("FlakBunkerAnchor") as Marker3D
	if not is_instance_valid(layout_anchor):
		layout_anchor = map_layout.get_node_or_null("BunkerAnchor") as Marker3D
	if is_instance_valid(layout_anchor):
		bunker_anchor_y = layout_anchor.global_position.y
	auto_snap_bunker_to_terrain = map_layout.get("auto_snap_bunker_to_terrain") == true
	if map_layout.has_method("get_bunker_xz"):
		var layout_origin: Vector2 = map_layout.call("get_bunker_xz")
		bunker_origin_xz = layout_origin
	if map_layout.has_method("get_bunker_initial_yaw"):
		bunker_initial_yaw = float(map_layout.call("get_bunker_initial_yaw"))
	if map_layout.has_method("has_flak88_bunker"):
		has_flak88_bunker = map_layout.call("has_flak88_bunker") == true
	if has_flak88_bunker:
		var flak88_layout_xz: Vector2 = map_layout.call("get_flak88_bunker_xz")
		flak88_origin_xz = flak88_layout_xz
		flak88_initial_yaw = float(map_layout.call("get_flak88_bunker_initial_yaw"))
		var flak88_world_pos: Vector3 = map_layout.call("get_flak88_bunker_world_position", null)
		flak88_anchor_y = flak88_world_pos.y
	if map_layout.has_method("has_dual_aa_bunker"):
		has_dual_aa_bunker = map_layout.call("has_dual_aa_bunker") == true
	if has_dual_aa_bunker:
		var dual_origin: Vector2 = map_layout.call("get_dual_aa_bunker_xz")
		dual_aa_origin_xz = dual_origin
		dual_aa_initial_yaw = float(map_layout.call("get_dual_aa_bunker_initial_yaw"))
		var dual_world_pos: Vector3 = map_layout.call("get_dual_aa_bunker_world_position", null)
		dual_aa_anchor_y = dual_world_pos.y

func _mount_layout_custom_props() -> void:
	if not is_instance_valid(map_layout) or not is_instance_valid(env_builder):
		return
	var props: Node3D = null
	if map_layout.has_method("get_custom_props_container"):
		props = map_layout.call("get_custom_props_container") as Node3D
	else:
		props = map_layout.get_node_or_null("CustomProps") as Node3D
	if is_instance_valid(props):
		_clear_layout_node_owners(props)
		props.reparent(env_builder, true)
		_set_world_cover_collision_layers(props)



func _set_world_cover_collision_layers(node: Node) -> void:
	if node is CollisionObject3D:
		var collision_object: CollisionObject3D = node as CollisionObject3D
		collision_object.collision_layer = 1
	for child in node.get_children():
		_set_world_cover_collision_layers(child)


func _get_next_beachhead_lane_x() -> float:
	if not _beachhead_landing_lanes.is_empty():
		var marker: Vector3 = _beachhead_landing_lanes[_beachhead_lane_cursor % _beachhead_landing_lanes.size()]
		return marker.x
	return float(BEACHHEAD_LANDING_LANES[_beachhead_lane_cursor % BEACHHEAD_LANDING_LANES.size()])

func _clear_layout_node_owners(node: Node) -> void:
	node.owner = null
	for child in node.get_children():
		_clear_layout_node_owners(child)

func get_bunker_position() -> Vector3:
	if is_instance_valid(player) and player.has_method("get_bunker_position"):
		var player_bunker_position: Vector3 = player.call("get_bunker_position")
		return player_bunker_position
	var terrain_ref := env_builder.get("terrain") as Node3D if is_instance_valid(env_builder) else null
	if is_instance_valid(map_layout) and map_layout.has_method("get_bunker_world_position"):
		var layout_base_position: Vector3 = map_layout.call("get_bunker_world_position", terrain_ref)
		return layout_base_position + Vector3(0.0, 1.85, 0.0)
	var ground_y := 0.0
	if is_instance_valid(terrain_ref) and terrain_ref.has_method("get_terrain_height"):
		ground_y = float(terrain_ref.call("get_terrain_height", bunker_origin_xz.x, bunker_origin_xz.y))
	return Vector3(bunker_origin_xz.x, ground_y + 1.85, bunker_origin_xz.y)


func _configure_dual_bunker_system() -> void:
	if not is_instance_valid(player) or not is_instance_valid(env_builder):
		return
	var terrain_ref := env_builder.get("terrain") as Node3D
	if has_dual_aa_bunker and is_instance_valid(terrain_ref):
		dual_aa_ground_y = float(terrain_ref.call("get_terrain_height", dual_aa_origin_xz.x, dual_aa_origin_xz.y)) if auto_snap_bunker_to_terrain else dual_aa_anchor_y
		player.call("configure_dual_aa_station", Vector3(dual_aa_origin_xz.x, dual_aa_ground_y + EnvironmentBuilder.DUAL_AA_PLAYER_CAMERA_Y, dual_aa_origin_xz.y), dual_aa_initial_yaw, true)
	else:
		player.call("configure_dual_aa_station", Vector3.ZERO, 0.0, false)
	_remove_ai_gunners()
	if not has_dual_aa_bunker:
		return
	ai_main_gunner = AIBunkerGunnerScript.new()
	ai_main_gunner.name = "AIMainBunkerGunner"
	ai_main_gunner.position = player.global_position - Vector3(0.0, 1.85, 0.0)
	ai_main_gunner.call("setup", "main_bunker", bunker_initial_yaw, sfx)
	world_node.add_child(ai_main_gunner)
	ai_dual_gunner = AIBunkerGunnerScript.new()
	ai_dual_gunner.name = "AIDualAABunkerGunner"
	ai_dual_gunner.position = Vector3(dual_aa_origin_xz.x, dual_aa_ground_y + EnvironmentBuilder.DUAL_AA_WEAPON_MOUNT_Y, dual_aa_origin_xz.y)
	ai_dual_gunner.call("setup", "dual_aa", dual_aa_initial_yaw, sfx)
	world_node.add_child(ai_dual_gunner)
	_on_player_station_changed(false, false)

func _remove_ai_gunners() -> void:
	for gunner in [ai_main_gunner, ai_dual_gunner]:
		if is_instance_valid(gunner):
			gunner.queue_free()
	ai_main_gunner = null
	ai_dual_gunner = null

func _on_player_station_changed(is_dual_station: bool, transitioning: bool) -> void:
	if not has_dual_aa_bunker:
		return
	var player_yaw := float(player.get("yaw_rad")) if is_instance_valid(player) else 0.0
	var player_pitch := float(player.get("pitch_rad")) if is_instance_valid(player) else 0.0
	if is_instance_valid(ai_main_gunner):
		var main_yaw := float(ai_main_gunner.call("get_turret_yaw"))
		var main_pitch := float(ai_main_gunner.call("get_turret_pitch"))
		if transitioning and not is_dual_station:
			main_yaw = player_yaw
			main_pitch = player_pitch
		elif not transitioning and is_dual_station:
			main_yaw = player_yaw
			main_pitch = player_pitch
		var player_on_flak88: bool = player.get("_station_is_flak88") == true if is_instance_valid(player) else false
		var main_gunner_is_ai := is_dual_station or player_on_flak88
		ai_main_gunner.call("set_active_ai", not transitioning and main_gunner_is_ai, main_yaw, main_pitch)
		ai_main_gunner.call("set_turret_visible", transitioning or main_gunner_is_ai)
	if is_instance_valid(ai_dual_gunner):
		var dual_yaw := float(ai_dual_gunner.call("get_turret_yaw"))
		var dual_pitch := float(ai_dual_gunner.call("get_turret_pitch"))
		if transitioning and is_dual_station:
			dual_yaw = player_yaw
			dual_pitch = player_pitch
		elif not transitioning and not is_dual_station:
			dual_yaw = player_yaw
			dual_pitch = player_pitch
		ai_dual_gunner.call("set_active_ai", not transitioning and not is_dual_station, dual_yaw, dual_pitch)
		ai_dual_gunner.call("set_turret_visible", transitioning or not is_dual_station)

func _set_ai_gunners_enabled(enabled: bool) -> void:
	if enabled:
		_on_player_station_changed(player.get("current_index") == 6, false)
		return
	for gunner in [ai_main_gunner, ai_dual_gunner]:
		if is_instance_valid(gunner):
			gunner.call("set_active_ai", false, float(player.get("yaw_rad")), float(player.get("pitch_rad")))
			gunner.call("set_turret_visible", false)

func _setup_main_menu() -> void:
	main_menu = MainMenuScript.new()
	add_child(main_menu)
	main_menu.setup(
		str(save_data.get("graphics_quality", "MEDIUM")),
		str(save_data.get("selected_map", "AIRFIELD")),
		str(save_data.get("selected_time", "DAY"))
	)
	main_menu.map_selected.connect(_on_map_selected)
	main_menu.time_selected.connect(_on_time_selected)
	main_menu.start_requested.connect(_on_start_game_requested)
	main_menu.resume_requested.connect(_resume_from_main_menu)
	main_menu.set_active_session(false)
	main_menu.graphics_quality_requested.connect(_on_graphics_quality_requested)
	main_menu.quit_requested.connect(func(): get_tree().quit())

func _on_start_game_requested() -> void:
	if _has_active_session:
		_clear_session_world()
	is_main_menu_open = false
	is_paused = false
	main_menu.visible = false
	hud.visible = true
	hud.set_pause_visible(false)
	get_tree().paused = false
	_start_new_game()

func _resume_from_main_menu() -> void:
	if not _has_active_session or is_game_over:
		return
	is_main_menu_open = false
	is_paused = false
	main_menu.visible = false
	hud.visible = true
	get_tree().paused = false
	player.controls_enabled = true
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _show_main_menu_from_pause() -> void:
	if not _has_active_session or is_game_over:
		return
	is_main_menu_open = true
	is_paused = false
	get_tree().paused = true
	player.controls_enabled = false
	hud.set_pause_visible(false)
	hud.visible = false
	main_menu.set_active_session(true)
	main_menu.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _start_new_game() -> void:
	cleanup_session()
	VFX.prepare_impact_pool(world_node)
	_has_active_session = true
	max_bunker_hp = 100.0 + float(UpgradeManager.get_level(upgrades, "bunker_armor")) * 15.0
	bunker_hp = max_bunker_hp
	coins = int(save_data.get("coins", 350))
	score = 0
	total_kills = 0
	combo_count = 0
	combo_timer = 0.0
	airdrop_timer = 26.0
	active_boss = null
	elapsed_time = 0.0
	_hud_refresh_timer = 0.0
	_last_timer_second = -1
	_auto_repair_cooldown = 0.0
	_auto_repair_warning_timer = 0.0
	current_wave = 0
	is_game_over = false
	is_paused = false
	player.controls_enabled = true
	_on_player_station_changed(player.call("is_dual_station_active") == true, false)
	is_weapon_menu_open = false
	get_tree().paused = false

	hud.game_over_panel.visible = false
	hud.crosshair_root.visible = true
	if player.current_index != 0:
		player.select_weapon(0)
	hud.update_hp(bunker_hp, max_bunker_hp)
	hud.update_coins(coins)
	hud.update_weapon(player.get_current_weapon())
	hud.refresh_weapon_grid(player.weapons, player.current_index)
	hud.update_boss_bar(false)
	player.damage_multiplier = UpgradeManager.get_weapon_multiplier(upgrades)
	player.mouse_sensitivity = float(save_data.get("mouse_sensitivity", 0.0024))
	player.load_ammo_save_data(save_data.get("weapon_ammo", {}))
	hud.refresh_upgrade_buttons(upgrades, _get_upgrade_costs())
	hud.update_phase(DayNightScript.PHASE_NAMES[day_night.current_phase])
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_start_next_wave()

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F11:
		if DisplayServer.get_name() != "headless":
			var current_mode := DisplayServer.window_get_mode()
			var target_mode := DisplayServer.WINDOW_MODE_WINDOWED if current_mode == DisplayServer.WINDOW_MODE_FULLSCREEN else DisplayServer.WINDOW_MODE_FULLSCREEN
			DisplayServer.window_set_mode(target_mode)
		return
	if is_main_menu_open or is_game_over:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE:
			if is_weapon_menu_open:
				_toggle_weapon_menu()
			else:
				_toggle_pause()
		elif event.keycode == KEY_TAB or event.keycode == KEY_Q:
			if not is_paused:
				_toggle_weapon_menu()

	if event is InputEventMouseButton and event.pressed:
		if (
			event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]
			and not is_paused
			and not is_weapon_menu_open
			and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED
		):
			# Re-capture the cursor on either gameplay click so RMB scope/CLU
			# can still receive mouse motion and a second RMB can close it.
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _process(delta: float) -> void:
	_auto_repair_cooldown = maxf(0.0, _auto_repair_cooldown - delta)
	_auto_repair_warning_timer = maxf(0.0, _auto_repair_warning_timer - delta)
	if is_main_menu_open or is_game_over or is_paused or is_weapon_menu_open:
		return

	_update_engagement_director(delta)
	_reconcile_wave_tickets(delta)
	elapsed_time += delta
	var elapsed_second := int(elapsed_time)
	if elapsed_second != _last_timer_second:
		_last_timer_second = elapsed_second
		hud.update_timer(elapsed_time)

	# Decay combo timer
	if combo_timer > 0.0:
		combo_timer -= delta
		if combo_timer <= 0.0:
			combo_count = 0

	# Friendly Supply Airdrop timer
	airdrop_timer -= delta
	if airdrop_timer <= 0.0:
		airdrop_timer = randf_range(30.0, 42.0)
		_spawn_supply_airdrop()

	# Refresh HUD dinamis 20 FPS
	_hud_refresh_timer -= delta
	if _hud_refresh_timer <= 0.0:
		_hud_refresh_timer = 0.05
		hud.radar.player_yaw = player.yaw_rad
		hud.update_damage_indicator_yaw(player.yaw_rad)
		hud.update_compass(player.yaw_rad)
		hud.update_crosshair(player.get_crosshair_spread(), player.is_zoomed)
		# Keep ordinary weapon scope visuals synchronized with the player's actual aim state.
		hud.set_zoomed(player.is_zoomed)
		hud.update_scope_range(player.get_aim_distance())
		hud.set_missile_clu_active(player.is_missile_clu_active())
		hud.update_missile_lock(player.get_lock_info())
		hud.update_minigun_heat(player.get_minigun_heat())
		if is_instance_valid(active_boss) and active_boss.get("hp") > 0.0:
			hud.update_boss_bar(true, active_boss.get_display_name(), float(active_boss.get("hp")), float(active_boss.get("max_hp")))
		else:
			active_boss = null
			hud.update_boss_bar(false)

	# Beachhead amphibious manifests launch only while the active combat loop is running.
	if _is_beachhead_map() and not beachhead_boat_manifests.is_empty():
		if active_enemies >= MAX_ACTIVE_ENEMIES:
			_beachhead_launch_timer = 0.5
		else:
			_beachhead_launch_timer -= delta
			if _beachhead_launch_timer <= 0.0:
				var next_manifest: Dictionary = beachhead_boat_manifests.pop_front()
				var launch_succeeded := _launch_beachhead_lcvp_manifest(next_manifest)
				if launch_succeeded:
					_beachhead_launch_timer = randf_range(7.0, 10.0) if not beachhead_boat_manifests.is_empty() else 0.0
				else:
					# Never discard a troop manifest: keep the wave pending and retry visibly.
					beachhead_boat_manifests.push_front(next_manifest)
					_beachhead_launch_timer = 2.0
				hud.update_wave(current_wave, _get_wave_remaining_count())

	# Dedicated LCM-3 schedule: exactly one Sherman carrier ticket per Beachhead wave.
	if _is_beachhead_map() and not beachhead_lcm_manifests.is_empty():
		if active_enemies >= MAX_ACTIVE_ENEMIES:
			_beachhead_lcm_launch_timer = 0.5
		else:
			_beachhead_lcm_launch_timer -= delta
			if _beachhead_lcm_launch_timer <= 0.0:
				var lcm_manifest: Dictionary = beachhead_lcm_manifests.pop_front()
				if _launch_beachhead_lcm_manifest(lcm_manifest):
					_beachhead_lcm_launch_timer = randf_range(7.0, 10.0) if not beachhead_lcm_manifests.is_empty() else 0.0
				else:
					beachhead_lcm_manifests.push_front(lcm_manifest)
					_beachhead_lcm_launch_timer = 2.0
				hud.update_wave(current_wave, _get_wave_remaining_count())

	# Spawner gelombang musuh
	if not enemies_to_spawn.is_empty():
		if active_enemies >= MAX_ACTIVE_ENEMIES:
			spawn_timer = 0.25
		else:
			spawn_timer -= delta
			if spawn_timer <= 0.0:
				var next_type: int = enemies_to_spawn.pop_front()
				_spawn_enemy(next_type)
				spawn_timer = maxf(0.45, 1.85 - float(current_wave) * 0.1)
	elif beachhead_boat_manifests.is_empty() and beachhead_lcm_manifests.is_empty() and active_enemies <= 0:
		if next_wave_delay <= 0.0:
			next_wave_delay = 3.2
			var bonus := 150 + current_wave * 60
			coins += bonus
			hud.update_coins(coins)
			hud.show_banner("WAVE %d SELESAI! BONUS +%d KOIN" % [current_wave, bonus], 2.8)
			_save_progress()
		else:
			next_wave_delay -= delta
			if next_wave_delay <= 0.0:
				_start_next_wave()

func _start_next_wave() -> void:
	current_wave += 1
	_mark_wave_progress()
	enemies_to_spawn.clear()

	# Hanya jumlah musuh yang bertambah progresif tiap wave; damage musuh ke bunker tetap konstan (adil).
	var infantry_count := 6 + current_wave * 4
	var scout_count := maxi(0, (current_wave - 1) * 2)
	var sherman_count := maxi(0, int(current_wave / 2))
	var heli_count := mini(6, 2 + int(current_wave / 2))
	var beachhead_only := _is_beachhead_map()
	beachhead_boat_manifests.clear()
	beachhead_lcm_manifests.clear()
	_beachhead_launch_timer = 1.5
	_beachhead_lcm_launch_timer = 2.5
	_beachhead_lane_cursor = 0
	if beachhead_only:
		for i in range(sherman_count):
			beachhead_lcm_manifests.append({"vehicle": "M4_SHERMAN"})

	if beachhead_only:
		# Beachhead infantry must arrive by LCVP only. Keep every boat load between
		# 6 and 8 troops so no final craft arrives with an implausibly tiny squad.
		var troop_types: Array[int] = []
		var beachhead_infantry_count := maxi(infantry_count, 12)
		for i in range(beachhead_infantry_count):
			troop_types.append(EnemyScript.EnemyType.INFANTRY)
		for i in range(scout_count):
			troop_types.append(EnemyScript.EnemyType.SCOUT)
		troop_types.shuffle()
		var boat_count := maxi(1, ceili(float(troop_types.size()) / 8.0))
		while boat_count > 1 and int(troop_types.size() / boat_count) < 6:
			boat_count -= 1
		var base_load := int(troop_types.size() / boat_count)
		var extra_troops := troop_types.size() % boat_count
		var troop_cursor := 0
		for boat_index in range(boat_count):
			var load_size := base_load + (1 if boat_index < extra_troops else 0)
			var troop_manifest: Array[int] = []
			for troop_index in range(load_size):
				troop_manifest.append(troop_types[troop_cursor])
				troop_cursor += 1
			beachhead_boat_manifests.append({"troops": troop_manifest})
	else:
		for i in range(infantry_count):
			enemies_to_spawn.append(EnemyScript.EnemyType.INFANTRY)
		for i in range(scout_count):
			enemies_to_spawn.append(EnemyScript.EnemyType.SCOUT)

	if not beachhead_only:
		for i in range(sherman_count):
			enemies_to_spawn.append(EnemyScript.EnemyType.SHERMAN)
	for i in range(heli_count):
		enemies_to_spawn.append(EnemyScript.EnemyType.HELICOPTER)

	# Boss Attack Jet tetap muncul pada kelipatan Wave 10; Boss Tank dihapus.
	if current_wave % 10 == 0:
		enemies_to_spawn.append(EnemyScript.EnemyType.BOSS_JET)

	enemies_to_spawn.shuffle()
	spawn_timer = 0.55
	hud.update_wave(current_wave, _get_wave_remaining_count())
	hud.show_banner("WAVE %d DIMULAI! (%d MUSUH)" % [current_wave, _get_wave_remaining_count()], 2.4)
	sfx.play("wave", -5.0, 0.02)

func _is_beachhead_map() -> bool:
	return MapPresetsScript.normalize_id(str(env_builder.get("current_map_id"))) == "BEACHHEAD" if is_instance_valid(env_builder) else false

func _get_wave_remaining_count() -> int:
	var pending_troops := 0
	for manifest in beachhead_boat_manifests:
		var troops: Array = manifest.get("troops", [])
		pending_troops += troops.size()
	var pending_lcm := beachhead_lcm_manifests.size()
	return enemies_to_spawn.size() + pending_troops + pending_lcm + active_enemies


func _register_wave_ticket(node: Node3D, kind: String, source: String) -> void:
	if not is_instance_valid(node):
		return
	var ticket_id := node.get_instance_id()
	if active_wave_tickets.has(ticket_id):
		return
	active_wave_tickets[ticket_id] = {
		"kind": kind,
		"node_ref": weakref(node),
		"spawn_wave": current_wave,
		"source": source,
		"registered_at": elapsed_time
	}
	_sync_active_enemy_count()
	_mark_wave_progress()
	print("[WaveTicket][REGISTER] id=%d kind=%s wave=%d source=%s node=%s" % [
		ticket_id, kind, current_wave, source, node.name
	])


func _resolve_wave_ticket(node: Node3D, reason: String) -> void:
	if not is_instance_valid(node):
		return
	var ticket_id := node.get_instance_id()
	if not active_wave_tickets.has(ticket_id):
		return
	var metadata: Dictionary = active_wave_tickets[ticket_id]
	active_wave_tickets.erase(ticket_id)
	_sync_active_enemy_count()
	_mark_wave_progress()
	print("[WaveTicket][RESOLVE] id=%d kind=%s wave=%d reason=%s" % [
		ticket_id, str(metadata.get("kind", "unknown")),
		int(metadata.get("spawn_wave", current_wave)), reason
	])


func _sync_active_enemy_count() -> void:
	active_enemies = active_wave_tickets.size()


func _mark_wave_progress() -> void:
	_wave_watchdog_timer = 0.0
	_wave_watchdog_reported = false


func _reconcile_wave_tickets(delta: float) -> void:
	_wave_watchdog_timer += delta
	var stale_ids: Array[int] = []
	for ticket_id_variant in active_wave_tickets.keys():
		var ticket_id := int(ticket_id_variant)
		var metadata: Dictionary = active_wave_tickets[ticket_id]
		var node_ref: WeakRef = metadata.get("node_ref") as WeakRef
		var node_obj: Object = node_ref.get_ref() if is_instance_valid(node_ref) else null
		if not is_instance_valid(node_obj):
			push_warning("[WaveTicket][STALE] id=%d kind=%s wave=%d source=%s registered_at=%.2f node_ref=freed_or_invalid; removing stale ticket." % [
				ticket_id, str(metadata.get("kind", "unknown")),
				int(metadata.get("spawn_wave", -1)), str(metadata.get("source", "unknown")),
				float(metadata.get("registered_at", 0.0))
			])
			stale_ids.append(ticket_id)
	for stale_id in stale_ids:
		active_wave_tickets.erase(stale_id)
	if not stale_ids.is_empty():
		_sync_active_enemy_count()
		_mark_wave_progress()
		return

	if _wave_watchdog_reported or _wave_watchdog_timer < 12.0:
		return
	var has_pending_manifests := not beachhead_boat_manifests.is_empty() or not beachhead_lcm_manifests.is_empty()
	var has_pending_work := not enemies_to_spawn.is_empty() or has_pending_manifests or not active_wave_tickets.is_empty()
	if not has_pending_work:
		return
	_wave_watchdog_reported = true
	var ticket_details: Array[String] = []
	for ticket_id_variant in active_wave_tickets.keys():
		var ticket_id := int(ticket_id_variant)
		var metadata: Dictionary = active_wave_tickets[ticket_id]
		var node_ref: WeakRef = metadata.get("node_ref") as WeakRef
		var node_obj: Object = node_ref.get_ref() if is_instance_valid(node_ref) else null
		var validity := "freed"
		var position_text := "n/a"
		var state_text := "n/a"
		if is_instance_valid(node_obj) and node_obj is Node3D:
			var ticket_node := node_obj as Node3D
			validity = "valid"
			position_text = str(ticket_node.global_position)
			state_text = _get_wave_ticket_state(ticket_node, str(metadata.get("kind", "unknown")))
		ticket_details.append("id=%d kind=%s %s pos=%s state=%s source=%s" % [
			ticket_id, str(metadata.get("kind", "unknown")), validity,
			position_text, state_text, str(metadata.get("source", "unknown"))
		])
	print("[WaveWatchdog] wave=%d enemies_to_spawn=%d lcvp_manifests=%d lcm_manifests=%d active_tickets=%d tickets=[%s]" % [
		current_wave, enemies_to_spawn.size(), beachhead_boat_manifests.size(),
		beachhead_lcm_manifests.size(), active_wave_tickets.size(),
		"; ".join(ticket_details)
	])


func _get_wave_ticket_state(node: Node3D, kind: String) -> String:
	if kind in ["lcvp_craft", "lcm3_carrier"]:
		match int(node.get("motion_state")):
			0: return "approaching"
			1: return "beaching"
			2: return "ramp_opening"
			3: return "disembarking"
			4: return "retreating"
			5: return "destroyed"
	if kind in ["lcvp_passenger", "lcm3_passenger"]:
		match int(node.get("carrier_state")):
			1: return "embarked"
			2: return "disembarking"
		return "ground_combat"
	if kind == "helicopter":
		match int(node.get("state")):
			7: return "crashing"
			8: return "destroyed"
			_: return "flying"
	if kind == "boss_jet":
		return "flying_or_attacking"
	return "active"

func _launch_beachhead_lcm_manifest(_manifest: Dictionary) -> bool:
	var lane_x: float = _get_next_beachhead_lane_x()
	_beachhead_lane_cursor += 1
	var terrain_ref := env_builder.get("terrain") as Node3D
	var map_preset: Dictionary = env_builder.get("current_map_preset")
	var water_y := float(map_preset.get("water_height", 0.0))
	var craft := LCM3CarrierScript.new() as Node3D
	if not is_instance_valid(craft):
		return false
	craft.name = "LCM3_Wave%d_Sherman" % current_wave
	world_node.add_child(craft)
	if not craft.has_signal("passenger_spawned") or not craft.has_signal("died") or not craft.has_signal("retreated") or not craft.has_method("launch"):
		craft.queue_free()
		push_error("[Beachhead][LCM3] Controller is missing required signals or launch().")
		return false
	craft.connect("passenger_spawned", Callable(self, "_on_lcm3_passenger_spawned"))
	craft.connect("died", Callable(self, "_on_enemy_died"))
	craft.connect("retreated", Callable(self, "_on_lcm3_retreated"))
	var setup_ok: bool = craft.call("launch", terrain_ref, water_y, current_wave, lane_x, get_bunker_position(), sfx) == true
	if not setup_ok:
		craft.queue_free()
		push_error("[Beachhead][LCM3] Launch failed; manifest will be retried.")
		return false
	_register_director_enemy(craft)
	_register_wave_ticket(craft, "lcm3_carrier", "beachhead_lcm_manifest")
	hud.update_wave(current_wave, _get_wave_remaining_count())
	print("[Beachhead][LCM3] Launched one Sherman carrier for wave %d at lane %.1f." % [current_wave, lane_x])
	return true


func _on_lcm3_passenger_spawned(enemy: Node3D) -> void:
	if not is_instance_valid(enemy):
		return
	enemy.connect("died", Callable(self, "_on_enemy_died"))
	enemy.connect("attacked_bunker", Callable(self, "_on_bunker_damaged"))
	_register_director_enemy(enemy)
	_register_wave_ticket(enemy, "lcm3_passenger", "lcm3_passenger_spawned")
	hud.update_wave(current_wave, _get_wave_remaining_count())


func _on_lcm3_retreated(craft: Node3D) -> void:
	_unregister_director_enemy(craft)
	_resolve_wave_ticket(craft, "retreated")
	hud.update_wave(current_wave, _get_wave_remaining_count())


func _launch_beachhead_lcvp_manifest(manifest: Dictionary) -> bool:
	var troops: Array = manifest.get("troops", [])
	var lane_x: float = _get_next_beachhead_lane_x()
	_beachhead_lane_cursor += 1
	var launch_manifest := manifest.duplicate(true)
	launch_manifest["lane_x"] = lane_x
	var terrain_ref := env_builder.get("terrain") as Node3D
	var map_preset: Dictionary = env_builder.get("current_map_preset")
	var water_y := float(map_preset.get("water_height", 0.0))
	var craft_script := load("res://scripts/vehicles/landing_craft.gd") as Script
	if craft_script == null:
		push_error("[Beachhead][LCVP] Cannot load res://scripts/vehicles/landing_craft.gd; troop manifest will be retried.")
		return false
	if not craft_script.can_instantiate():
		push_error("[Beachhead][LCVP] landing_craft.gd cannot instantiate; troop manifest will be retried.")
		return false

	var craft_object: Object = craft_script.new()
	if not is_instance_valid(craft_object) or not (craft_object is Node3D):
		push_error("[Beachhead][LCVP] Script.new() did not return a valid Node3D; troop manifest will be retried.")
		return false
	var craft := craft_object as Node3D
	craft.name = "LCVP24_Wave%d_Lane%d" % [current_wave, _beachhead_lane_cursor]
	world_node.add_child(craft)
	if not craft.is_inside_tree():
		push_error("[Beachhead][LCVP] Craft failed to enter the scene tree; troop manifest will be retried.")
		craft.queue_free()
		return false
	if not (craft.has_signal("passenger_spawned") and craft.has_signal("died") and craft.has_signal("retreated") and craft.has_method("launch_manifest")):
		push_error("[Beachhead][LCVP] Craft is missing required signals or launch_manifest(); troop manifest will be retried.")
		craft.queue_free()
		return false

	craft.connect("passenger_spawned", Callable(self, "_on_lcvp_passenger_spawned"))
	craft.connect("died", Callable(self, "_on_enemy_died"))
	craft.connect("retreated", Callable(self, "_on_lcvp_retreated"))
	var setup_ok: bool = craft.call("launch_manifest", launch_manifest, terrain_ref, water_y, current_wave, get_bunker_position(), sfx) == true
	var craft_z := craft.global_position.z
	print("[Beachhead][LCVP_DIAG] setup_ok=%s inside_tree=%s sync_to_physics=%s position=%s global_z=%.2f troop_count=%d" % [
		str(setup_ok), str(craft.is_inside_tree()), str(craft.get("sync_to_physics")),
		str(craft.position), craft_z, troops.size()
	])
	if setup_ok and craft.is_inside_tree() and craft_z >= 140.0:
		_register_wave_ticket(craft, "lcvp_craft", "beachhead_boat_manifest")
		hud.update_wave(current_wave, _get_wave_remaining_count())
		print("[Beachhead][LCVP] Launched lane_x=%.1f pos=%s shore_z=%.1f stop_z=%.1f troops=%d" % [
			lane_x, str(craft.global_position),
			float(craft.get("_shore_z")), float(craft.get("_stop_z")), troops.size()
		])
		return true

	if not setup_ok:
		push_error("[Beachhead][LCVP] launch_manifest() failed for lane_x=%.1f with %d troops; manifest will be retried. Check preceding [Stage1_LCVP_DIAG] output." % [lane_x, troops.size()])
	else:
		push_error("[Beachhead][LCVP] Post-setup validation failed: inside_tree=%s global_z=%.2f (expected >= 140); manifest will be retried." % [str(craft.is_inside_tree()), craft_z])
		# launch_manifest emitted passenger_spawned before this final guard. Roll
		# those ticket counts back if the craft failed its post-setup validation.
		var failed_passengers: Array = craft.get("_passengers")
		for passenger_variant in failed_passengers:
			var passenger := passenger_variant as Node3D
			if is_instance_valid(passenger):
				_unregister_director_enemy(passenger)
				_resolve_wave_ticket(passenger, "lcvp_launch_validation_failed")
		craft.queue_free()
		hud.update_wave(current_wave, _get_wave_remaining_count())
		return false
	craft.queue_free()
	return false

func _on_lcvp_passenger_spawned(enemy: Node3D) -> void:
	if not is_instance_valid(enemy):
		return
	enemy.connect("died", Callable(self, "_on_enemy_died"))
	enemy.connect("attacked_bunker", Callable(self, "_on_bunker_damaged"))
	_register_director_enemy(enemy)
	_register_wave_ticket(enemy, "lcvp_passenger", "lcvp_passenger_spawned")
	hud.update_wave(current_wave, _get_wave_remaining_count())

func _on_lcvp_retreated(craft: Node3D) -> void:
	_unregister_director_enemy(craft)
	_resolve_wave_ticket(craft, "retreated")
	hud.update_wave(current_wave, _get_wave_remaining_count())

func _spawn_enemy(e_type: int) -> void:
	var recommendation := TacticalData.get_recommendation(e_type)
	hud.update_tactical_hint("ANCAMAN TERDETEKSI | REKOMENDASI: %s" % recommendation)
	if e_type == EnemyScript.EnemyType.BOSS_JET:
		hud.show_banner("WARNING: STRIKE JET OVERLORD INBOUND!", 3.6)
		sfx.play("jet_flyby", -4.0, 0.05)

	var pos := _get_enemy_spawn_position(e_type)
	_spawn_enemy_at(e_type, pos)

func _get_enemy_spawn_position(e_type: int) -> Vector3:
	if e_type == EnemyScript.EnemyType.HELICOPTER:
		var heli_terrain := env_builder.get("terrain") as Node3D
		var bunker_world := get_bunker_position()
		var heli_forward := Vector3(-sin(bunker_initial_yaw), 0.0, -cos(bunker_initial_yaw)).normalized()
		return HelicopterFlightLanes.generate_spawn(bunker_world, heli_terrain, heli_forward)
	if str(env_builder.get("current_map_id")) == "BEACHHEAD":
		var beachhead_spawn: Vector3 = env_builder.call("get_beachhead_enemy_spawn_position", e_type)
		return beachhead_spawn
	var angle := randf_range(0.0, TAU)
	var distance := randf_range(76.0, 102.0)
	return Vector3(cos(angle) * distance, 0.0, sin(angle) * distance)

func _spawn_enemy_at(e_type: int, spawn_pos: Vector3) -> void:
	var enemy: Node3D
	if e_type == EnemyScript.EnemyType.HELICOPTER:
		enemy = HelicopterControllerScript.new()
	else:
		enemy = EnemyScript.new()
	world_node.add_child(enemy)
	enemy.set("sfx", sfx)
	if enemy.has_method("set_terrain"):
		enemy.call("set_terrain", env_builder.get("terrain") as Node3D)
	if enemy.has_method("set_bunker_position"):
		enemy.call("set_bunker_position", get_bunker_position())
	if e_type == EnemyScript.EnemyType.HELICOPTER:
		enemy.call("setup", spawn_pos)
	else:
		enemy.call("setup", e_type, spawn_pos)
	_register_director_enemy(enemy)
	var ticket_kind := "helicopter" if e_type == EnemyScript.EnemyType.HELICOPTER else ("boss_jet" if e_type == EnemyScript.EnemyType.BOSS_JET else "enemy")
	_register_wave_ticket(enemy, ticket_kind, "wave_spawn")
	enemy.connect("died", Callable(self, "_on_enemy_died"))
	enemy.connect("attacked_bunker", Callable(self, "_on_bunker_damaged"))

	if enemy.has_method("is_boss") and enemy.call("is_boss") == true:
		active_boss = enemy
		hud.update_boss_bar(true, str(enemy.call("get_display_name")), float(enemy.get("hp")), float(enemy.get("max_hp")))

	hud.update_wave(current_wave, _get_wave_remaining_count())

func _register_director_enemy(enemy: Node3D) -> void:
	if not is_instance_valid(enemy):
		return
	_director_enemy_refs.append(weakref(enemy))
	if enemy.has_method("set_attack_token"):
		enemy.call("set_attack_token", false)


func _unregister_director_enemy(enemy: Node3D) -> void:
	if not is_instance_valid(enemy):
		return
	if enemy.has_method("set_attack_token"):
		enemy.call("set_attack_token", false)
	for i in range(_director_enemy_refs.size() - 1, -1, -1):
		var enemy_ref: WeakRef = _director_enemy_refs[i]
		var target: Object = enemy_ref.get_ref()
		if target == null or target == enemy:
			_director_enemy_refs.remove_at(i)
	_director_rotation_timer = 0.0


func _update_engagement_director(delta: float) -> void:
	# Poll the weak-reference director at 0.30 s; token rotations remain deliberately slower.
	_director_poll_timer -= delta
	if _director_poll_timer > 0.0:
		return
	_director_poll_timer = 0.30
	_director_rotation_timer -= 0.30
	if _director_rotation_timer > 0.0:
		return
	_director_rotation_timer = randf_range(1.6, 2.8)

	var groups: Dictionary = {
		"infantry": [],
		"ground": [],
		"air": [],
		"boat": []
	}
	for i in range(_director_enemy_refs.size() - 1, -1, -1):
		var enemy_ref: WeakRef = _director_enemy_refs[i]
		var enemy_obj: Object = enemy_ref.get_ref()
		if not is_instance_valid(enemy_obj) or not (enemy_obj is Node3D):
			_director_enemy_refs.remove_at(i)
			continue
		var enemy := enemy_obj as Node3D
		if enemy.get("_is_dead") == true:
			continue
		var enemy_type_value: Variant = enemy.get("enemy_type")
		var category := "infantry"
		match int(enemy_type_value):
			EnemyScript.EnemyType.SHERMAN:
				category = "ground"
			EnemyScript.EnemyType.HELICOPTER, EnemyScript.EnemyType.BOSS_JET:
				category = "air"
			EnemyScript.EnemyType.LANDING_CRAFT:
				category = "boat"
			_:
				category = "infantry"
		var category_group: Array = groups[category]
		category_group.append(enemy)
		groups[category] = category_group

	var quotas: Dictionary = {"infantry": 5, "ground": 2, "air": 2, "boat": 1}
	for category_name in ["infantry", "ground", "air", "boat"]:
		var category_enemies: Array = groups[category_name]
		var group_size := category_enemies.size()
		if group_size == 0:
			continue
		var cursor := posmod(int(_director_cursors.get(category_name, 0)), group_size)
		var allowed_count: int = mini(int(quotas[category_name]), group_size)
		if category_name == "air":
			# Active helicopter salvos retain their reserved token until attack_salvo_finished.
			var reserved: Dictionary = {}
			var reserved_count := 0
			for candidate_value in category_enemies:
				var candidate := candidate_value as Node3D
				if candidate.has_method("is_in_attack_state") and candidate.call("is_in_attack_state") == true:
					reserved[candidate.get_instance_id()] = true
					reserved_count += 1
					candidate.call("set_attack_token", true)
			var free_slots := maxi(0, allowed_count - reserved_count)
			for offset in range(group_size):
				var enemy := category_enemies[(cursor + offset) % group_size] as Node3D
				if reserved.has(enemy.get_instance_id()):
					continue
				var eligible: bool = not enemy.has_method("can_receive_attack_token") or enemy.call("can_receive_attack_token") == true
				var allowed := free_slots > 0 and eligible
				if enemy.has_method("set_attack_token"):
					enemy.call("set_attack_token", allowed)
				if allowed:
					free_slots -= 1
		else:
			for offset in range(group_size):
				var enemy := category_enemies[(cursor + offset) % group_size] as Node3D
				var allowed := offset < allowed_count
				if enemy.has_method("set_attack_token"):
					enemy.call("set_attack_token", allowed)
		_director_cursors[category_name] = (cursor + allowed_count) % group_size


func _spawn_supply_airdrop() -> void:
	var ang := randf_range(0.0, TAU)
	var dist := randf_range(26.0, 56.0)
	var bunker_world := get_bunker_position()
	var spawn_pos := Vector3(bunker_world.x + cos(ang) * dist, 42.0, bunker_world.z + sin(ang) * dist)
	var drop := SupplyAirdropScript.new()
	world_node.add_child(drop)
	drop.setup(spawn_pos, env_builder.get("terrain") as Node3D)
	drop.claimed.connect(_on_airdrop_claimed)
	hud.push_killfeed("SUPPLY AIRDROP TERDETEKSI (CEK RADAR HIJAU!)", Color(0.38, 1.0, 0.55))
	sfx.play("airdrop", -9.0, 0.04)

func _on_airdrop_claimed(reward_type: String, amount: int, label_text: String) -> void:
	sfx.play("airdrop", -3.0, 0.04)
	match reward_type:
		"coins":
			coins += amount
			hud.update_coins(coins)
		"repair":
			bunker_hp = minf(max_bunker_hp, bunker_hp + float(amount))
			hud.update_hp(bunker_hp, max_bunker_hp)
		"ammo":
			# Isi amunisi senjata berat (Minigun, Cannon, Missile, Mortar)
			for idx in [1, 2, 3, 4]:
				if idx < player.weapons.size():
					var pack := int(player.weapons[idx].get("ammo_pack", 6))
					player.add_ammo(idx, maxi(2, pack / 2))
			hud.refresh_weapon_grid(player.weapons, player.current_index)
	hud.show_banner(label_text, 2.4)
	hud.push_killfeed(label_text, Color(0.45, 1.0, 0.58))


func _on_enemy_died(enemy: Node3D, reward_coins: int, score_val: int) -> void:
	_unregister_director_enemy(enemy)
	_resolve_wave_ticket(enemy, "died")
	total_kills += 1

	# Combo multiplier (kill beruntun dalam 4.2 detik -> x2..x5 + bonus koin!)
	combo_count = mini(5, combo_count + 1)
	combo_timer = 4.2
	var combo_bonus_mult := 1.0 + float(maxi(0, combo_count - 1)) * 0.15
	var final_coins := int(round(float(reward_coins) * combo_bonus_mult))
	var final_score := int(round(float(score_val) * combo_bonus_mult))
	coins += final_coins
	score += final_score

	if combo_count >= 2:
		hud.show_combo(combo_count)
		if combo_count == 3 or combo_count == 5:
			sfx.play("combo", -9.0, 0.05)

	var enemy_name: String = enemy.get_display_name() if enemy.has_method("get_display_name") else "HOSTILE"
	var feed_col := Color(1.0, 0.82, 0.28) if (enemy.has_method("is_boss") and enemy.is_boss()) else Color(0.88, 0.98, 0.86)
	hud.push_killfeed("+%d KOIN  %s DESTROYED" % [final_coins, enemy_name], feed_col)

	if enemy == active_boss:
		active_boss = null
		hud.update_boss_bar(false)
		hud.show_banner("%s HANCUR! +%d KOIN" % [enemy_name, final_coins], 3.0)

	hud.update_coins(coins)
	hud.update_wave(current_wave, _get_wave_remaining_count())

func _on_bunker_damaged(dmg: float, source_pos: Vector3 = Vector3.ZERO) -> void:
	if is_game_over:
		return
	var reduced_damage := dmg / UpgradeManager.get_bunker_multiplier(upgrades)
	bunker_hp = maxf(0.0, bunker_hp - reduced_damage)
	hud.update_hp(bunker_hp, max_bunker_hp)
	hud.flash_damage()
	if source_pos.length_squared() > 0.1:
		hud.show_directional_damage(source_pos)
	sfx.play("bunker_hit", -8.0, 0.12)
	if bunker_hp <= 0.0:
		_trigger_game_over()
	else:
		_try_auto_repair_bunker()

func _try_auto_repair_bunker() -> void:
	if bunker_hp <= 0.0 or bunker_hp / maxf(max_bunker_hp, 1.0) > 0.30 or _auto_repair_cooldown > 0.0:
		return
	if coins >= REPAIR_COST:
		coins -= REPAIR_COST
		bunker_hp = max_bunker_hp
		_auto_repair_cooldown = 1.0
		hud.update_coins(coins)
		hud.update_hp(bunker_hp, max_bunker_hp)
		hud.show_banner("AUTO-REPAIR BUNKER (+100%% HP | -%d KOIN)" % REPAIR_COST, 2.4)
		sfx.play("wave", -6.0, 0.05)
		_save_progress()
	else:
		if _auto_repair_warning_timer <= 0.0:
			_auto_repair_warning_timer = 4.0
			hud.show_banner("AUTO-REPAIR GAGAL: BUTUH %d KOIN" % REPAIR_COST, 2.2)

func _trigger_game_over() -> void:
	is_game_over = true
	_has_active_session = false
	cleanup_session()
	get_tree().paused = true
	player.controls_enabled = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_save_progress()
	hud.show_game_over(current_wave, total_kills, score, int(save_data.get("high_score", score)), int(save_data.get("total_kills", total_kills)))

func _on_airstrike_requested(center_pos: Vector3, weapon: Dictionary) -> void:
	hud.show_banner("SERANGAN UDARA MENUJU TARGET!", 2.0)
	var fwd := Vector3(-player.camera.global_transform.basis.z.x, 0.0, -player.camera.global_transform.basis.z.z).normalized()
	var right := Vector3(-fwd.z, 0.0, fwd.x)

	for i in range(5):
		var offset_side := (float(i) - 2.0) * 8.5
		var bomb_pos := center_pos + right * offset_side + fwd * randf_range(-4.0, 4.0)
		var ground_y := 0.2
		var terrain_ref := env_builder.get("terrain") as Node3D
		if is_instance_valid(terrain_ref) and terrain_ref.has_method("get_terrain_height"):
			ground_y = float(terrain_ref.call("get_terrain_height", bomb_pos.x, bomb_pos.z)) + 0.2
		bomb_pos.y = ground_y
		var delay := 0.45 + float(i) * 0.22
		var strike_tween := create_tween()
		strike_tween.tween_interval(delay)
		strike_tween.tween_callback(func() -> void:
			if is_instance_valid(world_node) and _has_active_session and not is_game_over:
				VFX.spawn_explosion(world_node, bomb_pos, weapon["splash_radius"])
				sfx.play("explosion", -2.0, 0.15)
				player.apply_splash_damage(bomb_pos, weapon["splash_radius"], (weapon["damage"] * player.damage_multiplier) / 5.0, weapon["armor_pen"], false, null, false, false, str(weapon.get("id", "pda")))
		)

func _on_weapon_changed(w: Dictionary, idx: int) -> void:
	hud.update_weapon(w)
	hud.refresh_weapon_grid(player.weapons, idx)

func _on_ammo_changed(w: Dictionary) -> void:
	hud.update_weapon(w)
	if is_weapon_menu_open:
		hud.refresh_weapon_grid(player.weapons, player.current_index)

func _toggle_weapon_menu() -> void:
	is_weapon_menu_open = not is_weapon_menu_open
	get_tree().paused = is_weapon_menu_open
	player.controls_enabled = not is_weapon_menu_open
	hud.set_weapon_menu_visible(is_weapon_menu_open)
	if is_weapon_menu_open:
		hud.refresh_weapon_grid(player.weapons, player.current_index)
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	else:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _toggle_pause() -> void:
	if is_main_menu_open or is_game_over:
		return
	is_paused = not is_paused
	get_tree().paused = is_paused
	player.controls_enabled = not is_paused
	hud.set_pause_visible(is_paused)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if is_paused else Input.MOUSE_MODE_CAPTURED

func _on_map_selected(map_id: String) -> void:
	save_data["selected_map"] = map_id
	SaveManager.save_data(save_data)
	_load_map_layout(map_id)
	var extra_pads: Array[Vector2] = []
	if has_dual_aa_bunker:
		extra_pads.append(dual_aa_origin_xz)
	env_builder.build_arena(map_id, bunker_origin_xz, extra_pads, flak88_origin_xz if has_flak88_bunker else Vector2(-99999.0, -99999.0))
	if has_flak88_bunker:
		var terrain_for_flak88 := env_builder.get("terrain") as Node3D
		var flak88_ground_y := flak88_anchor_y
		if auto_snap_bunker_to_terrain and is_instance_valid(terrain_for_flak88) and terrain_for_flak88.has_method("get_terrain_height"):
			flak88_ground_y = float(terrain_for_flak88.call("get_terrain_height", flak88_origin_xz.x, flak88_origin_xz.y))
		flak88_emplacement = env_builder.call("build_flak88_emplacement", Vector3(flak88_origin_xz.x, flak88_ground_y, flak88_origin_xz.y), flak88_initial_yaw) as Node3D
	_mount_layout_custom_props()
	if is_instance_valid(player):
		player.call("set_bunker_anchor", bunker_origin_xz, bunker_initial_yaw, bunker_anchor_y, auto_snap_bunker_to_terrain)
		player.sync_ground_height()
		_configure_dual_bunker_system()
		if is_instance_valid(flak88_emplacement):
			var flak88_operator := flak88_emplacement.get_node_or_null("Flak88OperatorStand") as Marker3D
			if is_instance_valid(flak88_operator):
				player.call("configure_flak88_station", flak88_operator.global_position + Vector3(0.0, 1.85, 0.0), flak88_operator.global_rotation.y, true)
			var flak88_station := Flak88StationScript.new() as Node3D
			flak88_station.name = "Flak88StationController"
			flak88_station.call("configure", player, world_node, sfx)
			flak88_emplacement.add_child(flak88_station)
		if (has_dual_aa_bunker and player.current_index == 6) or player.current_index == 8:
			player.select_weapon(0)
		_on_player_station_changed(false, false)
		hud.radar.set("bunker_position", player.call("get_bunker_position"))
	GraphicsSettings.apply(str(save_data.get("graphics_quality", "MEDIUM")), env_builder)
	day_night.setup(env_builder, str(save_data.get("selected_time", "DAY")))

func _on_time_selected(phase_name: String) -> void:
	var normalized := DayNightScript.normalize_phase_name(phase_name)
	save_data["selected_time"] = normalized
	SaveManager.save_data(save_data)
	day_night.set_phase_by_name(normalized, false)
	if is_instance_valid(hud):
		hud.update_phase(normalized)

func _on_graphics_quality_requested(level: String) -> void:
	var applied := GraphicsSettings.apply(level, env_builder)
	save_data["graphics_quality"] = applied
	SaveManager.save_data(save_data)
	hud.show_banner("KUALITAS GRAFIS: %s" % applied, 1.8)

func _on_menu_weapon_selected(index: int) -> void:
	player.select_weapon(index)
	_toggle_weapon_menu()

func _on_buy_ammo(target_idx: int) -> void:
	var idx: int = player.current_index if target_idx < 0 else target_idx
	var w: Dictionary = player.weapons[idx]
	if w["cost_ammo"] <= 0:
		hud.show_banner("AMUNISI LMG SUDAH TAK TERBATAS!", 1.8)
		return
	if coins < w["cost_ammo"]:
		hud.show_banner("KOIN TIDAK CUKUP! BUTUH %d KOIN" % w["cost_ammo"], 1.8)
		return
	coins -= w["cost_ammo"]
	player.add_ammo(idx, w["ammo_pack"])
	hud.update_coins(coins)
	hud.refresh_weapon_grid(player.weapons, player.current_index)
	_save_progress()
	sfx.play("switch", -5.0, 0.05)

func _on_repair_bunker() -> void:
	var cost := REPAIR_COST
	if bunker_hp >= max_bunker_hp:
		hud.show_banner("HP BUNKER SUDAH PENUH!", 1.8)
		return
	if coins < cost:
		hud.show_banner("KOIN TIDAK CUKUP! BUTUH %d KOIN" % cost, 1.8)
		return
	coins -= cost
	bunker_hp = minf(max_bunker_hp, bunker_hp + 35.0)
	hud.update_coins(coins)
	hud.update_hp(bunker_hp, max_bunker_hp)
	_save_progress()
	sfx.play("wave", -6.0, 0.05)

func hud_phase_changed(phase_name: String) -> void:
	hud.update_phase(phase_name)
	hud.show_banner("PERUBAHAN KONDISI: %s" % phase_name, 2.0)

func _get_upgrade_costs() -> Dictionary:
	var result := {}
	for upgrade_id in ["bunker_armor", "weapon_damage"]:
		result[upgrade_id] = UpgradeManager.get_cost(upgrades, upgrade_id)
	return result

func _on_upgrade_requested(upgrade_id: String) -> void:
	var result: Dictionary = UpgradeManager.purchase(upgrades, upgrade_id, coins)
	if not result["success"]:
		if result["reason"] == "MAX":
			hud.show_banner("UPGRADE SUDAH LEVEL MAKSIMUM!", 1.8)
		else:
			hud.show_banner("KOIN TIDAK CUKUP UNTUK UPGRADE!", 1.8)
		return
	coins = int(result["coins"])
	if upgrade_id == "bunker_armor":
		max_bunker_hp += 15.0
		bunker_hp = minf(max_bunker_hp, bunker_hp + 15.0)
		hud.update_hp(bunker_hp, max_bunker_hp)
	elif upgrade_id == "weapon_damage":
		player.damage_multiplier = UpgradeManager.get_weapon_multiplier(upgrades)
	hud.update_coins(coins)
	hud.refresh_upgrade_buttons(upgrades, _get_upgrade_costs())
	hud.show_banner("%s BERHASIL DITINGKATKAN!" % upgrade_id.replace("_", " ").to_upper(), 2.0)
	_save_progress()

func _save_progress() -> void:
	var pending_save: Dictionary = save_data.duplicate(true)
	pending_save["coins"] = coins
	pending_save["high_score"] = maxi(int(save_data.get("high_score", 0)), score)
	pending_save["highest_wave"] = maxi(int(save_data.get("highest_wave", 0)), current_wave)
	pending_save["total_kills"] = int(save_data.get("total_kills", 0)) + (total_kills - saved_session_kills)
	pending_save["mouse_sensitivity"] = player.mouse_sensitivity if is_instance_valid(player) else 0.0024
	pending_save["upgrades"] = upgrades.duplicate(true)
	pending_save["weapon_ammo"] = player.get_ammo_save_data()
	if SaveManager.save_data(pending_save):
		save_data = pending_save
		saved_session_kills = total_kills


func _clear_session_world() -> void:
	cleanup_session()

func _show_main_menu_after_game_over() -> void:
	if not is_game_over:
		return
	_clear_session_world()
	is_game_over = false
	is_main_menu_open = true
	is_paused = false
	_has_active_session = false
	get_tree().paused = true
	player.controls_enabled = false
	hud.visible = false
	main_menu.set_active_session(false)
	main_menu.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func cleanup_session() -> void:
	# Called only at lifecycle boundaries, never from a per-frame callback.
	_set_ai_gunners_enabled(false)
	for group_name in ["enemies", "airdrops", "projectiles", "ai_gunner_audio", "stage1_test_landing"]:
		for node in get_tree().get_nodes_in_group(group_name):
			if is_instance_valid(node):
				if node.has_method("stop_audio"):
					node.call("stop_audio")
				node.queue_free()
	_director_enemy_refs.clear()
	_director_cursors.clear()
	_director_rotation_timer = 0.0
	_director_poll_timer = 0.0
	active_wave_tickets.clear()
	active_enemies = 0
	_wave_watchdog_timer = 0.0
	_wave_watchdog_reported = false
	enemies_to_spawn.clear()
	beachhead_boat_manifests.clear()
	beachhead_lcm_manifests.clear()
	_beachhead_launch_timer = 0.0
	_beachhead_lcm_launch_timer = 2.5
	_beachhead_lane_cursor = 0
	active_boss = null
	EnemyScript.clear_active_enemy_registry()
	ProjectileScript.clear_pool()
	if is_instance_valid(player) and player.has_method("clear_transient_weapon_effects"):
		player.call("clear_transient_weapon_effects")
	if is_instance_valid(shell_pool) and shell_pool.has_method("clear_all"):
		shell_pool.call("clear_all")
	VFX.clear_transient_effects(world_node)

func _restart_scene() -> void:
	_save_progress()
	cleanup_session()
	get_tree().set_meta("restart_gameplay", true)
	get_tree().paused = false
	get_tree().reload_current_scene()
