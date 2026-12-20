extends Control

# ==============================================================================
# LEOPARD 2A7A1 — COMMANDER 3RD-PERSON DUAL RETICLE OVERLAY
# ==============================================================================

var outer_pos: Vector2 = Vector2.ZERO
var inner_pos: Vector2 = Vector2.ZERO
var has_outer: bool = false
var has_inner: bool = false
var aligned: bool = false
var ammo_count: int = 0
var active_ammo: String = "AP"
var has_probe: bool = false
var probe_color: Color = Color(0.28, 0.98, 0.45, 0.94)

func _draw() -> void:
	var center: Vector2 = size * 0.5
	var aim_pos: Vector2 = outer_pos if has_outer else center
	var gun_pos: Vector2 = inner_pos if has_inner else center
	var font: Font = ThemeDB.fallback_font

	var outer_col: Color = Color(0.95, 0.96, 0.94, 0.88)
	var inner_col: Color = probe_color if has_probe else (Color(0.28, 0.98, 0.45, 0.94) if aligned else Color(1.0, 0.76, 0.18, 0.92))

	draw_arc(aim_pos, 16.0, 0.0, TAU, 64, outer_col, 1.6, true)
	draw_arc(gun_pos, 6.5, 0.0, TAU, 48, inner_col, 2.0, true)

	if font != null:
		var status_txt: String = "ALIGNED" if aligned else "TRAVERSING"
		draw_string(font, Vector2(26.0, size.y - 48.0), "120MM L/55A1  |  [%s]  |  %s" % [active_ammo, status_txt], HORIZONTAL_ALIGNMENT_LEFT, -1, 13, outer_col)
		var ammo_text: String = "OUT OF %s  |  TEKAN [E] GANTI PELURU" % active_ammo if ammo_count <= 0 else "%s SHELLS: %02d   |   [WASD] JALAN   |   [E] PELURU   |   [RMB] SCOPE   |   [T] KELUAR TANK" % [active_ammo, ammo_count]
		draw_string(font, Vector2(26.0, size.y - 28.0), ammo_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.85, 0.90, 0.85, 0.88))
