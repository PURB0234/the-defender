extends Control

# ==============================================================================
# LEOPARD 2A7A1 — GUNNER OPTICAL SCOPE (120MM L/55A1) & VIGNETTE MASK
# ==============================================================================

static func create_scope_mask(viewport_size: Vector2) -> Dictionary:
	var mask := ColorRect.new()
	mask.set_anchors_preset(Control.PRESET_FULL_RECT)
	mask.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mask_shader := Shader.new()
	mask_shader.code = """
shader_type canvas_item;
uniform float aspect_ratio = 1.777;
uniform float scope_radius = 0.44;
void fragment() {
	vec2 p = UV - vec2(0.5);
	p.x *= aspect_ratio;
	float d = length(p);
	if (d > scope_radius) {
		COLOR = vec4(0.0, 0.0, 0.0, 1.0);
	} else {
		float tube_shadow = smoothstep(scope_radius - 0.045, scope_radius, d) * 0.55;
		COLOR = vec4(0.006, 0.014, 0.010, 0.08 + tube_shadow);
	}
}
"""
	var mat := ShaderMaterial.new()
	mat.shader = mask_shader
	mat.set_shader_parameter("aspect_ratio", viewport_size.x / maxf(viewport_size.y, 1.0))
	mat.set_shader_parameter("scope_radius", 0.44)
	mask.material = mat
	return {"rect": mask, "material": mat}

var reticle_offset: Vector2 = Vector2.ZERO
var gun_reticle_offset: Vector2 = Vector2.ZERO
var gun_aligned: bool = false
var ammo_count: int = 0
var active_ammo: String = "AP"
var has_probe: bool = false
var probe_color: Color = Color(0.28, 0.98, 0.45, 0.92)
var zoom_level: float = 4.0
var blast_flash: float = 0.0
var heading_deg: float = 0.0

