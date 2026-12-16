extends Node3D

# Pengendali utama game The Last Defender 3D:
# Wave, Boss Tank (Wave 5/15/..) & Boss Attack Jet (Wave 10/20/..), Friendly Supply Airdrop,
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
var active_enemies: int = 0
var spawn_timer: float = 0.0
var next_wave_delay: float = 0.0
var _beachhead_manifest_queue: Array[Dictionary] = []
var _beachhead_launch_timer: float = 0.0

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
	if has_dual_aa_bunker:
		extra_pads.append(dual_aa_origin_xz)
	env_builder.build_arena(selected_map_id, bunker_origin_xz, extra_pads)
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
	bunker_origin_xz = Vector2.ZERO
	bunker_initial_yaw = PI if normalized_map_id == "BEACHHEAD" else 0.0
	bunker_anchor_y = 0.0
	has_dual_aa_bunker = false
	dual_aa_origin_xz = Vector2.ZERO
	dual_aa_initial_yaw = 0.0
	dual_aa_anchor_y = 0.0
	dual_aa_ground_y = 0.0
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
	var layout_anchor := map_layout.get_node_or_null("FlakBunkerAnchor") as Marker3D
	if not is_instance_valid(layout_anchor):
		layout_anchor = map_layout.get_node_or_null("BunkerAnchor") as Marker3D
	if is_instance_valid(layout_anchor):
		bunker_anchor_y = layout_anchor.position.y
	auto_snap_bunker_to_terrain = bool(map_layout.get("auto_snap_bunker_to_terrain"))
	if map_layout.has_method("get_bunker_xz"):
		var layout_origin: Vector2 = map_layout.call("get_bunker_xz")
		bunker_origin_xz = layout_origin
	if map_layout.has_method("get_bunker_initial_yaw"):
		bunker_initial_yaw = float(map_layout.call("get_bunker_initial_yaw"))
	if map_layout.has_method("has_dual_aa_bunker"):
		has_dual_aa_bunker = bool(map_layout.call("has_dual_aa_bunker"))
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
	ai_main_gunner.position = player.global_position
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
		ai_main_gunner.call("set_active_ai", not transitioning and is_dual_station, main_yaw, main_pitch)
		ai_main_gunner.call("set_turret_visible", transitioning or is_dual_station)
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
		_on_player_station_changed(bool(player.get("current_index") == 6), false)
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
	_beachhead_manifest_queue.clear()
	_beachhead_launch_timer = 0.8
	is_game_over = false
	is_paused = false
	player.controls_enabled = true
	_on_player_station_changed(bool(player.call("is_dual_station_active")), false)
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

	# Beachhead amphibious manifests are launched independently; craft themselves hold no wave ticket.
	if MapPresetsScript.normalize_id(str(env_builder.get("current_map_id"))) == "BEACHHEAD" and not _beachhead_manifest_queue.is_empty():
		_beachhead_launch_timer -= delta
		if _beachhead_launch_timer <= 0.0 and active_enemies < MAX_ACTIVE_ENEMIES:
			_launch_beachhead_manifest()
			_beachhead_launch_timer = randf_range(8.0, 14.0)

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
	elif active_enemies <= 0 and _beachhead_manifest_queue.is_empty():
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
	enemies_to_spawn.clear()
	_beachhead_manifest_queue.clear()
	_beachhead_launch_timer = 0.0
	var is_beachhead := MapPresetsScript.normalize_id(str(env_builder.get("current_map_id"))) == "BEACHHEAD"

	# Hanya jumlah musuh yang bertambah progresif tiap wave; damage musuh ke bunker tetap konstan (adil).
	var infantry_count := 6 + current_wave * 4
	var scout_count := maxi(0, (current_wave - 1) * 2)
	var jeep_count := maxi(0, current_wave - 1)
	var tank_count := maxi(0, int(current_wave / 2))
	var heli_count := mini(6, 2 + int(current_wave / 2))

	if is_beachhead:
		_queue_beachhead_manifest(EnemyScript.EnemyType.INFANTRY, infantry_count)
		_queue_beachhead_manifest(EnemyScript.EnemyType.SCOUT, scout_count)
		_queue_beachhead_manifest(EnemyScript.EnemyType.JEEP, jeep_count)
		_queue_beachhead_manifest(EnemyScript.EnemyType.TANK, tank_count)
		print("[AmphibiousLanding] Wave %d queued %d manifest(s) for %d ground unit(s); first launch is immediate." % [current_wave, _beachhead_manifest_queue.size(), infantry_count + scout_count + jeep_count + tank_count])
	else:
		for i in range(infantry_count):
			enemies_to_spawn.append(EnemyScript.EnemyType.INFANTRY)
		for i in range(scout_count):
			enemies_to_spawn.append(EnemyScript.EnemyType.SCOUT)
		for i in range(jeep_count):
			enemies_to_spawn.append(EnemyScript.EnemyType.JEEP)
		for i in range(tank_count):
			enemies_to_spawn.append(EnemyScript.EnemyType.TANK)
	for i in range(heli_count):
		enemies_to_spawn.append(EnemyScript.EnemyType.HELICOPTER)


	# Boss Tank pada kelipatan Wave 5 (5, 15, ...), Boss Attack Jet pada kelipatan Wave 10 (10, 20, ...)
	if current_wave % 10 == 0:
		enemies_to_spawn.append(EnemyScript.EnemyType.BOSS_JET)
	elif current_wave % 5 == 0:
		enemies_to_spawn.append(EnemyScript.EnemyType.BOSS)

	enemies_to_spawn.shuffle()
	spawn_timer = 0.55
	hud.update_wave(current_wave, _get_wave_remaining_count())
	hud.show_banner("WAVE %d DIMULAI! (%d MUSUH)" % [current_wave, _get_wave_remaining_count()], 2.4)
	sfx.play("wave", -5.0, 0.02)

