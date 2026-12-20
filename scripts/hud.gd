extends CanvasLayer

# ==============================================================================
# HUD UTAMA THE LAST DEFENDER 3D (CLEAN 4-UNIT MODULAR ARCHITECTURE)
# [1] Flakvierling 38 | [2] Dual AA-Cannon | [3] Flak 88 | [T] Leopard 2A7A1
# ==============================================================================

const RadarScript = preload("res://scripts/hud/widgets/radar.gd")
const Flak88AmmoData = preload("res://scripts/flak88_ammo_data.gd")
const LeopardAmmoData = preload("res://scripts/leopard_ammo_data.gd")
const HudStyle = preload("res://scripts/hud/hud_style.gd")
const UnitAmmoShopPanel = preload("res://scripts/hud/shops/unit_ammo_shop_panel.gd")
const HudMenusBuilder = preload("res://scripts/hud/menus/hud_menus_builder.gd")
const HudCombatWidgets = preload("res://scripts/hud/widgets/hud_combat_widgets.gd")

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

var radar: Control
var hp_bar: ProgressBar
var hp_label: Label
var coin_label: Label
var ammo_label: Label
var weapon_name_label: Label
var wave_label: Label
var timer_label: Label
var phase_label: Label
var tactical_hint_label: Label
var compass_label: Label
var rangefinder_label: Label
var crosshair_parts: Array[ColorRect] = []
var _crosshair_gap: float = 14.0
var _target_crosshair_gap: float = 14.0
var upgrade_buttons: Array[Button] = []
var banner_label: Label

var crosshair_root: Control
var hitmarker_label: Label
var zoom_overlay: ColorRect
var damage_flash: ColorRect

var weapon_menu_panel: PanelContainer
var weapon_menu_buttons: Array[Button] = []
var weapon_menu_icons: Array[TextureRect] = []
var weapon_menu_names: Array[Label] = []
var weapon_menu_ammo: Array[Label] = []
var weapon_menu_fallbacks: Array[Label] = []
var active_weapon_icon: TextureRect
var active_weapon_fallback: Label
var weapon_strip_icons: Array[TextureRect] = []
var ammo_buy_btn: Button

var _flak88_shop_panel: UnitAmmoShopPanel
var _leopard_shop_panel: UnitAmmoShopPanel
var _is_driving_leopard_mode: bool = false
var _last_active_weapon_idx: int = 0
var _last_active_weapon_id: String = "flakvierling_38"

var pause_panel: PanelContainer
var pause_backdrop: ColorRect
var game_over_panel: PanelContainer
var game_over_stats: Label
var _combat_widgets: HudCombatWidgets

var _hitmarker_timer: float = 0.0
var _banner_timer: float = 0.0
var _damage_flash_alpha: float = 0.0
var _dual_aa_ads_blend: float = 0.0
var _dual_aa_crosshair_alpha: float = 1.0
var _dual_aa_ads_mode: bool = false
var _flak_38_ads_mode: bool = false
var _zoomed_state: bool = false

var ai_assist_badge: PanelContainer
var ai_assist_label: Label
var ai_assist_menu_btn: Button

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_overlays()
	_build_top_hud()
	_build_crosshair()
	_build_compass()
	_combat_widgets = HudCombatWidgets.new()
	add_child(_combat_widgets)
	_build_controls_hint()
	_build_weapon_grid_menu()

	var pause_ui := HudMenusBuilder.build_pause_menu(self, {
		"resume": func(): resume_requested.emit(),
		"main_menu": func(): main_menu_requested.emit(),
		"quit": func(): quit_requested.emit(),
		"graphics_quality": func(level: String): graphics_quality_requested.emit(level),
		"restart": func(): restart_requested.emit(),
	})
	pause_backdrop = pause_ui["backdrop"] as ColorRect
	pause_panel = pause_ui["panel"] as PanelContainer

	var over_ui := HudMenusBuilder.build_game_over_menu(self, {
		"restart": func(): restart_requested.emit(),
		"game_over_main_menu": func(): game_over_main_menu_requested.emit(),
	})
	game_over_panel = over_ui["panel"] as PanelContainer
	game_over_stats = over_ui["stats"] as Label

func _process(delta: float) -> void:
	var ads_t := _dual_aa_ads_blend
	if _flak_38_ads_mode:
		_dual_aa_crosshair_alpha = 1.0 - clampf(ads_t * 1.4, 0.0, 1.0)
	elif _dual_aa_ads_mode:
		var fade_t := clampf((ads_t - 0.15) / 0.30, 0.0, 1.0)
		fade_t = fade_t * fade_t * (3.0 - 2.0 * fade_t)
		_dual_aa_crosshair_alpha = 1.0 - fade_t
	else:
		_dual_aa_crosshair_alpha = 1.0
	_refresh_crosshair_alpha()

	if _hitmarker_timer > 0.0:
		_hitmarker_timer -= delta
		if _hitmarker_timer <= 0.0:
			hitmarker_label.visible = false

	if _banner_timer > 0.0:
		_banner_timer -= delta
		if _banner_timer <= 0.0:
			banner_label.visible = false

	if _damage_flash_alpha > 0.0:
		_damage_flash_alpha = maxf(0.0, _damage_flash_alpha - delta * 2.2)
		damage_flash.color = Color(0.85, 0.08, 0.05, _damage_flash_alpha)

	if is_instance_valid(_combat_widgets):
		_combat_widgets.step_timers(delta)

