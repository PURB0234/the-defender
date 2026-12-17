extends CanvasLayer

# Antarmuka (HUD) bergaya The Last Defender:
# - Kiri atas: Bar HP merah, Koin emas, Peluru, Wave
# - Kanan atas: Radar Minimap 360 derajat + Timer
# - Tengah: Crosshair dinamis, Hitmarker, Efek Zoom
# - Overlay TAB: Menu Arsenal 8 Senjata + Tombol Beli Amunisi & Perbaiki Bunker

const RadarScript = preload("res://scripts/radar.gd")
const DamageIndicatorScript = preload("res://scripts/damage_indicator.gd")
const ICON_ROOT := "res://assets/icons/"
const WEAPON_ICON_FILES := {
	"lmg": "icon_lmg.png",
	"minigun": "icon_minigun.png",
	"cannon": "icon_cannon.png",
	"bazooka": "icon_bazooka.png",
	"missile": "icon_missile.png",
	"mortar": "icon_mortar.png",
	"pda": "icon_pda.png",
	"dual_autocannon": "icon_dual_autocannon.png",
	"flakvierling_38": "icon_dual_autocannon.png",
	"flak88_station": "icon_cannon.png"
}

signal weapon_button_selected(index: int)
signal buy_ammo_requested(index: int)
signal repair_bunker_requested()
signal restart_requested()
signal resume_requested()
signal main_menu_requested()
signal quit_requested()
signal game_over_main_menu_requested()
signal upgrade_requested(upgrade_id: String)
signal graphics_quality_requested(level: String)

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
var mortar_range_label: Label
var _mortar_mode: bool = false
var missile_clu_overlay: Control
var missile_clu_status_label: Label
var _missile_clu_active: bool = false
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
var pause_panel: PanelContainer
var pause_backdrop: ColorRect
var game_over_panel: PanelContainer
var game_over_stats: Label

var _hitmarker_timer: float = 0.0
var _banner_timer: float = 0.0
var _damage_flash_alpha: float = 0.0
var damage_indicator: Control
var boss_panel: PanelContainer
var boss_name_label: Label
var boss_hp_bar: ProgressBar
var combo_label: Label
var killfeed_box: VBoxContainer
var _killfeed_entries: Array[Dictionary] = []
var lock_box: PanelContainer
var lock_label: Label
var heat_bar: ProgressBar
var _combo_fade_timer: float = 0.0
var _dual_aa_ads_blend: float = 0.0
var _dual_aa_crosshair_alpha: float = 1.0
var _dual_aa_ads_mode: bool = false
var _flak_38_ads_mode: bool = false
var _zoomed_state: bool = false

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_overlays()
	_build_top_hud()
	_build_crosshair()
	_build_compass()
	_build_combat_widgets()
	_build_controls_hint()
	_build_weapon_grid_menu()
	_build_pause_menu()
	_build_game_over_menu()

func _process(delta: float) -> void:
	var ads_t := _dual_aa_ads_blend
	if _flak_38_ads_mode:
		_dual_aa_crosshair_alpha = 1.0 - clampf(ads_t * 1.4, 0.0, 1.0)
	elif _dual_aa_ads_mode:
		# Fade only the default + lines/center pip as the built-in 3D sight settles.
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

	if _combo_fade_timer > 0.0:
		_combo_fade_timer -= delta
		if _combo_fade_timer <= 0.0 and combo_label:
			combo_label.visible = false

	for i in range(_killfeed_entries.size() - 1, -1, -1):
		_killfeed_entries[i]["ttl"] = float(_killfeed_entries[i]["ttl"]) - delta
		if float(_killfeed_entries[i]["ttl"]) <= 0.0:
			var lbl_node: Label = _killfeed_entries[i]["node"]
			if is_instance_valid(lbl_node):
				lbl_node.queue_free()
			_killfeed_entries.remove_at(i)

