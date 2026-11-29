extends RefCounted
class_name GraphicsSettings

const PRESETS := ["HIGH", "MEDIUM", "LOW / COMPATIBILITY"]
static var current_preset: String = "HIGH"

static func normalize_preset(value: String) -> String:
	var key := value.strip_edges().to_upper()
	if key.begins_with("LOW"):
		return "LOW"
	if key == "MEDIUM":
		return "MEDIUM"
	return "HIGH"

static func apply(level: String, target: Node = null) -> String:
	var preset := normalize_preset(level)
	current_preset = preset
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null:
		match preset:
			"HIGH":
				tree.root.msaa_3d = Viewport.MSAA_4X
			"MEDIUM":
				tree.root.msaa_3d = Viewport.MSAA_2X
			_:
				tree.root.msaa_3d = Viewport.MSAA_DISABLED
	if target != null:
		var environment_node := target.get_node_or_null("WorldEnvironment") as WorldEnvironment
		if environment_node != null and environment_node.environment != null:
			var env := environment_node.environment
			env.ssao_enabled = preset == "HIGH"
			env.volumetric_fog_enabled = preset == "HIGH"
			env.glow_enabled = preset != "LOW"
			env.glow_bloom = 0.25 if preset == "HIGH" else 0.16
			env.fog_density = 0.0042 if preset == "HIGH" else (0.0035 if preset == "MEDIUM" else 0.0025)
		var sun := target.get_node_or_null("Sun") as DirectionalLight3D
		if sun != null:
			sun.shadow_enabled = preset != "LOW"
			sun.directional_shadow_max_distance = 180.0 if preset == "HIGH" else 90.0
		for node in target.get_tree().get_nodes_in_group("performance_particles"):
			if node is GPUParticles3D:
				var particles := node as GPUParticles3D
				var base_amount := int(particles.get_meta("base_amount", particles.amount))
				var factor := 1.0 if preset == "HIGH" else (0.65 if preset == "MEDIUM" else 0.30)
				particles.amount = maxi(1, int(round(float(base_amount) * factor)))
		target.set_meta("graphics_preset", preset)
	return preset
