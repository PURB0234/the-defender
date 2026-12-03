extends Node

signal phase_changed(phase_name: String)

enum Phase { DAY, DUSK, NIGHT }

var cycle_duration: float = 240.0
var elapsed: float = 0.0
var current_phase: int = Phase.DAY
var sun: DirectionalLight3D
var world_environment: WorldEnvironment
var environment_root: Node

const PHASE_NAMES := ["DAY", "DUSK", "NIGHT"]

func setup(environment_root_node: Node) -> void:
	environment_root = environment_root_node
	sun = environment_root.get_node_or_null("Sun") as DirectionalLight3D
	world_environment = environment_root.get_node_or_null("WorldEnvironment") as WorldEnvironment
	_apply_phase()

func _process(delta: float) -> void:
	elapsed = fmod(elapsed + delta, cycle_duration)
	var progress := elapsed / cycle_duration
	var next_phase := Phase.DAY
	if progress >= 0.66:
		next_phase = Phase.NIGHT
	elif progress >= 0.33:
		next_phase = Phase.DUSK
	if next_phase != current_phase:
		current_phase = next_phase
		_apply_phase()
		phase_changed.emit(PHASE_NAMES[current_phase])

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
		env.fog_depth_begin = [88.0, 78.0, 64.0][current_phase]
		env.fog_depth_end = [265.0, 235.0, 205.0][current_phase]
		env.volumetric_fog_enabled = false
		env.ssao_enabled = false
	if environment_root.has_method("set_sky_phase"):
		environment_root.call("set_sky_phase", PHASE_NAMES[current_phase])
	if environment_root.has_method("set_night_lighting"):
		environment_root.call("set_night_lighting", current_phase == Phase.NIGHT)