func _build_overlays() -> void:
	zoom_overlay = ColorRect.new()
	zoom_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	zoom_overlay.color = Color(0.04, 0.14, 0.07, 0.10)
	zoom_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	zoom_overlay.visible = false
	add_child(zoom_overlay)
	for edge in [Vector4(0, 0, 1, 0.10), Vector4(0, 0.90, 1, 0.10), Vector4(0, 0, 0.12, 1), Vector4(0.88, 0, 0.12, 1)]:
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

	mortar_range_label = Label.new()
	mortar_range_label.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	mortar_range_label.position = Vector2(-360, -126)
	mortar_range_label.size = Vector2(720, 26)
	mortar_range_label.text = "MORTAR ARTILLERY  |  JARAK: 048m  (Mouse Atas/Bawah Atur Jarak)"
	mortar_range_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mortar_range_label.add_theme_font_size_override("font_size", 14)
	mortar_range_label.add_theme_color_override("font_color", Color(0.78, 1.0, 0.48, 0.96))
	mortar_range_label.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.95))
	mortar_range_label.add_theme_constant_override("shadow_offset_x", 1)
	mortar_range_label.add_theme_constant_override("shadow_offset_y", 1)
	mortar_range_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mortar_range_label.visible = false
	add_child(mortar_range_label)

	damage_flash = ColorRect.new()
	damage_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	damage_flash.color = Color(0.85, 0.08, 0.05, 0.0)
	damage_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(damage_flash)

	# CLU overlay: only the transparent artwork covers the 3D view.
	missile_clu_overlay = Control.new()
	missile_clu_overlay.name = "MissileCLUOverlay"
	missile_clu_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	missile_clu_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	missile_clu_overlay.z_index = 0
	missile_clu_overlay.visible = false
	add_child(missile_clu_overlay)

	var clu_texture_path := "res://assets/textures/ui/missile_clu_overlay.png"
	if ResourceLoader.exists(clu_texture_path):
		var clu_texture := TextureRect.new()
		clu_texture.name = "CLUTransparentArtwork"
		clu_texture.set_anchors_preset(Control.PRESET_FULL_RECT)
		clu_texture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		clu_texture.stretch_mode = TextureRect.STRETCH_SCALE
		clu_texture.texture = load(clu_texture_path) as Texture2D
		clu_texture.modulate = Color(1.0, 1.0, 1.0, 1.0)
		clu_texture.self_modulate = Color(1.0, 1.0, 1.0, 1.0)
		clu_texture.mouse_filter = Control.MOUSE_FILTER_IGNORE
		clu_texture.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		missile_clu_overlay.add_child(clu_texture)
	else:
		# Safe fallback: deliberately faint, never an opaque green fullscreen.
		var clu_fallback := ColorRect.new()
		clu_fallback.set_anchors_preset(Control.PRESET_FULL_RECT)
		clu_fallback.color = Color(0.04, 0.35, 0.12, 0.12)
		clu_fallback.mouse_filter = Control.MOUSE_FILTER_IGNORE
		missile_clu_overlay.add_child(clu_fallback)

	# Put the artwork behind all HUD widgets created below.
	move_child(missile_clu_overlay, 0)

	# Reticle and status are separate HUD elements, not part of the screen-covering artwork.
	var clu_reticle := Label.new()
	clu_reticle.name = "CLUSeekerReticle"
	clu_reticle.set_anchors_preset(Control.PRESET_CENTER)
	clu_reticle.position = Vector2(-28, -28)
	clu_reticle.size = Vector2(56, 56)
	clu_reticle.text = "＋"
	clu_reticle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	clu_reticle.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	clu_reticle.add_theme_font_size_override("font_size", 38)
	clu_reticle.add_theme_color_override("font_color", Color(0.68, 1.0, 0.70, 0.86))
	clu_reticle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	clu_reticle.z_index = 101
	clu_reticle.visible = false
	add_child(clu_reticle)

	missile_clu_status_label = Label.new()
	missile_clu_status_label.name = "MissileCLUStatus"
	missile_clu_status_label.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	missile_clu_status_label.position = Vector2(-260, -58)
	missile_clu_status_label.size = Vector2(520, 30)
	missile_clu_status_label.text = "CLU SEEKER: VEHICLE LOCK ONLY"
	missile_clu_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	missile_clu_status_label.add_theme_font_size_override("font_size", 17)
	missile_clu_status_label.add_theme_color_override("font_color", Color(0.68, 1.0, 0.70))
	missile_clu_status_label.add_theme_color_override("font_shadow_color", Color(0.01, 0.04, 0.02, 0.95))
	missile_clu_status_label.add_theme_constant_override("shadow_offset_x", 1)
	missile_clu_status_label.add_theme_constant_override("shadow_offset_y", 1)
	missile_clu_status_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	missile_clu_status_label.z_index = 101
	missile_clu_status_label.visible = false
	add_child(missile_clu_status_label)