func _spawn_enemy(e_type: int) -> void:
	var recommendation := "CANNON / MORTAR / MISSILE" if e_type == EnemyScript.EnemyType.LANDING_CRAFT else TacticalData.get_recommendation(e_type)
	hud.update_tactical_hint("ANCAMAN TERDETEKSI | REKOMENDASI: %s" % recommendation)
	if e_type == EnemyScript.EnemyType.BOSS:
		hud.show_banner("WARNING: ARMORED COMMANDER TANK INCOMING!", 3.6)
	elif e_type == EnemyScript.EnemyType.BOSS_JET:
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
	if MapPresetsScript.normalize_id(str(env_builder.get("current_map_id"))) == "BEACHHEAD":
		var beachhead_spawn: Vector3 = env_builder.call("get_beachhead_enemy_spawn_position", e_type)
		return beachhead_spawn
	var angle := randf_range(0.0, TAU)
	var distance := randf_range(76.0, 102.0)
	return Vector3(cos(angle) * distance, 0.0, sin(angle) * distance)

func _spawn_enemy_at(e_type: int, spawn_pos: Vector3, landing_craft: PhysicsBody3D = null, preserve_spawn_height: bool = false) -> Node3D:
	var enemy: Node3D
	if e_type == EnemyScript.EnemyType.HELICOPTER:
		enemy = HelicopterControllerScript.new()
	else:
		enemy = EnemyScript.new()
	world_node.add_child(enemy)
	enemy.set("sfx", sfx)
	if enemy.has_method("set_terrain"):
		enemy.call("set_terrain", env_builder.get("terrain") as Node3D)
	if enemy.has_method("set_beachhead_map"):
		enemy.call("set_beachhead_map", MapPresetsScript.normalize_id(str(env_builder.get("current_map_id"))) == "BEACHHEAD")
	if enemy.has_method("set_bunker_position"):
		enemy.call("set_bunker_position", get_bunker_position())
	if e_type == EnemyScript.EnemyType.HELICOPTER:
		enemy.call("setup", spawn_pos)
	else:
		enemy.call("setup", e_type, spawn_pos, preserve_spawn_height)
	_register_director_enemy(enemy)
	if is_instance_valid(landing_craft) and enemy is PhysicsBody3D:
		(enemy as PhysicsBody3D).add_collision_exception_with(landing_craft)
		landing_craft.add_collision_exception_with(enemy as PhysicsBody3D)
	enemy.connect("died", Callable(self, "_on_enemy_died"))
	enemy.connect("attacked_bunker", Callable(self, "_on_bunker_damaged"))
	if enemy.has_signal("landing_deploy_requested"):
		enemy.connect("landing_deploy_requested", Callable(self, "_on_landing_deploy_requested"))

	if enemy.has_method("is_boss") and bool(enemy.call("is_boss")):
		active_boss = enemy
		hud.update_boss_bar(true, str(enemy.call("get_display_name")), float(enemy.get("hp")), float(enemy.get("max_hp")))

	active_enemies += 1
	hud.update_wave(current_wave, _get_wave_remaining_count())
	return enemy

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
		if bool(enemy.get("_is_dead")):
			continue
		var enemy_type_value: Variant = enemy.get("enemy_type")
		var category := "infantry"
		match int(enemy_type_value):
			EnemyScript.EnemyType.JEEP, EnemyScript.EnemyType.TANK, EnemyScript.EnemyType.BOSS:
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
				if candidate.has_method("is_in_attack_state") and bool(candidate.call("is_in_attack_state")):
					reserved[candidate.get_instance_id()] = true
					reserved_count += 1
					candidate.call("set_attack_token", true)
			var free_slots := maxi(0, allowed_count - reserved_count)
			for offset in range(group_size):
				var enemy := category_enemies[(cursor + offset) % group_size] as Node3D
				if reserved.has(enemy.get_instance_id()):
					continue
				var eligible := not enemy.has_method("can_receive_attack_token") or bool(enemy.call("can_receive_attack_token"))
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


