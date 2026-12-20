extends Node3D

# Pengendali utama game The Last Defender 3D:
# Wave, M4 Sherman ground armor, Boss Attack Jet (Wave 10/20/..), Friendly Supply Airdrop,
# Combo Multiplier, Killfeed, Directional Damage Indicator, Upgrade, & Multi-Map!

const EnvironmentBuilder = preload("res://scripts/environment_builder.gd")
const MapPresetsScript = preload("res://scripts/world/map_presets.gd")
const PlayerBunkerScript = preload("res://scripts/player_bunker.gd")
const EnemyScript = preload("res://scripts/enemy.gd")
const HelicopterControllerScript = preload("res://scripts/enemies/helicopter/heli_controller.gd")
const HelicopterFlightLanes = preload("res://scripts/enemies/helicopter/helicopter_flight_lanes.gd")
const SupplyAirdropScript = preload("res://scripts/combat/supply_airdrop.gd")
const HUDScript = preload("res://scripts/hud.gd")
const SFXScript = preload("res://scripts/sfx_generator.gd")
const VFX = preload("res://scripts/vfx.gd")
const SaveManager = preload("res://scripts/core/save_manager.gd")
const UpgradeManager = preload("res://scripts/core/upgrade_manager.gd")
const DayNightScript = preload("res://scripts/world/day_night_manager.gd")
const TacticalData = preload("res://scripts/core/tactical_data.gd")
const ShellPoolScript = preload("res://scripts/combat/shell_pool.gd")
const ProjectileScript = preload("res://scripts/projectile.gd")
const GraphicsSettings = preload("res://scripts/core/graphics_settings.gd")
const MainMenuScript = preload("res://scripts/hud/menus/main_menu.gd")
const Flak88StationScript = preload("res://scripts/flak88_station.gd")
const MapLayoutLoader = preload("res://scripts/core/map_layout_loader.gd")
const EngagementDirector = preload("res://scripts/core/engagement_director.gd")
const WaveRosterBuilder = preload("res://scripts/core/wave_roster_builder.gd")
const WaveTicketTracker = preload("res://scripts/core/wave_ticket_tracker.gd")
const ShopEconomy = preload("res://scripts/core/shop_economy.gd")
const BeachheadLauncher = preload("res://scripts/core/beachhead_launcher.gd")
const AIGunnerCoordinator = preload("res://scripts/core/ai_gunner_coordinator.gd")
const LeopardSessionBridge = preload("res://scripts/core/leopard_session_bridge.gd")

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
var has_flak88_bunker: bool = false
var flak88_origin_xz: Vector2 = Vector2.ZERO
var flak88_initial_yaw: float = 0.0
var flak88_anchor_y: float = 0.0
var flak88_emplacement: Node3D
var leopard_tank: Node3D = null
var is_driving_leopard: bool = false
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

var combo_count: int = 0
var combo_timer: float = 0.0
var airdrop_timer: float = 28.0
var active_boss: Node3D = null

var current_wave: int = 0
var enemies_to_spawn: Array[int] = []
var active_enemies: int = 0
var spawn_timer: float = 0.0
var next_wave_delay: float = 0.0

var is_main_menu_open: bool = true
var is_weapon_menu_open: bool = false
var is_paused: bool = false
var is_game_over: bool = false
var _has_active_session: bool = false
var _auto_repair_cooldown: float = 0.0
var _auto_repair_warning_timer: float = 0.0