func _build_top_hud() -> void:
	# Panel status Kiri Atas
	var left_box := VBoxContainer.new()
	left_box.position = Vector2(20, 16)
	left_box.add_theme_constant_override("separation", 6)
	add_child(left_box)

	# Bar HP merah
	var hp_row := HBoxContainer.new()
	left_box.add_child(hp_row)

	hp_bar = ProgressBar.new()
	hp_bar.custom_minimum_size = Vector2(260, 24)
	hp_bar.max_value = 100.0
	hp_bar.value = 100.0
	hp_bar.show_percentage = false
	hp_bar.add_theme_stylebox_override("background", _make_box_style(Color(0.12, 0.14, 0.12, 0.85), Color(0.42, 0.85, 0.45)))
	hp_bar.add_theme_stylebox_override("fill", _make_box_style(Color(0.82, 0.16, 0.16, 0.95), Color(0.95, 0.3, 0.3), 0))
	hp_row.add_child(hp_bar)

	hp_label = Label.new()
	hp_label.text = "  100 / 100 HP"
	hp_label.add_theme_font_size_override("font_size", 16)
	hp_label.add_theme_color_override("font_color", Color(1.0, 0.92, 0.92))
	hp_label.add_theme_constant_override("outline_size", 3)
	hp_label.add_theme_color_override("font_outline_color", Color(0.02, 0.04, 0.03, 0.90))
	hp_row.add_child(hp_label)

	# Baris Koin & Amunisi (gaya hijau-emas di screenshot)
	var info_panel := PanelContainer.new()
	info_panel.add_theme_stylebox_override("panel", _make_box_style(Color(0.10, 0.18, 0.13, 0.78), Color(0.36, 0.82, 0.46)))
	left_box.add_child(info_panel)

	var info_row := HBoxContainer.new()
	info_row.add_theme_constant_override("separation", 18)
	info_panel.add_child(info_row)

	coin_label = Label.new()
	coin_label.text = "KOIN: 000300"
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
	weapon_name_label.text = "[1] LMG"
	weapon_name_label.add_theme_font_size_override("font_size", 18)
	weapon_name_label.add_theme_color_override("font_color", Color(0.55, 1.0, 0.62))
	info_row.add_child(weapon_name_label)

	ammo_label = Label.new()
	ammo_label.text = "45"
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

	# Kanan Atas: Radar Minimap 360 derajat + Timer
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

	# Banner tengah atas untuk pengumuman Wave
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
	var cardinals := ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]
	var index := int(round(degrees / 45.0)) % 8
	var heading: String = cardinals[index]
	compass_label.text = "%s   %s   [%s %03d°]   %s   %s" % [cardinals[(index + 6) % 8], cardinals[(index + 7) % 8], heading, int(degrees), cardinals[(index + 1) % 8], cardinals[(index + 2) % 8]]

func _build_controls_hint() -> void:
	var hint := Label.new()
	hint.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	hint.offset_left = 18
	hint.offset_top = -24
	hint.offset_right = 880
	hint.offset_bottom = -4
	hint.text = "[Mouse] Bidik 360°  |  [Klik Kiri] Tembak  |  [Klik Kanan] Zoom  |  [1-9 / Scroll] Senjata  |  [TAB] Menu Senjata & Toko  |  [ESC] Pause"
	hint.add_theme_font_size_override("font_size", 13)
	hint.add_theme_color_override("font_color", Color(0.86, 0.94, 0.86, 0.85))
	hint.add_theme_constant_override("outline_size", 2)
	hint.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.85))
	add_child(hint)

	var strip_backing := PanelContainer.new()
	strip_backing.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	strip_backing.offset_left = -286
	strip_backing.offset_top = -106
	strip_backing.offset_right = 286
	strip_backing.offset_bottom = -28
	strip_backing.add_theme_stylebox_override("panel", _make_box_style(Color(0.05, 0.08, 0.06, 0.58), Color(0.22, 0.30, 0.24, 0.42), 1, 6))
	strip_backing.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(strip_backing)

	var strip := HBoxContainer.new()
	strip.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	strip.offset_left = -274
	strip.offset_top = -98
	strip.offset_right = 274
	strip.offset_bottom = -36
	strip.add_theme_constant_override("separation", 6)
	strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(strip)
	var strip_ids := ["lmg", "minigun", "cannon", "missile", "mortar", "pda", "dual_autocannon", "flakvierling_38", "flak88_station"]
	for i in range(strip_ids.size()):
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
		icon.texture = _load_weapon_icon(strip_ids[i])
		icon.modulate = Color(1.0, 1.0, 1.0, 0.62)
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cell.add_child(icon)
		var fallback_label := Label.new()
		fallback_label.text = "88" if strip_ids[i] == "flak88_station" else ""
		fallback_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		fallback_label.add_theme_font_size_override("font_size", 8)
		fallback_label.add_theme_color_override("font_color", Color(0.82, 0.92, 0.84, 0.72))
		fallback_label.visible = icon.texture == null
		cell.add_child(fallback_label)
		weapon_strip_icons.append(icon)

