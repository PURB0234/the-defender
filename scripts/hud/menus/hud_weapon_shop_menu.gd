extends PanelContainer

# ==============================================================================
# HUD MENU — ARSENAL, UPGRADE, REPAIR & TOKO AMUNISI FLAK 88 / LEOPARD 2A7A1
# ==============================================================================

const Flak88AmmoData = preload("res://scripts/weapons/flak_88/config/flak88_ammo_data.gd")
const LeopardAmmoData = preload("res://scripts/leopard/config/leopard_ammo_data.gd")
const HudStyle = preload("res://scripts/hud/hud_style.gd")
const UnitAmmoShopPanel = preload("res://scripts/hud/shops/unit_ammo_shop_panel.gd")

signal weapon_button_selected(index: int)
signal buy_ammo_requested(index: int)
signal buy_flak88_ammo_requested(ammo_id: String, quantity: int)
signal buy_flak88_ammo_batch_requested(orders: Dictionary)
signal buy_leopard_ammo_requested(ammo_id: String, quantity: int)
signal buy_leopard_ammo_batch_requested(orders: Dictionary)
signal repair_bunker_requested()
signal upgrade_requested(upgrade_id: String)
signal ai_assist_toggle_requested()

var weapon_menu_buttons: Array[Button] = []
var weapon_menu_icons: Array[TextureRect] = []
var weapon_menu_names: Array[Label] = []
var weapon_menu_ammo: Array[Label] = []
var weapon_menu_fallbacks: Array[Label] = []
var upgrade_buttons: Array[Button] = []
var ammo_buy_btn: Button
var ai_assist_menu_btn: Button
var tactical_hint_label: Label

var _flak88_shop_panel: UnitAmmoShopPanel
var _leopard_shop_panel: UnitAmmoShopPanel
var _is_driving_leopard_mode: bool = false
var _last_active_weapon_idx: int = 0
var _last_active_weapon_id: String = "flakvierling_38"

func build(active_weapon_ids: Array[String]) -> void:
	set_anchors_preset(Control.PRESET_CENTER)
	offset_left = -350
	offset_top = -180
	offset_right = 350
	offset_bottom = 180
	add_theme_stylebox_override("panel", HudStyle.make_box_style(Color(0.09, 0.17, 0.14, 0.88), Color(0.42, 0.90, 0.60), 2, 12))
	visible = false

	var menu_split := HBoxContainer.new()
	menu_split.add_theme_constant_override("separation", 14)
	add_child(menu_split)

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

	for i in range(active_weapon_ids.size()):
		var wid: String = active_weapon_ids[i]
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(152, 96)
		btn.text = ""
		btn.clip_contents = true
		btn.add_theme_stylebox_override("normal", HudStyle.make_box_style(Color(0.14, 0.24, 0.20, 0.92), Color(0.38, 0.72, 0.55), 2, 8))
		btn.add_theme_stylebox_override("hover", HudStyle.make_box_style(Color(0.20, 0.36, 0.28, 0.98), Color(0.60, 1.0, 0.75), 2, 8))
		var idx: int = i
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
	repair_text.text = "REPAIR BUNKER\n+35 HP | 250 KOIN"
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
	ai_assist_menu_btn.text = "BANTUAN AI FLAKVIERLING 38: ON\n(Atau Tekan [H])"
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
		var upgrade_key: String = upgrade_id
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

func set_active_weapon_id(weapon_id: String) -> void:
	_last_active_weapon_id = weapon_id

func set_leopard_driving_mode(driving: bool) -> void:
	_is_driving_leopard_mode = driving
	update_shop_panel_visibility()

func update_shop_panel_visibility() -> void:
	var show_leopard: bool = _is_driving_leopard_mode
	var show_flak88: bool = (not show_leopard) and (_last_active_weapon_id == "flak88_station")
	if is_instance_valid(_flak88_shop_panel):
		_flak88_shop_panel.visible = show_flak88
	if is_instance_valid(_leopard_shop_panel):
		_leopard_shop_panel.visible = show_leopard
	if is_instance_valid(ammo_buy_btn):
		ammo_buy_btn.visible = (not show_flak88) and (not show_leopard)
	var side_open: bool = show_flak88 or show_leopard
	offset_left = -545 if side_open else -350
	offset_right = 545 if side_open else 350
	offset_top = -255 if show_leopard else (-205 if show_flak88 else -180)
	offset_bottom = 255 if show_leopard else (205 if show_flak88 else 180)

