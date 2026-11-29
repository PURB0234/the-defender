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
const SUN_ENERGY := [1.35, 0.55, 0.18]
const SUN_COLORS := [
	Color(1.0, 0.96, 0.88),
	Color(1.0, 0.57, 0.34),
	Color(0.35, 0.48, 0.78)
]
const AMBIENT_ENERGY := [0.82, 0.52, 0.34]
const SKY_TOP := [Color(0.22, 0.44, 0.72), Color(0.48, 0.24, 0.30), Color(0.025, 0.045, 0.12)]
const SKY_HORIZON := [Color(0.68, 0.78, 0.87), Color(0.95, 0.48, 0.30), Color(0.09, 0.12, 0.22)]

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
	if sun != null:
		sun.light_energy = SUN_ENERGY[current_phase]
		sun.light_color = SUN_COLORS[current_phase]
		sun.rotation_degrees.x = [-42.0, -8.0, 18.0][current_phase]
	if world_environment != null and world_environment.environment != null:
		world_environment.environment.ambient_light_energy = AMBIENT_ENERGY[current_phase]
		world_environment.environment.ambient_light_color = [Color(0.78, 0.83, 0.91), Color(0.82, 0.62, 0.52), Color(0.28, 0.34, 0.48)][current_phase]
		world_environment.environment.fog_mode = Environment.FOG_MODE_DEPTH
		world_environment.environment.fog_depth_begin = 95.0
		world_environment.environment.fog_depth_end = 280.0
		world_environment.environment.volumetric_fog_enabled = false
		world_environment.environment.fog_light_color = [
			Color(0.78, 0.84, 0.90),
			Color(0.80, 0.60, 0.52),
			Color(0.22, 0.30, 0.43)
		][current_phase]
		# Shader langit memakai transisi siang, senja, dan malam sendiri.
		if environment_root != null and environment_root.has_method("set_sky_day_factor"):
			var sky_factor: float = float([1.0, 0.5, 0.0][current_phase])
			environment_root.call("set_sky_day_factor", sky_factor)
	if environment_root and environment_root.has_method("set_night_lighting"):
		environment_root.call("set_night_lighting", current_phase == Phase.NIGHT)
