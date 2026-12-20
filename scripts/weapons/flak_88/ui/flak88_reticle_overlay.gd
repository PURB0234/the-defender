extends Control

# ==============================================================================
# 8.8 CM FLAK 36 — DUAL RETICLE OVERLAY (HIP POV ALA WAR THUNDER)
# ==============================================================================

var outer_pos := Vector2.ZERO
var inner_pos := Vector2.ZERO
var has_outer := false
var has_inner := false
var aligned := false
var ammo_count := 0

func _draw() -> void:
	var center: Vector2 = size * 0.5
	var aim_pos: Vector2 = outer_pos if has_outer else center
	var gun_pos: Vector2 = inner_pos if has_inner else center
	var font: Font = ThemeDB.fallback_font

	var outer_col := Color(0.95, 0.96, 0.94, 0.88)
	var inner_col := Color(0.28, 0.98, 0.45, 0.94) if aligned else Color(1.0, 0.76, 0.18, 0.92)

	draw_arc(aim_pos, 16.0, 0.0, TAU, 64, outer_col, 1.6, true)
	draw_arc(gun_pos, 6.5, 0.0, TAU, 48, inner_col, 2.0, true)

	if font != null:
		var status_txt := "ALIGNED" if aligned else "TRAVERSING"
		draw_string(font, Vector2(26.0, size.y - 54.0), "8.8 CM FLAK 36  |  155mm BONUS  |  %s" % status_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, outer_col)
		var ammo_text: String = "OUT OF 155mm BONUS  |  [TAB] TOKO" if ammo_count <= 0 else "155mm BONUS SHELLS: %02d   |   [RMB] SCOPE" % ammo_count
		draw_string(font, Vector2(26.0, size.y - 36.0), ammo_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.85, 0.89, 0.84, 0.85))
