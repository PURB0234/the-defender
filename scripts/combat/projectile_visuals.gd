extends RefCounted

# ==============================================================================
# COMBAT — PROJECTILE 3D VISUAL RIG BUILDERS (FLAK 88, DUAL AA, FLAK 38, ENEMY)
# ==============================================================================

const VFX = preload("res://scripts/vfx.gd")
const GraphicsSettings = preload("res://scripts/core/graphics_settings.gd")

static var _heavy_aa_tracer_mesh: CylinderMesh
static var _heavy_aa_tracer_material: StandardMaterial3D

static func build_flak88_visual(proj: Node3D, color: Color) -> Dictionary:
	var _glow_material: StandardMaterial3D = null
	var _tracer_streak: Node3D = null
	var _thruster_flame: MeshInstance3D = null
	var _flame_material: StandardMaterial3D = null
	var casing_material := StandardMaterial3D.new()
	casing_material.albedo_color = Color(0.34, 0.38, 0.32)
	casing_material.metallic = 0.82
	casing_material.roughness = 0.28
	var nose_material := StandardMaterial3D.new()
	nose_material.albedo_color = Color(0.22, 0.25, 0.21)
	nose_material.metallic = 0.74
	nose_material.roughness = 0.30
	var band_material := StandardMaterial3D.new()
	band_material.albedo_color = Color(0.62, 0.48, 0.22)
	band_material.metallic = 0.88
	band_material.roughness = 0.24

	var casing := MeshInstance3D.new()
	casing.name = "Flak88_Shell_Casing"
	var casing_mesh := CylinderMesh.new()
	casing_mesh.top_radius = 0.060
	casing_mesh.bottom_radius = 0.060
	casing_mesh.height = 0.42
	casing_mesh.radial_segments = 16
	casing.mesh = casing_mesh
	casing.rotation_degrees.x = 90.0
	casing.material_override = casing_material
	proj.add_child(casing)

	var warhead := MeshInstance3D.new()
	warhead.name = "Flak88_Explosive_Warhead"
	var warhead_mesh := CylinderMesh.new()
	warhead_mesh.top_radius = 0.0
	warhead_mesh.bottom_radius = 0.060
	warhead_mesh.height = 0.18
	warhead_mesh.radial_segments = 16
	warhead.mesh = warhead_mesh
	warhead.rotation_degrees.x = -90.0
	warhead.position.z = -0.29
	warhead.material_override = nose_material
	proj.add_child(warhead)

	var driving_band := MeshInstance3D.new()
	var band_mesh := CylinderMesh.new()
	band_mesh.top_radius = 0.064
	band_mesh.bottom_radius = 0.064
	band_mesh.height = 0.045
	band_mesh.radial_segments = 16
	driving_band.mesh = band_mesh
	driving_band.rotation_degrees.x = 90.0
	driving_band.position.z = 0.10
	driving_band.material_override = band_material
	proj.add_child(driving_band)

	for fin_index in range(4):
		var fin := MeshInstance3D.new()
		fin.name = "Flak88_TailFin_%d" % fin_index
		var fin_mesh := BoxMesh.new()
		fin_mesh.size = Vector3(0.018, 0.15, 0.15)
		fin.mesh = fin_mesh
		fin.position = Vector3(0.0, 0.0, 0.24)
		fin.rotation.z = float(fin_index) * PI * 0.5
		fin.material_override = nose_material
		proj.add_child(fin)

	var tracer := MeshInstance3D.new()
	tracer.name = "Flak88_Tracer"
	var tracer_mesh := SphereMesh.new()
	tracer_mesh.radius = 0.022
	tracer_mesh.height = 0.044
	tracer.mesh = tracer_mesh
	tracer.position.z = 0.30
	var tracer_material := StandardMaterial3D.new()
	tracer_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	tracer_material.albedo_color = color
	tracer_material.emission_enabled = true
	tracer_material.emission = color
	tracer_material.emission_energy_multiplier = 3.0
	tracer.material_override = tracer_material
	_glow_material = tracer_material
	proj.add_child(tracer)
	return {"glow_material": _glow_material, "tracer_streak": _tracer_streak, "thruster_flame": _thruster_flame, "flame_material": _flame_material}