var _wave_tickets: WaveTicketTracker = WaveTicketTracker.new()
var _engagement_director: EngagementDirector = EngagementDirector.new()
var _beachhead_launcher: BeachheadLauncher = BeachheadLauncher.new()
var _ai_gunners: AIGunnerCoordinator = AIGunnerCoordinator.new()
var _leopard_bridge: LeopardSessionBridge = LeopardSessionBridge.new()

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		_save_progress()

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	VFX.prewarm_helicopter_explosion()
	Flak88StationScript.prewarm_fx_resources()
	LeopardSessionBridge.prewarm()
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

	var selected_map_id: String = str(save_data.get("selected_map", "AIRFIELD"))
	env_builder = EnvironmentBuilder.new()
	world_node.add_child(env_builder)
	_build_arena_for_map(selected_map_id)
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
	_attach_flak88_station()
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

	hud.weapon_button_selected.connect(_on_menu_weapon_selected)
	hud.buy_ammo_requested.connect(_on_buy_ammo)
	hud.buy_flak88_ammo_requested.connect(_on_buy_flak88_ammo)
	hud.buy_flak88_ammo_batch_requested.connect(_on_buy_flak88_ammo_batch)
	if hud.has_signal("buy_leopard_ammo_requested"):
		hud.connect("buy_leopard_ammo_requested", Callable(self, "_on_buy_leopard_ammo"))
	if hud.has_signal("buy_leopard_ammo_batch_requested"):
		hud.connect("buy_leopard_ammo_batch_requested", Callable(self, "_on_buy_leopard_ammo_batch"))
	hud.repair_bunker_requested.connect(_on_repair_bunker)
	hud.ai_assist_toggle_requested.connect(_toggle_flakvierling_ai_assist)
	hud.upgrade_requested.connect(_on_upgrade_requested)
	hud.graphics_quality_requested.connect(_on_graphics_quality_requested)
	hud.restart_requested.connect(_restart_scene)
	hud.resume_requested.connect(_toggle_pause)
	hud.main_menu_requested.connect(_show_main_menu_from_pause)
	hud.quit_requested.connect(func(): get_tree().quit())
	hud.game_over_main_menu_requested.connect(_show_main_menu_after_game_over)
	_spawn_leopard_tank()

func _build_arena_for_map(map_id: String) -> void:
	_load_map_layout(map_id)
	var extra_pads: Array[Vector2] = []
	var extra_pad_anchor_y: Array[float] = []
	var extra_pad_yaw: Array[float] = []
	if has_dual_aa_bunker:
		extra_pads.append(dual_aa_origin_xz)
		extra_pad_anchor_y.append(dual_aa_anchor_y)
		extra_pad_yaw.append(dual_aa_initial_yaw)
	var layout_terrain: Node3D = null
	var normalized_map: String = MapPresetsScript.normalize_id(map_id)
	if normalized_map == "BEACHHEAD" and is_instance_valid(map_layout) and map_layout.has_method("get_terrain_instance"):
		layout_terrain = map_layout.call("get_terrain_instance") as Node3D
	env_builder.build_arena(
		map_id,
		bunker_origin_xz,
		extra_pads,
		flak88_origin_xz if has_flak88_bunker else Vector2(-99999.0, -99999.0),
		layout_terrain,
		bunker_anchor_y,
		auto_snap_bunker_to_terrain,
		extra_pad_anchor_y,
		extra_pad_yaw
	)
	if normalized_map == "BEACHHEAD" and is_instance_valid(map_layout):
		var built_terrain: Node3D = env_builder.get("terrain") as Node3D
		_beachhead_launcher.sync_lanes_from_layout(map_layout, built_terrain)
	if has_flak88_bunker and is_instance_valid(env_builder):
		var terrain_for_flak88: Node3D = env_builder.get("terrain") as Node3D
		var flak88_ground_y: float = flak88_anchor_y
		if auto_snap_bunker_to_terrain and is_instance_valid(terrain_for_flak88) and terrain_for_flak88.has_method("get_terrain_height"):
			flak88_ground_y = float(terrain_for_flak88.call("get_terrain_height", flak88_origin_xz.x, flak88_origin_xz.y))
		flak88_emplacement = env_builder.call("build_flak88_emplacement", Vector3(flak88_origin_xz.x, flak88_ground_y, flak88_origin_xz.y), flak88_initial_yaw) as Node3D
	MapLayoutLoader.mount_custom_props(map_layout, env_builder)

func _attach_flak88_station() -> void:
	if not is_instance_valid(flak88_emplacement) or not is_instance_valid(player):
		return
	var flak88_operator: Marker3D = flak88_emplacement.get_node_or_null("Flak88OperatorStand") as Marker3D
	if is_instance_valid(flak88_operator):
		player.call("configure_flak88_station", flak88_operator.global_position + Vector3(0.0, 1.85, 0.0), flak88_operator.global_rotation.y, true)
	var flak88_station: Node3D = Flak88StationScript.new() as Node3D
	flak88_station.name = "Flak88StationController"
	flak88_station.call("configure", player, world_node, sfx, shell_pool)
	flak88_emplacement.add_child(flak88_station)