func _build_overlays() -> void:
	zoom_overlay = ColorRect.new()
	zoom_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	zoom_overlay.color = Color(0.04, 0.14, 0.07, 0.10)
	zoom_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	zoom_overlay.visible = false
	add_child(zoom_overlay)

	var edges: Array[Vector4] = [Vector4(0, 0, 1, 0.10), Vector4(0, 0.90, 1, 0.10), Vector4(0, 0, 0.12, 1), Vector4(0.88, 0, 0.12, 1)]
	for edge: Vector4 in edges:
		var shade := ColorRect.new()
		shade.anchor_left = edge.x
		shade.anchor_top = edge.y
		shade.anchor_right = edge.x + edge.z
		shade.anchor_bottom = edge.y + edge.w
		shade.color = Color(0.01, 0.02, 0.015, 0.88)
		shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
		zoom_overlay.add_child(shade)

	var scope_h := ColorRect.new()
	scope_h.set_anchors_preset(Control.PRESET_CENTER)
	scope_h.position = Vector2(-110, -1)
	scope_h.size = Vector2(220, 2)
	scope_h.color = Color(0.72, 0.92, 0.72, 0.78)
	scope_h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	zoom_overlay.add_child(scope_h)

	var scope_v := ColorRect.new()
	scope_v.set_anchors_preset(Control.PRESET_CENTER)
	scope_v.position = Vector2(-1, -110)
	scope_v.size = Vector2(2, 220)
	scope_v.color = Color(0.72, 0.92, 0.72, 0.78)
	scope_v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	zoom_overlay.add_child(scope_v)

	for dot_index in range(-3, 4):
		var mil_dot := ColorRect.new()
		mil_dot.set_anchors_preset(Control.PRESET_CENTER)
		mil_dot.position = Vector2(float(dot_index) * 18.0 - 1.5, -1.5)
		mil_dot.size = Vector2(3, 3)
		mil_dot.color = Color(0.72, 0.96, 0.72, 0.82)
		mil_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		zoom_overlay.add_child(mil_dot)

	rangefinder_label = Label.new()
	rangefinder_label.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	rangefinder_label.position = Vector2(-110, -56)
	rangefinder_label.size = Vector2(220, 28)
	rangefinder_label.text = "RANGE  |  MIL-DOT  |  000m"
	rangefinder_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rangefinder_label.add_theme_color_override("font_color", Color(0.78, 1.0, 0.78))
	rangefinder_label.add_theme_font_size_override("font_size", 13)
	rangefinder_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	zoom_overlay.add_child(rangefinder_label)

	damage_flash = ColorRect.new()
	damage_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	damage_flash.color = Color(0.85, 0.08, 0.05, 0.0)
	damage_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(damage_flash)