func _build_weapon_grid_menu() -> void:
	# Panel Grid 4x3 transparan hijau militer.
	weapon_menu_panel = PanelContainer.new()
	weapon_menu_panel.set_anchors_preset(Control.PRESET_CENTER)
	weapon_menu_panel.offset_left = -380
	weapon_menu_panel.offset_top = -275
	weapon_menu_panel.offset_right = 380
	weapon_menu_panel.offset_bottom = 275
	weapon_menu_panel.add_theme_stylebox_override("panel", _make_box_style(Color(0.09, 0.17, 0.14, 0.88), Color(0.42, 0.90, 0.60), 2, 12))
	weapon_menu_panel.visible = false
	add_child(weapon_menu_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	weapon_menu_panel.add_child(vbox)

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

	# 9 Slot Senjata
	for i in range(9):
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(148, 96)
		btn.text = ""
		btn.clip_contents = true
		btn.add_theme_stylebox_override("normal", _make_box_style(Color(0.14, 0.24, 0.20, 0.92), Color(0.38, 0.72, 0.55), 2, 8))
		btn.add_theme_stylebox_override("hover", _make_box_style(Color(0.20, 0.36, 0.28, 0.98), Color(0.60, 1.0, 0.75), 2, 8))
		btn.add_theme_font_size_override("font_size", 13)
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
		icon.texture = _load_weapon_icon(str(["lmg", "minigun", "cannon", "missile", "mortar", "pda", "dual_autocannon", "flakvierling_38", "flak88_station"][idx]))
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.add_child(icon)
		var fallback := Label.new()
		fallback.text = "88" if idx == 8 else ""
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

	# Slot aksi setelah sembilan senjata: Perbaiki Bunker (+35 HP)
	var repair_btn := Button.new()
	repair_btn.custom_minimum_size = Vector2(148, 96)
	repair_btn.text = "REPAIR BUNKER
+35 HP
(250 Koin)"
	repair_btn.add_theme_stylebox_override("normal", _make_box_style(Color(0.18, 0.26, 0.14, 0.92), Color(0.55, 0.95, 0.45), 2, 8))
	repair_btn.add_theme_stylebox_override("hover", _make_box_style(Color(0.26, 0.40, 0.20, 0.98), Color(0.75, 1.0, 0.65), 2, 8))
	repair_btn.text = ""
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
	repair_icon.texture = _load_action_icon("repair")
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

	# Restock dipisahkan di bawah grid agar susunan arsenal tetap rapi.
	ammo_buy_btn = Button.new()
	var ammo_btn := ammo_buy_btn
	ammo_btn.custom_minimum_size = Vector2(180, 48)
	ammo_btn.text = "ISI AMUNISI"
	ammo_btn.icon = _load_action_icon("ammo")
	ammo_btn.add_theme_stylebox_override("normal", _make_box_style(Color(0.28, 0.22, 0.10, 0.92), Color(1.0, 0.80, 0.30), 2, 8))
	ammo_btn.add_theme_stylebox_override("hover", _make_box_style(Color(0.40, 0.32, 0.14, 0.98), Color(1.0, 0.92, 0.50), 2, 8))
	ammo_btn.pressed.connect(func(): buy_ammo_requested.emit(-1))
	var action_row := HBoxContainer.new()
	action_row.alignment = BoxContainer.ALIGNMENT_CENTER
	action_row.add_child(ammo_btn)
	vbox.add_child(action_row)

	tactical_hint_label = Label.new()
	tactical_hint_label.text = "Tip: Gunakan Cannon/Missile/Mortar untuk Tank & Helikopter. PDA Strike memanggil bom udara di arah bidikan!"
	tactical_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tactical_hint_label.add_theme_font_size_override("font_size", 12)
	tactical_hint_label.add_theme_color_override("font_color", Color(0.82, 0.92, 0.84))
	vbox.add_child(tactical_hint_label)

	var upgrade_row := HBoxContainer.new()
	upgrade_row.add_theme_constant_override("separation", 8)
	vbox.add_child(upgrade_row)
	for upgrade_id in ["bunker_armor", "weapon_damage"]:
		var upgrade_key := str(upgrade_id)
		var upgrade_btn := Button.new()
		upgrade_btn.custom_minimum_size = Vector2(220, 44)
		upgrade_btn.add_theme_font_size_override("font_size", 12)
		upgrade_btn.pressed.connect(func(): upgrade_requested.emit(upgrade_key))
		upgrade_row.add_child(upgrade_btn)
		upgrade_buttons.append(upgrade_btn)

func _build_pause_menu() -> void:
	pause_backdrop = ColorRect.new()
	pause_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	pause_backdrop.color = Color(0.01, 0.02, 0.018, 0.68)
	pause_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	pause_backdrop.visible = false
	add_child(pause_backdrop)

	pause_panel = PanelContainer.new()
	pause_panel.set_anchors_preset(Control.PRESET_CENTER)
	pause_panel.offset_left = -170
	pause_panel.offset_top = -190
	pause_panel.offset_right = 190
	pause_panel.offset_bottom = 190
	pause_panel.add_theme_stylebox_override("panel", _make_box_style(Color(0.08, 0.12, 0.10, 0.94), Color(0.45, 0.9, 0.55), 2, 10))
	pause_panel.visible = false
	add_child(pause_panel)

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
	btn_resume.pressed.connect(func(): resume_requested.emit())
	vb.add_child(btn_resume)

	var btn_main_menu := Button.new()
	btn_main_menu.text = "MENU UTAMA"
	btn_main_menu.custom_minimum_size = Vector2(0, 44)
	btn_main_menu.pressed.connect(func(): main_menu_requested.emit())
	vb.add_child(btn_main_menu)

	var btn_quit := Button.new()
	btn_quit.text = "KELUAR GAME"
	btn_quit.custom_minimum_size = Vector2(0, 44)
	btn_quit.pressed.connect(func(): quit_requested.emit())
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
	quality_option.item_selected.connect(func(index: int): graphics_quality_requested.emit(quality_option.get_item_text(index)))
	vb.add_child(quality_option)

	var btn_restart := Button.new()
	btn_restart.text = "ULANGI MISI"
	btn_restart.custom_minimum_size = Vector2(0, 44)
	btn_restart.pressed.connect(func(): restart_requested.emit())
	vb.add_child(btn_restart)

func _build_game_over_menu() -> void:
	game_over_panel = PanelContainer.new()
	game_over_panel.set_anchors_preset(Control.PRESET_CENTER)
	game_over_panel.offset_left = -220
	game_over_panel.offset_top = -130
	game_over_panel.offset_right = 220
	game_over_panel.offset_bottom = 130
	game_over_panel.add_theme_stylebox_override("panel", _make_box_style(Color(0.16, 0.06, 0.06, 0.94), Color(0.95, 0.30, 0.25), 2, 10))
	game_over_panel.visible = false
	add_child(game_over_panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 14)
	game_over_panel.add_child(vb)

	var lbl := Label.new()
	lbl.text = "BUNKER HANCUR - GAME OVER"
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 24)
	lbl.add_theme_color_override("font_color", Color(1.0, 0.4, 0.35))
	vb.add_child(lbl)

	game_over_stats = Label.new()
	game_over_stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	game_over_stats.add_theme_font_size_override("font_size", 16)
	vb.add_child(game_over_stats)

	var btn_retry := Button.new()
	btn_retry.text = "MAIN LAGI"
	btn_retry.custom_minimum_size = Vector2(0, 46)
	btn_retry.pressed.connect(func(): restart_requested.emit())
	vb.add_child(btn_retry)

	var btn_main_menu := Button.new()
	btn_main_menu.text = "MENU UTAMA"
	btn_main_menu.custom_minimum_size = Vector2(0, 42)
	btn_main_menu.pressed.connect(func(): game_over_main_menu_requested.emit())
	vb.add_child(btn_main_menu)

