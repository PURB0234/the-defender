class_name LeopardAmmoData
extends RefCounted

# ==============================================================================
# LEOPARD 2A7A1 / 2A7+ — 120mm L/55A1 BALLISTICS & ARMOR DATA (100% STANDALONE)
# Tidak memiliki keterkaitan dengan Flak88AmmoData atau senjata bunker lainnya.
# ==============================================================================
const CALIBER_MM: float = 120.0
const AMMO_SWITCH_TIME: float = 3.0
const SHOP_SLIDER_MAX: int = 200
const INITIAL_AMMO_COUNT: int = 80

const AMMO_ORDER: Array[String] = ["AP", "APCR", "HEAT", "HESH", "HE"]

const AMMO_PRICES: Dictionary = {
	"AP": 1000,
	"APCR": 4000,
	"HEAT": 4000,
	"HESH": 8000,
	"HE": 1900,
}

const AMMO_SPECS: Dictionary = {
	"AP": {
		"id": "AP",
		"name": "APFSDS (DM53)",
		"short_desc": "Norm 5° | Overmatch 120mm | Seimbang",
		"speed": 980.0,
		"gravity": 0.10,
		"pen_100m": 240.0,
		"pen_drop_per_m": 0.06,
		"min_pen": 185.0,
		"alpha_damage": 360.0,
		"module_damage": 160.0,
		"normalization_deg": 5.0,
		"ricochet_deg": 72.0,
		"can_ricochet": true,
		"can_overmatch": true,
		"is_heat": false,
		"is_he_family": false,
		"soft_splash_radius": 2.6,
		"tracer_color": Color(1.0, 0.90, 0.58),
		"badge_color": Color(0.76, 0.84, 0.90),
		"icon_path": "res://assets/icons/ammo/leopard_ap.png",
		"fallback_icon": "res://assets/icons/ammo/flak88_ap.png",
	},
	"APCR": {
		"id": "APCR",
		"name": "APFSDS-T (DM63)",
		"short_desc": "Tercepat | Pen Tertinggi | Datar",
		"speed": 1280.0,
		"gravity": 0.05,
		"pen_100m": 310.0,
		"pen_drop_per_m": 0.14,
		"min_pen": 210.0,
		"alpha_damage": 360.0,
		"module_damage": 165.0,
		"normalization_deg": 2.0,
		"ricochet_deg": 72.0,
		"can_ricochet": true,
		"can_overmatch": true,
		"is_heat": false,
		"is_he_family": false,
		"soft_splash_radius": 2.0,
		"tracer_color": Color(0.92, 0.97, 1.0),
		"badge_color": Color(0.96, 0.86, 0.44),
		"icon_path": "res://assets/icons/ammo/leopard_apcr.png",
		"fallback_icon": "res://assets/icons/ammo/flak88_apcr.png",
	},
	"HEAT": {
		"id": "HEAT",
		"name": "HEAT-MP (DM12A1)",
		"short_desc": "No Drop | Ric 85° | Lemah Track",
		"speed": 760.0,
		"gravity": 0.22,
		"pen_100m": 280.0,
		"pen_drop_per_m": 0.0,
		"min_pen": 280.0,
		"alpha_damage": 380.0,
		"module_damage": 170.0,
		"normalization_deg": 0.0,
		"ricochet_deg": 85.0,
		"can_ricochet": true,
		"can_overmatch": false,
		"is_heat": true,
		"is_he_family": false,
		"soft_splash_radius": 4.2,
		"tracer_color": Color(1.0, 0.56, 0.16),
		"badge_color": Color(1.0, 0.54, 0.18),
		"icon_path": "res://assets/icons/ammo/leopard_heat.png",
		"fallback_icon": "res://assets/icons/ammo/flak88_heat.png",
	},
	"HESH": {
		"id": "HESH",
		"name": "HESH 120mm",
		"short_desc": "High Pen HE | No Ric | Anti Samping",
		"speed": 700.0,
		"gravity": 0.26,
		"pen_100m": 135.0,
		"pen_drop_per_m": 0.0,
		"min_pen": 135.0,
		"alpha_damage": 490.0,
		"module_damage": 210.0,
		"normalization_deg": 0.0,
		"ricochet_deg": 999.0,
		"can_ricochet": false,
		"can_overmatch": false,
		"is_heat": false,
		"is_he_family": true,
		"soft_splash_radius": 6.8,
		"tracer_color": Color(1.0, 0.38, 0.24),
		"badge_color": Color(0.94, 0.32, 0.26),
		"icon_path": "res://assets/icons/ammo/leopard_hesh.png",
		"fallback_icon": "res://assets/icons/ammo/flak88_hesh.png",
	},
	"HE": {
		"id": "HE",
		"name": "HE-FRAG (DM11)",
		"short_desc": "Splash Luas | No Ric | Anti Soft",
		"speed": 720.0,
		"gravity": 0.25,
		"pen_100m": 65.0,
		"pen_drop_per_m": 0.0,
		"min_pen": 65.0,
		"alpha_damage": 460.0,
		"module_damage": 195.0,
		"normalization_deg": 0.0,
		"ricochet_deg": 999.0,
		"can_ricochet": false,
		"can_overmatch": false,
		"is_heat": false,
		"is_he_family": true,
		"soft_splash_radius": 13.5,
		"tracer_color": Color(1.0, 0.88, 0.22),
		"badge_color": Color(0.96, 0.82, 0.20),
		"icon_path": "res://assets/icons/ammo/leopard_he.png",
		"fallback_icon": "res://assets/icons/ammo/flak88_he.png",
	},
}

