extends Control

# ==============================================================================
# HUD COMBAT WIDGETS — DAMAGE INDICATOR, BOSS HP BAR, COMBO & KILLFEED
# ==============================================================================

const DamageIndicatorScript = preload("res://scripts/hud/widgets/damage_indicator.gd")
const HudStyle = preload("res://scripts/hud/hud_style.gd")

var damage_indicator: Control
var boss_panel: PanelContainer
var boss_name_label: Label
var boss_hp_bar: ProgressBar
var combo_label: Label
var killfeed_box: VBoxContainer
var _killfeed_entries: Array[Dictionary] = []
var _combo_fade_timer: float = 0.0

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	damage_indicator = DamageIndicatorScript.new()
	add_child(damage_indicator)

	boss_panel = PanelContainer.new()
	boss_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	boss_panel.offset_left = -240
	boss_panel.offset_top = 56
	boss_panel.offset_right = 240
	boss_panel.offset_bottom = 108
	boss_panel.add_theme_stylebox_override("panel", HudStyle.make_box_style(Color(0.16, 0.04, 0.04, 0.88), Color(1.0, 0.28, 0.18), 2, 8))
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
	boss_hp_bar.add_theme_stylebox_override("background", HudStyle.make_box_style(Color(0.10, 0.05, 0.05, 0.9), Color(0.5, 0.15, 0.12), 1, 4))
	boss_hp_bar.add_theme_stylebox_override("fill", HudStyle.make_box_style(Color(0.95, 0.22, 0.12, 0.96), Color(1.0, 0.45, 0.25), 0, 4))
	boss_vb.add_child(boss_hp_bar)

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

	killfeed_box = VBoxContainer.new()
	killfeed_box.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	killfeed_box.offset_left = -330
	killfeed_box.offset_top = 224
	killfeed_box.offset_right = -16
	killfeed_box.offset_bottom = 360
	killfeed_box.add_theme_constant_override("separation", 3)
	killfeed_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(killfeed_box)

func step_timers(delta: float) -> void:
	if _combo_fade_timer > 0.0:
		_combo_fade_timer -= delta
		if _combo_fade_timer <= 0.0 and is_instance_valid(combo_label):
			combo_label.visible = false

	for i in range(_killfeed_entries.size() - 1, -1, -1):
		_killfeed_entries[i]["ttl"] = float(_killfeed_entries[i]["ttl"]) - delta
		if float(_killfeed_entries[i]["ttl"]) <= 0.0:
			var lbl_node: Label = _killfeed_entries[i]["node"] as Label
			if is_instance_valid(lbl_node):
				lbl_node.queue_free()
			_killfeed_entries.remove_at(i)

func show_directional_damage(source_world_pos: Vector3) -> void:
	if is_instance_valid(damage_indicator) and damage_indicator.has_method("register_hit"):
		damage_indicator.call("register_hit", source_world_pos)

func update_damage_indicator_yaw(yaw_rad: float) -> void:
	if is_instance_valid(damage_indicator):
		damage_indicator.set("player_yaw", yaw_rad)

func update_boss_bar(visible_state: bool, boss_title: String = "", cur_hp: float = 0.0, max_hp_val: float = 100.0) -> void:
	if not is_instance_valid(boss_panel):
		return
	boss_panel.visible = visible_state
	if visible_state:
		boss_name_label.text = "BOSS: %s  (%d / %d)" % [boss_title, int(ceilf(cur_hp)), int(max_hp_val)]
		boss_hp_bar.max_value = maxf(1.0, max_hp_val)
		boss_hp_bar.value = clampf(cur_hp, 0.0, max_hp_val)

func show_combo(combo_count: int) -> void:
	if not is_instance_valid(combo_label):
		return
	if combo_count >= 2:
		combo_label.text = "COMBO x%d!" % combo_count
		combo_label.visible = true
		_combo_fade_timer = 3.2

func push_killfeed(text_line: String, tint: Color = Color(0.88, 0.98, 0.86)) -> void:
	if not is_instance_valid(killfeed_box):
		return
	while _killfeed_entries.size() >= 4:
		var old_item: Dictionary = _killfeed_entries.pop_front()
		var old_lbl: Label = old_item["node"] as Label
		if is_instance_valid(old_lbl):
			old_lbl.queue_free()
	var lbl := Label.new()
	lbl.text = text_line
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	lbl.add_theme_font_size_override("font_size", 13)
	lbl.add_theme_color_override("font_color", tint)
	killfeed_box.add_child(lbl)
	_killfeed_entries.append({"node": lbl, "ttl": 4.2})
