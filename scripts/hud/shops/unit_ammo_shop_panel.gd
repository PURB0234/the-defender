extends PanelContainer

# ==============================================================================
# HUD AMMO SHOP PANEL — REUSABLE SLIDER SHOP (FLAK 88 155MM & LEOPARD 120MM)
# ==============================================================================

const HudStyle = preload("res://scripts/hud/hud_style.gd")

signal buy_single_requested(ammo_id: String, quantity: int)
signal buy_batch_requested(orders: Dictionary)

var _ammo_data_script: Script = null
var _ammo_order: Array[String] = []
var _rows: Dictionary = {}
var _total_label: Label = null
var _buy_all_btn: Button = null
var _current_coins: int = 0

func build_shop(config: Dictionary) -> void:
	_ammo_data_script = config["ammo_data"] as Script
	_ammo_order.clear()
	var order_src: Array = config.get("ammo_order", [])
	for aid in order_src:
		_ammo_order.append(str(aid))

	custom_minimum_size = Vector2(360, 0)
	add_theme_stylebox_override("panel", HudStyle.make_box_style(config["panel_bg"], config["panel_border"], 2, 10))
	visible = false

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	add_child(vb)

	var title := Label.new()
	title.text = str(config["title"])
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", int(config.get("title_font_size", 15)))
	title.add_theme_color_override("font_color", config["title_color"])
	vb.add_child(title)

	var subtitle := Label.new()
	subtitle.text = str(config["subtitle"])
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.add_theme_font_size_override("font_size", 11)
	subtitle.add_theme_color_override("font_color", config["subtitle_color"])
	vb.add_child(subtitle)

	var icon_px: int = int(config.get("icon_size", 32))
	var slider_max: int = int(config.get("slider_max", 200))
	var default_qty: int = int(config.get("default_qty", 100))

	for ammo_id: String in _ammo_order:
		var spec: Dictionary = _ammo_data_script.call("get_spec", ammo_id)
		var unit_price: int = int(_ammo_data_script.call("get_unit_price", ammo_id))
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", HudStyle.make_box_style(config["card_bg"], spec["badge_color"], 1, 6))
		vb.add_child(card)

		var row_vb := VBoxContainer.new()
		row_vb.add_theme_constant_override("separation", 4)
		card.add_child(row_vb)

		var top_row := HBoxContainer.new()
		top_row.add_theme_constant_override("separation", 8)
		row_vb.add_child(top_row)

		var icon_tex: Texture2D = _ammo_data_script.call("get_icon", ammo_id) as Texture2D
		if icon_tex != null:
			var icon := TextureRect.new()
			icon.custom_minimum_size = Vector2(icon_px, icon_px)
			icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			icon.texture = icon_tex
			top_row.add_child(icon)
		else:
			var badge := Label.new()
			badge.text = str(config.get("fallback_badge", ammo_id))
			badge.custom_minimum_size = Vector2(40, 24)
			badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			badge.add_theme_font_size_override("font_size", 11)
			badge.add_theme_color_override("font_color", spec["badge_color"])
			top_row.add_child(badge)

		var name_vb := VBoxContainer.new()
		name_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_vb.add_theme_constant_override("separation", 0)
		top_row.add_child(name_vb)

		var header_lbl := Label.new()
		header_lbl.text = "%s  |  Stok: %d" % [str(spec["name"]), default_qty]
		header_lbl.add_theme_font_size_override("font_size", 12)
		header_lbl.add_theme_color_override("font_color", Color(0.95, 1.0, 0.95))
		name_vb.add_child(header_lbl)

		var desc_lbl := Label.new()
		desc_lbl.text = "%d Koin/btr  •  %s" % [unit_price, str(spec["short_desc"])]
		desc_lbl.add_theme_font_size_override("font_size", 10)
		desc_lbl.add_theme_color_override("font_color", config["desc_color"])
		name_vb.add_child(desc_lbl)

		var bot_row := HBoxContainer.new()
		bot_row.add_theme_constant_override("separation", 8)
		row_vb.add_child(bot_row)

		var slider := HSlider.new()
		slider.min_value = 0
		slider.max_value = slider_max
		slider.step = 1
		slider.value = 0
		slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bot_row.add_child(slider)

		var qty_lbl := Label.new()
		qty_lbl.text = "+0 (0)"
		qty_lbl.custom_minimum_size = Vector2(96, 0)
		qty_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		qty_lbl.add_theme_font_size_override("font_size", 11)
		qty_lbl.add_theme_color_override("font_color", Color(1.0, 0.88, 0.35))
		bot_row.add_child(qty_lbl)

		var buy_btn := Button.new()
		buy_btn.text = "BELI"
		buy_btn.custom_minimum_size = Vector2(54, 24)
		buy_btn.add_theme_font_size_override("font_size", 11)
		buy_btn.disabled = true
		bot_row.add_child(buy_btn)

		var aid := ammo_id
		slider.value_changed.connect(func(_val: float): _update_totals())
		buy_btn.pressed.connect(func():
			var qty := int(slider.value)
			if qty > 0:
				buy_single_requested.emit(aid, qty)
				slider.value = 0
		)

		_rows[ammo_id] = {
			"header": header_lbl,
			"slider": slider,
			"qty_lbl": qty_lbl,
			"buy_btn": buy_btn,
		}

	var foot_row := HBoxContainer.new()
	foot_row.add_theme_constant_override("separation", 8)
	vb.add_child(foot_row)

	_total_label = Label.new()
	_total_label.text = "TOTAL: 0 KOIN"
	_total_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_total_label.add_theme_font_size_override("font_size", 12)
	_total_label.add_theme_color_override("font_color", Color(1.0, 0.88, 0.35))
	foot_row.add_child(_total_label)

	_buy_all_btn = Button.new()
	_buy_all_btn.text = "BELI SEMUA"
	_buy_all_btn.custom_minimum_size = Vector2(120, 32)
	_buy_all_btn.disabled = true
	_buy_all_btn.add_theme_stylebox_override("normal", HudStyle.make_box_style(config["buy_all_bg"], config["buy_all_border"], 2, 6))
	_buy_all_btn.pressed.connect(func():
		var orders := {}
		for aid: String in _ammo_order:
			var row: Dictionary = _rows[aid]
			var q := int((row["slider"] as HSlider).value)
			if q > 0:
				orders[aid] = q
		if not orders.is_empty():
			buy_batch_requested.emit(orders)
			for aid: String in _ammo_order:
				(_rows[aid]["slider"] as HSlider).value = 0
	)
	foot_row.add_child(_buy_all_btn)