func _load_map_layout(map_id: String) -> void:
	if is_instance_valid(map_layout):
		map_layout.queue_free()
	map_layout = null
	flak88_emplacement = null
	_ai_gunners.dual_aa_ground_y = 0.0
	var info: Dictionary = MapLayoutLoader.load_layout(world_node, map_id)
	map_layout = info["map_layout"] as Node3D
	_beachhead_launcher.set_landing_lanes(info["beachhead_landing_lanes"])
	bunker_origin_xz = info["bunker_origin_xz"] as Vector2
	bunker_initial_yaw = float(info["bunker_initial_yaw"])
	bunker_anchor_y = float(info["bunker_anchor_y"])
	auto_snap_bunker_to_terrain = bool(info["auto_snap_bunker_to_terrain"])
	has_dual_aa_bunker = bool(info["has_dual_aa_bunker"])
	dual_aa_origin_xz = info["dual_aa_origin_xz"] as Vector2
	dual_aa_initial_yaw = float(info["dual_aa_initial_yaw"])
	dual_aa_anchor_y = float(info["dual_aa_anchor_y"])
	has_flak88_bunker = bool(info["has_flak88_bunker"])
	flak88_origin_xz = info["flak88_origin_xz"] as Vector2
	flak88_initial_yaw = float(info["flak88_initial_yaw"])
	flak88_anchor_y = float(info["flak88_anchor_y"])

func get_bunker_position() -> Vector3:
	if is_instance_valid(player) and player.has_method("get_bunker_position"):
		var player_bunker_position: Vector3 = player.call("get_bunker_position")
		return player_bunker_position
	var terrain_ref: Node3D = env_builder.get("terrain") as Node3D if is_instance_valid(env_builder) else null
	if is_instance_valid(map_layout) and map_layout.has_method("get_bunker_world_position"):
		var layout_base_position: Vector3 = map_layout.call("get_bunker_world_position", terrain_ref)
		return layout_base_position + Vector3(0.0, 1.85, 0.0)
	var ground_y: float = 0.0
	if is_instance_valid(terrain_ref) and terrain_ref.has_method("get_terrain_height"):
		ground_y = float(terrain_ref.call("get_terrain_height", bunker_origin_xz.x, bunker_origin_xz.y))
	return Vector3(bunker_origin_xz.x, ground_y + 1.85, bunker_origin_xz.y)

func _configure_dual_bunker_system() -> void:
	_ai_gunners.configure_dual_bunker(
		world_node,
		player,
		env_builder,
		sfx,
		bunker_initial_yaw,
		has_dual_aa_bunker,
		dual_aa_origin_xz,
		dual_aa_initial_yaw,
		dual_aa_anchor_y,
		auto_snap_bunker_to_terrain
	)

func _on_player_station_changed(is_dual_station: bool, transitioning: bool) -> void:
	_ai_gunners.on_player_station_changed(player, has_dual_aa_bunker, is_dual_station, transitioning)

func _toggle_flakvierling_ai_assist() -> void:
	_ai_gunners.toggle_flakvierling_assist(player, hud, sfx)

func _allow_player_controls() -> bool:
	return not is_paused and not is_weapon_menu_open and not is_main_menu_open and not is_game_over

func _sync_leopard_state() -> void:
	leopard_tank = _leopard_bridge.leopard_tank
	is_driving_leopard = _leopard_bridge.is_driving

func _spawn_leopard_tank() -> void:
	_leopard_bridge.spawn_tank(
		world_node,
		env_builder,
		player,
		hud,
		sfx,
		shell_pool,
		save_data,
		bunker_origin_xz,
		bunker_initial_yaw,
		_is_beachhead_map(),
		Callable(self, "_on_leopard_destroyed"),
		_allow_player_controls()
	)
	_sync_leopard_state()

func _toggle_leopard_tank_mode() -> void:
	_leopard_bridge.toggle_mode(player, hud, sfx, _allow_player_controls())
	_sync_leopard_state()

func _exit_leopard_tank_mode(restore_weapon: bool = true) -> void:
	_leopard_bridge.exit_mode(player, hud, sfx, _allow_player_controls(), restore_weapon)
	_sync_leopard_state()

func _on_leopard_destroyed() -> void:
	_exit_leopard_tank_mode(true)
	hud.show_banner("LEOPARD 2A7A1 HANCUR! KEMBALI KE BUNKER (REPAIR OTOMATIS DI WAVE BERIKUTNYA)", 3.0)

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
		cleanup_session()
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
	player.controls_enabled = not is_driving_leopard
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