func _build_top_hud() -> void:
	var left_box := VBoxContainer.new()
	left_box.position = Vector2(20, 16)
	left_box.add_theme_constant_override("separation", 6)
	add_child(left_box)

	var hp_row := HBoxContainer.new()
	left_box.add_child(hp_row)

	hp_bar = ProgressBar.new()
	hp_bar.custom_minimum_size = Vector2(260, 24)
	hp_bar.max_value = 100.0
	hp_bar.value = 100.0
	hp_bar.show_percentage = false
	hp_bar.add_theme_stylebox_override("background", HudStyle.make_box_style(Color(0.12, 0.14, 0.12, 0.85), Color(0.42, 0.85, 0.45)))
	hp_bar.add_theme_stylebox_override("fill", HudStyle.make_box_style(Color(0.82, 0.16, 0.16, 0.95), Color(0.95, 0.3, 0.3), 0))
	hp_row.add_child(hp_bar)

	hp_label = Label.new()
	hp_label.text = "  100 / 100 HP"
	hp_label.add_theme_font_size_override("font_size", 16)
	hp_label.add_theme_color_override("font_color", Color(1.0, 0.92, 0.92))
	hp_label.add_theme_constant_override("outline_size", 3)
	hp_label.add_theme_color_override("font_outline_color", Color(0.02, 0.04, 0.03, 0.90))
	hp_row.add_child(hp_label)

	var info_panel := PanelContainer.new()
	info_panel.add_theme_stylebox_override("panel", HudStyle.make_box_style(Color(0.10, 0.18, 0.13, 0.78), Color(0.36, 0.82, 0.46)))
	left_box.add_child(info_panel)

	var info_row := HBoxContainer.new()
	info_row.add_theme_constant_override("separation", 18)
	info_panel.add_child(info_row)

	coin_label = Label.new()
	coin_label.text = "KOIN: 000350"
	coin_label.add_theme_font_size_override("font_size", 18)
	coin_label.add_theme_color_override("font_color", Color(1.0, 0.86, 0.25))
	info_row.add_child(coin_label)

	active_weapon_icon = TextureRect.new()
	active_weapon_icon.custom_minimum_size = Vector2(56, 56)
	active_weapon_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	active_weapon_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	active_weapon_icon.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	active_weapon_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info_row.add_child(active_weapon_icon)

	active_weapon_fallback = Label.new()
	active_weapon_fallback.custom_minimum_size = Vector2(56, 56)
	active_weapon_fallback.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	active_weapon_fallback.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	active_weapon_fallback.add_theme_font_size_override("font_size", 14)
	active_weapon_fallback.add_theme_color_override("font_color", Color(0.82, 1.0, 0.84))
	active_weapon_fallback.visible = false
	info_row.add_child(active_weapon_fallback)

	weapon_name_label = Label.new()
	weapon_name_label.text = "[1] FLAKVIERLING 38"
	weapon_name_label.add_theme_font_size_override("font_size", 18)
	weapon_name_label.add_theme_color_override("font_color", Color(0.55, 1.0, 0.62))
	info_row.add_child(weapon_name_label)

	ammo_label = Label.new()
	ammo_label.text = "320"
	ammo_label.add_theme_font_size_override("font_size", 18)
	ammo_label.add_theme_color_override("font_color", Color(0.95, 1.0, 0.95))
	info_row.add_child(ammo_label)

	wave_label = Label.new()
	wave_label.text = "WAVE 1  |  MUSUH TERSISA: 0"
	wave_label.add_theme_font_size_override("font_size", 15)
	wave_label.add_theme_color_override("font_color", Color(0.85, 0.96, 0.88))
	wave_label.add_theme_constant_override("outline_size", 3)
	wave_label.add_theme_color_override("font_outline_color", Color(0.02, 0.04, 0.03, 0.90))
	left_box.add_child(wave_label)

	ai_assist_badge = PanelContainer.new()
	ai_assist_badge.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	ai_assist_badge.add_theme_stylebox_override("panel", HudStyle.make_box_style(Color(0.08, 0.20, 0.12, 0.82), Color(0.36, 0.90, 0.48), 1, 5))
	left_box.add_child(ai_assist_badge)

	ai_assist_label = Label.new()
	ai_assist_label.text = "[H] BANTUAN AI FLAKVIERLING 38: ON"
	ai_assist_label.add_theme_font_size_override("font_size", 12)
	ai_assist_label.add_theme_color_override("font_color", Color(0.55, 1.0, 0.65))
	ai_assist_badge.add_child(ai_assist_label)

	var radar_holder := VBoxContainer.new()
	radar_holder.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	radar_holder.offset_left = -182
	radar_holder.offset_top = 16
	radar_holder.offset_right = -16
	radar_holder.offset_bottom = 212
	add_child(radar_holder)

	radar = RadarScript.new()
	radar.custom_minimum_size = Vector2(166, 166)
	radar_holder.add_child(radar)

	timer_label = Label.new()
	timer_label.text = "00:00"
	timer_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	timer_label.add_theme_font_size_override("font_size", 16)
	timer_label.add_theme_color_override("font_color", Color(1.0, 0.88, 0.35))
	timer_label.add_theme_constant_override("outline_size", 3)
	timer_label.add_theme_color_override("font_outline_color", Color(0.02, 0.04, 0.03, 0.90))
	radar_holder.add_child(timer_label)

	phase_label = Label.new()
	phase_label.text = "DAY OPERATIONS"
	phase_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	phase_label.add_theme_font_size_override("font_size", 13)
	phase_label.add_theme_color_override("font_color", Color(0.75, 1.0, 0.78))
	phase_label.add_theme_constant_override("outline_size", 3)
	phase_label.add_theme_color_override("font_outline_color", Color(0.02, 0.04, 0.03, 0.90))
	radar_holder.add_child(phase_label)

	banner_label = Label.new()
	banner_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	banner_label.offset_left = -260
	banner_label.offset_top = 86
	banner_label.offset_right = 260
	banner_label.offset_bottom = 136
	banner_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner_label.add_theme_font_size_override("font_size", 30)
	banner_label.add_theme_color_override("font_color", Color(1.0, 0.92, 0.38))
	banner_label.visible = false
	add_child(banner_label)

func _build_crosshair() -> void:
	crosshair_root = Control.new()
	crosshair_root.set_anchors_preset(Control.PRESET_CENTER)
	crosshair_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(crosshair_root)

	var ch_color := Color(0.35, 1.0, 0.45, 0.92)
	crosshair_parts.append(_add_ch_rect(Vector2(-14, -1), Vector2(9, 2), ch_color))
	crosshair_parts.append(_add_ch_rect(Vector2(5, -1), Vector2(9, 2), ch_color))
	crosshair_parts.append(_add_ch_rect(Vector2(-1, -14), Vector2(2, 9), ch_color))
	crosshair_parts.append(_add_ch_rect(Vector2(-1, 5), Vector2(2, 9), ch_color))
	crosshair_parts.append(_add_ch_rect(Vector2(-1.5, -1.5), Vector2(3, 3), Color(1.0, 0.25, 0.2, 0.95)))

	hitmarker_label = Label.new()
	hitmarker_label.text = "X"
	hitmarker_label.position = Vector2(-9, -15)
	hitmarker_label.add_theme_font_size_override("font_size", 24)
	hitmarker_label.add_theme_color_override("font_color", Color(1.0, 0.25, 0.2))
	hitmarker_label.visible = false
	crosshair_root.add_child(hitmarker_label)

func _add_ch_rect(pos: Vector2, sz: Vector2, c: Color) -> ColorRect:
	var r := ColorRect.new()
	r.position = pos
	r.size = sz
	r.color = c
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	crosshair_root.add_child(r)
	return r

func _build_compass() -> void:
	compass_label = Label.new()
	compass_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	compass_label.position = Vector2(-190, 20)
	compass_label.size = Vector2(380, 28)
	compass_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	compass_label.text = "W  |  NW  |  N  |  NE  |  E"
	compass_label.add_theme_font_size_override("font_size", 15)
	compass_label.add_theme_color_override("font_color", Color(0.75, 1.0, 0.78, 0.92))
	compass_label.add_theme_constant_override("outline_size", 3)
	compass_label.add_theme_color_override("font_outline_color", Color(0.02, 0.04, 0.03, 0.90))
	compass_label.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.9))
	compass_label.add_theme_constant_override("shadow_offset_x", 1)
	compass_label.add_theme_constant_override("shadow_offset_y", 1)
	add_child(compass_label)

