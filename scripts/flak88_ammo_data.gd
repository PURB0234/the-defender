class_name Flak88AmmoData
extends RefCounted

# ==============================================================================
# KONSTANTA TUNING PELURU FLAK 88 (SINGLE AMMO: 155mm BONUS)
# Harga satuan: 1000 Koin | Stok awal: 100 peluru | Slider Toko: 0 - 200
# ==============================================================================
const CALIBER_MM: float = 155.0
const AMMO_SWITCH_TIME: float = 0.0
const SHOP_SLIDER_MAX: int = 200
const INITIAL_AMMO_COUNT: int = 100

const AMMO_ORDER: Array[String] = ["BONUS_155"]

const AMMO_PRICES: Dictionary = {
	"BONUS_155": 1000,
}

const AMMO_SPECS: Dictionary = {
	"BONUS_155": {
		"id": "BONUS_155",
		"name": "155mm BONUS",
		"short_desc": "Pen 80-100% | 1-3 Hit Tank | High-Explosive",
		"speed": 780.0,
		"gravity": 0.22,
		"pen_100m": 320.0,
		"pen_drop_per_m": 0.0,
		"min_pen": 320.0,
		"alpha_damage": 1200.0,
		"module_damage": 240.0,
		"normalization_deg": 0.0,
		"ricochet_deg": 999.0,
		"can_ricochet": false,
		"can_overmatch": false,
		"is_heat": false,
		"is_he_family": true,
		"soft_splash_radius": 10.5,
		"tracer_color": Color(1.0, 0.72, 0.22),
		"badge_color": Color(1.0, 0.82, 0.30),
		"icon_path": "res://assets/icons/ammo/flak88_155mm_bonus.png",
	},
}

static var _icon_cache: Dictionary = {}

static func create_default_stock() -> Dictionary:
	var stock := {}
	for ammo_id in AMMO_ORDER:
		stock[ammo_id] = INITIAL_AMMO_COUNT
	return stock

static func get_spec(ammo_id: String) -> Dictionary:
	if AMMO_SPECS.has(ammo_id):
		return AMMO_SPECS[ammo_id]
	return AMMO_SPECS["BONUS_155"]

static func get_unit_price(ammo_id: String) -> int:
	return int(AMMO_PRICES.get(ammo_id, 1000))

static func get_icon(ammo_id: String) -> Texture2D:
	if _icon_cache.has(ammo_id):
		return _icon_cache[ammo_id] as Texture2D
	var spec: Dictionary = get_spec(ammo_id)
	var path: String = str(spec.get("icon_path", ""))
	var tex: Texture2D = null
	if not path.is_empty() and ResourceLoader.exists(path):
		tex = load(path) as Texture2D
	elif ResourceLoader.exists("res://assets/icons/ammo/flak88_he.png"):
		tex = load("res://assets/icons/ammo/flak88_he.png") as Texture2D
	_icon_cache[ammo_id] = tex
	return tex

static func get_penetration_at_distance(_ammo_id: String, _dist_m: float) -> float:
	return 320.0

# Stub kompatibilitas agar skrip lama tidak error saat parsing
static func evaluate_sherman_ray_hit(_sherman: Node3D, _ray_from: Vector3, _ray_to: Vector3) -> Dictionary:
	return {}
