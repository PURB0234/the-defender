extends RefCounted

# ==============================================================================
# ENEMIES — ROSTER STATS, PROFILES, DISPLAY NAMES & RADAR COLORS
# ==============================================================================

const TYPE_INFANTRY: int = 0
const TYPE_SHERMAN: int = 1
const TYPE_HELICOPTER: int = 3
const TYPE_SCOUT: int = 4
const TYPE_BOSS_JET: int = 6
const TYPE_LANDING_CRAFT: int = 7

static func is_vehicle(enemy_type: int) -> bool:
	return enemy_type in [TYPE_SHERMAN, TYPE_BOSS_JET, TYPE_LANDING_CRAFT]

static func is_boss(enemy_type: int) -> bool:
	return enemy_type == TYPE_BOSS_JET

static func is_infantry(enemy_type: int) -> bool:
	return enemy_type == TYPE_INFANTRY or enemy_type == TYPE_SCOUT

static func get_display_name(enemy_type: int) -> String:
	match enemy_type:
		TYPE_INFANTRY:
			return "INFANTRY"
		TYPE_SCOUT:
			return "RECON SCOUT"
		TYPE_SHERMAN:
			return "M4 SHERMAN"
		TYPE_BOSS_JET:
			return "STRIKE JET OVERLORD"
		TYPE_LANDING_CRAFT:
			return "ARMORED LANDING CRAFT"
	return "HOSTILE"

static func get_radar_color(enemy_type: int) -> Color:
	match enemy_type:
		TYPE_INFANTRY:
			return Color(1.0, 0.22, 0.22)
		TYPE_SHERMAN:
			return Color(0.95, 0.72, 0.18)
		TYPE_HELICOPTER:
			return Color(0.25, 0.88, 1.0)
		TYPE_SCOUT:
			return Color(0.95, 0.35, 0.55)
		TYPE_BOSS_JET:
			return Color(1.0, 0.28, 0.95)
	return Color.RED

static func build_unit_profile(enemy_type: int) -> Dictionary:
	var profile: Dictionary = {
		"max_hp": 60.0,
		"armor": 0.0,
		"armor_tier": "unarmored",
		"variant_name": "standard",
		"variant_color": Color(0.55, 0.82, 0.42),
		"tactic_style": 0,
		"tactic_side": -1.0 if randf() < 0.5 else 1.0,
		"move_speed": 7.0,
		"stop_distance": 16.0,
		"attack_damage": 5.0,
		"attack_interval": 1.6,
		"reward_coins": 50,
		"score_value": 100,
	}

	match enemy_type:
		TYPE_INFANTRY:
			profile["max_hp"] = 52.0
			profile["armor"] = 0.0
			profile["armor_tier"] = "unarmored"
			profile["variant_name"] = "infantry"
			profile["variant_color"] = Color(0.48, 0.78, 0.38)
			profile["tactic_style"] = randi_range(0, 2)
			profile["move_speed"] = randf_range(6.2, 8.2)
			profile["stop_distance"] = randf_range(13.0, 22.0)
			profile["attack_damage"] = 3.0
			profile["attack_interval"] = randf_range(1.4, 2.1)
			profile["reward_coins"] = 45
			profile["score_value"] = 100
		TYPE_SHERMAN:
			profile["max_hp"] = 520.0
			profile["armor"] = 0.82
			profile["armor_tier"] = "heavy_armor"
			profile["variant_name"] = "m4_sherman"
			profile["variant_color"] = Color(0.72, 0.70, 0.48)
			profile["move_speed"] = 4.2
			profile["stop_distance"] = randf_range(30.0, 38.0)
			profile["attack_damage"] = 13.0
			profile["attack_interval"] = 3.0
			profile["reward_coins"] = 280
			profile["score_value"] = 560
		TYPE_SCOUT:
			profile["max_hp"] = 38.0
			profile["armor"] = 0.0
			profile["armor_tier"] = "unarmored"
			profile["variant_name"] = "scout_infantry"
			profile["variant_color"] = Color(0.88, 0.44, 0.38)
			profile["tactic_style"] = randi_range(0, 2)
			profile["move_speed"] = randf_range(10.5, 13.0)
			profile["stop_distance"] = randf_range(10.0, 16.0)
			profile["attack_damage"] = 2.2
			profile["attack_interval"] = randf_range(0.95, 1.35)
			profile["reward_coins"] = 55
			profile["score_value"] = 130
		TYPE_LANDING_CRAFT:
			var armored_transport: bool = randf() < 0.5
			profile["variant_name"] = "armored_transport" if armored_transport else "fast_landing_craft"
			profile["variant_color"] = Color(0.82, 0.42, 0.24) if armored_transport else Color(0.34, 0.78, 0.88)
			profile["max_hp"] = 900.0 if armored_transport else 620.0
			profile["armor"] = 0.82 if armored_transport else 0.56
			profile["armor_tier"] = "heavy_armor" if armored_transport else "light_armor"
			profile["move_speed"] = 7.2 if armored_transport else 11.0
			profile["stop_distance"] = 42.0
			profile["attack_damage"] = 12.0 if armored_transport else 8.0
			profile["attack_interval"] = 2.35
			profile["reward_coins"] = 480 if armored_transport else 420
			profile["score_value"] = 1080 if armored_transport else 950
		TYPE_BOSS_JET:
			profile["max_hp"] = 920.0
			profile["armor"] = 0.62
			profile["armor_tier"] = "light_armor"
			profile["variant_name"] = "strike_jet"
			profile["variant_color"] = Color(0.86, 0.28, 0.88)
			profile["move_speed"] = 32.0
			profile["stop_distance"] = 48.0
			profile["attack_damage"] = 11.0
			profile["attack_interval"] = 1.65
			profile["reward_coins"] = 750
			profile["score_value"] = 1800

	# Semua kendaraan tempur memiliki 5x HP dasar; infanteri/scout tetap normal.
	if is_vehicle(enemy_type):
		profile["max_hp"] = float(profile["max_hp"]) * 5.0
	return profile
