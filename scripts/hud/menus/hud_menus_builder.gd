extends RefCounted

# ==============================================================================
# HUD MENUS BUILDER — PAUSE MENU & GAME OVER MENU
# ==============================================================================

const HudStyle = preload("res://scripts/hud/hud_style.gd")

static func build_pause_menu(parent: Node, callbacks: Dictionary) -> Dictionary:
	var pause_backdrop := ColorRect.new()
	pause_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	pause_backdrop.color = Color(0.01, 0.02, 0.018, 0.68)
	pause_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	pause_backdrop.visible = false
	parent.add_child(pause_backdrop)

	var pause_panel := PanelContainer.new()
	pause_panel.set_anchors_preset(Control.PRESET_CENTER)
	pause_panel.offset_left = -170
	pause_panel.offset_top = -190
	pause_panel.offset_right = 190
	pause_panel.offset_bottom = 190
	pause_panel.add_theme_stylebox_override("panel", HudStyle.make_box_style(Color(0.08, 0.12, 0.10, 0.94), Color(0.45, 0.9, 0.55), 2, 10))
	pause_panel.visible = false
	parent.add_child(pause_panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 14)
	pause_panel.add_child(vb)

	var lbl := Label.new()
	lbl.text = "GAME DIJEDA"
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 24)
	vb.add_child(lbl)

	var btn_resume := Button.new()
	btn_resume.text = "LANJUTKAN (ESC)"
	btn_resume.custom_minimum_size = Vector2(0, 44)
	btn_resume.pressed.connect(callbacks["resume"] as Callable)
	vb.add_child(btn_resume)

	var btn_main_menu := Button.new()
	btn_main_menu.text = "MENU UTAMA"
	btn_main_menu.custom_minimum_size = Vector2(0, 44)
	btn_main_menu.pressed.connect(callbacks["main_menu"] as Callable)
	vb.add_child(btn_main_menu)

	var btn_quit := Button.new()
	btn_quit.text = "KELUAR GAME"
	btn_quit.custom_minimum_size = Vector2(0, 44)
	btn_quit.pressed.connect(callbacks["quit"] as Callable)
	vb.add_child(btn_quit)

	var quality_label := Label.new()
	quality_label.text = "KUALITAS GRAFIS"
	quality_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(quality_label)

	var quality_option := OptionButton.new()
	quality_option.add_item("Low")
	quality_option.add_item("Medium")
	quality_option.add_item("High")
	quality_option.select(2)
	var quality_cb: Callable = callbacks["graphics_quality"] as Callable
	quality_option.item_selected.connect(func(index: int): quality_cb.call(quality_option.get_item_text(index)))
	vb.add_child(quality_option)

	var btn_restart := Button.new()
	btn_restart.text = "ULANGI MISI"
	btn_restart.custom_minimum_size = Vector2(0, 44)
	btn_restart.pressed.connect(callbacks["restart"] as Callable)
	vb.add_child(btn_restart)

	return {"backdrop": pause_backdrop, "panel": pause_panel}

static func build_game_over_menu(parent: Node, callbacks: Dictionary) -> Dictionary:
	var game_over_panel := PanelContainer.new()
	game_over_panel.set_anchors_preset(Control.PRESET_CENTER)
	game_over_panel.offset_left = -220
	game_over_panel.offset_top = -130
	game_over_panel.offset_right = 220
	game_over_panel.offset_bottom = 130
	game_over_panel.add_theme_stylebox_override("panel", HudStyle.make_box_style(Color(0.16, 0.06, 0.06, 0.94), Color(0.95, 0.30, 0.25), 2, 10))
	game_over_panel.visible = false
	parent.add_child(game_over_panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 14)
	game_over_panel.add_child(vb)

	var lbl := Label.new()
	lbl.text = "BUNKER HANCUR - GAME OVER"
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 24)
	lbl.add_theme_color_override("font_color", Color(1.0, 0.4, 0.35))
	vb.add_child(lbl)

	var game_over_stats := Label.new()
	game_over_stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	game_over_stats.add_theme_font_size_override("font_size", 16)
	vb.add_child(game_over_stats)

	var btn_retry := Button.new()
	btn_retry.text = "MAIN LAGI"
	btn_retry.custom_minimum_size = Vector2(0, 46)
	btn_retry.pressed.connect(callbacks["restart"] as Callable)
	vb.add_child(btn_retry)

	var btn_main_menu := Button.new()
	btn_main_menu.text = "MENU UTAMA"
	btn_main_menu.custom_minimum_size = Vector2(0, 42)
	btn_main_menu.pressed.connect(callbacks["game_over_main_menu"] as Callable)
	vb.add_child(btn_main_menu)

	return {"panel": game_over_panel, "stats": game_over_stats}
