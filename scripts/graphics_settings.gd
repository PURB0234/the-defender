@tool
extends RefCounted
class_name GraphicsSettings

const PRESETS := ["HIGH", "MEDIUM", "LOW / COMPATIBILITY"]
static var current_preset: String = "MEDIUM"

static func normalize_preset(value: String) -> String:
	var key := value.strip_edges().to_upper()
	if key.begins_with("LOW"):
		return "LOW"
	if key == "MEDIUM":
		return "MEDIUM"
	return "HIGH"

static func is_compatibility_renderer() -> bool:
	var renderer := str(ProjectSettings.get_setting("rendering/renderer/rendering_method", "gl_compatibility")).to_lower()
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
	# Do not mutate the editor's root viewport when previewing a map.
	if not Engine.is_editor_hint() and tree != null and tree.root != null:
		match preset:
			"HIGH":
				tree.root.msaa_3d = Viewport.MSAA_4X
			"MEDIUM":
				tree.root.msaa_3d = Viewport.MSAA_2X
			_:
				tree.root.msaa_3d = Viewport.MSAA_DISABLED

	if target != null:
		if target.has_method("apply_graphics_quality"):
			target.call("apply_graphics_quality", preset)
		if not Engine.is_editor_hint() and tree != null:
			for node in tree.get_nodes_in_group("performance_particles"):
				if node is GPUParticles3D:
					var particles := node as GPUParticles3D
					var base_amount := int(particles.get_meta("base_amount", particles.amount))
					particles.set_meta("base_amount", base_amount)
					particles.amount = scale_particle_count(base_amount)
		target.set_meta("graphics_preset", preset)
	return preset