func _refresh_flak88_shop_ui() -> void:
	if is_instance_valid(hud) and is_instance_valid(player) and hud.has_method("refresh_flak88_ammo_shop"):
		hud.call("refresh_flak88_ammo_shop", player.call("get_flak88_ammo_stock"), str(player.get("flak88_active_ammo")), coins)
	if is_instance_valid(hud) and is_instance_valid(leopard_tank) and hud.has_method("refresh_leopard_ammo_shop"):
		hud.call("refresh_leopard_ammo_shop", leopard_tank.call("get_ammo_stock"), str(leopard_tank.call("get_active_ammo")), coins)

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
	hud.refresh_weapon_grid(player.weapons, player.current_index)
	_refresh_flak88_shop_ui()
	hud.refresh_upgrade_buttons(upgrades, ShopEconomy.get_upgrade_costs(upgrades))
	hud.update_phase(DayNightScript.PHASE_NAMES[day_night.current_phase])
	hud.update_ai_assist_status(_ai_gunners.flakvierling_assist_enabled)
	_leopard_bridge.reset_for_new_game(player, hud, sfx, save_data, _allow_player_controls())
	_sync_leopard_state()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_start_next_wave()

func _input(event: InputEvent) -> void:
	if is_main_menu_open or is_game_over:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_TAB or event.physical_keycode == KEY_TAB or event.keycode == KEY_Q or event.physical_keycode == KEY_Q:
			if not is_paused:
				_toggle_weapon_menu()
				get_viewport().set_input_as_handled()
				return
		elif event.keycode == KEY_ESCAPE and is_weapon_menu_open:
			_toggle_weapon_menu()
			get_viewport().set_input_as_handled()
			return

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F11:
		if DisplayServer.get_name() != "headless":
			var current_mode: DisplayServer.WindowMode = DisplayServer.window_get_mode()
			var target_mode: DisplayServer.WindowMode = DisplayServer.WINDOW_MODE_WINDOWED if current_mode == DisplayServer.WINDOW_MODE_FULLSCREEN else DisplayServer.WINDOW_MODE_FULLSCREEN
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
		elif event.keycode == KEY_H or event.physical_keycode == KEY_H:
			if not is_paused:
				_toggle_flakvierling_ai_assist()
		elif event.keycode == KEY_T or event.physical_keycode == KEY_T:
			if not is_paused and not is_weapon_menu_open:
				_toggle_leopard_tank_mode()
		elif event.keycode == KEY_F9 or event.physical_keycode == KEY_F9:
			if not is_paused and not is_weapon_menu_open:
				_debug_spawn_test_sherman()

	if event is InputEventMouseButton and event.pressed:
		if (
			event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]
			and not is_paused
			and not is_weapon_menu_open
			and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED
		):
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _process(delta: float) -> void:
	_auto_repair_cooldown = maxf(0.0, _auto_repair_cooldown - delta)
	_auto_repair_warning_timer = maxf(0.0, _auto_repair_warning_timer - delta)
	if is_main_menu_open or is_game_over or is_paused or is_weapon_menu_open:
		return

	_engagement_director.update(delta)
	_wave_tickets.reconcile(delta, current_wave, enemies_to_spawn.size(), _beachhead_launcher.boat_manifests.size(), _beachhead_launcher.lcm_manifests.size())
	active_enemies = _wave_tickets.get_active_count()
	elapsed_time += delta
	var elapsed_second: int = int(elapsed_time)
	if elapsed_second != _last_timer_second:
		_last_timer_second = elapsed_second
		hud.update_timer(elapsed_time)

	if combo_timer > 0.0:
		combo_timer -= delta
		if combo_timer <= 0.0:
			combo_count = 0

	airdrop_timer -= delta
	if airdrop_timer <= 0.0:
		airdrop_timer = randf_range(30.0, 42.0)
		_spawn_supply_airdrop()

	_hud_refresh_timer -= delta
	if _hud_refresh_timer <= 0.0:
		_hud_refresh_timer = 0.05
		if is_driving_leopard:
			_leopard_bridge.update_hud_navigation(hud)
		else:
			hud.radar.player_yaw = player.yaw_rad
			hud.update_damage_indicator_yaw(player.yaw_rad)
			hud.update_compass(player.yaw_rad)
		hud.update_crosshair(player.get_crosshair_spread(), player.is_zoomed)
		hud.set_zoomed(player.is_zoomed)
		hud.update_scope_range(player.get_aim_distance())
		if is_instance_valid(active_boss) and float(active_boss.get("hp")) > 0.0:
			hud.update_boss_bar(true, active_boss.get_display_name(), float(active_boss.get("hp")), float(active_boss.get("max_hp")))
		else:
			active_boss = null
			hud.update_boss_bar(false)

	if _beachhead_launcher.step(delta, _is_beachhead_map(), active_enemies, MAX_ACTIVE_ENEMIES, _make_beachhead_context()):
		hud.update_wave(current_wave, _get_wave_remaining_count())

	if not enemies_to_spawn.is_empty():
		if active_enemies >= MAX_ACTIVE_ENEMIES:
			spawn_timer = 0.25
		else:
			spawn_timer -= delta
			if spawn_timer <= 0.0:
				var next_type: int = enemies_to_spawn.pop_front()
				_spawn_enemy(next_type)
				spawn_timer = maxf(0.45, 1.85 - float(current_wave) * 0.1)
	elif not _beachhead_launcher.has_pending_manifests() and active_enemies <= 0:
		if next_wave_delay <= 0.0:
			next_wave_delay = 3.2
			var bonus: int = 150 + current_wave * 60
			coins += bonus
			hud.update_coins(coins)
			hud.show_banner("WAVE %d SELESAI! BONUS +%d KOIN" % [current_wave, bonus], 2.8)
			_save_progress()
		else:
			next_wave_delay -= delta
			if next_wave_delay <= 0.0:
				_start_next_wave()

