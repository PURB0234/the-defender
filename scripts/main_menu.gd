extends CanvasLayer

signal start_requested()
signal graphics_quality_requested(level: String)
signal quit_requested()

var quality_option: OptionButton

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 20

func setup(current_quality: String = "HIGH") -> void:
	var backdrop := ColorRect.new()
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.color = Color(0.015, 0.035, 0.028, 0.88)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(backdrop)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(440, 0)
	panel.add_theme_stylebox_override("panel", _panel_style())
	center.add_child(panel)

	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 16)
	panel.add_child(content)

	var eyebrow := Label.new()
	eyebrow.text = "BUNKER DEFENSE OPERATIONS"
	eyebrow.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	eyebrow.add_theme_font_size_override("font_size", 13)
	eyebrow.add_theme_color_override("font_color", Color(0.55, 0.88, 0.65))
	content.add_child(eyebrow)

	var title := Label.new()
	title.text = "THE LAST DEFENDER"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 34)
	title.add_theme_color_override("font_color", Color(0.9, 1.0, 0.9))
	content.add_child(title)

	var subtitle := Label.new()
	subtitle.text = "PERTAHANKAN BUNKER. BERTAHAN DI SETIAP WAVE."
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.add_theme_font_size_override("font_size", 11)
	subtitle.add_theme_color_override("font_color", Color(0.68, 0.78, 0.69))
	content.add_child(subtitle)

	var separator := HSeparator.new()
	content.add_child(separator)

	var start_button := Button.new()
	start_button.text = "MULAI PERMAINAN"
	start_button.custom_minimum_size = Vector2(0, 52)
	start_button.add_theme_font_size_override("font_size", 17)
	start_button.pressed.connect(func(): start_requested.emit())
	content.add_child(start_button)

	var quality_label := Label.new()
	quality_label.text = "KUALITAS GRAFIS"
	quality_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	quality_label.add_theme_color_override("font_color", Color(0.78, 0.9, 0.8))
	content.add_child(quality_label)

	quality_option = OptionButton.new()
	quality_option.custom_minimum_size = Vector2(0, 40)
	quality_option.add_item("LOW")
	quality_option.add_item("MEDIUM")
	quality_option.add_item("HIGH")
	var selected := ["LOW", "MEDIUM", "HIGH"].find(current_quality.to_upper())
	quality_option.select(maxi(0, selected))
	quality_option.item_selected.connect(func(index: int):
		graphics_quality_requested.emit(quality_option.get_item_text(index))
	)
	content.add_child(quality_option)

	var quit_button := Button.new()
	quit_button.text = "KELUAR"
	quit_button.custom_minimum_size = Vector2(0, 44)
	quit_button.pressed.connect(func(): quit_requested.emit())
	content.add_child(quit_button)

	var footer := Label.new()
	footer.text = "WASD bergerak  |  Mouse membidik  |  ESC jeda"
	footer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	footer.add_theme_font_size_override("font_size", 10)
	footer.add_theme_color_override("font_color", Color(0.55, 0.66, 0.57))
	content.add_child(footer)

func _panel_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.045, 0.085, 0.065, 0.98)
	style.border_color = Color(0.32, 0.68, 0.42, 0.95)
	style.set_border_width_all(2)
	style.set_corner_radius_all(12)
	style.content_margin_left = 34
	style.content_margin_right = 34
	style.content_margin_top = 30
	style.content_margin_bottom = 30
	return style
