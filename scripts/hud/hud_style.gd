extends RefCounted

# ==============================================================================
# HUD STYLE & ICON HELPER (CLEAN 3-STATION BUNKER + LEOPARD)
# ==============================================================================

const ICON_ROOT := "res://assets/icons/"
const WEAPON_ICON_FILES := {
	"flakvierling_38": "icon_dual_autocannon.png",
	"dual_autocannon": "icon_dual_autocannon.png",
	"flak88_station": "icon_cannon.png"
}

static func make_box_style(bg: Color, border: Color, border_w: int = 2, radius: int = 6) -> StyleBoxFlat:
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

static func load_weapon_icon(weapon_id: String) -> Texture2D:
	var file_name := str(WEAPON_ICON_FILES.get(weapon_id, ""))
	if file_name.is_empty():
		return null
	var path := ICON_ROOT + file_name
	if not ResourceLoader.exists(path):
		return null
	return load(path) as Texture2D

static func load_action_icon(action_id: String) -> Texture2D:
	var path := ICON_ROOT + ("icon_repair.png" if action_id == "repair" else "icon_ammo.png")
	if not ResourceLoader.exists(path):
		return null
	return load(path) as Texture2D