func update_compass(yaw_rad: float) -> void:
	if compass_label == null:
		return
	var degrees := wrapf(rad_to_deg(yaw_rad), 0.0, 360.0)
	var cardinals: Array[String] = ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]
	var index := int(round(degrees / 45.0)) % 8
	compass_label.text = "%s   %s   [%s %03d°]   %s   %s" % [cardinals[(index + 6) % 8], cardinals[(index + 7) % 8], cardinals[index], int(degrees), cardinals[(index + 1) % 8], cardinals[(index + 2) % 8]]

func _build_controls_hint() -> void:
	var hint := Label.new()
	hint.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	hint.offset_left = 18
	hint.offset_top = -24
	hint.offset_right = 1040
	hint.offset_bottom = -4
	hint.text = "[Mouse] Bidik 360°  |  [Klik Kiri] Tembak  |  [Klik Kanan] Zoom  |  [1-3 / Scroll] Senjata  |  [T] Tank Leopard  |  [H] AI Flak38  |  [TAB] Toko  |  [ESC] Pause"
	hint.add_theme_font_size_override("font_size", 13)
	hint.add_theme_color_override("font_color", Color(0.86, 0.94, 0.86, 0.85))
	hint.add_theme_constant_override("outline_size", 2)
	hint.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.85))
	add_child(hint)

	var strip_backing := PanelContainer.new()
	strip_backing.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	strip_backing.offset_left = -108
	strip_backing.offset_top = -106
	strip_backing.offset_right = 108
	strip_backing.offset_bottom = -28
	strip_backing.add_theme_stylebox_override("panel", HudStyle.make_box_style(Color(0.05, 0.08, 0.06, 0.58), Color(0.22, 0.30, 0.24, 0.42), 1, 6))
	strip_backing.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(strip_backing)

	var strip := HBoxContainer.new()
	strip.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	strip.offset_left = -96
	strip.offset_top = -98
	strip.offset_right = 96
	strip.offset_bottom = -36
	strip.alignment = BoxContainer.ALIGNMENT_CENTER
	strip.add_theme_constant_override("separation", 14)
	strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(strip)

	for i in range(ACTIVE_WEAPON_IDS.size()):
		var wid: String = ACTIVE_WEAPON_IDS[i]
		var cell := VBoxContainer.new()
		cell.add_theme_constant_override("separation", 1)
		cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
		strip.add_child(cell)

		var key_label := Label.new()
		key_label.text = str(i + 1)
		key_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		key_label.add_theme_font_size_override("font_size", 10)
		key_label.add_theme_color_override("font_color", Color(0.82, 1.0, 0.84, 0.72))
		cell.add_child(key_label)

		var icon := TextureRect.new()
		icon.custom_minimum_size = Vector2(44, 40)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		icon.texture = HudStyle.load_weapon_icon(wid)
		icon.modulate = Color(1.0, 1.0, 1.0, 0.62)
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cell.add_child(icon)

		var fallback_label := Label.new()
		fallback_label.text = "88" if wid == "flak88_station" else ""
		fallback_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		fallback_label.add_theme_font_size_override("font_size", 8)
		fallback_label.add_theme_color_override("font_color", Color(0.82, 0.92, 0.84, 0.72))
		fallback_label.visible = icon.texture == null
		cell.add_child(fallback_label)
		weapon_strip_icons.append(icon)