func refresh_shop(stock: Dictionary, active_ammo: String, current_coins: int) -> void:
	_current_coins = current_coins
	if _ammo_data_script == null:
		return
	for ammo_id: String in _ammo_order:
		if not _rows.has(ammo_id):
			continue
		var row: Dictionary = _rows[ammo_id]
		var spec: Dictionary = _ammo_data_script.call("get_spec", ammo_id)
		var count: int = int(stock.get(ammo_id, 0))
		var active_tag := "  [AKTIF]" if ammo_id == active_ammo else ""
		(row["header"] as Label).text = "%s  |  Stok: %d%s" % [str(spec["name"]), count, active_tag]
	_update_totals()

func _update_totals() -> void:
	if _ammo_data_script == null:
		return
	var grand_total := 0
	for ammo_id: String in _ammo_order:
		if not _rows.has(ammo_id):
			continue
		var row: Dictionary = _rows[ammo_id]
		var qty := int((row["slider"] as HSlider).value)
		var unit_price: int = int(_ammo_data_script.call("get_unit_price", ammo_id))
		var subtotal := qty * unit_price
		grand_total += subtotal
		var qty_lbl := row["qty_lbl"] as Label
		qty_lbl.text = "+%d (%d)" % [qty, subtotal]
		qty_lbl.add_theme_color_override("font_color", Color(1.0, 0.35, 0.25) if subtotal > _current_coins else Color(1.0, 0.88, 0.35))
		(row["buy_btn"] as Button).disabled = qty <= 0 or subtotal > _current_coins
	if is_instance_valid(_total_label):
		_total_label.text = "TOTAL: %d KOIN" % grand_total
		_total_label.add_theme_color_override("font_color", Color(1.0, 0.35, 0.25) if grand_total > _current_coins else Color(1.0, 0.88, 0.35))
	if is_instance_valid(_buy_all_btn):
		_buy_all_btn.disabled = grand_total <= 0 or grand_total > _current_coins