func update_hp(cur: float, maximum: float) -> void:
	hp_bar.max_value = maximum
	hp_bar.value = cur
	hp_label.text = "  %d / %d HP" % [int(ceilf(cur)), int(maximum)]

func update_coins(coins: int) -> void:
	coin_label.text = "KOIN: %06d" % coins

func update_weapon(w: Dictionary) -> void:
	weapon_name_label.text = "[%d] %s" % [w["key"], w["name"]]
	var ammo_value := "INF" if int(w["ammo"]) < 0 else str(int(w["ammo"]))
	ammo_label.text = ammo_value
	var weapon_id := str(w.get("id", ""))
	_mortar_mode = weapon_id == "mortar"
	_dual_aa_ads_mode = weapon_id == "dual_autocannon"
	_flak_38_ads_mode = weapon_id == "flakvierling_38"
	if not _dual_aa_ads_mode:
		_dual_aa_crosshair_alpha = 1.0
	if weapon_id != "missile":
		set_missile_clu_active(false)
	_refresh_crosshair_alpha()
	if is_instance_valid(mortar_range_label):
		mortar_range_label.visible = _mortar_mode
	active_weapon_icon.texture = _load_weapon_icon(weapon_id)
	active_weapon_icon.visible = active_weapon_icon.texture != null
	active_weapon_fallback.text = weapon_id.to_upper().substr(0, 3)
	active_weapon_fallback.visible = active_weapon_icon.texture == null
	for i in range(weapon_strip_icons.size()):
		weapon_strip_icons[i].modulate = Color.WHITE if i == int(w.get("key", 1)) - 1 else Color(1.0, 1.0, 1.0, 0.48)