static var _icon_cache: Dictionary = {}

static func create_default_stock() -> Dictionary:
	var stock: Dictionary = {}
	for ammo_id in AMMO_ORDER:
		stock[ammo_id] = INITIAL_AMMO_COUNT
	return stock

static func get_spec(ammo_id: String) -> Dictionary:
	if AMMO_SPECS.has(ammo_id):
		return AMMO_SPECS[ammo_id]
	return AMMO_SPECS["AP"]

static func get_unit_price(ammo_id: String) -> int:
	return int(AMMO_PRICES.get(ammo_id, 1000))

static func get_icon(ammo_id: String) -> Texture2D:
	if _icon_cache.has(ammo_id):
		return _icon_cache[ammo_id] as Texture2D
	var spec: Dictionary = get_spec(ammo_id)
	var path: String = str(spec.get("icon_path", ""))
	var fb: String = str(spec.get("fallback_icon", ""))
	var tex: Texture2D = null
	if not path.is_empty() and ResourceLoader.exists(path):
		tex = load(path) as Texture2D
	elif not fb.is_empty() and ResourceLoader.exists(fb):
		tex = load(fb) as Texture2D
	_icon_cache[ammo_id] = tex
	return tex

static func get_penetration_at_distance(ammo_id: String, dist_m: float) -> float:
	var spec: Dictionary = get_spec(ammo_id)
	var base_pen: float = float(spec.get("pen_100m", 240.0))
	var drop_per_m: float = float(spec.get("pen_drop_per_m", 0.0))
	if drop_per_m <= 0.0:
		return base_pen
	var extra_dist: float = maxf(0.0, dist_m - 60.0)
	return maxf(float(spec.get("min_pen", 160.0)), base_pen - extra_dist * drop_per_m)

