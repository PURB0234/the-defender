extends CanvasLayer

# ==============================================================================
# HUD UTAMA THE LAST DEFENDER 3D (CLEAN 4-UNIT MODULAR FACADE)
# [1] Flakvierling 38 | [2] Dual AA-Cannon | [3] Flak 88 | [T] Leopard 2A7A1
# ==============================================================================

const HudMenusBuilder = preload("res://scripts/hud/menus/hud_menus_builder.gd")
const HudWeaponShopMenu = preload("res://scripts/hud/menus/hud_weapon_shop_menu.gd")
const HudCombatWidgets = preload("res://scripts/hud/widgets/hud_combat_widgets.gd")
const HudReticleAndOverlays = preload("res://scripts/hud/widgets/hud_reticle_and_overlays.gd")
const HudStatusBar = preload("res://scripts/hud/widgets/hud_status_bar.gd")

const ACTIVE_WEAPON_IDS: Array[String] = ["flakvierling_38", "dual_autocannon", "flak88_station"]

signal weapon_button_selected(index: int)
signal buy_ammo_requested(index: int)
signal buy_flak88_ammo_requested(ammo_id: String, quantity: int)
signal buy_flak88_ammo_batch_requested(orders: Dictionary)
signal buy_leopard_ammo_requested(ammo_id: String, quantity: int)
signal buy_leopard_ammo_batch_requested(orders: Dictionary)
signal repair_bunker_requested()
signal restart_requested()
signal resume_requested()
signal main_menu_requested()
signal quit_requested()
signal game_over_main_menu_requested()
signal upgrade_requested(upgrade_id: String)
signal graphics_quality_requested(level: String)
signal ai_assist_toggle_requested()

# Kontrak node publik yang diakses oleh main.gd, flak88_station.gd, & leopard_session_bridge.gd
var radar: Control
var crosshair_root: Control
var weapon_menu_panel: PanelContainer
var pause_panel: PanelContainer
var pause_backdrop: ColorRect
var game_over_panel: PanelContainer
var game_over_stats: Label

var _reticle_overlays: HudReticleAndOverlays
var _status_bar: HudStatusBar
var _combat_widgets: HudCombatWidgets
var _weapon_shop_menu: HudWeaponShopMenu

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS

	_reticle_overlays = HudReticleAndOverlays.new()
	_reticle_overlays.build_screen_overlays(self)

	_status_bar = HudStatusBar.new()
	_status_bar.build_top_hud(self)
	radar = _status_bar.radar

	_reticle_overlays.build_crosshair(self)
	crosshair_root = _reticle_overlays.crosshair_root

	_status_bar.build_compass(self)

	_combat_widgets = HudCombatWidgets.new()
	add_child(_combat_widgets)

	_status_bar.build_controls_hint_and_strip(self, ACTIVE_WEAPON_IDS)

	_weapon_shop_menu = HudWeaponShopMenu.new()
	add_child(_weapon_shop_menu)
	_weapon_shop_menu.build(ACTIVE_WEAPON_IDS)
	weapon_menu_panel = _weapon_shop_menu
	_weapon_shop_menu.weapon_button_selected.connect(func(idx: int): weapon_button_selected.emit(idx))
	_weapon_shop_menu.buy_ammo_requested.connect(func(idx: int): buy_ammo_requested.emit(idx))
	_weapon_shop_menu.buy_flak88_ammo_requested.connect(func(aid: String, qty: int): buy_flak88_ammo_requested.emit(aid, qty))
	_weapon_shop_menu.buy_flak88_ammo_batch_requested.connect(func(orders: Dictionary): buy_flak88_ammo_batch_requested.emit(orders))
	_weapon_shop_menu.buy_leopard_ammo_requested.connect(func(aid: String, qty: int): buy_leopard_ammo_requested.emit(aid, qty))
	_weapon_shop_menu.buy_leopard_ammo_batch_requested.connect(func(orders: Dictionary): buy_leopard_ammo_batch_requested.emit(orders))
	_weapon_shop_menu.repair_bunker_requested.connect(func(): repair_bunker_requested.emit())
	_weapon_shop_menu.upgrade_requested.connect(func(uid: String): upgrade_requested.emit(uid))
	_weapon_shop_menu.ai_assist_toggle_requested.connect(func(): ai_assist_toggle_requested.emit())

	var pause_ui: Dictionary = HudMenusBuilder.build_pause_menu(self, {
		"resume": func(): resume_requested.emit(),
		"main_menu": func(): main_menu_requested.emit(),
		"quit": func(): quit_requested.emit(),
		"graphics_quality": func(level: String): graphics_quality_requested.emit(level),
		"restart": func(): restart_requested.emit(),
	})
	pause_backdrop = pause_ui["backdrop"] as ColorRect
	pause_panel = pause_ui["panel"] as PanelContainer

	var over_ui: Dictionary = HudMenusBuilder.build_game_over_menu(self, {
		"restart": func(): restart_requested.emit(),
		"game_over_main_menu": func(): game_over_main_menu_requested.emit(),
	})
	game_over_panel = over_ui["panel"] as PanelContainer
	game_over_stats = over_ui["stats"] as Label

func _process(delta: float) -> void:
	if _reticle_overlays != null:
		_reticle_overlays.step(delta)
	if _status_bar != null:
		_status_bar.step(delta)
	if is_instance_valid(_combat_widgets):
		_combat_widgets.step_timers(delta)

func update_compass(yaw_rad: float) -> void:
	if _status_bar != null:
		_status_bar.update_compass(yaw_rad)

