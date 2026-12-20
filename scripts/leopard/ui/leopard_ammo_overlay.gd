extends Control

# ==============================================================================
# LEOPARD 2A7A1 — HUD AMMO SWITCHER [E], TELEMETRI HP/SPEED & STATUS MODUL
# ==============================================================================

const LeopardConfig = preload("res://scripts/leopard/config/leopard_config.gd")

var slot_entries: Array = []
var active_ammo: String = "AP"
var selector_open: bool = false
var selector_idx: int = 0
var switch_timer: float = 0.0
var switch_duration: float = 3.0
var pending_ammo: String = ""
var fire_cooldown: float = 0.0
var fire_interval: float = 2.15
var feedback_text: String = ""
var feedback_color: Color = Color.WHITE
var probe_text: String = ""
var probe_color: Color = Color(0.28, 0.98, 0.45, 0.94)
var range_m: float = 0.0
var tank_hp: float = 280.0
var tank_max_hp: float = 280.0
var speed_kmh: float = 0.0
var tracks_down: float = 0.0
var engine_down: float = 0.0

func _draw() -> void:
	var font: Font = ThemeDB.fallback_font
	if font == null or slot_entries.is_empty():
		return
	var w: float = size.x
	var h: float = size.y
	var cx: float = w * 0.5
	var compact: bool = h <= 760.0

	# Live Rangefinder & Reload Bar (antar-tembakan 120mm)
	var range_txt: String = "RANGE: %03dm" % int(round(range_m)) if range_m > 0.5 else "RANGE: ---m"
	draw_string(font, Vector2(cx - 80.0, h * 0.5 + 30.0), range_txt, HORIZONTAL_ALIGNMENT_CENTER, 160.0, 11, Color(0.84, 0.96, 0.86, 0.88))

	if fire_cooldown > 0.01 and switch_timer <= 0.0:
		var r_w: float = 96.0
		var r_h: float = 4.0
		var rx: float = cx - r_w * 0.5
		var ry: float = h * 0.5 + 36.0
		var r_frac: float = clampf(1.0 - fire_cooldown / maxf(fire_interval, 0.01), 0.0, 1.0)
		draw_rect(Rect2(rx, ry, r_w, r_h), Color(0.06, 0.08, 0.07, 0.78), true)
		draw_rect(Rect2(rx, ry, r_w * r_frac, r_h), Color(0.98, 0.80, 0.24, 0.94), true)

	if not probe_text.is_empty():
		draw_string(font, Vector2(cx - 230.0, h * 0.5 + 54.0), probe_text, HORIZONTAL_ALIGNMENT_CENTER, 460.0, 12, probe_color)

	if not feedback_text.is_empty():
		draw_string(font, Vector2(cx - 270.0, h * 0.5 - 52.0), feedback_text, HORIZONTAL_ALIGNMENT_CENTER, 540.0, 15, feedback_color)

	if switch_timer > 0.0 and not pending_ammo.is_empty():
		var bar_w: float = 230.0
		var bar_h: float = 10.0
		var bx: float = cx - bar_w * 0.5
		var by: float = h * 0.5 + 74.0
		var frac: float = clampf(1.0 - switch_timer / maxf(switch_duration, 0.01), 0.0, 1.0)
		draw_rect(Rect2(bx, by, bar_w, bar_h), Color(0.06, 0.09, 0.08, 0.85), true)
		draw_rect(Rect2(bx, by, bar_w * frac, bar_h), Color(1.0, 0.80, 0.24, 0.95), true)
		draw_rect(Rect2(bx, by, bar_w, bar_h), Color(0.88, 0.92, 0.88, 0.80), false, 1.2)
		draw_string(font, Vector2(bx, by - 6.0), "LOADING 120MM %s... %.1fs" % [pending_ammo, switch_timer], HORIZONTAL_ALIGNMENT_CENTER, bar_w, 12, Color(1.0, 0.90, 0.42, 0.96))

	# Panel Status Tank (Kiri Bawah di atas teks ammo)
	var px: float = 24.0
	var py: float = h - 144.0
	var pw: float = 250.0
	var ph: float = 72.0
	draw_rect(Rect2(px, py, pw, ph), Color(0.05, 0.08, 0.07, 0.82), true)
	draw_rect(Rect2(px, py, pw, ph), Color(0.36, 0.72, 0.46, 0.85), false, 1.4)
	draw_string(font, Vector2(px + 10.0, py + 18.0), "LEOPARD 2A7A1  |  %02d KM/H" % int(round(absf(speed_kmh))), HORIZONTAL_ALIGNMENT_LEFT, pw - 20.0, 12, Color(0.92, 0.98, 0.92))

	var hp_frac: float = clampf(tank_hp / maxf(tank_max_hp, 1.0), 0.0, 1.0)
	var hp_col: Color = Color(0.28, 0.92, 0.45) if hp_frac > 0.5 else (Color(0.96, 0.75, 0.20) if hp_frac > 0.25 else Color(0.95, 0.26, 0.22))
	draw_rect(Rect2(px + 10.0, py + 26.0, pw - 20.0, 12.0), Color(0.09, 0.12, 0.10, 0.95), true)
	draw_rect(Rect2(px + 10.0, py + 26.0, (pw - 20.0) * hp_frac, 12.0), hp_col, true)
	draw_string(font, Vector2(px + 10.0, py + 36.0), "ARMOR HP: %d / %d" % [int(ceil(tank_hp)), int(tank_max_hp)], HORIZONTAL_ALIGNMENT_CENTER, pw - 20.0, 10, Color(0.04, 0.06, 0.05))

	var trk_txt: String = "TRACKS: PUTUS (%.1fs)" % tracks_down if tracks_down > 0.0 else "TRACKS: OK"
	var trk_col: Color = Color(1.0, 0.36, 0.24) if tracks_down > 0.0 else Color(0.45, 0.94, 0.58)
	var eng_txt: String = "ENGINE: RUSAK" if engine_down > 0.0 else "ENGINE: OK"
	var eng_col: Color = Color(1.0, 0.72, 0.22) if engine_down > 0.0 else Color(0.45, 0.94, 0.58)
	draw_string(font, Vector2(px + 10.0, py + 58.0), trk_txt, HORIZONTAL_ALIGNMENT_LEFT, 130.0, 10, trk_col)
	draw_string(font, Vector2(px + 145.0, py + 58.0), eng_txt, HORIZONTAL_ALIGNMENT_LEFT, 100.0, 10, eng_col)

	# Strip 5 slot peluru 120mm
	var slot_w: float = (72.0 if compact else 78.0) if selector_open else (54.0 if compact else 60.0)
	var slot_h: float = (62.0 if compact else 70.0) if selector_open else (44.0 if compact else 48.0)
	var gap: float = 6.0 if compact else 8.0
	var count: int = slot_entries.size()
	var total_w: float = float(count) * slot_w + float(count - 1) * gap
	var start_x: float = cx - total_w * 0.5
	var base_y: float = h - ((188.0 if compact else 204.0) if selector_open else (158.0 if compact else 166.0))

	if selector_open:
		var panel_rect := Rect2(start_x - 14.0, base_y - 26.0, total_w + 28.0, slot_h + 40.0)
		draw_rect(panel_rect, Color(0.04, 0.08, 0.07, 0.90), true)
		draw_rect(panel_rect, Color(1.0, 0.84, 0.28, 0.96), false, 2.0)
		draw_string(font, Vector2(start_x - 10.0, base_y - 8.0), "120MM PELURU [SCROLL]  •  [KLIK KIRI] TERAPKAN (3.0s)  •  [E/RMB] BATAL", HORIZONTAL_ALIGNMENT_CENTER, total_w + 20.0, 10 if compact else 11, Color(1.0, 0.92, 0.50, 0.98))

	for i in range(count):
		var item: Dictionary = slot_entries[i]
		var aid: String = str(item.get("id", "AP"))
		var qty: int = int(item.get("qty", 0))
		var badge_col: Color = item.get("badge_color", Color.WHITE)
		var tex: Texture2D = item.get("icon") as Texture2D

		var rx: float = start_x + float(i) * (slot_w + gap)
		var rect := Rect2(rx, base_y, slot_w, slot_h)
		var is_loaded: bool = aid == active_ammo
		var is_hovered: bool = selector_open and i == selector_idx

		var bg: Color = Color(0.20, 0.32, 0.24, 0.95) if is_hovered else (Color(0.10, 0.22, 0.16, 0.86) if is_loaded else Color(0.06, 0.10, 0.09, 0.74))
		var border: Color = Color(1.0, 0.85, 0.25, 0.98) if is_hovered else (Color(0.32, 0.98, 0.50, 0.94) if is_loaded else Color(0.42, 0.52, 0.46, 0.65))
		draw_rect(rect, bg, true)
		draw_rect(rect, border, false, 2.4 if (is_hovered or is_loaded) else 1.1)

		if tex != null:
			var icon_sz: float = (28.0 if compact else 32.0) if selector_open else (20.0 if compact else 22.0)
			var icon_rect := Rect2(rx + (slot_w - icon_sz) * 0.5, base_y + 3.0, icon_sz, icon_sz)
			draw_texture_rect(tex, icon_rect, false, Color(1, 1, 1, 0.35 if qty <= 0 else 1.0))

		var name_col: Color = badge_col if qty > 0 else Color(0.55, 0.55, 0.55, 0.7)
		draw_string(font, Vector2(rx, base_y + slot_h - 16.0), aid, HORIZONTAL_ALIGNMENT_CENTER, slot_w, 11 if compact else 12, name_col)
		draw_string(font, Vector2(rx, base_y + slot_h - 4.0), str(qty), HORIZONTAL_ALIGNMENT_CENTER, slot_w, 10 if compact else 11, Color(0.92, 0.96, 0.92, 0.92) if qty > 0 else Color(0.95, 0.32, 0.28, 0.9))