# ==============================================================================
# PROFIL ARMOR LEOPARD 2A7A1 (SAAT MUSUH MENEMBAK TANK PEMAIN)
# ==============================================================================
static func evaluate_incoming_hit_on_leopard(tank_node: Node3D, source_pos: Vector3, raw_damage: float) -> Dictionary:
	if not is_instance_valid(tank_node):
		return {"final_damage": raw_damage, "zone": "HULL", "outcome": "HIT", "module_hit": ""}
	var to_attacker: Vector3 = source_pos - tank_node.global_position
	to_attacker.y = 0.0
	if to_attacker.length_squared() < 0.01:
		return {"final_damage": raw_damage * 0.5, "zone": "TOP", "outcome": "HIT", "module_hit": ""}
	var dir_att: Vector3 = to_attacker.normalized()
	var tank_fwd: Vector3 = -tank_node.global_transform.basis.z
	tank_fwd.y = 0.0
	tank_fwd = tank_fwd.normalized() if tank_fwd.length_squared() > 0.001 else Vector3.FORWARD

	var dot_fwd: float = tank_fwd.dot(dir_att)
	var zone: String = "SIDE SKIRT"
	var armor_factor: float = 0.55
	var outcome: String = "PENETRATED"
	var module_hit: String = ""

	if dot_fwd >= 0.52:
		# Depan Leopard 2A7A1 (Arrowhead composite + Glacis add-on) sangat keras!
		zone = "FRONT COMPOSITE"
		if raw_damage <= 5.0:
			# Tembakan senapan infanteri / scout memantul total
			return {"final_damage": 0.0, "zone": zone, "outcome": "RICOCHET", "module_hit": ""}
		armor_factor = 0.28
		outcome = "PARTIAL BLOCK" if randf() < 0.55 else "ARMOR ABSORBED"
	elif dot_fwd <= -0.52:
		# Belakang mesin lebih tipis -> rentan Engine Crit
		zone = "REAR ENGINE"
		armor_factor = 0.92
		if raw_damage >= 8.0 and randf() < 0.30:
			module_hit = "ENGINE"
	else:
		# Samping (Side Skirts + Rantai) -> rentan Tracks Crit
		zone = "SIDE / TRACKS"
		armor_factor = 0.58
		if raw_damage >= 8.0 and randf() < 0.26:
			module_hit = "TRACKS"

	var final_dmg: float = maxf(0.0, raw_damage * armor_factor)
	return {
		"final_damage": final_dmg,
		"zone": zone,
		"outcome": outcome,
		"module_hit": module_hit,
	}

# ==============================================================================
# MODEL ARMOR ANALITIK M4A3 SHERMAN (STANDALONE UNTUK 120mm LEOPARD)
# ==============================================================================
static func _intersect_ray_aabb_local(ro: Vector3, rd: Vector3, bmin: Vector3, bmax: Vector3) -> Dictionary:
	var tmin: float = -INF
	var tmax: float = INF
	var enter_normal: Vector3 = Vector3.UP

	for axis in range(3):
		var origin_c: float = ro[axis]
		var dir_c: float = rd[axis]
		var min_c: float = bmin[axis]
		var max_c: float = bmax[axis]
		if absf(dir_c) < 0.000001:
			if origin_c < min_c or origin_c > max_c:
				return {}
		else:
			var inv_d: float = 1.0 / dir_c
			var t1: float = (min_c - origin_c) * inv_d
			var t2: float = (max_c - origin_c) * inv_d
			var n: Vector3 = Vector3.ZERO
			n[axis] = -1.0
			if t1 > t2:
				var tmp: float = t1
				t1 = t2
				t2 = tmp
				n[axis] = 1.0
			if t1 > tmin:
				tmin = t1
				enter_normal = n
			tmax = minf(tmax, t2)
			if tmin > tmax:
				return {}

	if tmax < 0.0 or tmin > 1.0:
		return {}
	var t_hit: float = maxf(0.0, tmin)
	return {
		"t_enter": t_hit,
		"t_exit": minf(1.0, tmax),
		"local_pos": ro + rd * t_hit,
		"local_exit": ro + rd * minf(1.0, tmax),
		"local_normal": enter_normal,
	}