func set_leopard_driving_mode(driving: bool) -> void:
	if is_instance_valid(_weapon_shop_menu):
		_weapon_shop_menu.set_leopard_driving_mode(driving)

func refresh_flak88_ammo_shop(stock: Dictionary, active_ammo: String, current_coins: int) -> void:
	if is_instance_valid(_weapon_shop_menu):
		_weapon_shop_menu.refresh_flak88_ammo_shop(stock, active_ammo, current_coins)

func refresh_leopard_ammo_shop(stock: Dictionary, active_ammo: String, current_coins: int) -> void:
	if is_instance_valid(_weapon_shop_menu):
		_weapon_shop_menu.refresh_leopard_ammo_shop(stock, active_ammo, current_coins)

func update_hp(cur: float, maximum: float) -> void:
	if _status_bar != null:
		_status_bar.update_hp(cur, maximum)

func update_coins(coins: int) -> void:
	if _status_bar != null:
		_status_bar.update_coins(coins)

func update_weapon(w: Dictionary) -> void:
	var weapon_id: String = _status_bar.update_weapon(w) if _status_bar != null else str(w.get("id", ""))
	if is_instance_valid(_weapon_shop_menu):
		_weapon_shop_menu.set_active_weapon_id(weapon_id)
	if _reticle_overlays != null:
		_reticle_overlays.set_weapon_ads_mode(weapon_id)

func refresh_weapon_grid(weapons: Array[Dictionary], active_idx: int) -> void:
	if is_instance_valid(_weapon_shop_menu):
		_weapon_shop_menu.refresh_weapon_grid(weapons, active_idx)

func update_tactical_hint(message: String) -> void:
	if is_instance_valid(_weapon_shop_menu):
		_weapon_shop_menu.update_tactical_hint(message)

func update_phase(phase_name: String) -> void:
	if _status_bar != null:
		_status_bar.update_phase(phase_name)

func refresh_upgrade_buttons(upgrades: Dictionary, costs: Dictionary) -> void:
	if is_instance_valid(_weapon_shop_menu):
		_weapon_shop_menu.refresh_upgrade_buttons(upgrades, costs)

func update_wave(wave: int, remaining: int) -> void:
	if _status_bar != null:
		_status_bar.update_wave(wave, remaining)

func update_ai_assist_status(enabled: bool) -> void:
	if _status_bar != null:
		_status_bar.update_ai_assist_badge(enabled)
	if is_instance_valid(_weapon_shop_menu):
		_weapon_shop_menu.update_ai_assist_button(enabled)

func update_timer(seconds: float) -> void:
	if _status_bar != null:
		_status_bar.update_timer(seconds)

func show_hitmarker(is_kill: bool) -> void:
	if _reticle_overlays != null:
		_reticle_overlays.show_hitmarker(is_kill)

func flash_damage() -> void:
	if _reticle_overlays != null:
		_reticle_overlays.flash_damage()

func show_banner(msg: String, duration: float = 2.6) -> void:
	if _status_bar != null:
		_status_bar.show_banner(msg, duration)

func set_zoomed(state: bool) -> void:
	if _reticle_overlays != null:
		_reticle_overlays.set_zoomed(state)

func set_dual_aa_ads_blend(blend: float) -> void:
	if _reticle_overlays != null:
		_reticle_overlays.set_dual_aa_ads_blend(blend)

func update_scope_range(distance: float) -> void:
	if _reticle_overlays != null:
		_reticle_overlays.update_scope_range(distance)

func update_crosshair(spread: float, zoomed: bool = false) -> void:
	if _reticle_overlays != null:
		_reticle_overlays.update_crosshair(spread, zoomed)

func set_weapon_menu_visible(vis: bool) -> void:
	if is_instance_valid(_weapon_shop_menu):
		_weapon_shop_menu.visible = vis
		if vis:
			_weapon_shop_menu.update_shop_panel_visibility()
	if is_instance_valid(crosshair_root):
		crosshair_root.visible = not vis

func set_pause_visible(vis: bool) -> void:
	pause_backdrop.visible = vis
	pause_panel.visible = vis
	if is_instance_valid(crosshair_root):
		crosshair_root.visible = not vis

func show_game_over(wave: int, kills: int, score: int, record_score: int = 0, lifetime_kills: int = 0) -> void:
	game_over_stats.text = "Bertahan sampai Wave %d\nKill sesi ini: %d\nSkor Akhir: %d\nRekor Skor: %d\nTotal Kill Sepanjang Waktu: %d" % [wave, kills, score, record_score, lifetime_kills]
	game_over_panel.visible = true
	if is_instance_valid(crosshair_root):
		crosshair_root.visible = false

func show_directional_damage(source_world_pos: Vector3) -> void:
	if is_instance_valid(_combat_widgets):
		_combat_widgets.show_directional_damage(source_world_pos)

func update_damage_indicator_yaw(yaw_rad: float) -> void:
	if is_instance_valid(_combat_widgets):
		_combat_widgets.update_damage_indicator_yaw(yaw_rad)

func update_boss_bar(visible_state: bool, boss_title: String = "", cur_hp: float = 0.0, max_hp_val: float = 100.0) -> void:
	if is_instance_valid(_combat_widgets):
		_combat_widgets.update_boss_bar(visible_state, boss_title, cur_hp, max_hp_val)

func show_combo(combo_count: int) -> void:
	if is_instance_valid(_combat_widgets):
		_combat_widgets.show_combo(combo_count)

func push_killfeed(text_line: String, tint: Color = Color(0.88, 0.98, 0.86)) -> void:
	if is_instance_valid(_combat_widgets):
		_combat_widgets.push_killfeed(text_line, tint)
