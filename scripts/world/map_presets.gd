@tool
extends RefCounted
class_name MapPresets

const MAP_ORDER := ["AIRFIELD", "DESERT", "HIGHLAND", "BEACHHEAD"]

# Beachhead visibility tuning. Keep within the authored ~600 m ocean horizon and 800 m player camera.
# Recommended: 350.0..650.0; above 650 m may expose the ocean edge, and >800 m reaches camera clipping.
const BEACHHEAD_FOG_VISIBILITY_DISTANCE: float = 580.0
const APPLY_BEACHHEAD_VISIBILITY_TO_ALL_MAPS: bool = false
const HIGH_QUALITY_BLOOM_STRENGTH: float = 0.10

static func get_fog_depth_range(map_id: String, phase: int = 0) -> Vector2:
	var normalized_id: String = normalize_id(map_id)
	var is_beachhead: bool = normalized_id == "BEACHHEAD"
	var base_end: float = maxf(120.0, BEACHHEAD_FOG_VISIBILITY_DISTANCE) if (is_beachhead or APPLY_BEACHHEAD_VISIBILITY_TO_ALL_MAPS) else 265.0
	var safe_phase: int = clampi(phase, 0, 2)
	var end_multipliers: Array[float] = [1.0, 0.8868, 0.7736]
	var beachhead_begin_ratios: Array[float] = [0.37, 0.35, 0.32]
	var inland_begin_ratios: Array[float] = [0.332, 0.332, 0.312]
	var fog_end: float = base_end * end_multipliers[safe_phase]
	var begin_ratio: float = beachhead_begin_ratios[safe_phase] if (is_beachhead or APPLY_BEACHHEAD_VISIBILITY_TO_ALL_MAPS) else inland_begin_ratios[safe_phase]
	return Vector2(fog_end * begin_ratio, fog_end)


static func get_display_names() -> Array[String]:
	return [
		"MAINLAND DEFENSE (Airfield)",
		"GURUN PERBATASAN (Desert)",
		"DATARAN TINGGI (Highland)",
		"BEACHHEAD ASSAULT (Coastal Landing)"
	]

static func normalize_id(raw_id: String) -> String:
	var key := raw_id.strip_edges().to_upper()
	if MAP_ORDER.has(key):
		return key
	return "AIRFIELD"