static func _get_sherman_transforms(sherman: Node3D) -> Dictionary:
	var hull_node: Node3D = null
	var turret_node: Node3D = null
	if sherman.has_meta("_leo_sherman_hull_ref"):
		var href: WeakRef = sherman.get_meta("_leo_sherman_hull_ref") as WeakRef
		if is_instance_valid(href):
			hull_node = href.get_ref() as Node3D
	if not is_instance_valid(hull_node):
		hull_node = sherman.find_child("Hull_Mesh", true, false) as Node3D
		if not is_instance_valid(hull_node):
			hull_node = sherman.find_child("Tank_M4_Sherman", true, false) as Node3D
		if is_instance_valid(hull_node):
			sherman.set_meta("_leo_sherman_hull_ref", weakref(hull_node))

	if sherman.has_meta("_leo_sherman_turret_ref"):
		var tref: WeakRef = sherman.get_meta("_leo_sherman_turret_ref") as WeakRef
		if is_instance_valid(tref):
			turret_node = tref.get_ref() as Node3D
	if not is_instance_valid(turret_node):
		turret_node = sherman.find_child("Turret_Pivot", true, false) as Node3D
		if is_instance_valid(turret_node):
			sherman.set_meta("_leo_sherman_turret_ref", weakref(turret_node))

	var hull_xform: Transform3D = hull_node.global_transform if is_instance_valid(hull_node) else sherman.global_transform
	var turret_xform: Transform3D = turret_node.global_transform if is_instance_valid(turret_node) else (hull_xform * Transform3D(Basis.IDENTITY, Vector3(0.0, 1.90, -0.25)))
	return {"hull_xform": hull_xform, "turret_xform": turret_xform}

static func _classify_hull_plate(local_pos: Vector3, box_normal: Vector3, is_lower: bool) -> Dictionary:
	if is_lower:
		if box_normal.z < -0.5 or local_pos.z < -2.62:
			return {"zone": "LOWER GLACIS", "nominal_mm": 51.0, "normal": Vector3(0.0, -0.28, -0.96).normalized()}
		if box_normal.z > 0.5:
			return {"zone": "LOWER REAR", "nominal_mm": 38.0, "normal": Vector3(0.0, 0.0, 1.0)}
		return {"zone": "LOWER HULL SIDE", "nominal_mm": 38.0, "normal": box_normal}

	if box_normal.y > 0.7:
		if local_pos.z < -1.92:
			return {"zone": "UPPER GLACIS", "nominal_mm": 63.5, "normal": Vector3(0.0, 0.72, -0.69).normalized()}
		return {"zone": "ENGINE DECK", "nominal_mm": 20.0, "normal": Vector3(0.0, 1.0, 0.0)}
	if box_normal.z < -0.5 or local_pos.z < -1.96:
		return {"zone": "UPPER GLACIS", "nominal_mm": 63.5, "normal": Vector3(0.0, 0.72, -0.69).normalized()}
	if box_normal.z > 0.5:
		return {"zone": "HULL REAR", "nominal_mm": 38.0, "normal": Vector3(0.0, 0.22, 0.975).normalized()}
	var sx: float = 1.0 if box_normal.x >= 0.0 else -1.0
	return {"zone": "HULL SIDE", "nominal_mm": 38.0, "normal": Vector3(sx * 0.95, 0.31, 0.0).normalized()}