func _on_landing_deploy_requested(beach_position: Vector3, infantry_count: int, scout_count: int, landing_craft: PhysicsBody3D) -> void:
	hud.show_banner("LANDING CRAFT DEPLOYING TROOPS!", 2.6)
	hud.push_killfeed("AMPHIBIOUS ASSAULT: INFANTRY ON THE BEACH", Color(1.0, 0.78, 0.38))
	var terrain_ref := env_builder.get("terrain") as Node3D
	for i in range(infantry_count):
		# Keep every soldier at least 11.75 m forward of the hull center.
		var spawn := beach_position + Vector3(randf_range(-5.0, 5.0), 0.0, randf_range(-0.75, 0.75))
		if is_instance_valid(terrain_ref) and terrain_ref.has_method("get_terrain_height"):
			spawn.y = float(terrain_ref.call("get_terrain_height", spawn.x, spawn.z)) + 0.05
		_spawn_enemy_at(EnemyScript.EnemyType.INFANTRY, spawn, landing_craft)
	for i in range(scout_count):
		var spawn := beach_position + Vector3(randf_range(-5.5, 5.5), 0.0, randf_range(-0.75, 0.75))
		if is_instance_valid(terrain_ref) and terrain_ref.has_method("get_terrain_height"):
			spawn.y = float(terrain_ref.call("get_terrain_height", spawn.x, spawn.z)) + 0.05
		_spawn_enemy_at(EnemyScript.EnemyType.SCOUT, spawn, landing_craft)


func _queue_beachhead_manifest(enemy_type: int, unit_count: int) -> void:
	var remaining := unit_count
	while remaining > 0:
		var capacity := 8 if enemy_type in [EnemyScript.EnemyType.INFANTRY, EnemyScript.EnemyType.SCOUT] else 1
		var take_count := mini(capacity, remaining)
		var passenger_types: Array[int] = []
		for _i in range(take_count):
			passenger_types.append(enemy_type)
		_beachhead_manifest_queue.append({
			"asset_id": "lcvp_24" if enemy_type in [EnemyScript.EnemyType.INFANTRY, EnemyScript.EnemyType.SCOUT] else "lcm_3",
			"passengers": passenger_types
		})
		remaining -= take_count

