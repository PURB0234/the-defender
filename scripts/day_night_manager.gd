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
const AMBIENT_ENERGY := [0.65, 0.32, 0.18]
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
		world_environment.environment.fog_density = [0.0035, 0.0055, 0.0075][current_phase]
		world_environment.environment.volumetric_fog_density = [0.009, 0.014, 0.020][current_phase]
		world_environment.environment.fog_light_color = [
			Color(0.68, 0.75, 0.82),
			Color(0.72, 0.42, 0.34),
			Color(0.10, 0.16, 0.27)
		][current_phase]
		var sky := world_environment.environment.sky
		if sky != null and sky.sky_material is ProceduralSkyMaterial:
			var sky_material := sky.sky_material as ProceduralSkyMaterial
			sky_material.sky_top_color = SKY_TOP[current_phase]
			sky_material.sky_horizon_color = SKY_HORIZON[current_phase]
	if environment_root and environment_root.has_method("set_night_lighting"):
		environment_root.call("set_night_lighting", current_phase == Phase.NIGHT)