func _make_beachhead_context() -> Dictionary:
	return {
		"world_node": world_node,
		"env_builder": env_builder,
		"current_wave": current_wave,
		"bunker_pos": get_bunker_position(),
		"sfx": sfx,
		"on_lcm_passenger": Callable(self, "_on_lcm3_passenger_spawned"),
		"on_lcvp_passenger": Callable(self, "_on_lcvp_passenger_spawned"),
		"on_enemy_died": Callable(self, "_on_enemy_died"),
		"on_lcm_retreated": Callable(self, "_on_lcm3_retreated"),
		"on_lcvp_retreated": Callable(self, "_on_lcvp_retreated"),
		"on_register_director": Callable(self, "_register_director_enemy"),
		"on_unregister_director": Callable(self, "_unregister_director_enemy"),
		"on_register_ticket": Callable(self, "_register_wave_ticket"),
		"on_resolve_ticket": Callable(self, "_resolve_wave_ticket"),
	}

func _start_next_wave() -> void:
	current_wave += 1
	_wave_tickets.mark_progress()
	_leopard_bridge.repair_if_destroyed()
	var plan: Dictionary = WaveRosterBuilder.build_wave_plan(current_wave, _is_beachhead_map())
	enemies_to_spawn.assign(plan["enemies_to_spawn"])
	_beachhead_launcher.prepare_wave(plan["boat_manifests"], plan["lcm_manifests"])
	spawn_timer = 0.55
	hud.update_wave(current_wave, _get_wave_remaining_count())
	hud.show_banner("WAVE %d DIMULAI! (%d MUSUH)" % [current_wave, _get_wave_remaining_count()], 2.4)
	sfx.play("wave", -5.0, 0.02)

func _is_beachhead_map() -> bool:
	return MapPresetsScript.normalize_id(str(env_builder.get("current_map_id"))) == "BEACHHEAD" if is_instance_valid(env_builder) else false

func _get_wave_remaining_count() -> int:
	return enemies_to_spawn.size() + _beachhead_launcher.get_pending_count() + active_enemies

func _register_wave_ticket(node: Node3D, kind: String, source: String) -> void:
	_wave_tickets.register_ticket(node, kind, source, current_wave, elapsed_time)
	active_enemies = _wave_tickets.get_active_count()

func _resolve_wave_ticket(node: Node3D, reason: String) -> void:
	_wave_tickets.resolve_ticket(node, reason, current_wave)
	active_enemies = _wave_tickets.get_active_count()

func _register_director_enemy(enemy: Node3D) -> void:
	_engagement_director.register_enemy(enemy)

func _unregister_director_enemy(enemy: Node3D) -> void:
	_engagement_director.unregister_enemy(enemy)

func _on_lcm3_passenger_spawned(enemy: Node3D) -> void:
	_register_craft_passenger(enemy, "lcm3_passenger", "lcm3_passenger_spawned")

func _on_lcvp_passenger_spawned(enemy: Node3D) -> void:
	_register_craft_passenger(enemy, "lcvp_passenger", "lcvp_passenger_spawned")

func _register_craft_passenger(enemy: Node3D, kind: String, source: String) -> void:
	if not is_instance_valid(enemy):
		return
	enemy.connect("died", Callable(self, "_on_enemy_died"))
	enemy.connect("attacked_bunker", Callable(self, "_on_bunker_damaged"))
	_register_director_enemy(enemy)
	_register_wave_ticket(enemy, kind, source)
	hud.update_wave(current_wave, _get_wave_remaining_count())