static func build_chain_gun_visual(proj: Node3D, color: Color) -> Dictionary:
	var _glow_material: StandardMaterial3D = null
	var _tracer_streak: Node3D = null
	var _thruster_flame: MeshInstance3D = null
	var _flame_material: StandardMaterial3D = null
	var bullet_body := MeshInstance3D.new()
	bullet_body.name = "M230_30mm_TracerRound"
	var bullet_mesh := CylinderMesh.new()
	bullet_mesh.top_radius = 0.032
	bullet_mesh.bottom_radius = 0.046
	bullet_mesh.height = 0.34
	bullet_mesh.radial_segments = 8
	bullet_body.mesh = bullet_mesh
	bullet_body.rotation_degrees.x = 90.0
	var bullet_material := StandardMaterial3D.new()
	bullet_material.albedo_color = color
	bullet_material.metallic = 0.62
	bullet_material.roughness = 0.32
	bullet_material.emission_enabled = true
	bullet_material.emission = color
	bullet_material.emission_energy_multiplier = 1.6
	bullet_body.material_override = bullet_material
	_glow_material = bullet_material
	proj.add_child(bullet_body)

	var tracer := MeshInstance3D.new()
	tracer.name = "M230_TracerStreak"
	var tracer_mesh := CylinderMesh.new()
	tracer_mesh.top_radius = 0.012
	tracer_mesh.bottom_radius = 0.012
	tracer_mesh.height = 1.55
	tracer_mesh.radial_segments = 6
	tracer.mesh = tracer_mesh
	tracer.rotation_degrees.x = 90.0
	tracer.position.z = 0.90
	var tracer_material := StandardMaterial3D.new()
	tracer_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	tracer_material.albedo_color = Color(1.0, 0.82, 0.42, 0.84)
	tracer_material.emission_enabled = true
	tracer_material.emission = Color(1.0, 0.56, 0.16)
	tracer_material.emission_energy_multiplier = 2.8
	tracer_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	tracer.material_override = tracer_material
	proj.add_child(tracer)
	tracer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bullet_body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return {"glow_material": _glow_material, "tracer_streak": _tracer_streak, "thruster_flame": _thruster_flame, "flame_material": _flame_material}

