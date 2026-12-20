extends Control

# ==============================================================================
# 8.8 CM FLAK 36 — SINGLE-SHELL HUD OVERLAY (155MM BONUS + RANGEFINDER + RELOAD)
# ==============================================================================

const Flak88Config = preload("res://scripts/weapons/flak_88/config/flak88_config.gd")

static var _bonus_icon_tex: Texture2D = null

var ammo_count: int = 0
var bonus_icon: Texture2D = null
var fire_cooldown: float = 0.0
var fire_interval: float = Flak88Config.FIRE_INTERVAL
var feedback_text: String = ""
var feedback_color: Color = Color.WHITE
var range_m: float = 0.0

static func get_bonus_icon() -> Texture2D:
	if _bonus_icon_tex != null:
		return _bonus_icon_tex
	if ResourceLoader.exists(Flak88Config.BONUS_SHELL_ICON_PATH):
		_bonus_icon_tex = load(Flak88Config.BONUS_SHELL_ICON_PATH) as Texture2D
	elif ResourceLoader.exists(Flak88Config.BONUS_SHELL_FALLBACK_ICON_PATH):
		_bonus_icon_tex = load(Flak88Config.BONUS_SHELL_FALLBACK_ICON_PATH) as Texture2D
	return _bonus_icon_tex

func _draw() -> void:
	var font: Font = ThemeDB.fallback_font
	if font == null:
		return
	var w: float = size.x
	var h: float = size.y
	var cx: float = w * 0.5
	var compact: bool = h <= 760.0

	# Live Rangefinder & Reload Bar
	var range_txt := "RANGE: %03dm" % int(round(range_m)) if range_m > 0.5 else "RANGE: ---m"
	draw_string(font, Vector2(cx - 80.0, h * 0.5 + 30.0), range_txt, HORIZONTAL_ALIGNMENT_CENTER, 160.0, 11, Color(0.84, 0.96, 0.86, 0.86))

	if fire_cooldown > 0.01:
		var r_w := 92.0
		var r_h := 4.0
		var rx := cx - r_w * 0.5
		var ry := h * 0.5 + 36.0
		var r_frac := clampf(1.0 - fire_cooldown / maxf(fire_interval, 0.01), 0.0, 1.0)
		draw_rect(Rect2(rx, ry, r_w, r_h), Color(0.06, 0.08, 0.07, 0.78), true)
		draw_rect(Rect2(rx, ry, r_w * r_frac, r_h), Color(0.98, 0.78, 0.24, 0.92), true)

	if not feedback_text.is_empty():
		draw_string(font, Vector2(cx - 260.0, h * 0.5 - 52.0), feedback_text, HORIZONTAL_ALIGNMENT_CENTER, 520.0, 15, feedback_color)

	# Single-shell badge: 155mm BONUS (rapi di atas strip senjata 1-9)
	var card_w := 156.0 if compact else 172.0
	var card_h := 44.0 if compact else 48.0
	var card_x := cx - card_w * 0.5
	var card_y := h - (158.0 if compact else 166.0)
	var rect := Rect2(card_x, card_y, card_w, card_h)
	draw_rect(rect, Color(0.08, 0.14, 0.11, 0.86), true)
	draw_rect(rect, Color(0.95, 0.76, 0.28, 0.94) if ammo_count > 0 else Color(0.95, 0.30, 0.24, 0.94), false, 1.8)

	var text_x := card_x + 10.0
	if bonus_icon != null:
		var icon_sz := 32.0 if compact else 36.0
		draw_texture_rect(bonus_icon, Rect2(card_x + 7.0, card_y + (card_h - icon_sz) * 0.5, icon_sz, icon_sz), false, Color(1, 1, 1, 0.4 if ammo_count <= 0 else 1.0))
		text_x = card_x + icon_sz + 14.0

	draw_string(font, Vector2(text_x, card_y + 18.0), "155mm BONUS", HORIZONTAL_ALIGNMENT_LEFT, card_w - 48.0, 12, Color(1.0, 0.84, 0.34, 0.96))
	var qty_txt := "READY: %02d" % ammo_count if ammo_count > 0 else "HABIS [TAB]"
	var qty_col := Color(0.90, 0.96, 0.90, 0.92) if ammo_count > 0 else Color(0.98, 0.36, 0.28, 0.96)
	draw_string(font, Vector2(text_x, card_y + 35.0), qty_txt, HORIZONTAL_ALIGNMENT_LEFT, card_w - 48.0, 11, qty_col)