func _on_lcm3_retreated(craft: Node3D) -> void:
	_on_craft_retreated(craft)

func _on_lcvp_retreated(craft: Node3D) -> void:
	_on_craft_retreated(craft)

func _on_craft_retreated(craft: Node3D) -> void:
	_unregister_director_enemy(craft)
	_resolve_wave_ticket(craft, "retreated")
	hud.update_wave(current_wave, _get_wave_remaining_count())

func _spawn_enemy(e_type: int) -> void:
	var recommendation: String = TacticalData.get_recommendation(e_type)
	hud.update_tactical_hint("ANCAMAN TERDETEKSI | REKOMENDASI: %s" % recommendation)
	if e_type == EnemyScript.EnemyType.BOSS_JET:
		hud.show_banner("WARNING: STRIKE JET OVERLORD INBOUND!", 3.6)
		sfx.play("jet_flyby", -4.0, 0.05)
	_spawn_enemy_at(e_type, _get_enemy_spawn_position(e_type))

func _get_enemy_spawn_position(e_type: int) -> Vector3:
	if e_type == EnemyScript.EnemyType.HELICOPTER:
		var heli_terrain: Node3D = env_builder.get("terrain") as Node3D
		var bunker_world: Vector3 = get_bunker_position()
		var heli_forward: Vector3 = Vector3(-sin(bunker_initial_yaw), 0.0, -cos(bunker_initial_yaw)).normalized()
		return HelicopterFlightLanes.generate_spawn(bunker_world, heli_terrain, heli_forward)
	if str(env_builder.get("current_map_id")) == "BEACHHEAD":
		var beachhead_spawn: Vector3 = env_builder.call("get_beachhead_enemy_spawn_position", e_type)
		return beachhead_spawn
	var angle: float = randf_range(0.0, TAU)
	var distance: float = randf_range(76.0, 102.0)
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
	var ticket_kind: String = "helicopter" if e_type == EnemyScript.EnemyType.HELICOPTER else ("boss_jet" if e_type == EnemyScript.EnemyType.BOSS_JET else "enemy")
	_register_wave_ticket(enemy, ticket_kind, "wave_spawn")
	enemy.connect("died", Callable(self, "_on_enemy_died"))
	enemy.connect("attacked_bunker", Callable(self, "_on_bunker_damaged"))

	if enemy.has_method("is_boss") and enemy.call("is_boss") == true:
		active_boss = enemy
		hud.update_boss_bar(true, str(enemy.call("get_display_name")), float(enemy.get("hp")), float(enemy.get("max_hp")))

	hud.update_wave(current_wave, _get_wave_remaining_count())

func _debug_spawn_test_sherman() -> void:
	if not is_instance_valid(world_node) or not is_instance_valid(player):
		return
	var origin: Vector3 = flak88_emplacement.global_position if is_instance_valid(flak88_emplacement) else get_bunker_position()
	var yaw_ref: float = float(player.get("yaw_rad"))
	var fwd: Vector3 = Vector3(-sin(yaw_ref), 0.0, -cos(yaw_ref)).normalized()
	if fwd.length_squared() < 0.1:
		fwd = Vector3.FORWARD
	var spawn_pos: Vector3 = origin + fwd * 56.0
	var terrain_ref: Node3D = env_builder.get("terrain") as Node3D if is_instance_valid(env_builder) else null
	if is_instance_valid(terrain_ref) and terrain_ref.has_method("get_terrain_height"):
		spawn_pos.y = float(terrain_ref.call("get_terrain_height", spawn_pos.x, spawn_pos.z))
	else:
		spawn_pos.y = 0.0
	_spawn_enemy_at(EnemyScript.EnemyType.SHERMAN, spawn_pos)
	hud.show_banner("[DEBUG F9] M4 SHERMAN MUNCUL 56M DI DEPAN!", 2.0)

func _spawn_supply_airdrop() -> void:
	var ang: float = randf_range(0.0, TAU)
	var dist: float = randf_range(26.0, 56.0)
	var bunker_world: Vector3 = get_bunker_position()
	var spawn_pos: Vector3 = Vector3(bunker_world.x + cos(ang) * dist, 42.0, bunker_world.z + sin(ang) * dist)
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
			for idx in [1, 2, 3, 4]:
				if idx < player.weapons.size():
					var pack: int = int(player.weapons[idx].get("ammo_pack", 6))
					player.add_ammo(idx, maxi(2, pack / 2))
			hud.refresh_weapon_grid(player.weapons, player.current_index)
	hud.show_banner(label_text, 2.4)
	hud.push_killfeed(label_text, Color(0.45, 1.0, 0.58))