func _build_weapon_grid_menu() -> void:
	weapon_menu_panel = PanelContainer.new()
	weapon_menu_panel.set_anchors_preset(Control.PRESET_CENTER)
	weapon_menu_panel.offset_left = -350
	weapon_menu_panel.offset_top = -180
	weapon_menu_panel.offset_right = 350
	weapon_menu_panel.offset_bottom = 180
	weapon_menu_panel.add_theme_stylebox_override("panel", HudStyle.make_box_style(Color(0.09, 0.17, 0.14, 0.88), Color(0.42, 0.90, 0.60), 2, 12))
	weapon_menu_panel.visible = false
	add_child(weapon_menu_panel)

	var menu_split := HBoxContainer.new()
	menu_split.add_theme_constant_override("separation", 14)
	weapon_menu_panel.add_child(menu_split)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	menu_split.add_child(vbox)

	var title := Label.new()
	title.text = "ARSENAL & DUKUNGAN BUNKER  (Tekan TAB untuk kembali)"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 18)
	title.add_theme_color_override("font_color", Color(0.75, 1.0, 0.82))
	vbox.add_child(title)

	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	vbox.add_child(grid)

	for i in range(ACTIVE_WEAPON_IDS.size()):
		var wid: String = ACTIVE_WEAPON_IDS[i]
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(152, 96)
		btn.text = ""
		btn.clip_contents = true
		btn.add_theme_stylebox_override("normal", HudStyle.make_box_style(Color(0.14, 0.24, 0.20, 0.92), Color(0.38, 0.72, 0.55), 2, 8))
		btn.add_theme_stylebox_override("hover", HudStyle.make_box_style(Color(0.20, 0.36, 0.28, 0.98), Color(0.60, 1.0, 0.75), 2, 8))
		var idx := i
		btn.pressed.connect(func(): weapon_button_selected.emit(idx))

		var card := Control.new()
		card.set_anchors_preset(Control.PRESET_FULL_RECT)
		card.mouse_filter = Control.MOUSE_FILTER_IGNORE
		btn.add_child(card)

		var hotkey := Label.new()
		hotkey.text = "[%d]" % (idx + 1)
		hotkey.position = Vector2(7, 4)
		hotkey.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hotkey.add_theme_font_size_override("font_size", 11)
		hotkey.add_theme_color_override("font_color", Color(0.82, 1.0, 0.84, 0.9))
		card.add_child(hotkey)

		var icon := TextureRect.new()
		icon.set_anchors_preset(Control.PRESET_CENTER)
		icon.offset_left = -27
		icon.offset_top = -34
		icon.offset_right = 27
		icon.offset_bottom = 20
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		icon.texture = HudStyle.load_weapon_icon(wid)
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.add_child(icon)

		var fallback := Label.new()
		fallback.text = "88" if wid == "flak88_station" else ""
		fallback.set_anchors_preset(Control.PRESET_CENTER)
		fallback.offset_left = -24
		fallback.offset_top = -26
		fallback.offset_right = 24
		fallback.offset_bottom = 12
		fallback.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		fallback.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		fallback.mouse_filter = Control.MOUSE_FILTER_IGNORE
		fallback.add_theme_font_size_override("font_size", 23)
		fallback.add_theme_color_override("font_color", Color(0.82, 0.92, 0.84, 0.9))
		fallback.visible = icon.texture == null
		card.add_child(fallback)

		var weapon_title := Label.new()
		weapon_title.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
		weapon_title.offset_left = 5
		weapon_title.offset_top = -34
		weapon_title.offset_right = -5
		weapon_title.offset_bottom = -18
		weapon_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		weapon_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
		weapon_title.add_theme_font_size_override("font_size", 12)
		weapon_title.add_theme_color_override("font_color", Color(0.94, 1.0, 0.94))
		card.add_child(weapon_title)

		var weapon_ammo := Label.new()
		weapon_ammo.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
		weapon_ammo.offset_left = 5
		weapon_ammo.offset_top = -18
		weapon_ammo.offset_right = -5
		weapon_ammo.offset_bottom = -2
		weapon_ammo.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		weapon_ammo.mouse_filter = Control.MOUSE_FILTER_IGNORE
		weapon_ammo.add_theme_font_size_override("font_size", 10)
		weapon_ammo.add_theme_color_override("font_color", Color(0.72, 0.88, 0.76))
		card.add_child(weapon_ammo)

		btn.mouse_entered.connect(func(): _animate_card(btn, Vector2(1.035, 1.035)))
		btn.mouse_exited.connect(func(): _animate_card(btn, Vector2.ONE))
		grid.add_child(btn)
		weapon_menu_buttons.append(btn)
		weapon_menu_icons.append(icon)
		weapon_menu_names.append(weapon_title)
		weapon_menu_ammo.append(weapon_ammo)
		weapon_menu_fallbacks.append(fallback)

	var repair_btn := Button.new()
	repair_btn.custom_minimum_size = Vector2(152, 96)
	repair_btn.text = ""
	repair_btn.add_theme_stylebox_override("normal", HudStyle.make_box_style(Color(0.18, 0.26, 0.14, 0.92), Color(0.55, 0.95, 0.45), 2, 8))
	repair_btn.add_theme_stylebox_override("hover", HudStyle.make_box_style(Color(0.26, 0.40, 0.20, 0.98), Color(0.75, 1.0, 0.65), 2, 8))
	repair_btn.pressed.connect(func(): repair_bunker_requested.emit())

	var repair_icon := TextureRect.new()
	repair_icon.set_anchors_preset(Control.PRESET_CENTER)
	repair_icon.offset_left = -26
	repair_icon.offset_top = -34
	repair_icon.offset_right = 26
	repair_icon.offset_bottom = 18
	repair_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	repair_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	repair_icon.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	repair_icon.texture = HudStyle.load_action_icon("repair")
	repair_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	repair_btn.add_child(repair_icon)

	var repair_text := Label.new()
	repair_text.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	repair_text.offset_left = 4
	repair_text.offset_top = -34
	repair_text.offset_right = -4
	repair_text.offset_bottom = -3
	repair_text.text = "REPAIR BUNKER
+35 HP | 250 KOIN"
	repair_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	repair_text.add_theme_font_size_override("font_size", 11)
	repair_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	repair_btn.add_child(repair_text)
	grid.add_child(repair_btn)

	ammo_buy_btn = Button.new()
	ammo_buy_btn.custom_minimum_size = Vector2(180, 48)
	ammo_buy_btn.text = "ISI AMUNISI"
	ammo_buy_btn.icon = HudStyle.load_action_icon("ammo")
	ammo_buy_btn.add_theme_stylebox_override("normal", HudStyle.make_box_style(Color(0.28, 0.22, 0.10, 0.92), Color(1.0, 0.80, 0.30), 2, 8))
	ammo_buy_btn.add_theme_stylebox_override("hover", HudStyle.make_box_style(Color(0.40, 0.32, 0.14, 0.98), Color(1.0, 0.92, 0.50), 2, 8))
	ammo_buy_btn.pressed.connect(func(): buy_ammo_requested.emit(-1))

	var action_row := HBoxContainer.new()
	action_row.alignment = BoxContainer.ALIGNMENT_CENTER
	action_row.add_theme_constant_override("separation", 8)
	action_row.add_child(ammo_buy_btn)
	vbox.add_child(action_row)

	ai_assist_menu_btn = Button.new()
	ai_assist_menu_btn.custom_minimum_size = Vector2(215, 48)
	ai_assist_menu_btn.text = "BANTUAN AI FLAKVIERLING 38: ON
