extends CanvasLayer

const MapPresets = preload("res://scripts/world/map_presets.gd")
const DayNightScript = preload("res://scripts/world/day_night_manager.gd")

signal start_requested()
signal resume_requested()
signal graphics_quality_requested(level: String)
signal map_selected(map_id: String)
signal time_selected(phase_name: String)
signal quit_requested()

var quality_option: OptionButton
var map_option: OptionButton
var time_option: OptionButton
var _selected_map_id: String = "AIRFIELD"
var _start_button: Button
var _resume_button: Button

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 20

func setup(current_quality: String = "MEDIUM", current_map: String = "AIRFIELD", current_time: String = "DAY") -> void:
	_selected_map_id = MapPresets.normalize_id(current_map)
	# Latar semi-transparan agar pemain bisa melihat pratinjau map & waktu secara langsung
	var backdrop := ColorRect.new()
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.color = Color(0.015, 0.025, 0.020, 0.46)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(backdrop)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(570, 0)
	panel.add_theme_stylebox_override("panel", _panel_style())
	center.add_child(panel)

	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 11)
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
	title.add_theme_color_override("font_color", Color(0.92, 1.0, 0.92))
	content.add_child(title)

	var subtitle := Label.new()
	subtitle.text = "PERTAHANKAN BUNKER. BERTAHAN DI SETIAP WAVE."
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.add_theme_font_size_override("font_size", 11)
	subtitle.add_theme_color_override("font_color", Color(0.68, 0.78, 0.69))
	content.add_child(subtitle)

	var separator := HSeparator.new()
	content.add_child(separator)

	_resume_button = Button.new()
	_resume_button.text = "LANJUTKAN GAME"
	_resume_button.custom_minimum_size = Vector2(0, 48)
	_resume_button.add_theme_font_size_override("font_size", 17)
	_resume_button.pressed.connect(func(): resume_requested.emit())
	_resume_button.visible = false
	content.add_child(_resume_button)

	_start_button = Button.new()
	_start_button.text = "MULAI PERMAINAN"
	_start_button.custom_minimum_size = Vector2(0, 48)
	_start_button.add_theme_font_size_override("font_size", 17)
	_start_button.pressed.connect(func(): start_requested.emit())
	content.add_child(_start_button)


	var map_heading := Label.new()
	map_heading.text = "PILIH MEDAN OPERASI"
	map_heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	map_heading.add_theme_color_override("font_color", Color(0.84, 0.94, 0.78))
	content.add_child(map_heading)
	var map_cards := HBoxContainer.new()
	map_cards.alignment = BoxContainer.ALIGNMENT_CENTER
	map_cards.add_theme_constant_override("separation", 12)
	content.add_child(map_cards)
	_add_map_card(map_cards, "MAINLAND DEFENSE", "Pertahanan daratan utama", "res://assets/icons/map_mainland.png", "AIRFIELD")
	_add_map_card(map_cards, "BEACHHEAD ASSAULT", "Serangan amfibi dari laut", "res://assets/icons/map_beachhead.png", "BEACHHEAD")

	# Pilihan Map / Medan Tempur
	var map_label := Label.new()
	map_label.text = "MAP DARATAN LAINNYA / LEGACY"
	map_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	map_label.add_theme_color_override("font_color", Color(0.84, 0.94, 0.78))
	content.add_child(map_label)

	map_option = OptionButton.new()
	map_option.custom_minimum_size = Vector2(0, 36)
	var display_names := MapPresets.get_display_names()
	for name_str in display_names:
		map_option.add_item(name_str)
	var map_idx := MapPresets.MAP_ORDER.find(_selected_map_id)
	map_option.select(maxi(0, map_idx))
	map_option.item_selected.connect(func(index: int):
		if index >= 0 and index < MapPresets.MAP_ORDER.size():
			_selected_map_id = MapPresets.MAP_ORDER[index]
			map_selected.emit(_selected_map_id)
	)
	content.add_child(map_option)

	# Pilihan Waktu / Kondisi Cuaca (Tetap Sepanjang Pertandingan)
	var time_label := Label.new()
	time_label.text = "PILIH WAKTU / CUACA OPERASI"
	time_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	time_label.add_theme_color_override("font_color", Color(0.84, 0.94, 0.78))
	content.add_child(time_label)

	time_option = OptionButton.new()
	time_option.custom_minimum_size = Vector2(0, 36)
	for label_str in DayNightScript.PHASE_DISPLAY_NAMES:
		time_option.add_item(label_str)
	var time_idx := DayNightScript.PHASE_NAMES.find(DayNightScript.normalize_phase_name(current_time))
	time_option.select(maxi(0, time_idx))
	time_option.item_selected.connect(func(index: int):
		if index >= 0 and index < DayNightScript.PHASE_NAMES.size():
			time_selected.emit(DayNightScript.PHASE_NAMES[index])
	)
	content.add_child(time_option)

	var quality_label := Label.new()
	quality_label.text = "KUALITAS GRAFIS"
	quality_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	quality_label.add_theme_color_override("font_color", Color(0.78, 0.9, 0.8))
	content.add_child(quality_label)

	quality_option = OptionButton.new()
	quality_option.custom_minimum_size = Vector2(0, 36)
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
	quit_button.custom_minimum_size = Vector2(0, 40)
	quit_button.pressed.connect(func(): quit_requested.emit())
	content.add_child(quit_button)

	var footer := Label.new()
	footer.text = "Mouse bidik 360°  |  1-8 senjata  |  TAB toko & upgrade  |  ESC jeda"
	footer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	footer.add_theme_font_size_override("font_size", 10)
	footer.add_theme_color_override("font_color", Color(0.58, 0.68, 0.59))
	content.add_child(footer)