func refresh_flak88_ammo_shop(stock: Dictionary, active_ammo: String, current_coins: int) -> void:
	if is_instance_valid(_flak88_shop_panel):
		_flak88_shop_panel.refresh_shop(stock, active_ammo, current_coins)

func refresh_leopard_ammo_shop(stock: Dictionary, active_ammo: String, current_coins: int) -> void:
	if is_instance_valid(_leopard_shop_panel):
		_leopard_shop_panel.refresh_shop(stock, active_ammo, current_coins)

func refresh_weapon_grid(weapons: Array[Dictionary], active_idx: int) -> void:
	_last_active_weapon_idx = active_idx
	if active_idx >= 0 and active_idx < weapons.size():
		_last_active_weapon_id = str(weapons[active_idx].get("id", ""))
	for i in range(mini(weapons.size(), weapon_menu_buttons.size())):
		var w: Dictionary = weapons[i]
		var wid: String = str(w.get("id", ""))
		var ammo_str: String = "INF" if int(w["ammo"]) < 0 else str(int(w["ammo"]))
		var cost_str: String = "155mm BONUS" if wid == "flak88_station" else ("Gratis" if int(w["cost_ammo"]) == 0 else ("+%d: %d Koin" % [int(w["ammo_pack"]), int(w["cost_ammo"])]))
		weapon_menu_names[i].text = str(w["name"])
		weapon_menu_ammo[i].text = "%s  |  %s" % [ammo_str, cost_str]
		weapon_menu_icons[i].texture = HudStyle.load_weapon_icon(wid)
		weapon_menu_fallbacks[i].text = "88" if wid == "flak88_station" else ""
		weapon_menu_fallbacks[i].visible = weapon_menu_icons[i].texture == null
		if i == active_idx:
			weapon_menu_buttons[i].add_theme_stylebox_override("normal", HudStyle.make_box_style(Color(0.18, 0.42, 0.32, 0.96), Color(0.55, 1.0, 0.72), 3, 8))
		else:
			weapon_menu_buttons[i].add_theme_stylebox_override("normal", HudStyle.make_box_style(Color(0.12, 0.22, 0.18, 0.90), Color(0.35, 0.65, 0.48), 2, 8))

	update_shop_panel_visibility()

	var is_flak88_selected: bool = _last_active_weapon_id == "flak88_station"
	if is_instance_valid(ammo_buy_btn) and active_idx >= 0 and active_idx < weapons.size() and not is_flak88_selected:
		var aw: Dictionary = weapons[active_idx]
		if int(aw["cost_ammo"]) <= 0:
			ammo_buy_btn.text = "ISI AMUNISI\n%s\n(Tak Terbatas)" % str(aw["name"])
		else:
			ammo_buy_btn.text = "ISI AMUNISI\n+%d %s\n(%d Koin)" % [int(aw["ammo_pack"]), str(aw["name"]), int(aw["cost_ammo"])]

func update_tactical_hint(message: String) -> void:
	if is_instance_valid(tactical_hint_label):
		tactical_hint_label.text = message

func refresh_upgrade_buttons(upgrades: Dictionary, costs: Dictionary) -> void:
	var ids: Array[String] = ["bunker_armor", "weapon_damage"]
	for i in range(mini(ids.size(), upgrade_buttons.size())):
		var upgrade_id: String = ids[i]
		var level: int = int(upgrades.get(upgrade_id, 0))
		var cost: int = int(costs.get(upgrade_id, -1))
		var cost_text: String = "MAX LEVEL" if cost < 0 else "%d COINS" % cost
		upgrade_buttons[i].text = "%s  LV.%d/%d\n%s" % [upgrade_id.replace("_", " ").to_upper(), level, 5, cost_text]

func update_ai_assist_button(enabled: bool) -> void:
	var state_text: String = "ON" if enabled else "OFF"
	if is_instance_valid(ai_assist_menu_btn):
		ai_assist_menu_btn.text = "BANTUAN AI FLAKVIERLING 38: %s\n(Atau Tekan [H])" % state_text
		var btn_bg := Color(0.10, 0.26, 0.16, 0.94) if enabled else Color(0.28, 0.10, 0.10, 0.94)
		var btn_border := Color(0.40, 0.95, 0.55) if enabled else Color(0.95, 0.35, 0.30)
		ai_assist_menu_btn.add_theme_stylebox_override("normal", HudStyle.make_box_style(btn_bg, btn_border, 2, 8))

func _animate_card(card: Control, target_scale: Vector2) -> void:
	var tween := create_tween()
	tween.tween_property(card, "scale", target_scale, 0.10).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