(Atau Tekan [H])"
	ai_assist_menu_btn.add_theme_font_size_override("font_size", 11)
	ai_assist_menu_btn.add_theme_stylebox_override("normal", HudStyle.make_box_style(Color(0.10, 0.26, 0.16, 0.94), Color(0.40, 0.95, 0.55), 2, 8))
	ai_assist_menu_btn.add_theme_stylebox_override("hover", HudStyle.make_box_style(Color(0.16, 0.36, 0.22, 0.98), Color(0.62, 1.0, 0.72), 2, 8))
	ai_assist_menu_btn.pressed.connect(func(): ai_assist_toggle_requested.emit())
	action_row.add_child(ai_assist_menu_btn)

	tactical_hint_label = Label.new()
	tactical_hint_label.text = "Tip: Gunakan [3] Flak 88 (155mm BONUS) atau [T] Leopard 2A7A1 untuk menghancurkan Tank & Helikopter!"
	tactical_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tactical_hint_label.add_theme_font_size_override("font_size", 12)
	tactical_hint_label.add_theme_color_override("font_color", Color(0.82, 0.92, 0.84))
	vbox.add_child(tactical_hint_label)

	var upgrade_row := HBoxContainer.new()
	upgrade_row.alignment = BoxContainer.ALIGNMENT_CENTER
	upgrade_row.add_theme_constant_override("separation", 8)
	vbox.add_child(upgrade_row)
	var upgrade_ids: Array[String] = ["bunker_armor", "weapon_damage"]
	for upgrade_id: String in upgrade_ids:
		var upgrade_key := upgrade_id
		var upgrade_btn := Button.new()
		upgrade_btn.custom_minimum_size = Vector2(220, 44)
		upgrade_btn.add_theme_font_size_override("font_size", 12)
		upgrade_btn.pressed.connect(func(): upgrade_requested.emit(upgrade_key))
		upgrade_row.add_child(upgrade_btn)
		upgrade_buttons.append(upgrade_btn)

	_flak88_shop_panel = UnitAmmoShopPanel.new()
	menu_split.add_child(_flak88_shop_panel)
	_flak88_shop_panel.build_shop({
		"ammo_data": Flak88AmmoData,
		"ammo_order": Flak88AmmoData.AMMO_ORDER,
		"slider_max": Flak88AmmoData.SHOP_SLIDER_MAX,
		"title": "TOKO AMUNISI 8.8 CM FLAK 36",
		"subtitle": "Peluru Tunggal 155mm BONUS  •  Geser slider (0-200) lalu BELI",
		"title_font_size": 15,
		"icon_size": 34,
		"default_qty": 100,
		"fallback_badge": "155",
		"panel_bg": Color(0.06, 0.12, 0.10, 0.94),
		"panel_border": Color(0.95, 0.78, 0.30),
		"card_bg": Color(0.10, 0.18, 0.15, 0.92),
		"title_color": Color(1.0, 0.88, 0.38),
		"subtitle_color": Color(0.76, 0.90, 0.80),
		"desc_color": Color(0.74, 0.86, 0.78),
		"buy_all_bg": Color(0.28, 0.22, 0.08, 0.96),
		"buy_all_border": Color(1.0, 0.84, 0.30),
	})
	_flak88_shop_panel.buy_single_requested.connect(func(aid: String, qty: int): buy_flak88_ammo_requested.emit(aid, qty))
	_flak88_shop_panel.buy_batch_requested.connect(func(orders: Dictionary): buy_flak88_ammo_batch_requested.emit(orders))

	_leopard_shop_panel = UnitAmmoShopPanel.new()
	menu_split.add_child(_leopard_shop_panel)
	_leopard_shop_panel.build_shop({
		"ammo_data": LeopardAmmoData,
		"ammo_order": LeopardAmmoData.AMMO_ORDER,
		"slider_max": LeopardAmmoData.SHOP_SLIDER_MAX,
		"title": "TOKO AMUNISI LEOPARD 2A7A1 (120MM)",
		"subtitle": "Geser slider (0-200) lalu klik BELI  |  [E] Ganti Peluru Tank",
		"title_font_size": 14,
		"icon_size": 30,
		"default_qty": 80,
		"panel_bg": Color(0.06, 0.11, 0.14, 0.94),
		"panel_border": Color(0.45, 0.86, 1.0),
		"card_bg": Color(0.09, 0.16, 0.18, 0.92),
		"title_color": Color(0.55, 0.92, 1.0),
		"subtitle_color": Color(0.76, 0.90, 0.94),
		"desc_color": Color(0.74, 0.86, 0.88),
		"buy_all_bg": Color(0.14, 0.26, 0.34, 0.96),
		"buy_all_border": Color(0.45, 0.88, 1.0),
	})
	_leopard_shop_panel.buy_single_requested.connect(func(aid: String, qty: int): buy_leopard_ammo_requested.emit(aid, qty))
	_leopard_shop_panel.buy_batch_requested.connect(func(orders: Dictionary): buy_leopard_ammo_batch_requested.emit(orders))

func set_leopard_driving_mode(driving: bool) -> void:
	_is_driving_leopard_mode = driving
	_update_shop_panel_visibility()