func _draw() -> void:
	var w: float = size.x
	var h: float = size.y
	var center: Vector2 = size * 0.5
	var radius: float = minf(w, h) * 0.44
	var font: Font = ThemeDB.fallback_font

	var etch_main := Color(0.05, 0.06, 0.06, 0.86)
	var etch_fine := Color(0.06, 0.07, 0.07, 0.70)
	var etch_text := Color(0.05, 0.06, 0.06, 0.88)
	var ring_white := Color(0.95, 0.96, 0.94, 0.82)
	var rim_col := Color(0.10, 0.12, 0.11, 0.72)
	var hud_bright := Color(0.92, 0.94, 0.90, 0.86)
	var hud_soft := Color(0.84, 0.88, 0.83, 0.72)
	var gun_ring_col: Color = probe_color if has_probe else (Color(0.28, 0.98, 0.45, 0.92) if gun_aligned else Color(1.0, 0.74, 0.16, 0.92))

	if blast_flash > 0.01:
		draw_circle(center, radius, Color(1.0, 0.90, 0.68, blast_flash * 0.10))

	draw_line(Vector2(center.x - radius, center.y), Vector2(center.x + radius, center.y), etch_main, 1.0, true)
	draw_line(Vector2(center.x, center.y - radius), Vector2(center.x, center.y + radius), etch_main, 1.0, true)

	var mil_px: float = clampf(radius * 0.0195, 5.0, 9.0)
	var sides: Array[float] = [-1.0, 1.0]
	for side: float in sides:
		for mil: int in range(4, 37, 4):
			var tx: float = center.x + side * float(mil) * mil_px
			if absf(tx - center.x) > radius - 14.0:
				continue
			var is_major: bool = (mil % 8) == 0
			var tick_len: float = 12.0 if is_major else 6.0
			draw_line(Vector2(tx, center.y - tick_len), Vector2(tx, center.y + tick_len), etch_main if is_major else etch_fine, 1.0, true)
			if is_major and mil <= 32 and font != null:
				draw_string(font, Vector2(tx - 12.0, center.y - tick_len - 6.0), str(mil), HORIZONTAL_ALIGNMENT_CENTER, 24.0, 11, etch_text)

	var step_2_px: float = clampf(radius * 0.032, 8.0, 14.0)
	var left_col_x: float = center.x - 24.0 * mil_px
	for unit: int in range(2, 62, 2):
		var ty: float = center.y + (float(unit) * 0.5) * step_2_px
		var dy: float = ty - center.y
		if dy > radius - 16.0:
			break
		var is_major: bool = (unit % 4) == 0
		var half_tick: float = 6.5 if is_major else 3.5
		draw_line(Vector2(center.x - half_tick, ty), Vector2(center.x + half_tick, ty), etch_main if is_major else etch_fine, 1.0, true)
		if is_major:
			var chord_half: float = sqrt(maxf(0.0, radius * radius - dy * dy))
			var inner_left: float = center.x - chord_half + 14.0
			var bar_start_x: float = maxf(inner_left + 26.0, left_col_x - 28.0)
			var bar_end_x: float = left_col_x + (14.0 if (unit % 8) == 0 else 4.0)
			if bar_end_x > bar_start_x + 4.0 and bar_end_x < center.x - 16.0:
				draw_line(Vector2(bar_start_x, ty), Vector2(bar_end_x, ty), etch_fine, 1.0, true)
			if font != null and (bar_start_x - 26.0) >= inner_left:
				draw_string(font, Vector2(bar_start_x - 28.0, ty + 4.0), str(unit), HORIZONTAL_ALIGNMENT_RIGHT, 24.0, 11, etch_text)

	draw_arc(center, radius, 0.0, TAU, 128, rim_col, 1.5, true)

	var aim_center: Vector2 = center + reticle_offset
	var gun_center: Vector2 = center + gun_reticle_offset
	draw_arc(aim_center, 14.0, 0.0, TAU, 56, ring_white, 1.3, true)
	draw_arc(gun_center, 5.5, 0.0, TAU, 44, gun_ring_col, 1.8, true)

	var compass_y: float = 24.0
	var compass_half_w: float = minf(w * 0.30, 260.0)
	var px_per_deg: float = 10.5
	var base_deg: float = fposmod(heading_deg, 360.0)
	var center_deg_int: int = int(floor(base_deg))
	for offset: int in range(-28, 29):
		var deg_val: int = center_deg_int + offset
		var delta_deg: float = float(deg_val) - base_deg
		var cx: float = center.x + delta_deg * px_per_deg
		if absf(cx - center.x) > compass_half_w:
			continue
		var wrapped: int = posmod(deg_val, 360)
		var is_cardinal: bool = (wrapped % 90) == 0
		var is_ten: bool = (wrapped % 10) == 0
		if (wrapped % 5) != 0:
			continue
		var tick_h: float = 8.0 if (is_cardinal or is_ten) else 4.5
		var alpha_fade: float = clampf(1.0 - absf(cx - center.x) / compass_half_w, 0.0, 1.0)
		var tick_col := Color(hud_bright.r, hud_bright.g, hud_bright.b, alpha_fade * 0.80)
		draw_line(Vector2(cx, compass_y), Vector2(cx, compass_y + tick_h), tick_col, 1.0, true)
		if font != null and (is_cardinal or is_ten):
			var label: String = str(wrapped)
			match wrapped:
				0: label = "N"
				90: label = "E"
				180: label = "S"
				270: label = "W"
			draw_string(font, Vector2(cx - 16.0, compass_y - 5.0), label, HORIZONTAL_ALIGNMENT_CENTER, 32.0, 11, tick_col)

	draw_line(Vector2(center.x - 5.0, compass_y + 15.0), Vector2(center.x, compass_y + 9.0), hud_bright, 1.1, true)
	draw_line(Vector2(center.x + 5.0, compass_y + 15.0), Vector2(center.x, compass_y + 9.0), hud_bright, 1.1, true)

	if font != null:
		draw_string(font, Vector2(26.0, h - 48.0), "EMES-15 OPTIC  |  120MM L/55A1  |  [%s]  |  ZOOM %.1fX" % [active_ammo, zoom_level], HORIZONTAL_ALIGNMENT_LEFT, -1, 13, hud_bright)
		var ammo_text: String = "OUT OF %s  |  TEKAN [E]" % active_ammo if ammo_count <= 0 else "%s SHELLS: %02d" % [active_ammo, ammo_count]
		draw_string(font, Vector2(26.0, h - 28.0), ammo_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, hud_soft)
		draw_string(font, Vector2(w - 430.0, h - 28.0), "WASD MOVE  |  LMB FIRE  |  [E] AMMO  |  SCROLL ZOOM  |  [T] EXIT", HORIZONTAL_ALIGNMENT_RIGHT, 404.0, 12, hud_soft)

# ==============================================================================
# SETUP & LIFECYCLE
# ==============================================================================