func _get_available_beachhead_lane() -> float:
	var candidates: Array[float] = [-48.0, -36.0, -24.0, -12.0, 0.0, 12.0, 24.0, 36.0, 48.0]
	candidates.shuffle()
	for candidate in candidates:
		var available := true
		for craft_node in get_tree().get_nodes_in_group("landing_craft"):
			if not is_instance_valid(craft_node):
				continue
			if absf(craft_node.global_position.x - candidate) < 11.0:
				available = false
				break
		if available:
			return candidate
	return INF

func _launch_beachhead_manifest() -> void:
	if _beachhead_manifest_queue.is_empty():
		return
	var lane_x := _get_available_beachhead_lane()
	if lane_x > 1000.0:
		return
	var manifest: Dictionary = _beachhead_manifest_queue.pop_front()
	var asset_id := str(manifest.get("asset_id", "lcvp_24"))
	var passenger_types: Array = manifest.get("passengers", [])
	var terrain_ref := env_builder.get("terrain") as Node3D
	var map_preset: Dictionary = env_builder.get("current_map_preset")
	var water_y := float(map_preset.get("water_height", 0.0))
	var craft_script := load("res://scripts/vehicles/landing_craft.gd") as Script
	if craft_script == null or not craft_script.can_instantiate():
		_spawn_beachhead_manifest_fallback(manifest, "landing_craft.gd gagal dimuat atau tidak dapat di-instantiate")
		return
	var craft_object: Object = craft_script.new()
	if craft_object == null or not (craft_object is Node3D):
		_spawn_beachhead_manifest_fallback(manifest, "LandingCraftScript.new() gagal menghasilkan Node3D")
		return
	var craft := craft_object as Node3D
	if not is_instance_valid(world_node):
		craft.queue_free()
		_spawn_beachhead_manifest_fallback(manifest, "world_node tidak valid")
		return
	craft.name = "LandingCraft_%s_Wave%d" % [asset_id, current_wave]
	var spawn_arg := Vector3(lane_x, water_y, randf_range(118.0, 142.0))
	# Add to the live tree before assigning global transform or running setup.
	world_node.add_child(craft)
	if not craft.is_inside_tree():
		craft.queue_free()
		_spawn_beachhead_manifest_fallback(manifest, "kapal gagal masuk SceneTree setelah add_child")
		return
	craft.global_position = spawn_arg
	craft.rotation = Vector3.ZERO
	if not craft.has_method("setup"):
		craft.queue_free()
		_spawn_beachhead_manifest_fallback(manifest, "LandingCraft tidak memiliki method setup()")
		return
	craft.call("setup", asset_id, terrain_ref, spawn_arg, lane_x, get_bunker_position(), current_wave)
	if not is_instance_valid(craft) or not craft.is_inside_tree() or craft.global_position.z < 100.0 or not craft.has_method("get_passenger_slot") or not craft.has_method("add_passenger"):
		if is_instance_valid(craft):
			push_warning("[AmphibiousLanding] Kapal %s gagal validasi setelah setup; manifest dialihkan ke ground spawner." % asset_id)
			craft.queue_free()
		_spawn_beachhead_manifest_fallback(manifest, "validasi transform/API kapal gagal")
		return
	if craft.has_signal("destroyed"):
		craft.connect("destroyed", Callable(self, "_on_landing_craft_destroyed"))
	if craft.has_signal("attacked_bunker"):
		craft.connect("attacked_bunker", Callable(self, "_on_bunker_damaged"))
	var cargo := asset_id == "lcm_3"
	var passenger_slots: Array[Node3D] = []
	for i in range(passenger_types.size()):
		var slot: Node3D = craft.call("get_passenger_slot", i, cargo) as Node3D
		if not is_instance_valid(slot):
			push_warning("[AmphibiousLanding] %s passenger slot %d is missing; manifest redirected to ground spawner." % [asset_id, i])
			craft.queue_free()
			_spawn_beachhead_manifest_fallback(manifest, "passenger slot tidak tersedia")
			return
		passenger_slots.append(slot)
	for i in range(passenger_types.size()):
		var unit_type := int(passenger_types[i])
		var passenger := _spawn_enemy_at(unit_type, passenger_slots[i].global_position, craft, true)
		if is_instance_valid(passenger):
			craft.call("add_passenger", passenger, passenger_slots[i])
		else:
			push_warning("[AmphibiousLanding] Passenger spawn failed for type %d; deploying that unit directly." % unit_type)
			_spawn_enemy(unit_type)
	var visible_meshes := int(craft.call("get_visible_mesh_count")) if craft.has_method("get_visible_mesh_count") else 0
	var shore_stop_z := float(craft.call("get_shore_stop_z"))
	print("[AmphibiousLanding] Spawned %s in_tree=%s spawn_arg=%s actual_global_position=%s -> shore_z=%.1f, passengers=%d, meshes=%d" % [
		asset_id, str(craft.is_inside_tree()), str(spawn_arg), str(craft.global_position), shore_stop_z, int(craft.call("get_passenger_count")), visible_meshes
	])
	if visible_meshes <= 0:
		push_warning("[AmphibiousLanding] %s spawned with no visible mesh geometry." % asset_id)
	hud.show_banner("AMPHIBIOUS ASSAULT: %s INBOUND" % ("LCM-3 TANK CARRIER" if cargo else "LCVP-24 TROOP CARRIER"), 2.0)
	hud.push_killfeed("LANDING CRAFT APPROACHING FROM SEA", Color(0.58, 0.84, 1.0))
	hud.update_wave(current_wave, _get_wave_remaining_count())