func refresh_weapon_grid(weapons: Array[Dictionary], active_idx: int) -> void:
	for i in range(mini(weapons.size(), weapon_menu_buttons.size())):
		var w: Dictionary = weapons[i]
		var ammo_str := "INF" if int(w["ammo"]) < 0 else str(int(w["ammo"]))
		var cost_str := "Gratis" if w["cost_ammo"] == 0 else ("+%d: %d Koin" % [w["ammo_pack"], w["cost_ammo"]])
		weapon_menu_names[i].text = str(w["name"])
		weapon_menu_ammo[i].text = "%s  |  %s" % [ammo_str, cost_str]
		weapon_menu_icons[i].texture = _load_weapon_icon(str(w.get("id", "")))
		weapon_menu_fallbacks[i].text = "88" if str(w.get("id", "")) == "flak88_station" else ""
		weapon_menu_fallbacks[i].visible = weapon_menu_icons[i].texture == null
		if i == active_idx:
			weapon_menu_buttons[i].add_theme_stylebox_override("normal", _make_box_style(Color(0.18, 0.42, 0.32, 0.96), Color(0.55, 1.0, 0.72), 3, 8))
		else:
			weapon_menu_buttons[i].add_theme_stylebox_override("normal", _make_box_style(Color(0.12, 0.22, 0.18, 0.90), Color(0.35, 0.65, 0.48), 2, 8))
	if ammo_buy_btn and active_idx >= 0 and active_idx < weapons.size():
		var aw: Dictionary = weapons[active_idx]
		if aw["cost_ammo"] <= 0:
			ammo_buy_btn.text = "ISI AMUNISI\n%s\n(Tak Terbatas)" % aw["name"]
		else:
			ammo_buy_btn.text = "ISI AMUNISI\n+%d %s\n(%d Koin)" % [aw["ammo_pack"], aw["name"], aw["cost_ammo"]]

func update_tactical_hint(message: String) -> void:
	if tactical_hint_label:
		tactical_hint_label.text = message

func update_phase(phase_name: String) -> void:
	if phase_label:
		phase_label.text = phase_name + " OPERATIONS"

func refresh_upgrade_buttons(upgrades: Dictionary, costs: Dictionary) -> void:
	var ids := ["bunker_armor", "weapon_damage"]
	for i in range(mini(ids.size(), upgrade_buttons.size())):
		var upgrade_id: String = ids[i]
		var level := int(upgrades.get(upgrade_id, 0))
		var cost := int(costs.get(upgrade_id, -1))
		var cost_text := "MAX LEVEL" if cost < 0 else "%d COINS" % cost
		upgrade_buttons[i].text = "%s  LV.%d/%d\n%s" % [upgrade_id.replace("_", " ").to_upper(), level, 5, cost_text]

func update_wave(wave: int, remaining: int) -> void:
	wave_label.text = "WAVE %d  |  MUSUH TERSISA: %d" % [wave, remaining]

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
	if _dual_aa_ads_blend > 0.001 or (is_instance_valid(missile_clu_overlay) and missile_clu_overlay.visible):
		zoom_overlay.visible = false
	else:
		zoom_overlay.visible = state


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
	if mortar_range_label and _mortar_mode:
		mortar_range_label.text = "MORTAR ARTILLERY  |  JARAK: %03dm  (Mouse Atas/Bawah Atur Jarak)" % int(round(distance))

func _refresh_crosshair_alpha() -> void:
	if is_instance_valid(crosshair_root):
		var base_alpha := 0.25 if _mortar_mode else 1.0
		# Keep the hitmarker label unaffected: only crosshair primitives fade.
		crosshair_root.modulate = Color(1.0, 1.0, 1.0, base_alpha)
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
		set_missile_clu_active(false)
	crosshair_root.visible = not vis
	if mortar_range_label:
		mortar_range_label.visible = _mortar_mode and not vis

func set_pause_visible(vis: bool) -> void:
	pause_backdrop.visible = vis
	pause_panel.visible = vis
	if vis:
		set_missile_clu_active(false)
	crosshair_root.visible = not vis
	if mortar_range_label:
		mortar_range_label.visible = _mortar_mode and not vis

func show_game_over(wave: int, kills: int, score: int, record_score: int = 0, lifetime_kills: int = 0) -> void:
	game_over_stats.text = "Bertahan sampai Wave %d\nKill sesi ini: %d\nSkor Akhir: %d\nRekor Skor: %d\nTotal Kill Sepanjang Waktu: %d" % [wave, kills, score, record_score, lifetime_kills]
	game_over_panel.visible = true
	set_missile_clu_active(false)
	crosshair_root.visible = false
	if mortar_range_label:
		mortar_range_label.visible = false