static func _classify_turret_plate(local_pos: Vector3, box_normal: Vector3) -> Dictionary:
	if box_normal.y > 0.7:
		return {"zone": "TURRET ROOF", "nominal_mm": 25.0, "normal": Vector3(0.0, 1.0, 0.0)}
	if box_normal.z < -0.5 or local_pos.z < -0.70:
		if absf(local_pos.x) <= 0.62 and local_pos.y >= 0.08 and local_pos.y <= 0.62:
			var curve_x: float = clampf(local_pos.x / 0.9, -0.45, 0.45)
			return {"zone": "GUN MANTLET", "nominal_mm": 95.0, "normal": Vector3(curve_x, 0.14, -1.0).normalized()}
		var cheek_x: float = clampf(local_pos.x * 0.55, -0.55, 0.55)
		return {"zone": "TURRET FRONT", "nominal_mm": 76.0, "normal": Vector3(cheek_x, 0.22, -0.92).normalized()}
	if box_normal.z > 0.5:
		return {"zone": "TURRET REAR", "nominal_mm": 51.0, "normal": Vector3(0.0, 0.15, 0.988).normalized()}
	var sx: float = 1.0 if box_normal.x >= 0.0 else -1.0
	return {"zone": "TURRET SIDE", "nominal_mm": 51.0, "normal": Vector3(sx * 0.96, 0.28, 0.0).normalized()}

static func evaluate_sherman_ray_hit(sherman: Node3D, ray_from: Vector3, ray_to: Vector3) -> Dictionary:
	if not is_instance_valid(sherman):
		return {}
	var xforms: Dictionary = _get_sherman_transforms(sherman)
	var hull_xform: Transform3D = xforms["hull_xform"]
	var turret_xform: Transform3D = xforms["turret_xform"]
	var hull_inv: Transform3D = hull_xform.affine_inverse()
	var turret_inv: Transform3D = turret_xform.affine_inverse()

	var h_ro: Vector3 = hull_inv * ray_from
	var h_rd: Vector3 = (hull_inv * ray_to) - h_ro
	var t_ro: Vector3 = turret_inv * ray_from
	var t_rd: Vector3 = (turret_inv * ray_to) - t_ro

	var hits: Array = []
	var screen_boxes: Array = [
		{"name": "LEFT TRACK", "bmin": Vector3(-1.79, 0.0, -2.96), "bmax": Vector3(-1.17, 1.15, 2.92), "mm": 20.0},
		{"name": "RIGHT TRACK", "bmin": Vector3(1.17, 0.0, -2.96), "bmax": Vector3(1.79, 1.15, 2.92), "mm": 20.0},
		{"name": "LEFT SKIRT", "bmin": Vector3(-1.84, 0.96, -2.75), "bmax": Vector3(-1.76, 1.22, 2.75), "mm": 12.0},
		{"name": "RIGHT SKIRT", "bmin": Vector3(1.76, 0.96, -2.75), "bmax": Vector3(1.84, 1.22, 2.75), "mm": 12.0},
	]
	for sb in screen_boxes:
		var res: Dictionary = _intersect_ray_aabb_local(h_ro, h_rd, sb["bmin"], sb["bmax"])
		if not res.is_empty():
			hits.append({
				"t_enter": res["t_enter"], "t_exit": res["t_exit"], "is_screen": true,
				"zone": sb["name"], "nominal_mm": sb["mm"],
				"world_pos": hull_xform * (res["local_pos"] as Vector3),
				"world_exit": hull_xform * (res["local_exit"] as Vector3),
				"world_normal": (hull_xform.basis * (res["local_normal"] as Vector3)).normalized(),
			})

	var lower_res: Dictionary = _intersect_ray_aabb_local(h_ro, h_rd, Vector3(-1.12, 0.40, -3.08), Vector3(1.12, 1.16, 2.72))
	if not lower_res.is_empty():
		var info: Dictionary = _classify_hull_plate(lower_res["local_pos"], lower_res["local_normal"], true)
		hits.append({
			"t_enter": lower_res["t_enter"], "t_exit": lower_res["t_exit"], "is_screen": false,
			"zone": info["zone"], "nominal_mm": info["nominal_mm"],
			"world_pos": hull_xform * (lower_res["local_pos"] as Vector3),
			"world_normal": (hull_xform.basis * (info["normal"] as Vector3)).normalized(),
		})

	var upper_res: Dictionary = _intersect_ray_aabb_local(h_ro, h_rd, Vector3(-1.68, 1.16, -2.88), Vector3(1.68, 1.88, 3.04))
	if not upper_res.is_empty():
		var info: Dictionary = _classify_hull_plate(upper_res["local_pos"], upper_res["local_normal"], false)
		hits.append({
			"t_enter": upper_res["t_enter"], "t_exit": upper_res["t_exit"], "is_screen": false,
			"zone": info["zone"], "nominal_mm": info["nominal_mm"],
			"world_pos": hull_xform * (upper_res["local_pos"] as Vector3),
			"world_normal": (hull_xform.basis * (info["normal"] as Vector3)).normalized(),
		})

	var turret_res: Dictionary = _intersect_ray_aabb_local(t_ro, t_rd, Vector3(-1.08, 0.0, -0.96), Vector3(1.08, 0.80, 1.36))
	if not turret_res.is_empty():
		var info: Dictionary = _classify_turret_plate(turret_res["local_pos"], turret_res["local_normal"])
		hits.append({
			"t_enter": turret_res["t_enter"], "t_exit": turret_res["t_exit"], "is_screen": false,
			"zone": info["zone"], "nominal_mm": info["nominal_mm"],
			"world_pos": turret_xform * (turret_res["local_pos"] as Vector3),
			"world_normal": (turret_xform.basis * (info["normal"] as Vector3)).normalized(),
		})

	if hits.is_empty():
		return {}

	hits.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["t_enter"]) < float(b["t_enter"])
	)

	var first_hit: Dictionary = hits[0]
	var main_hit: Dictionary = {}
	var screen_hit: Dictionary = {}
	if bool(first_hit["is_screen"]):
		screen_hit = first_hit
		for i in range(1, hits.size()):
			if not bool(hits[i]["is_screen"]):
				main_hit = hits[i]
				break
	else:
		main_hit = first_hit

	return {
		"hit": true,
		"t_enter": float(first_hit["t_enter"]),
		"world_pos": first_hit["world_pos"],
		"world_normal": first_hit["world_normal"],
		"screen_hit": screen_hit,
		"main_hit": main_hit,
		"hull_xform": hull_xform,
	}