static func get_preset(map_id: String) -> Dictionary:
	var key := normalize_id(map_id)
	match key:
		"BEACHHEAD":
			return {
				"id": "BEACHHEAD",
				"label": "BEACHHEAD ASSAULT",
				"layout_scene": "res://scenes/maps/beachhead_assault.tscn",
				"tex_primary": "res://assets/textures/terrain/beach_wet_sand.png",
				"tex_secondary": "res://assets/textures/terrain/airfield_dirt_worn.png",
				"tex_dark": "res://assets/textures/terrain/airfield_mud_dark.png",
				"tex_mountain": "res://assets/textures/terrain/airfield_mountain_cliff.png",
				"tex_asphalt": "res://assets/textures/terrain/asphalt_cracked.png",
				"sky_day": "res://assets/textures/terrain/sky_beach_day.png",
				"sun_color": Color(1.0, 0.95, 0.84),
				"sun_energy": 1.02,
				"ambient_energy": 0.46,
				"fog_color": Color(0.54, 0.66, 0.80),
				"fog_depth_begin": 165.0,
				"fog_depth_end": 460.0,
				"exposure": 0.84,
				"wall_tint": Color(0.78, 0.76, 0.68),
				"sandbag_tint": Color(0.72, 0.62, 0.42),
				"hangar_tint": Color(0.78, 0.76, 0.68),
				"shoulder_color": Color(0.36, 0.32, 0.24),
				"road_enabled": 0.0,
				"road_tint": Color(0.76, 0.68, 0.56),
				"field_tile": 0.10,
				"rock_tile": 0.028,
				"noise_seed": 6319,
				"mountain_height_mult": 0.0,
				"mountain_ridge_sharpness": 1.32,
				"has_ocean": true,
				"water_height": 0.0,
				"ocean_albedo": "res://assets/textures/terrain/ocean_water_albedo.png",
				"ocean_normal": "res://assets/textures/terrain/ocean_water_normal.png",
				"wet_sand_normal": "res://assets/textures/terrain/beach_wet_sand_normal.png",
				"sea_sector_min_deg": -75.0,
				"sea_sector_max_deg": 75.0
			}
		"DESERT":
			return {
				"id": "DESERT",
				"label": "GURUN PERBATASAN",
				"layout_scene": "res://scenes/maps/desert_border.tscn",
				"tex_primary": "res://assets/textures/terrain/desert_sand_packed.png",
				"tex_secondary": "res://assets/textures/terrain/desert_gravel_dark.png",
				"tex_dark": "res://assets/textures/terrain/airfield_mud_dark.png",
				"tex_mountain": "res://assets/textures/terrain/desert_canyon_rock.png",
				"tex_asphalt": "res://assets/textures/terrain/asphalt_cracked.png",
				"sky_day": "res://assets/textures/terrain/sky_desert_day.png",
				"sun_color": Color(1.0, 0.90, 0.74),
				"sun_energy": 1.08,
				"ambient_energy": 0.42,
				"fog_color": Color(0.68, 0.61, 0.50),
				"exposure": 0.86,
				"wall_tint": Color(0.95, 0.87, 0.76),
				"sandbag_tint": Color(0.96, 0.88, 0.74),
				"hangar_tint": Color(0.96, 0.89, 0.80),
				"shoulder_color": Color(0.42, 0.34, 0.23),
				"road_enabled": 0.65,
				"road_tint": Color(0.76, 0.68, 0.56),
				"field_tile": 0.09,
				"rock_tile": 0.028,
				"noise_seed": 7711,
				"mountain_height_mult": 1.15,
				"mountain_ridge_sharpness": 1.35
			}
		"HIGHLAND":
			return {
				"id": "HIGHLAND",
				"label": "DATARAN TINGGI",
				"layout_scene": "res://scenes/maps/highland_defense.tscn",
				"tex_primary": "res://assets/textures/terrain/highland_moss_grass.png",
				"tex_secondary": "res://assets/textures/terrain/airfield_dirt_worn.png",
				"tex_dark": "res://assets/textures/terrain/highland_mud_wet.png",
				"tex_mountain": "res://assets/textures/terrain/highland_slate_rock.png",
				"tex_asphalt": "res://assets/textures/terrain/asphalt_cracked.png",
				"sky_day": "res://assets/textures/terrain/sky_highland_day.png",
				"sun_color": Color(0.88, 0.92, 0.98),
				"sun_energy": 0.92,
				"ambient_energy": 0.38,
				"fog_color": Color(0.47, 0.53, 0.58),
				"exposure": 0.88,
				"wall_tint": Color(0.84, 0.86, 0.88),
				"sandbag_tint": Color(0.82, 0.81, 0.76),
				"hangar_tint": Color(0.82, 0.85, 0.88),
				"shoulder_color": Color(0.24, 0.23, 0.19),
				"road_enabled": 1.0,
				"road_tint": Color(0.85, 0.87, 0.90),
				"field_tile": 0.095,
				"rock_tile": 0.026,
				"noise_seed": 9311,
				"mountain_height_mult": 1.25,
				"mountain_ridge_sharpness": 1.45
			}
		_:
			# AIRFIELD (Default): Gritty classic The Last Defender battlefield
			return {
				"id": "AIRFIELD",
				"label": "PANGKALAN UDARA",
				"layout_scene": "res://scenes/maps/mainland_defense.tscn",
				"tex_primary": "res://assets/textures/terrain/airfield_grass_dry.png",
				"tex_secondary": "res://assets/textures/terrain/airfield_dirt_worn.png",
				"tex_dark": "res://assets/textures/terrain/airfield_mud_dark.png",
				"tex_mountain": "res://assets/textures/terrain/airfield_mountain_cliff.png",
				"tex_asphalt": "res://assets/textures/terrain/asphalt_cracked.png",
				"sky_day": "res://assets/textures/terrain/sky_airfield_day.png",
				"sun_color": Color(0.98, 0.94, 0.86),
				"sun_energy": 1.04,
				"ambient_energy": 0.40,
				"fog_color": Color(0.58, 0.64, 0.70),
				"exposure": 0.87,
				"wall_tint": Color(0.90, 0.89, 0.85),
				"sandbag_tint": Color(0.88, 0.84, 0.76),
				"hangar_tint": Color(0.88, 0.87, 0.84),
				"shoulder_color": Color(0.32, 0.29, 0.22),
				"road_enabled": 1.0,
				"road_tint": Color(0.92, 0.92, 0.90),
				"field_tile": 0.10,
				"rock_tile": 0.028,
				"noise_seed": 4217,
				"mountain_height_mult": 1.08,
				"mountain_ridge_sharpness": 1.25
			}