func _load_weapon_icon(weapon_id: String) -> Texture2D:
	var file_name := str(WEAPON_ICON_FILES.get(weapon_id, ""))
	if file_name.is_empty():
		return null
	var path := ICON_ROOT + file_name
	if not ResourceLoader.exists(path):
		return null
	return load(path) as Texture2D

func _load_action_icon(action_id: String) -> Texture2D:
	var path := ICON_ROOT + ("icon_repair.png" if action_id == "repair" else "icon_ammo.png")
	if not ResourceLoader.exists(path):
		return null
	return load(path) as Texture2D

func _animate_card(card: Control, target_scale: Vector2) -> void:
	var tween := create_tween()
	tween.tween_property(card, "scale", target_scale, 0.10).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

func _make_box_style(bg: Color, border: Color, border_w: int = 2, radius: int = 6) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	return sb

func _build_combat_widgets() -> void:
	# 1. Directional Damage Indicator around crosshair
	damage_indicator = DamageIndicatorScript.new()
	add_child(damage_indicator)

	# 2. Boss Health Bar (top-center, below compass)
	boss_panel = PanelContainer.new()
	boss_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	boss_panel.offset_left = -240
	boss_panel.offset_top = 56
	boss_panel.offset_right = 240
	boss_panel.offset_bottom = 108
	boss_panel.add_theme_stylebox_override("panel", _make_box_style(Color(0.16, 0.04, 0.04, 0.88), Color(1.0, 0.28, 0.18), 2, 8))
	boss_panel.visible = false
	add_child(boss_panel)

	var boss_vb := VBoxContainer.new()
	boss_vb.add_theme_constant_override("separation", 4)
	boss_panel.add_child(boss_vb)

	boss_name_label = Label.new()
	boss_name_label.text = "BOSS: ARMORED COMMANDER"
	boss_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	boss_name_label.add_theme_font_size_override("font_size", 13)
	boss_name_label.add_theme_color_override("font_color", Color(1.0, 0.78, 0.45))
	boss_vb.add_child(boss_name_label)

	boss_hp_bar = ProgressBar.new()
	boss_hp_bar.custom_minimum_size = Vector2(450, 16)
	boss_hp_bar.max_value = 100.0
	boss_hp_bar.value = 100.0
	boss_hp_bar.show_percentage = false
	boss_hp_bar.add_theme_stylebox_override("background", _make_box_style(Color(0.10, 0.05, 0.05, 0.9), Color(0.5, 0.15, 0.12), 1, 4))
	boss_hp_bar.add_theme_stylebox_override("fill", _make_box_style(Color(0.95, 0.22, 0.12, 0.96), Color(1.0, 0.45, 0.25), 0, 4))
	boss_vb.add_child(boss_hp_bar)

	# 3. Combo Multiplier Badge (right below crosshair/slightly right)
	combo_label = Label.new()
	combo_label.set_anchors_preset(Control.PRESET_CENTER)
	combo_label.offset_left = 48
	combo_label.offset_top = -18
	combo_label.offset_right = 240
	combo_label.offset_bottom = 18
	combo_label.text = "COMBO x2!"
	combo_label.add_theme_font_size_override("font_size", 20)
	combo_label.add_theme_color_override("font_color", Color(1.0, 0.86, 0.24))
	combo_label.visible = false
	add_child(combo_label)

	# 4. Tactical Killfeed (right side below radar)
	killfeed_box = VBoxContainer.new()
	killfeed_box.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	killfeed_box.offset_left = -330
	killfeed_box.offset_top = 224
	killfeed_box.offset_right = -16
	killfeed_box.offset_bottom = 360
	killfeed_box.add_theme_constant_override("separation", 3)
	killfeed_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(killfeed_box)

	# 5. Minigun Heat Bar (compact gauge right under crosshair)
	heat_bar = ProgressBar.new()
	heat_bar.set_anchors_preset(Control.PRESET_CENTER)
	heat_bar.offset_left = -46
	heat_bar.offset_top = 34
	heat_bar.offset_right = 46
	heat_bar.offset_bottom = 42
	heat_bar.max_value = 100.0
	heat_bar.value = 0.0
	heat_bar.show_percentage = false
	heat_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	heat_bar.add_theme_stylebox_override("background", _make_box_style(Color(0.08, 0.08, 0.08, 0.72), Color(0.55, 0.55, 0.55), 1, 3))
	heat_bar.add_theme_stylebox_override("fill", _make_box_style(Color(1.0, 0.36, 0.08, 0.95), Color(1.0, 0.65, 0.2), 0, 3))
	heat_bar.visible = false
	add_child(heat_bar)

	# 6. Missile Lock-On Reticle Box (projected in screen space over target)
	lock_box = PanelContainer.new()
	lock_box.z_index = 110
	lock_box.custom_minimum_size = Vector2(56, 56)
	lock_box.size = Vector2(56, 56)
	lock_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lock_box.add_theme_stylebox_override("panel", _make_box_style(Color(0.0, 0.0, 0.0, 0.0), Color(1.0, 0.22, 0.16, 0.95), 2, 4))
	lock_box.visible = false
	add_child(lock_box)

	lock_label = Label.new()
	lock_label.text = "LOCK"
	lock_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lock_label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	lock_label.add_theme_font_size_override("font_size", 11)
	lock_label.add_theme_color_override("font_color", Color(1.0, 0.35, 0.22))
	lock_box.add_child(lock_label)

