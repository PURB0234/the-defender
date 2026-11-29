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

static func is_compatibility_renderer() -> bool:
	var renderer := str(ProjectSettings.get_setting("rendering/renderer/rendering_method", "forward_plus")).to_lower()
	return renderer == "gl_compatibility" or renderer == "mobile"

static func use_scorch_quad() -> bool:
	return current_preset == "LOW" or is_compatibility_renderer()

static func particle_scale_factor() -> float:
	match current_preset:
		"MEDIUM":
			return 0.65
		"LOW":
			return 0.30
		_:
			return 1.0

static func scale_particle_count(base_amount: int) -> int:
	return maxi(1, int(round(float(base_amount) * particle_scale_factor())))

static func _find_first(root: Node, type_name: String) -> Node:
	if root == null:
		return null
	if root.is_class(type_name):
		return root
	var matches := root.find_children("*", type_name, true, false)
	return matches[0] if not matches.is_empty() else null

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
		var environment_node := _find_first(target, "WorldEnvironment") as WorldEnvironment
		if environment_node != null and environment_node.environment != null:
			var env := environment_node.environment
			env.ssao_enabled = preset == "HIGH"
			env.volumetric_fog_enabled = preset == "HIGH"
			env.fog_enabled = preset != "LOW"
			env.glow_enabled = preset != "LOW"
			env.glow_bloom = 0.25 if preset == "HIGH" else 0.16
			env.fog_density = 0.0042 if preset == "HIGH" else (0.0035 if preset == "MEDIUM" else 0.0)

		var sun := _find_first(target, "DirectionalLight3D") as DirectionalLight3D
		if sun != null:
			sun.shadow_enabled = preset != "LOW"
			sun.directional_shadow_max_distance = 180.0 if preset == "HIGH" else (110.0 if preset == "MEDIUM" else 55.0)
			if preset == "HIGH":
				sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
			elif preset == "MEDIUM":
				sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS

		if tree != null:
			for node in tree.get_nodes_in_group("performance_particles"):
				if node is GPUParticles3D:
					var particles := node as GPUParticles3D
					var base_amount := int(particles.get_meta("base_amount", particles.amount))
					particles.set_meta("base_amount", base_amount)
					particles.amount = scale_particle_count(base_amount)
		if target.has_method("apply_graphics_quality"):
			target.call("apply_graphics_quality", preset)
		target.set_meta("graphics_preset", preset)
	return preset