func _update_shop_panel_visibility() -> void:
	var show_leopard := _is_driving_leopard_mode
	var show_flak88 := (not show_leopard) and (_last_active_weapon_id == "flak88_station")
	if is_instance_valid(_flak88_shop_panel):
		_flak88_shop_panel.visible = show_flak88
	if is_instance_valid(_leopard_shop_panel):
		_leopard_shop_panel.visible = show_leopard
	if is_instance_valid(ammo_buy_btn):
		ammo_buy_btn.visible = (not show_flak88) and (not show_leopard)
	var side_open := show_flak88 or show_leopard
	if is_instance_valid(weapon_menu_panel):
		weapon_menu_panel.offset_left = -545 if side_open else -350
		weapon_menu_panel.offset_right = 545 if side_open else 350
		weapon_menu_panel.offset_top = -255 if show_leopard else (-205 if show_flak88 else -180)
		weapon_menu_panel.offset_bottom = 255 if show_leopard else (205 if show_flak88 else 180)

func refresh_flak88_ammo_shop(stock: Dictionary, active_ammo: String, current_coins: int) -> void:
	if is_instance_valid(_flak88_shop_panel):
		_flak88_shop_panel.refresh_shop(stock, active_ammo, current_coins)

func refresh_leopard_ammo_shop(stock: Dictionary, active_ammo: String, current_coins: int) -> void:
	if is_instance_valid(_leopard_shop_panel):
		_leopard_shop_panel.refresh_shop(stock, active_ammo, current_coins)

func update_hp(cur: float, maximum: float) -> void:
	hp_bar.max_value = maximum
	hp_bar.value = cur
	hp_label.text = "  %d / %d HP" % [int(ceilf(cur)), int(maximum)]

func update_coins(coins: int) -> void:
	coin_label.text = "KOIN: %06d" % coins

func update_weapon(w: Dictionary) -> void:
	var weapon_id := str(w.get("id", ""))
	_last_active_weapon_id = weapon_id
	weapon_name_label.text = "[%d] %s" % [int(w.get("key", 1)), str(w.get("name", ""))]
	var ammo_value := "INF" if int(w["ammo"]) < 0 else str(int(w["ammo"]))
	ammo_label.text = ("%s [155mm BONUS]" % ammo_value) if weapon_id == "flak88_station" else ammo_value
	_dual_aa_ads_mode = weapon_id == "dual_autocannon"
	_flak_38_ads_mode = weapon_id == "flakvierling_38"
	if not _dual_aa_ads_mode:
		_dual_aa_crosshair_alpha = 1.0
	_refresh_crosshair_alpha()
	active_weapon_icon.texture = HudStyle.load_weapon_icon(weapon_id)
	active_weapon_icon.visible = active_weapon_icon.texture != null
	active_weapon_fallback.text = weapon_id.to_upper().substr(0, 3)
	active_weapon_fallback.visible = active_weapon_icon.texture == null
	for i in range(weapon_strip_icons.size()):
		weapon_strip_icons[i].modulate = Color.WHITE if i == int(w.get("key", 1)) - 1 else Color(1.0, 1.0, 1.0, 0.48)

func refresh_weapon_grid(weapons: Array[Dictionary], active_idx: int) -> void:
	_last_active_weapon_idx = active_idx
	if active_idx >= 0 and active_idx < weapons.size():
		_last_active_weapon_id = str(weapons[active_idx].get("id", ""))
	for i in range(mini(weapons.size(), weapon_menu_buttons.size())):
		var w: Dictionary = weapons[i]
		var wid := str(w.get("id", ""))
		var ammo_str := "INF" if int(w["ammo"]) < 0 else str(int(w["ammo"]))
		var cost_str := "155mm BONUS" if wid == "flak88_station" else ("Gratis" if int(w["cost_ammo"]) == 0 else ("+%d: %d Koin" % [int(w["ammo_pack"]), int(w["cost_ammo"])]))
		weapon_menu_names[i].text = str(w["name"])
		weapon_menu_ammo[i].text = "%s  |  %s" % [ammo_str, cost_str]
		weapon_menu_icons[i].texture = HudStyle.load_weapon_icon(wid)
		weapon_menu_fallbacks[i].text = "88" if wid == "flak88_station" else ""
		weapon_menu_fallbacks[i].visible = weapon_menu_icons[i].texture == null
		if i == active_idx:
			weapon_menu_buttons[i].add_theme_stylebox_override("normal", HudStyle.make_box_style(Color(0.18, 0.42, 0.32, 0.96), Color(0.55, 1.0, 0.72), 3, 8))
		else:
			weapon_menu_buttons[i].add_theme_stylebox_override("normal", HudStyle.make_box_style(Color(0.12, 0.22, 0.18, 0.90), Color(0.35, 0.65, 0.48), 2, 8))

	_update_shop_panel_visibility()

	var is_flak88_selected := _last_active_weapon_id == "flak88_station"
	if ammo_buy_btn and active_idx >= 0 and active_idx < weapons.size() and not is_flak88_selected:
		var aw: Dictionary = weapons[active_idx]
		if int(aw["cost_ammo"]) <= 0:
			ammo_buy_btn.text = "ISI AMUNISI
%s
(Tak Terbatas)" % str(aw["name"])
		else:
			ammo_buy_btn.text = "ISI AMUNISI
+%d %s
(%d Koin)" % [int(aw["ammo_pack"]), str(aw["name"]), int(aw["cost_ammo"])]

func update_tactical_hint(message: String) -> void:
	if tactical_hint_label:
		tactical_hint_label.text = message

func update_phase(phase_name: String) -> void:
	if phase_label:
		phase_label.text = phase_name + " OPERATIONS"