func _on_enemy_died(enemy: Node3D, reward_coins: int, score_val: int) -> void:
	_unregister_director_enemy(enemy)
	_resolve_wave_ticket(enemy, "died")
	total_kills += 1

	combo_count = mini(5, combo_count + 1)
	combo_timer = 4.2
	var combo_bonus_mult: float = 1.0 + float(maxi(0, combo_count - 1)) * 0.15
	var final_coins: int = int(round(float(reward_coins) * combo_bonus_mult))
	var final_score: int = int(round(float(score_val) * combo_bonus_mult))
	coins += final_coins
	score += final_score

	if combo_count >= 2:
		hud.show_combo(combo_count)
		if combo_count == 3 or combo_count == 5:
			sfx.play("combo", -9.0, 0.05)

	var enemy_name: String = enemy.get_display_name() if enemy.has_method("get_display_name") else "HOSTILE"
	var feed_col: Color = Color(1.0, 0.82, 0.28) if (enemy.has_method("is_boss") and enemy.is_boss()) else Color(0.88, 0.98, 0.86)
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
	if _leopard_bridge.try_absorb_bunker_hit(dmg, source_pos, hud, sfx):
		return
	var reduced_damage: float = dmg / UpgradeManager.get_bunker_multiplier(upgrades)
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
	elif _auto_repair_warning_timer <= 0.0:
		_auto_repair_warning_timer = 4.0
		hud.show_banner("AUTO-REPAIR GAGAL: BUTUH %d KOIN" % REPAIR_COST, 2.2)

func _trigger_game_over() -> void:
	is_game_over = true
	_has_active_session = false
	cleanup_session()
	get_tree().paused = true
	if is_driving_leopard:
		_exit_leopard_tank_mode(false)
	player.controls_enabled = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_save_progress()
	hud.show_game_over(current_wave, total_kills, score, int(save_data.get("high_score", score)), int(save_data.get("total_kills", total_kills)))

func _on_weapon_changed(w: Dictionary, idx: int) -> void:
	hud.update_weapon(w)
	hud.refresh_weapon_grid(player.weapons, idx)
	_refresh_flak88_shop_ui()

func _on_ammo_changed(w: Dictionary) -> void:
	hud.update_weapon(w)
	if is_weapon_menu_open:
		hud.refresh_weapon_grid(player.weapons, player.current_index)
		_refresh_flak88_shop_ui()

func _toggle_weapon_menu() -> void:
	is_weapon_menu_open = not is_weapon_menu_open
	get_tree().paused = is_weapon_menu_open
	player.controls_enabled = (not is_weapon_menu_open) and (not is_driving_leopard)
	if is_instance_valid(hud) and hud.has_method("set_leopard_driving_mode"):
		hud.call("set_leopard_driving_mode", is_driving_leopard)
	hud.set_weapon_menu_visible(is_weapon_menu_open)
	if is_weapon_menu_open:
		hud.refresh_weapon_grid(player.weapons, player.current_index)
		_refresh_flak88_shop_ui()
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	else:
		if is_driving_leopard and is_instance_valid(hud) and is_instance_valid(hud.crosshair_root):
			hud.crosshair_root.visible = false
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _toggle_pause() -> void:
	if is_main_menu_open or is_game_over:
		return
	is_paused = not is_paused
	get_tree().paused = is_paused
	player.controls_enabled = (not is_paused) and (not is_driving_leopard)
	hud.set_pause_visible(is_paused)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if is_paused else Input.MOUSE_MODE_CAPTURED

func _on_map_selected(map_id: String) -> void:
	save_data["selected_map"] = map_id
	SaveManager.save_data(save_data)
	_build_arena_for_map(map_id)
	if is_instance_valid(player):
		player.call("set_bunker_anchor", bunker_origin_xz, bunker_initial_yaw, bunker_anchor_y, auto_snap_bunker_to_terrain)
		player.sync_ground_height()
		_configure_dual_bunker_system()
		_attach_flak88_station()
		var active_wid: String = str(player.call("get_current_weapon_id"))
		if (has_dual_aa_bunker and active_wid == "dual_autocannon") or active_wid == "flak88_station":
			player.select_weapon(0)
		_on_player_station_changed(false, false)
		hud.radar.set("bunker_position", player.call("get_bunker_position"))
	GraphicsSettings.apply(str(save_data.get("graphics_quality", "MEDIUM")), env_builder)
	day_night.setup(env_builder, str(save_data.get("selected_time", "DAY")))
	_spawn_leopard_tank()