func _spawn_beachhead_manifest_fallback(manifest: Dictionary, reason: String) -> void:
	var passenger_types: Array = manifest.get("passengers", [])
	push_warning("[AmphibiousLanding] FALLBACK GROUND SPAWN: %s; deploying %d unit(s) directly onto Beachhead." % [reason, passenger_types.size()])
	for unit_value in passenger_types:
		var unit_type := int(unit_value)
		_spawn_enemy(unit_type)
	hud.update_wave(current_wave, _get_wave_remaining_count())


func _get_wave_remaining_count() -> int:
	var pending := enemies_to_spawn.size()
	for manifest in _beachhead_manifest_queue:
		var passengers: Array = manifest.get("passengers", [])
		pending += passengers.size()
	return pending + active_enemies

func _on_landing_craft_destroyed(_craft: Node3D, reward_coins: int, score_value: int) -> void:
	coins += reward_coins
	score += score_value
	hud.update_coins(coins)
	hud.push_killfeed("+%d KOIN  LANDING CRAFT DESTROYED" % reward_coins, Color(1.0, 0.72, 0.35))
	hud.update_wave(current_wave, _get_wave_remaining_count())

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
	active_enemies = maxi(0, active_enemies - 1)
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
				player.apply_splash_damage(bomb_pos, weapon["splash_radius"], (weapon["damage"] * player.damage_multiplier) / 5.0, weapon["armor_pen"])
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
	env_builder.build_arena(map_id, bunker_origin_xz, extra_pads)
	_mount_layout_custom_props()
	if is_instance_valid(player):
		player.call("set_bunker_anchor", bunker_origin_xz, bunker_initial_yaw, bunker_anchor_y, auto_snap_bunker_to_terrain)
		player.sync_ground_height()
		_configure_dual_bunker_system()
		if has_dual_aa_bunker and player.current_index == 6:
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
	for group_name in ["enemies", "airdrops", "projectiles", "ai_gunner_audio"]:
		for node in get_tree().get_nodes_in_group(group_name):
			if is_instance_valid(node):
				if node.has_method("stop_audio"):
					node.call("stop_audio")
				node.queue_free()
	_director_enemy_refs.clear()
	_director_cursors.clear()
	_director_rotation_timer = 0.0
	_director_poll_timer = 0.0
	active_enemies = 0
	enemies_to_spawn.clear()
	_beachhead_manifest_queue.clear()
	_beachhead_launch_timer = 0.8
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
