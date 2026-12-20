@tool
extends Node

signal phase_changed(phase_name: String)

enum Phase { DAY, DUSK, NIGHT }

const PHASE_NAMES := ["DAY", "DUSK", "NIGHT"]
const MapPresetsScript = preload("res://scripts/world/map_presets.gd")
const PHASE_DISPLAY_NAMES: Array[String] = [
	"SIANG CERAH (Day)",
	"SENJA / DUSK (Dusk)",
	"MALAM HARI (Night)"
]

# Auto-cycle dimatikan: cuaca/waktu tetap sesuai pilihan pemain di Main Menu (default: Siang Cerah).
var auto_cycle: bool = false
var current_phase: int = Phase.DAY
var sun: DirectionalLight3D
var world_environment: WorldEnvironment
var environment_root: Node


static func normalize_phase_name(raw_name: String) -> String:
	var key := raw_name.strip_edges().to_upper()
	if PHASE_NAMES.has(key):
		return key
	return "DAY"


func setup(environment_root_node: Node, initial_phase_name: String = "DAY") -> void:
	environment_root = environment_root_node
	sun = environment_root.get_node_or_null("Sun") as DirectionalLight3D
	world_environment = environment_root.get_node_or_null("WorldEnvironment") as WorldEnvironment
	set_phase_by_name(initial_phase_name, false)


func set_phase_by_name(phase_name: String, emit_banner: bool = false) -> void:
	var normalized := normalize_phase_name(phase_name)
	var idx := PHASE_NAMES.find(normalized)
	current_phase = idx if idx >= 0 else Phase.DAY
	_apply_phase()
	if emit_banner:
		phase_changed.emit(PHASE_NAMES[current_phase])


func get_phase_name() -> String:
	return PHASE_NAMES[current_phase]


func _apply_phase() -> void:
	if environment_root == null:
		return
	sun = environment_root.get_node_or_null("Sun") as DirectionalLight3D
	world_environment = environment_root.get_node_or_null("WorldEnvironment") as WorldEnvironment

	var preset: Dictionary = {}
	if environment_root.has_method("get_map_preset"):
		preset = environment_root.call("get_map_preset")

	var day_sun_energy: float = float(preset.get("sun_energy", 1.04))
	var day_sun_color: Color = preset.get("sun_color", Color(0.98, 0.94, 0.86))
	var day_ambient: float = float(preset.get("ambient_energy", 0.40))
	var day_fog: Color = preset.get("fog_color", Color(0.58, 0.64, 0.70))
	var day_exp: float = float(preset.get("exposure", 0.87))

	var sun_energies := [day_sun_energy, 0.56, 0.20]
	var sun_colors := [day_sun_color, Color(0.96, 0.56, 0.34), Color(0.34, 0.46, 0.74)]
	var ambient_energies := [day_ambient, 0.28, 0.16]
	var fog_colors := [day_fog, Color(0.72, 0.44, 0.30), Color(0.06, 0.09, 0.16)]

	if sun != null:
		sun.light_energy = sun_energies[current_phase]
		sun.light_color = sun_colors[current_phase]
		sun.rotation_degrees.x = [-40.0, -14.0, -28.0][current_phase]
	if world_environment != null and world_environment.environment != null:
		var env := world_environment.environment
		env.ambient_light_energy = ambient_energies[current_phase]
		env.tonemap_exposure = [day_exp, 0.84, 0.92][current_phase]
		env.fog_mode = Environment.FOG_MODE_DEPTH
		env.fog_light_color = fog_colors[current_phase]
		var active_map_id: String = str(environment_root.get("current_map_id"))
		var fog_range: Vector2 = MapPresetsScript.get_fog_depth_range(active_map_id, current_phase)
		var active_quality: String = str(environment_root.get("graphics_quality")).to_lower()
		var keep_inland_quality_offset: bool = active_map_id != "BEACHHEAD" and not MapPresetsScript.APPLY_BEACHHEAD_VISIBILITY_TO_ALL_MAPS and current_phase == Phase.DAY
		if keep_inland_quality_offset and active_quality == "low":
			fog_range = Vector2(98.0, 275.0)
		elif keep_inland_quality_offset and active_quality == "medium":
			fog_range = Vector2(90.0, 265.0)
		env.fog_depth_begin = fog_range.x
		env.fog_depth_end = fog_range.y
		environment_root.set("active_fog_phase", current_phase)
		env.volumetric_fog_enabled = false
		env.ssao_enabled = false
	if environment_root.has_method("set_sky_phase"):
		environment_root.call("set_sky_phase", PHASE_NAMES[current_phase])
	if environment_root.has_method("set_night_lighting"):
		environment_root.call("set_night_lighting", current_phase == Phase.NIGHT)