func _on_time_selected(phase_name: String) -> void:
	var normalized: String = DayNightScript.normalize_phase_name(phase_name)
	save_data["selected_time"] = normalized
	SaveManager.save_data(save_data)
	day_night.set_phase_by_name(normalized, false)
	if is_instance_valid(hud):
		hud.update_phase(normalized)

func _on_graphics_quality_requested(level: String) -> void:
	var applied: String = GraphicsSettings.apply(level, env_builder)
	save_data["graphics_quality"] = applied
	SaveManager.save_data(save_data)
	hud.show_banner("KUALITAS GRAFIS: %s" % applied, 1.8)

func _on_menu_weapon_selected(index: int) -> void:
	player.select_weapon(index)
	_toggle_weapon_menu()

func _apply_shop_purchase(res: Dictionary, refresh_grid: bool, refresh_unit_shop: bool, fail_duration: float, ok_duration: float) -> void:
	var banner_msg: String = str(res.get("banner", ""))
	if not bool(res.get("ok", false)):
		if not banner_msg.is_empty():
			hud.show_banner(banner_msg, fail_duration)
		return
	coins = int(res["coins"])
	hud.update_coins(coins)
	if refresh_grid:
		hud.refresh_weapon_grid(player.weapons, player.current_index)
	if refresh_unit_shop:
		_refresh_flak88_shop_ui()
	if not banner_msg.is_empty():
		hud.show_banner(banner_msg, ok_duration)
	_save_progress()
	sfx.play("switch", -5.0, 0.05)

func _on_buy_ammo(target_idx: int) -> void:
	_apply_shop_purchase(ShopEconomy.buy_standard_ammo(player, coins, target_idx), true, false, 1.8, 1.8)

func _on_buy_flak88_ammo(ammo_id: String, quantity: int) -> void:
	_apply_shop_purchase(ShopEconomy.buy_flak88_single(player, coins, ammo_id, quantity), true, true, 2.0, 1.8)

func _on_buy_flak88_ammo_batch(orders: Dictionary) -> void:
	_apply_shop_purchase(ShopEconomy.buy_flak88_batch(player, coins, orders), true, true, 2.0, 2.0)

func _on_buy_leopard_ammo(ammo_id: String, quantity: int) -> void:
	_apply_shop_purchase(ShopEconomy.buy_leopard_single(leopard_tank, coins, ammo_id, quantity), false, true, 2.0, 1.8)

func _on_buy_leopard_ammo_batch(orders: Dictionary) -> void:
	_apply_shop_purchase(ShopEconomy.buy_leopard_batch(leopard_tank, coins, orders), false, true, 2.0, 2.0)

func _on_repair_bunker() -> void:
	var cost: int = REPAIR_COST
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
	_refresh_flak88_shop_ui()
	_save_progress()
	sfx.play("wave", -6.0, 0.05)

func hud_phase_changed(phase_name: String) -> void:
	hud.update_phase(phase_name)
	hud.show_banner("PERUBAHAN KONDISI: %s" % phase_name, 2.0)

func _on_upgrade_requested(upgrade_id: String) -> void:
	var result: Dictionary = UpgradeManager.purchase(upgrades, upgrade_id, coins)
	if not bool(result["success"]):
		if str(result["reason"]) == "MAX":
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
		_leopard_bridge.apply_damage_multiplier(player.damage_multiplier)
	hud.update_coins(coins)
	hud.refresh_upgrade_buttons(upgrades, ShopEconomy.get_upgrade_costs(upgrades))
	_refresh_flak88_shop_ui()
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
	if is_instance_valid(leopard_tank):
		pending_save["leopard_ammo"] = leopard_tank.call("get_ammo_save_data")
	if SaveManager.save_data(pending_save):
		save_data = pending_save
		saved_session_kills = total_kills

func _show_main_menu_after_game_over() -> void:
	if not is_game_over:
		return
	cleanup_session()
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
	_ai_gunners.set_enabled(player, has_dual_aa_bunker, false)
	for group_name in ["enemies", "airdrops", "projectiles", "ai_gunner_audio", "stage1_test_landing"]:
		for node in get_tree().get_nodes_in_group(group_name):
			if is_instance_valid(node):
				if node.has_method("stop_audio"):
					node.call("stop_audio")
				node.queue_free()
	_engagement_director.reset()
	_wave_tickets.reset()
	_beachhead_launcher.reset_session()
	active_enemies = 0
	enemies_to_spawn.clear()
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