func set_active_session(active: bool) -> void:
	if is_instance_valid(_resume_button):
		_resume_button.visible = active
	if is_instance_valid(_start_button):
		_start_button.text = "MULAI BARU" if active else "MULAI PERMAINAN"

func _add_map_card(parent: HBoxContainer, title_text: String, subtitle_text: String, icon_path: String, map_id: String) -> void:
	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(245, 112)
	card.add_theme_stylebox_override("panel", _card_style(map_id == _selected_map_id))
	parent.add_child(card)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 4)
	card.add_child(stack)
	var icon := TextureRect.new()
	icon.custom_minimum_size = Vector2(220, 66)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	if ResourceLoader.exists(icon_path):
		icon.texture = load(icon_path) as Texture2D
	else:
		icon.modulate = Color(0.42, 0.55, 0.43)
	stack.add_child(icon)
	var button := Button.new()
	button.text = title_text + "\\n" + subtitle_text
	button.custom_minimum_size = Vector2(0, 42)
	button.add_theme_font_size_override("font_size", 12)
	button.pressed.connect(func(): _select_map(map_id))
	stack.add_child(button)

func _select_map(map_id: String) -> void:
	_selected_map_id = MapPresets.normalize_id(map_id)
	if is_instance_valid(map_option):
		var index := MapPresets.MAP_ORDER.find(_selected_map_id)
		if index >= 0:
			map_option.select(index)
	map_selected.emit(_selected_map_id)

func _card_style(selected: bool) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.07, 0.12, 0.08, 0.96)
	style.border_color = Color(0.42, 0.90, 0.52, 1.0) if selected else Color(0.24, 0.42, 0.29, 0.95)
	style.set_border_width_all(2 if selected else 1)
	style.set_corner_radius_all(8)
	style.content_margin_left = 8
	style.content_margin_right = 8
	style.content_margin_top = 8
	style.content_margin_bottom = 8
	return style

func _panel_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.04, 0.075, 0.055, 0.94)
	style.border_color = Color(0.32, 0.68, 0.42, 0.95)
	style.set_border_width_all(2)
	style.set_corner_radius_all(12)
	style.content_margin_left = 34
	style.content_margin_right = 34
	style.content_margin_top = 24
	style.content_margin_bottom = 24
	return style
