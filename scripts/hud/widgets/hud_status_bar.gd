extends RefCounted

# ==============================================================================
# HUD WIDGET — TOP STATUS BAR, RADAR, COMPASS, BANNER & WEAPON QUICK-STRIP
# ==============================================================================

const RadarScript = preload("res://scripts/hud/widgets/radar.gd")
const HudStyle = preload("res://scripts/hud/hud_style.gd")

var radar: Control
var hp_bar: ProgressBar
var hp_label: Label
var coin_label: Label
var ammo_label: Label
var weapon_name_label: Label
var wave_label: Label
var timer_label: Label
var phase_label: Label
var compass_label: Label
var banner_label: Label
var active_weapon_icon: TextureRect
var active_weapon_fallback: Label
var weapon_strip_icons: Array[TextureRect] = []
var ai_assist_badge: PanelContainer
var ai_assist_label: Label

var _banner_timer: float = 0.0

func build_top_hud(parent: Node) -> void:
	var left_box := VBoxContainer.new()
	left_box.position = Vector2(20, 16)
	left_box.add_theme_constant_override("separation", 6)
	parent.add_child(left_box)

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
	parent.add_child(radar_holder)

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
	parent.add_child(banner_label)

func build_compass(parent: Node) -> void:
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
	parent.add_child(compass_label)

func build_controls_hint_and_strip(parent: Node, active_weapon_ids: Array[String]) -> void:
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
	parent.add_child(hint)

	var strip_backing := PanelContainer.new()
	strip_backing.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	strip_backing.offset_left = -108
	strip_backing.offset_top = -106
	strip_backing.offset_right = 108
	strip_backing.offset_bottom = -28
	strip_backing.add_theme_stylebox_override("panel", HudStyle.make_box_style(Color(0.05, 0.08, 0.06, 0.58), Color(0.22, 0.30, 0.24, 0.42), 1, 6))
	strip_backing.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(strip_backing)

	var strip := HBoxContainer.new()
	strip.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	strip.offset_left = -96
	strip.offset_top = -98
	strip.offset_right = 96
	strip.offset_bottom = -36
	strip.alignment = BoxContainer.ALIGNMENT_CENTER
	strip.add_theme_constant_override("separation", 14)
	strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(strip)

	for i in range(active_weapon_ids.size()):
		var wid: String = active_weapon_ids[i]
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

func step(delta: float) -> void:
	if _banner_timer > 0.0:
		_banner_timer -= delta
		if _banner_timer <= 0.0 and is_instance_valid(banner_label):
			banner_label.visible = false

func update_compass(yaw_rad: float) -> void:
	if not is_instance_valid(compass_label):
		return
	var degrees: float = wrapf(rad_to_deg(yaw_rad), 0.0, 360.0)
	var cardinals: Array[String] = ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]
	var index: int = int(round(degrees / 45.0)) % 8
	compass_label.text = "%s   %s   [%s %03d°]   %s   %s" % [
		cardinals[(index + 6) % 8],
		cardinals[(index + 7) % 8],
		cardinals[index],
		int(degrees),
		cardinals[(index + 1) % 8],
		cardinals[(index + 2) % 8],
	]

func update_hp(cur: float, maximum: float) -> void:
	hp_bar.max_value = maximum
	hp_bar.value = cur
	hp_label.text = "  %d / %d HP" % [int(ceilf(cur)), int(maximum)]

func update_coins(coins: int) -> void:
	coin_label.text = "KOIN: %06d" % coins

func update_weapon(w: Dictionary) -> String:
	var weapon_id: String = str(w.get("id", ""))
	var weapon_key: int = int(w.get("key", 1))
	weapon_name_label.text = "[%d] %s" % [weapon_key, str(w.get("name", ""))]
	var ammo_value: String = "INF" if int(w["ammo"]) < 0 else str(int(w["ammo"]))
	ammo_label.text = ("%s [155mm BONUS]" % ammo_value) if weapon_id == "flak88_station" else ammo_value
	active_weapon_icon.texture = HudStyle.load_weapon_icon(weapon_id)
	active_weapon_icon.visible = active_weapon_icon.texture != null
	active_weapon_fallback.text = weapon_id.to_upper().substr(0, 3)
	active_weapon_fallback.visible = active_weapon_icon.texture == null
	for i in range(weapon_strip_icons.size()):
		weapon_strip_icons[i].modulate = Color.WHITE if i == weapon_key - 1 else Color(1.0, 1.0, 1.0, 0.48)
	return weapon_id

func update_phase(phase_name: String) -> void:
	if is_instance_valid(phase_label):
		phase_label.text = phase_name + " OPERATIONS"

func update_wave(wave: int, remaining: int) -> void:
	wave_label.text = "WAVE %d  |  MUSUH TERSISA: %d" % [wave, remaining]

func update_ai_assist_badge(enabled: bool) -> void:
	var state_text: String = "ON" if enabled else "OFF"
	if is_instance_valid(ai_assist_label):
		ai_assist_label.text = "[H] BANTUAN AI FLAKVIERLING 38: %s" % state_text
		ai_assist_label.add_theme_color_override("font_color", Color(0.55, 1.0, 0.65) if enabled else Color(1.0, 0.45, 0.38))
	if is_instance_valid(ai_assist_badge):
		var bg := Color(0.08, 0.20, 0.12, 0.82) if enabled else Color(0.22, 0.08, 0.08, 0.82)
		var border := Color(0.36, 0.90, 0.48) if enabled else Color(0.92, 0.32, 0.28)
		ai_assist_badge.add_theme_stylebox_override("panel", HudStyle.make_box_style(bg, border, 1, 5))

func update_timer(seconds: float) -> void:
	var mins: int = int(seconds) / 60
	var secs: int = int(seconds) % 60
	timer_label.text = "%02d:%02d" % [mins, secs]

func show_banner(msg: String, duration: float = 2.6) -> void:
	banner_label.text = msg
	banner_label.visible = true
	_banner_timer = duration