static func _check_internal_module_hit(hull_xform: Transform3D, entry_world: Vector3, ray_dir: Vector3) -> String:
	var travel_len: float = maxf(0.6, (CALIBER_MM * 10.0) / 1000.0)
	var hull_inv: Transform3D = hull_xform.affine_inverse()
	var ro: Vector3 = hull_inv * entry_world
	var rd: Vector3 = (hull_inv * (entry_world + ray_dir * travel_len)) - ro
	if not _intersect_ray_aabb_local(ro, rd, Vector3(-0.95, 0.50, 0.85), Vector3(0.95, 1.75, 2.75)).is_empty():
		return "ENGINE"
	if not _intersect_ray_aabb_local(ro, rd, Vector3(-1.45, 0.85, -0.75), Vector3(-0.65, 1.65, 0.65)).is_empty():
		return "AMMO RACK"
	if not _intersect_ray_aabb_local(ro, rd, Vector3(0.65, 0.85, -0.75), Vector3(1.45, 1.65, 0.65)).is_empty():
		return "AMMO RACK"
	return ""

static func resolve_sherman_ballistics(
	ammo_id: String,
	sherman: Node3D,
	ray_from: Vector3,
	ray_to: Vector3,
	travel_dist_m: float,
	apply_rng: bool = true,
	precomputed_hit: Dictionary = {}
) -> Dictionary:
	var hit_data: Dictionary = precomputed_hit if not precomputed_hit.is_empty() else evaluate_sherman_ray_hit(sherman, ray_from, ray_to)
	if hit_data.is_empty():
		return {"hit": false}

	var spec: Dictionary = get_spec(ammo_id)
	var ray_dir: Vector3 = (ray_to - ray_from).normalized()
	var pen_nominal: float = get_penetration_at_distance(ammo_id, travel_dist_m)
	var pen_remaining: float = pen_nominal * (randf_range(0.75, 1.25) if apply_rng else 1.0)
	var alpha: float = float(spec["alpha_damage"])
	var base_norm: float = float(spec["normalization_deg"])
	var is_heat: bool = bool(spec["is_heat"])
	var is_he_family: bool = bool(spec["is_he_family"])
	var can_ricochet: bool = bool(spec["can_ricochet"])
	var ricochet_deg: float = float(spec["ricochet_deg"])
	var can_overmatch: bool = bool(spec["can_overmatch"])

	var screen_hit: Dictionary = hit_data.get("screen_hit", {})
	var main_hit: Dictionary = hit_data.get("main_hit", {})

	if not screen_hit.is_empty():
		var s_mm: float = float(screen_hit["nominal_mm"])
		var s_norm: Vector3 = screen_hit["world_normal"]
		var s_cos: float = clampf((-ray_dir).dot(s_norm), 0.02, 1.0)
		var s_angle_deg: float = rad_to_deg(acos(clampf(s_cos, 0.0, 1.0)))

		if is_he_family:
			pen_remaining -= s_mm * 3.0
		elif is_heat:
			var s_eff: float = s_mm / maxf(s_cos, 0.15)
			pen_remaining -= s_eff
			if not main_hit.is_empty():
				var gap_m: float = (screen_hit["world_exit"] as Vector3).distance_to(main_hit["world_pos"] as Vector3)
				var gap_penalty_frac: float = clampf((gap_m / 0.10) * 0.05, 0.0, 0.95)
				pen_remaining *= (1.0 - gap_penalty_frac)
		else:
			var s_eff_angle: float = maxf(0.0, s_angle_deg - base_norm)
			var s_eff: float = s_mm / maxf(cos(deg_to_rad(s_eff_angle)), 0.15)
			pen_remaining -= s_eff

		if pen_remaining <= 0.0:
			return {
				"hit": true, "outcome": "TRACK_STOPPED", "damage": 0.0,
				"impact_pos": screen_hit["world_pos"], "impact_normal": s_norm, "ricochet_dir": Vector3.ZERO,
				"zone_name": str(screen_hit["zone"]), "nominal_mm": s_mm, "effective_mm": s_mm * (3.0 if is_he_family else 1.0),
				"impact_angle_deg": s_angle_deg, "pen_nominal": pen_nominal, "pen_rolled": 0.0,
				"overmatch_level": 0, "module_crit": "TRACKS", "pen_chance_color": Color(0.95, 0.24, 0.20),
			}
		if main_hit.is_empty():
			return {
				"hit": true, "outcome": "TRACK_NO_HULL", "damage": 0.0,
				"impact_pos": screen_hit["world_pos"], "impact_normal": s_norm, "ricochet_dir": Vector3.ZERO,
				"zone_name": str(screen_hit["zone"]), "nominal_mm": s_mm, "effective_mm": s_mm,
				"impact_angle_deg": s_angle_deg, "pen_nominal": pen_nominal, "pen_rolled": pen_remaining,
				"overmatch_level": 0, "module_crit": "TRACKS", "pen_chance_color": Color(0.98, 0.72, 0.18),
			}

	var nominal_mm: float = float(main_hit["nominal_mm"])
	var plate_normal: Vector3 = main_hit["world_normal"]
	var impact_pos: Vector3 = main_hit["world_pos"]
	var zone_name: String = str(main_hit["zone"])
	var cos_raw: float = clampf((-ray_dir).dot(plate_normal), 0.0, 1.0)
	var impact_angle_deg: float = rad_to_deg(acos(cos_raw))

	var overmatch_level: int = 0
	var norm_deg: float = base_norm
	if can_overmatch:
		if CALIBER_MM > 3.0 * nominal_mm:
			overmatch_level = 3
			norm_deg = (base_norm * 1.4 * CALIBER_MM) / maxf(nominal_mm, 1.0)
		elif CALIBER_MM > 2.0 * nominal_mm:
			overmatch_level = 2
			norm_deg = (base_norm * 1.4 * CALIBER_MM) / maxf(nominal_mm, 1.0)

	var is_ricochet: bool = can_ricochet and overmatch_level < 3 and impact_angle_deg >= ricochet_deg
	var eff_angle_deg: float = maxf(0.0, impact_angle_deg - norm_deg)
	var eff_armor_mm: float = nominal_mm / maxf(cos(deg_to_rad(eff_angle_deg)), 0.03)

	var pen_color: Color = Color(0.95, 0.24, 0.20)
	if not is_ricochet:
		if pen_remaining >= eff_armor_mm * 1.15:
			pen_color = Color(0.24, 0.96, 0.42)
		elif pen_remaining >= eff_armor_mm * 0.78 or is_he_family:
			pen_color = Color(1.0, 0.78, 0.16)

	if is_ricochet:
		return {
			"hit": true, "outcome": "RICOCHET", "damage": 0.0,
			"impact_pos": impact_pos, "impact_normal": plate_normal,
			"ricochet_dir": ray_dir.bounce(plate_normal).normalized(),
			"zone_name": zone_name, "nominal_mm": nominal_mm, "effective_mm": eff_armor_mm,
			"impact_angle_deg": impact_angle_deg, "pen_nominal": pen_nominal, "pen_rolled": pen_remaining,
			"overmatch_level": overmatch_level, "module_crit": "", "pen_chance_color": Color(0.95, 0.24, 0.20),
		}

	if pen_remaining >= eff_armor_mm:
		var dmg: float = alpha * (randf_range(0.75, 1.25) if apply_rng else 1.0)
		var mod_crit: String = ""
		if apply_rng:
			mod_crit = _check_internal_module_hit(hit_data["hull_xform"], impact_pos, ray_dir)
			if mod_crit == "AMMO RACK" and randf() < 0.35:
				dmg *= 1.50
		return {
			"hit": true, "outcome": "PENETRATION", "damage": dmg,
			"impact_pos": impact_pos, "impact_normal": plate_normal, "ricochet_dir": Vector3.ZERO,
			"zone_name": zone_name, "nominal_mm": nominal_mm, "effective_mm": eff_armor_mm,
			"impact_angle_deg": impact_angle_deg, "pen_nominal": pen_nominal, "pen_rolled": pen_remaining,
			"overmatch_level": overmatch_level, "module_crit": mod_crit, "pen_chance_color": pen_color,
		}

	if is_he_family:
		var alpha_roll: float = alpha * (randf_range(0.75, 1.25) if apply_rng else 1.0)
		var non_pen_dmg: float = maxf(0.0, 0.5 * alpha_roll - 1.1 * nominal_mm)
		return {
			"hit": true, "outcome": "HE_NON_PEN", "damage": non_pen_dmg,
			"impact_pos": impact_pos, "impact_normal": plate_normal, "ricochet_dir": Vector3.ZERO,
			"zone_name": zone_name, "nominal_mm": nominal_mm, "effective_mm": eff_armor_mm,
			"impact_angle_deg": impact_angle_deg, "pen_nominal": pen_nominal, "pen_rolled": pen_remaining,
			"overmatch_level": 0, "module_crit": "", "pen_chance_color": Color(1.0, 0.78, 0.16),
		}

	return {
		"hit": true, "outcome": "NON_PENETRATION", "damage": 0.0,
		"impact_pos": impact_pos, "impact_normal": plate_normal, "ricochet_dir": Vector3.ZERO,
		"zone_name": zone_name, "nominal_mm": nominal_mm, "effective_mm": eff_armor_mm,
		"impact_angle_deg": impact_angle_deg, "pen_nominal": pen_nominal, "pen_rolled": pen_remaining,
		"overmatch_level": overmatch_level, "module_crit": "", "pen_chance_color": pen_color,
	}