func show_directional_damage(source_world_pos: Vector3) -> void:
	if damage_indicator and damage_indicator.has_method("register_hit"):
		damage_indicator.call("register_hit", source_world_pos)

func update_damage_indicator_yaw(yaw_rad: float) -> void:
	if damage_indicator:
		damage_indicator.set("player_yaw", yaw_rad)

func update_boss_bar(visible_state: bool, boss_title: String = "", cur_hp: float = 0.0, max_hp_val: float = 100.0) -> void:
	if boss_panel == null:
		return
	boss_panel.visible = visible_state
	if visible_state:
		boss_name_label.text = "BOSS: %s  (%d / %d)" % [boss_title, int(ceilf(cur_hp)), int(max_hp_val)]
		boss_hp_bar.max_value = maxf(1.0, max_hp_val)
		boss_hp_bar.value = clampf(cur_hp, 0.0, max_hp_val)

func show_combo(combo_count: int) -> void:
	if combo_label == null:
		return
	if combo_count >= 2:
		combo_label.text = "COMBO x%d!" % combo_count
		combo_label.visible = true
		_combo_fade_timer = 3.2

func push_killfeed(text_line: String, tint: Color = Color(0.88, 0.98, 0.86)) -> void:
	if killfeed_box == null:
		return
	while _killfeed_entries.size() >= 4:
		var old_item: Dictionary = _killfeed_entries.pop_front()
		var old_lbl: Label = old_item["node"]
		if is_instance_valid(old_lbl):
			old_lbl.queue_free()
	var lbl := Label.new()
	lbl.text = text_line
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	lbl.add_theme_font_size_override("font_size", 13)
	lbl.add_theme_color_override("font_color", tint)
	killfeed_box.add_child(lbl)
	_killfeed_entries.append({"node": lbl, "ttl": 4.2})

func update_missile_lock(info: Dictionary) -> void:
	if lock_box == null:
		return
	var active: bool = bool(info.get("active", false))
	lock_box.visible = active and (crosshair_root.visible or _missile_clu_active)
	if not lock_box.visible:
		return
	var pos: Vector2 = info.get("screen_pos", Vector2.ZERO)
	var locked: bool = bool(info.get("locked", false))
	var sz := 46.0 if locked else lerpf(78.0, 46.0, float(info.get("progress", 0.0)))
	lock_box.size = Vector2(sz, sz)
	lock_box.position = pos - Vector2(sz * 0.5, sz * 0.5)
	lock_label.text = "LOCKED" if locked else "TRACK"
	var border_col := Color(1.0, 0.16, 0.12, 0.98) if locked else Color(1.0, 0.82, 0.24, 0.88)
	lock_box.add_theme_stylebox_override("panel", _make_box_style(Color(0.0, 0.0, 0.0, 0.0), border_col, 2, 4))

func set_missile_clu_active(active: bool) -> void:
	_missile_clu_active = active
	if active and is_instance_valid(zoom_overlay):
		zoom_overlay.visible = false
	if is_instance_valid(missile_clu_overlay):
		missile_clu_overlay.visible = active
	if is_instance_valid(missile_clu_status_label):
		missile_clu_status_label.visible = active
	var clu_reticle := get_node_or_null("CLUSeekerReticle")
	if is_instance_valid(clu_reticle):
		clu_reticle.visible = active
	if is_instance_valid(crosshair_root):
		if active:
			crosshair_root.visible = false
		else:
			crosshair_root.visible = not (is_instance_valid(pause_panel) and pause_panel.visible) and not (is_instance_valid(weapon_menu_panel) and weapon_menu_panel.visible) and not (is_instance_valid(game_over_panel) and game_over_panel.visible)
	if is_instance_valid(lock_box) and not active:
		lock_box.visible = false

func update_minigun_heat(heat: float) -> void:
	if heat_bar == null:
		return
	heat_bar.visible = heat > 0.02 and crosshair_root.visible
	heat_bar.value = heat * 100.0