static func build_standard_visual(proj: Node3D, color: Color, is_flak_shell: bool, gravity_scale: float, homing_target: Node3D) -> Dictionary:
	var _glow_material: StandardMaterial3D = null
	var _tracer_streak: Node3D = null
	var _thruster_flame: MeshInstance3D = null
	var _flame_material: StandardMaterial3D = null
	if is_flak_shell:
		var shell_mat := StandardMaterial3D.new()
		shell_mat.albedo_color = Color(0.30, 0.35, 0.32)
		shell_mat.metallic = 0.86
		shell_mat.roughness = 0.30
		var shell_body := MeshInstance3D.new()
		var shell_mesh := CylinderMesh.new()
		shell_mesh.top_radius = 0.045
		shell_mesh.bottom_radius = 0.058
		shell_mesh.height = 0.30
		shell_mesh.radial_segments = 12
		shell_body.mesh = shell_mesh
		shell_body.rotation_degrees.x = 90.0
		shell_body.material_override = shell_mat
		proj.add_child(shell_body)

		var shell_nose := MeshInstance3D.new()
		var nose_mesh := CylinderMesh.new()
		nose_mesh.top_radius = 0.0
		nose_mesh.bottom_radius = 0.046
		nose_mesh.height = 0.12
		nose_mesh.radial_segments = 12
		shell_nose.mesh = nose_mesh
		shell_nose.rotation_degrees.x = -90.0
		shell_nose.position.z = -0.20
		shell_nose.material_override = shell_mat
		proj.add_child(shell_nose)

		var tracer := MeshInstance3D.new()
		var tracer_mesh := SphereMesh.new()
		tracer_mesh.radius = 0.018
		tracer_mesh.height = 0.036
		tracer.mesh = tracer_mesh
		tracer.position.z = -0.255
		var tracer_mat := StandardMaterial3D.new()
		tracer_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		tracer_mat.albedo_color = Color(1.0, 0.94, 0.72, 1.0)
		tracer_mat.emission_enabled = true
		tracer_mat.emission = Color(1.0, 0.78, 0.28)
		tracer_mat.emission_energy_multiplier = 4.0
		tracer.material_override = tracer_mat
		proj.add_child(tracer)

		var tracer_core := MeshInstance3D.new()
		tracer_core.name = "Tracer40mmCore"
		var core_mesh := CylinderMesh.new()
		core_mesh.top_radius = 0.038
		core_mesh.bottom_radius = 0.038
		core_mesh.height = 2.6
		core_mesh.radial_segments = 8
		tracer_core.mesh = core_mesh
		tracer_core.rotation_degrees.x = 90.0
		tracer_core.position.z = 1.30
		var core_mat := StandardMaterial3D.new()
		core_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		core_mat.albedo_color = Color(1.0, 0.94, 0.72, 1.0)
		core_mat.emission_enabled = true
		core_mat.emission = Color(1.0, 0.78, 0.28)
		core_mat.emission_energy_multiplier = 4.0
		tracer_core.material_override = core_mat
		proj.add_child(tracer_core)

		var streak_gradient := Gradient.new()
		streak_gradient.set_color(0, Color(1.0, 0.96, 0.76, 1.0))
		streak_gradient.add_point(0.42, Color(1.0, 0.42, 0.08, 0.78))
		streak_gradient.set_color(1, Color(1.0, 0.12, 0.015, 0.0))
		var streak_texture := GradientTexture2D.new()
		streak_texture.gradient = streak_gradient
		streak_texture.fill_from = Vector2(0.5, 0.0)
		streak_texture.fill_to = Vector2(0.5, 1.0)
		_tracer_streak = Node3D.new()
		_tracer_streak.name = "TracerStreak"
		proj.add_child(_tracer_streak)
		for streak_index in range(2):
			var streak := MeshInstance3D.new()
			var streak_mesh := QuadMesh.new()
			streak_mesh.size = Vector2(0.11, 7.5)
			streak.mesh = streak_mesh
			streak.position.z = 3.75
			streak.basis = Basis(Vector3.RIGHT, Vector3.BACK, Vector3.DOWN) if streak_index == 0 else Basis(Vector3.UP, Vector3.BACK, Vector3.RIGHT)
			var streak_mat := StandardMaterial3D.new()
			streak_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			streak_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			streak_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			streak_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
			streak_mat.no_depth_test = false
			streak_mat.albedo_texture = streak_texture
			streak_mat.albedo_color = Color.WHITE
			streak_mat.emission_enabled = true
			streak_mat.emission = Color(1.0, 0.38, 0.06)
			streak_mat.emission_energy_multiplier = 2.6
			streak.material_override = streak_mat
			_tracer_streak.add_child(streak)
		_tracer_streak.scale.z = 0.15
		return {"glow_material": _glow_material, "tracer_streak": _tracer_streak, "thruster_flame": _thruster_flame, "flame_material": _flame_material}

	var armor := StandardMaterial3D.new()
	armor.albedo_color = Color(0.28, 0.32, 0.25)
	armor.metallic = 0.68
	armor.roughness = 0.34
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.09, 0.10, 0.09)
	dark.metallic = 0.52
	dark.roughness = 0.48

	var body := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.12
	cyl.bottom_radius = 0.17
	cyl.height = 1.12
	cyl.radial_segments = 12
	body.mesh = cyl
	body.rotation_degrees.x = 90.0
	body.material_override = armor
	proj.add_child(body)

	var nose := MeshInstance3D.new()
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = 0.14
	cone.height = 0.34
	cone.radial_segments = 12
	nose.mesh = cone
	nose.rotation_degrees.x = -90.0
	nose.position.z = -0.70
	nose.material_override = dark
	proj.add_child(nose)

	for side in [-1.0, 1.0]:
		for vertical in [-1.0, 1.0]:
			var fin := MeshInstance3D.new()
			var fin_mesh := BoxMesh.new()
			fin_mesh.size = Vector3(0.035, 0.28, 0.34)
			fin.mesh = fin_mesh
			fin.position = Vector3(side * 0.16, vertical * 0.10, 0.40)
			fin.material_override = dark
			proj.add_child(fin)

	var thruster := MeshInstance3D.new()
	var flame_mesh := CylinderMesh.new()
	flame_mesh.top_radius = 0.03
	flame_mesh.bottom_radius = 0.17
	flame_mesh.height = 0.62
	flame_mesh.radial_segments = 10
	thruster.mesh = flame_mesh
	thruster.rotation_degrees.x = -90.0
	thruster.position.z = 0.82
	var flame_mat := StandardMaterial3D.new()
	flame_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flame_mat.albedo_color = Color(1.0, 0.38, 0.08, 0.85)
	flame_mat.emission_enabled = true
	flame_mat.emission = Color(1.0, 0.24, 0.035)
	flame_mat.emission_energy_multiplier = 5.0
	flame_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	thruster.material_override = flame_mat
	_thruster_flame = thruster
	_flame_material = flame_mat
	proj.add_child(thruster)

	var glow := MeshInstance3D.new()
	var sp := SphereMesh.new()
	sp.radius = 0.10
	sp.height = 0.20
	glow.mesh = sp
	glow.position = Vector3(0.0, 0.0, 0.94)
	var gmat := StandardMaterial3D.new()
	gmat.albedo_color = color
	gmat.emission_enabled = true
	gmat.emission = color
	gmat.emission_energy_multiplier = 3.0
	gmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.material_override = gmat
	_glow_material = gmat
	proj.add_child(glow)

	var trail := GPUParticles3D.new()
	trail.amount = GraphicsSettings.scale_particle_count(28)
	trail.set_meta("base_amount", 28)
	trail.add_to_group("performance_particles")
	trail.lifetime = 1.35
	trail.emitting = true
	trail.local_coords = false
	var trail_process := ParticleProcessMaterial.new()
	trail_process.direction = Vector3(0.0, 0.0, 1.0)
	trail_process.spread = 13.0
	trail_process.initial_velocity_min = 0.5
	trail_process.initial_velocity_max = 2.0
	trail_process.gravity = Vector3(0.0, 0.7, 0.0)
	trail_process.scale_min = 0.10
	trail_process.scale_max = 0.24
	trail_process.color = Color(0.34, 0.34, 0.32, 0.42)
	var trail_fade := Gradient.new()
	trail_fade.set_color(0, Color(1.0, 1.0, 1.0, 0.42))
	trail_fade.set_color(1, Color(1.0, 1.0, 1.0, 0.0))
	var trail_ramp := GradientTexture1D.new()
	trail_ramp.gradient = trail_fade
	trail_process.color_ramp = trail_ramp
	trail.process_material = trail_process
	var smoke_mesh := SphereMesh.new()
	smoke_mesh.radius = 0.15
	smoke_mesh.height = 0.3
	var trail_material := StandardMaterial3D.new()
	trail_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	trail_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	trail_material.albedo_color = Color(0.55, 0.55, 0.52, 0.4)
	smoke_mesh.material = trail_material
	trail.draw_pass_1 = smoke_mesh
	trail.position.z = 0.82
	proj.add_child(trail)
	return {"glow_material": _glow_material, "tracer_streak": _tracer_streak, "thruster_flame": _thruster_flame, "flame_material": _flame_material}

