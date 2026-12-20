extends RefCounted

# ==============================================================================
# HUD WIDGET — CROSSHAIR DINAMIS, HITMARKER, SCOPE OVERLAY & DAMAGE FLASH
# ==============================================================================

var zoom_overlay: ColorRect
var rangefinder_label: Label
var damage_flash: ColorRect
var crosshair_root: Control
var crosshair_parts: Array[ColorRect] = []
var hitmarker_label: Label

var _crosshair_gap: float = 14.0
var _target_crosshair_gap: float = 14.0
var _hitmarker_timer: float = 0.0
var _damage_flash_alpha: float = 0.0
var _dual_aa_ads_blend: float = 0.0
var _dual_aa_crosshair_alpha: float = 1.0
var _dual_aa_ads_mode: bool = false
var _flak_38_ads_mode: bool = false
var _zoomed_state: bool = false

func build_screen_overlays(parent: Node) -> void:
	zoom_overlay = ColorRect.new()
	zoom_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	zoom_overlay.color = Color(0.04, 0.14, 0.07, 0.10)
	zoom_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	zoom_overlay.visible = false
	parent.add_child(zoom_overlay)

	var edges: Array[Vector4] = [
		Vector4(0, 0, 1, 0.10),
		Vector4(0, 0.90, 1, 0.10),
		Vector4(0, 0, 0.12, 1),
		Vector4(0.88, 0, 0.12, 1),
	]
	for edge: Vector4 in edges:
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

	damage_flash = ColorRect.new()
	damage_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	damage_flash.color = Color(0.85, 0.08, 0.05, 0.0)
	damage_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(damage_flash)

func build_crosshair(parent: Node) -> void:
	crosshair_root = Control.new()
	crosshair_root.set_anchors_preset(Control.PRESET_CENTER)
	crosshair_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(crosshair_root)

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

func step(delta: float) -> void:
	var ads_t: float = _dual_aa_ads_blend
	if _flak_38_ads_mode:
		_dual_aa_crosshair_alpha = 1.0 - clampf(ads_t * 1.4, 0.0, 1.0)
	elif _dual_aa_ads_mode:
		var fade_t: float = clampf((ads_t - 0.15) / 0.30, 0.0, 1.0)
		fade_t = fade_t * fade_t * (3.0 - 2.0 * fade_t)
		_dual_aa_crosshair_alpha = 1.0 - fade_t
	else:
		_dual_aa_crosshair_alpha = 1.0
	_refresh_crosshair_alpha()

	if _hitmarker_timer > 0.0:
		_hitmarker_timer -= delta
		if _hitmarker_timer <= 0.0 and is_instance_valid(hitmarker_label):
			hitmarker_label.visible = false

	if _damage_flash_alpha > 0.0:
		_damage_flash_alpha = maxf(0.0, _damage_flash_alpha - delta * 2.2)
		if is_instance_valid(damage_flash):
			damage_flash.color = Color(0.85, 0.08, 0.05, _damage_flash_alpha)

func set_weapon_ads_mode(weapon_id: String) -> void:
	_dual_aa_ads_mode = weapon_id == "dual_autocannon"
	_flak_38_ads_mode = weapon_id == "flakvierling_38"
	if not _dual_aa_ads_mode:
		_dual_aa_crosshair_alpha = 1.0
	_refresh_crosshair_alpha()

func show_hitmarker(is_kill: bool) -> void:
	if not is_instance_valid(hitmarker_label):
		return
	hitmarker_label.visible = true
	hitmarker_label.add_theme_color_override("font_color", Color(1.0, 0.2, 0.15) if is_kill else Color(1.0, 1.0, 1.0))
	_hitmarker_timer = 0.14 if is_kill else 0.08

func flash_damage() -> void:
	_damage_flash_alpha = 0.42

func set_zoomed(state: bool) -> void:
	_zoomed_state = state
	if not is_instance_valid(zoom_overlay):
		return
	zoom_overlay.visible = false if _dual_aa_ads_blend > 0.001 else state

func set_dual_aa_ads_blend(blend: float) -> void:
	_dual_aa_ads_blend = clampf(blend, 0.0, 1.0)
	if is_instance_valid(zoom_overlay):
		if _dual_aa_ads_blend > 0.001:
			zoom_overlay.visible = false
		else:
			set_zoomed(_zoomed_state)

func update_scope_range(distance: float) -> void:
	if is_instance_valid(rangefinder_label):
		rangefinder_label.text = "RANGE  |  MIL-DOT  |  %03dm" % int(round(distance))

func _refresh_crosshair_alpha() -> void:
	if is_instance_valid(crosshair_root):
		crosshair_root.modulate = Color(1.0, 1.0, 1.0, 1.0)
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