func refresh_upgrade_buttons(upgrades: Dictionary, costs: Dictionary) -> void:
	var ids: Array[String] = ["bunker_armor", "weapon_damage"]
	for i in range(mini(ids.size(), upgrade_buttons.size())):
		var upgrade_id: String = ids[i]
		var level := int(upgrades.get(upgrade_id, 0))
		var cost := int(costs.get(upgrade_id, -1))
		var cost_text := "MAX LEVEL" if cost < 0 else "%d COINS" % cost
		upgrade_buttons[i].text = "%s  LV.%d/%d
%s" % [upgrade_id.replace("_", " ").to_upper(), level, 5, cost_text]

func update_wave(wave: int, remaining: int) -> void:
	wave_label.text = "WAVE %d  |  MUSUH TERSISA: %d" % [wave, remaining]

func update_ai_assist_status(enabled: bool) -> void:
	var state_text := "ON" if enabled else "OFF"
	if is_instance_valid(ai_assist_label):
		ai_assist_label.text = "[H] BANTUAN AI FLAKVIERLING 38: %s" % state_text
		ai_assist_label.add_theme_color_override("font_color", Color(0.55, 1.0, 0.65) if enabled else Color(1.0, 0.45, 0.38))
	if is_instance_valid(ai_assist_badge):
		var bg := Color(0.08, 0.20, 0.12, 0.82) if enabled else Color(0.22, 0.08, 0.08, 0.82)
		var border := Color(0.36, 0.90, 0.48) if enabled else Color(0.92, 0.32, 0.28)
		ai_assist_badge.add_theme_stylebox_override("panel", HudStyle.make_box_style(bg, border, 1, 5))
	if is_instance_valid(ai_assist_menu_btn):
		ai_assist_menu_btn.text = "BANTUAN AI FLAKVIERLING 38: %s
(Atau Tekan [H])" % state_text
		var btn_bg := Color(0.10, 0.26, 0.16, 0.94) if enabled else Color(0.28, 0.10, 0.10, 0.94)
		var btn_border := Color(0.40, 0.95, 0.55) if enabled else Color(0.95, 0.35, 0.30)
		ai_assist_menu_btn.add_theme_stylebox_override("normal", HudStyle.make_box_style(btn_bg, btn_border, 2, 8))

func update_timer(seconds: float) -> void:
	var mins := int(seconds) / 60
	var secs := int(seconds) % 60
	timer_label.text = "%02d:%02d" % [mins, secs]

func show_hitmarker(is_kill: bool) -> void:
	hitmarker_label.visible = true
	hitmarker_label.add_theme_color_override("font_color", Color(1.0, 0.2, 0.15) if is_kill else Color(1.0, 1.0, 1.0))
	_hitmarker_timer = 0.14 if is_kill else 0.08

func flash_damage() -> void:
	_damage_flash_alpha = 0.42

func show_banner(msg: String, duration: float = 2.6) -> void:
	banner_label.text = msg
	banner_label.visible = true
	_banner_timer = duration

func set_zoomed(state: bool) -> void:
	_zoomed_state = state
	if not is_instance_valid(zoom_overlay):
		return
	zoom_overlay.visible = false if _dual_aa_ads_blend > 0.001 else state

func set_dual_aa_ads_blend(blend: float) -> void:
	_dual_aa_ads_blend = clampf(blend, 0.0, 1.0)
	if is_instance_valid(zoom_overlay):
		if _dual_aa_ads_blend > 0.001:
			zoom_overlay.visible = false
		else:
			set_zoomed(_zoomed_state)

func update_scope_range(distance: float) -> void:
	if rangefinder_label:
		rangefinder_label.text = "RANGE  |  MIL-DOT  |  %03dm" % int(round(distance))

func _refresh_crosshair_alpha() -> void:
	if is_instance_valid(crosshair_root):
		crosshair_root.modulate = Color(1.0, 1.0, 1.0, 1.0)
	for part in crosshair_parts:
		if is_instance_valid(part):
			part.modulate = Color(1.0, 1.0, 1.0, _dual_aa_crosshair_alpha)

func update_crosshair(spread: float, zoomed: bool = false) -> void:
	_refresh_crosshair_alpha()
	_target_crosshair_gap = 7.0 if zoomed else clampf(10.0 + spread, 10.0, 34.0)
	_crosshair_gap = lerpf(_crosshair_gap, _target_crosshair_gap, 0.28)
	if crosshair_parts.size() >= 4:
		crosshair_parts[0].position = Vector2(-_crosshair_gap - 9.0, -1.0)
		crosshair_parts[1].position = Vector2(_crosshair_gap, -1.0)
		crosshair_parts[2].position = Vector2(-1.0, -_crosshair_gap - 9.0)
		crosshair_parts[3].position = Vector2(-1.0, _crosshair_gap)

func set_weapon_menu_visible(vis: bool) -> void:
	weapon_menu_panel.visible = vis
	if vis:
		_update_shop_panel_visibility()
	crosshair_root.visible = not vis

func set_pause_visible(vis: bool) -> void:
	pause_backdrop.visible = vis
	pause_panel.visible = vis
	crosshair_root.visible = not vis

func show_game_over(wave: int, kills: int, score: int, record_score: int = 0, lifetime_kills: int = 0) -> void:
	game_over_stats.text = "Bertahan sampai Wave %d
Kill sesi ini: %d
Skor Akhir: %d
Rekor Skor: %d
Total Kill Sepanjang Waktu: %d" % [wave, kills, score, record_score, lifetime_kills]
	game_over_panel.visible = true
	crosshair_root.visible = false

func _animate_card(card: Control, target_scale: Vector2) -> void:
	var tween := create_tween()
	tween.tween_property(card, "scale", target_scale, 0.10).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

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