static func build_heavy_aa_kinetic_visual(proj: Node3D, velocity: Vector3) -> Dictionary:
	if _heavy_aa_tracer_mesh == null:
		_heavy_aa_tracer_mesh = CylinderMesh.new()
		_heavy_aa_tracer_mesh.top_radius = 0.012
		_heavy_aa_tracer_mesh.bottom_radius = 0.012
		_heavy_aa_tracer_mesh.height = 2.8
		_heavy_aa_tracer_mesh.radial_segments = 6
	if _heavy_aa_tracer_material == null:
		_heavy_aa_tracer_material = StandardMaterial3D.new()
		_heavy_aa_tracer_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_heavy_aa_tracer_material.albedo_color = Color(1.0, 0.92, 0.68, 0.99)
		_heavy_aa_tracer_material.emission_enabled = true
		_heavy_aa_tracer_material.emission = Color(1.0, 0.68, 0.24)
		_heavy_aa_tracer_material.emission_energy_multiplier = 4.6
		_heavy_aa_tracer_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var tracer := MeshInstance3D.new()
	tracer.name = "HeavyAAKineticTracer"
	tracer.mesh = _heavy_aa_tracer_mesh
	tracer.material_override = _heavy_aa_tracer_material
	tracer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var tracer_len: float = randf_range(1.6, 2.6)
	tracer.scale.y = tracer_len / 2.2
	if randf() < 0.33:
		tracer.transparency = 0.28
	proj.add_child(tracer)
	update_heavy_aa_tracer_orientation(tracer, velocity, tracer_len)
	return {"tracer": tracer, "length": tracer_len}

static func update_heavy_aa_tracer_orientation(tracer: MeshInstance3D, velocity: Vector3, tracer_length: float) -> void:
	if not is_instance_valid(tracer) or velocity.length_squared() < 0.001:
		return
	var direction := velocity.normalized()
	tracer.basis = Basis(Quaternion(Vector3.UP, direction))
	tracer.position = -direction * (tracer_length * 0.5)
