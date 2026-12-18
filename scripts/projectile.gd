extends Node3D

# Proyektil 3D untuk Meriam (Cannon), Rudal Pencari Target (Homing Missile), dan Mortir (Arc).

const VFX = preload("res://scripts/vfx.gd")
const GraphicsSettings = preload("res://scripts/graphics_settings.gd")
const EnemyScript = preload("res://scripts/enemy.gd")
const HelicopterControllerScript = preload("res://scripts/enemies/heli_controller.gd")

static var _heavy_aa_tracer_mesh: CylinderMesh
static var _heavy_aa_tracer_material: StandardMaterial3D
static var _projectile_pools: Dictionary = {0: [], 1: [], 2: [], 3: [], 4: []}
const MAX_POOL_PER_TYPE: int = 24

signal exploded(pos: Vector3, radius: float, damage: float, armor_pen: float, airburst: bool, direct_target: Node, proximity_trigger: bool)

var velocity: Vector3 = Vector3.ZERO
var gravity_scale: float = 0.0
var damage: float = 100.0
var splash_radius: float = 8.0
var armor_pen: float = 1.0
var is_flak_shell: bool = false
var is_flak_round: bool = false
var is_heavy_aa_kinetic: bool = false
var is_flakvierling_round: bool = false
var is_flak88_round: bool = false
var is_chain_gun: bool = false
var ignore_supply_drops: bool = false
var _heavy_aa_tracer: MeshInstance3D = null
var _heavy_aa_tracer_length: float = 2.2
var _heavy_aa_gravity: float = 6.0
var suppress_explosion_shake: bool = false
var airburst_radius: float = 4.5
var homing_target: Node3D = null
var homing_turn_rate: float = 6.5
var speed: float = 60.0
var lifetime: float = 6.0
var _smoke_timer: float = 0.0
var _exploded: bool = false
var _thruster_flame: MeshInstance3D
var _flame_material: StandardMaterial3D
var _tracer_streak: Node3D
var _airburst_scan_timer: float = 0.0
var _airburst_scan_origin: Vector3 = Vector3.ZERO
var _pool_key: int = 0
var _is_pooled: bool = false
var ray_collision_mask: int = 3
var owner_exclude: RID = RID()
var _visual_built: bool = false
var _glow_material: StandardMaterial3D = null
var _tracer_streak_elapsed: float = 0.0
var _flame_clock: float = 0.0

func setup(
	start_pos: Vector3,
	dir: Vector3,
	p_speed: float,
	p_damage: float,
	p_splash: float,
	p_armor_pen: float,
	p_gravity: float = 0.0,
	p_homing_target: Node3D = null,
	p_color: Color = Color(1.0, 0.65, 0.15),
	p_is_flak: bool = false,
	p_airburst_radius: float = 4.5,
	p_heavy_aa_kinetic: bool = false,
	p_is_chain_gun: bool = false,
	p_ignore_supply_drops: bool = false,
	p_is_flakvierling_round: bool = false,
	p_is_flak88_round: bool = false
) -> void:
	if is_in_group("projectile_pool"):
		remove_from_group("projectile_pool")
	add_to_group("projectiles")
	_is_pooled = false
	visible = true
	set_physics_process(true)
	global_position = start_pos
	ray_collision_mask = 3
	owner_exclude = RID()
	rotation = Vector3.ZERO
	speed = p_speed
	velocity = dir.normalized() * speed
	damage = p_damage
	splash_radius = p_splash
	armor_pen = p_armor_pen
	is_heavy_aa_kinetic = p_heavy_aa_kinetic
	is_flakvierling_round = p_is_flakvierling_round and p_heavy_aa_kinetic
	is_flak88_round = p_is_flak88_round
	is_chain_gun = p_is_chain_gun
	ignore_supply_drops = p_ignore_supply_drops
	is_flak_shell = p_is_flak and not is_heavy_aa_kinetic
	is_flak_round = is_flak_shell
	suppress_explosion_shake = is_heavy_aa_kinetic or is_flak_round or p_airburst_radius > 0.0
	airburst_radius = maxf(0.1, p_airburst_radius) if not is_heavy_aa_kinetic else 0.0
	splash_radius = 0.0 if is_heavy_aa_kinetic else p_splash
	gravity_scale = p_gravity
	lifetime = 2.8 if is_heavy_aa_kinetic else 6.0
	homing_target = p_homing_target if is_instance_valid(p_homing_target) else null
	_exploded = false
	_smoke_timer = 0.0
	_flame_clock = 0.0
	_tracer_streak_elapsed = 0.0
	_airburst_scan_origin = start_pos
	_airburst_scan_timer = randf_range(0.0, 0.045)
	if not _visual_built:
		_build_visual(p_color)
		_visual_built = true
	else:
		_update_reused_visual(p_color)
	for mesh_node in find_children("*", "MeshInstance3D", true, false):
		var projectile_mesh := mesh_node as MeshInstance3D
		projectile_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		projectile_mesh.visible = true
	for particle_node in find_children("*", "GPUParticles3D", true, false):
		var particles := particle_node as GPUParticles3D
		particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		particles.restart()
		particles.emitting = true


static func clear_pool() -> void:
	for pool_key in [0, 1, 2, 3, 4]:
		var pool: Array = _projectile_pools.get(pool_key, [])
		for projectile in pool:
			if is_instance_valid(projectile) and projectile is Node:
				(projectile as Node).queue_free()
		pool.clear()
		_projectile_pools[pool_key] = pool


static func acquire(parent: Node, p_is_flak: bool = false, p_is_heavy_kinetic: bool = false, p_is_chain_gun: bool = false, p_is_flak88: bool = false) -> Node3D:
	if not is_instance_valid(parent):
		return null
	var pool_key := 4 if p_is_flak88 else (3 if p_is_chain_gun else (2 if p_is_heavy_kinetic else (1 if p_is_flak else 0)))
	var pool: Array = _projectile_pools.get(pool_key, [])
	var projectile: Node3D = null
	while not pool.is_empty():
		var candidate: Variant = pool.pop_back()
		if is_instance_valid(candidate) and (candidate as Node).get_parent() == parent:
			projectile = candidate as Node3D
			break
		if is_instance_valid(candidate):
			(candidate as Node).queue_free()
	_projectile_pools[pool_key] = pool
	if projectile == null:
		var projectile_script := load("res://scripts/projectile.gd") as Script
		projectile = projectile_script.new() as Node3D
		parent.add_child(projectile)
	projectile.set("_pool_key", pool_key)
	projectile.set("_is_pooled", false)
	projectile.visible = true
	projectile.set_physics_process(true)
	return projectile


func _update_reused_visual(color: Color) -> void:
	if is_instance_valid(_glow_material):
		_glow_material.albedo_color = color
		_glow_material.emission = color
	if is_instance_valid(_tracer_streak):
		_tracer_streak.scale = Vector3.ONE
		_tracer_streak.scale.z = 0.15
	if is_instance_valid(_thruster_flame):
		_thruster_flame.scale = Vector3.ONE
	for particle_node in find_children("*", "GPUParticles3D", true, false):
		var particles := particle_node as GPUParticles3D
		particles.restart()
		particles.emitting = true


func _return_to_pool() -> void:
	if _is_pooled:
		return
	_is_pooled = true
	_exploded = true
	velocity = Vector3.ZERO
	owner_exclude = RID()
	ray_collision_mask = 3
	ignore_supply_drops = false
	is_flakvierling_round = false
	is_flak88_round = false
	is_flak_shell = false
	is_flak_round = false
	homing_target = null
	set_physics_process(false)
	visible = false
	if is_in_group("projectiles"):
		remove_from_group("projectiles")
	add_to_group("projectile_pool")
	for connection in exploded.get_connections():
		var callback: Callable = connection.get("callable", Callable())
		if callback.is_valid() and exploded.is_connected(callback):
			exploded.disconnect(callback)
	for particle_node in find_children("*", "GPUParticles3D", true, false):
		(particle_node as GPUParticles3D).emitting = false
	var pool: Array = _projectile_pools.get(_pool_key, [])
	if pool.size() < MAX_POOL_PER_TYPE and is_instance_valid(get_parent()):
		pool.append(self)
		_projectile_pools[_pool_key] = pool
	else:
		queue_free()


func _build_flak88_visual(color: Color) -> void:
	# Dedicated 88 mm cannon shell: solid casing, pointed explosive nose,
	# driving band and four tail fins. No rocket motor or player-viewmodel mesh.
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
	add_child(casing)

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
	add_child(warhead)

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
	add_child(driving_band)

	for fin_index in range(4):
		var fin := MeshInstance3D.new()
		fin.name = "Flak88_TailFin_%d" % fin_index
		var fin_mesh := BoxMesh.new()
		fin_mesh.size = Vector3(0.018, 0.15, 0.15)
		fin.mesh = fin_mesh
		fin.position = Vector3(0.0, 0.0, 0.24)
		fin.rotation.z = float(fin_index) * PI * 0.5
		fin.material_override = nose_material
		add_child(fin)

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
	add_child(tracer)


func _build_chain_gun_visual(color: Color) -> void:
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
	add_child(bullet_body)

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
	add_child(tracer)
	tracer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bullet_body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _build_visual(color: Color) -> void:
	if is_flak88_round:
		_build_flak88_visual(color)
		return
	if is_chain_gun:
		_build_chain_gun_visual(color)
		return
	if is_heavy_aa_kinetic:
		_build_heavy_aa_kinetic_visual()
		return
	if is_flak_shell:
		# Compact solid-shot body: no rocket exhaust or persistent particle trail.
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
		add_child(shell_body)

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
		add_child(shell_nose)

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
		add_child(tracer)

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
		add_child(tracer_core)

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
		add_child(_tracer_streak)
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
		return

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
	add_child(body)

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
	add_child(nose)

	for side in [-1.0, 1.0]:
		for vertical in [-1.0, 1.0]:
			var fin := MeshInstance3D.new()
			var fin_mesh := BoxMesh.new()
			fin_mesh.size = Vector3(0.035, 0.28, 0.34)
			fin.mesh = fin_mesh
			fin.position = Vector3(side * 0.16, vertical * 0.10, 0.40)
			fin.material_override = dark
			add_child(fin)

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
	add_child(thruster)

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
	add_child(glow)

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
	add_child(trail)

func _physics_process(delta: float) -> void:
	if _exploded:
		return
	if is_heavy_aa_kinetic:
		_physics_process_heavy_kinetic(delta)
		return
	_flame_clock += delta
	if is_instance_valid(_tracer_streak) and _tracer_streak_elapsed < 0.035:
		_tracer_streak_elapsed = minf(0.035, _tracer_streak_elapsed + delta)
		var tracer_t := _tracer_streak_elapsed / 0.035
		_tracer_streak.scale.z = lerpf(0.15, 1.0, tracer_t)
	if is_instance_valid(_thruster_flame) and is_instance_valid(_flame_material):
		var flicker := randf_range(0.86, 1.14)
		_thruster_flame.scale = Vector3(1.0, 1.0, flicker)
		_flame_material.emission_energy_multiplier = 4.0 + flicker * 1.8
	lifetime -= delta
	if lifetime <= 0.0:
		if is_flak88_round:
			_return_to_pool()
		else:
			_detonate(global_position)
		return

	if is_instance_valid(homing_target):
		var target_pos: Vector3 = homing_target.global_position + Vector3(0.0, 1.2, 0.0)
		var desired_dir := (target_pos - global_position).normalized()
		var cur_dir := velocity.normalized()
		var new_dir := cur_dir.lerp(desired_dir, clampf(homing_turn_rate * delta, 0.0, 1.0)).normalized()
		velocity = new_dir * speed
		if global_position.distance_to(target_pos) < 2.4:
			_detonate(target_pos, false, homing_target, true)
			return

	if gravity_scale > 0.0:
		velocity.y -= 26.0 * gravity_scale * delta

	var prev_pos: Vector3 = global_position
	var next_pos: Vector3 = prev_pos + velocity * delta

	# Flak 88 uses a swept enemy test so its fast shell cannot tunnel through
	# enemy colliders on layers that are outside the generic projectile mask.
	if is_flak88_round:
		var flak88_hit := _find_flak88_swept_hit(prev_pos, next_pos)
		if not flak88_hit.is_empty():
			_detonate(flak88_hit["position"], false, flak88_hit["enemy"], false)
			return

	# Flak proximity scans use the central weak-reference registry at 20 Hz,
	# testing the complete swept segment accumulated since the previous scan.
	if is_flak_shell and airburst_radius > 0.0 and not _exploded:
		_airburst_scan_timer -= delta
		if _airburst_scan_timer <= 0.0:
			_airburst_scan_timer = 0.05
			var seg: Vector3 = next_pos - _airburst_scan_origin
			var seg_len_sq: float = seg.length_squared()
			var scan_origin := _airburst_scan_origin
			_airburst_scan_origin = next_pos
			for enemy_node in EnemyScript.get_active_enemies():
				if not is_instance_valid(enemy_node) or enemy_node.is_in_group("airdrops") or enemy_node.is_in_group("supply_airdrop"):
					continue
				var hp_value: Variant = enemy_node.get("hp")
				if hp_value == null or float(hp_value) <= 0.0:
					continue
				var enemy_type_value: Variant = enemy_node.get("enemy_type")
				var is_air_target: bool = int(enemy_type_value) == 3 or int(enemy_type_value) == 6 or enemy_node.global_position.y > 6.0
				var target_center: Vector3 = enemy_node.global_position if is_air_target else enemy_node.global_position + Vector3(0.0, 1.3, 0.0)
				var t: float = 0.0 if seg_len_sq <= 0.0001 else clampf((target_center - scan_origin).dot(seg) / seg_len_sq, 0.0, 1.0)
				var closest_pt: Vector3 = scan_origin + seg * t
				var trigger_r: float = airburst_radius * 0.50
				if is_air_target or target_center.y > 6.0:
					trigger_r = airburst_radius
				elif enemy_node.has_method("is_vehicle") and enemy_node.call("is_vehicle") == true:
					trigger_r = airburst_radius * 0.72
				if closest_pt.distance_to(target_center) <= trigger_r:
					_detonate(closest_pt, true, enemy_node, true)
					return

	# Retain the swept raycast for direct hits and world geometry.
	var query := PhysicsRayQueryParameters3D.create(prev_pos, next_pos, ray_collision_mask)
	if is_flak88_round:
		query.collide_with_areas = true
		query.collide_with_bodies = true
	if owner_exclude.is_valid():
		query.exclude = [owner_exclude]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		var hit_collider: Object = hit.get("collider")
		var hit_supply := resolve_supply_node(hit_collider)
		var hit_enemy := resolve_enemy_node(hit_collider)
		VFX.spawn_impact(get_parent(), hit.position, hit.get("normal", Vector3.UP), hit_enemy != null)
		if is_instance_valid(hit_supply):
			if not ignore_supply_drops:
				hit_supply.call("take_damage", damage, armor_pen)
			_detonate(hit.position, false, null, false)
		else:
			_detonate(hit.position, is_flak_shell, hit_enemy, false)
		return

	if is_flak88_round:
		var terrain_node := get_parent().find_child("TerrainSystem", true, false) if is_instance_valid(get_parent()) else null
		var ground_y := 0.05
		if is_instance_valid(terrain_node) and terrain_node.has_method("get_terrain_height"):
			ground_y = maxf(ground_y, float(terrain_node.call("get_terrain_height", next_pos.x, next_pos.z)))
		if next_pos.y <= ground_y:
			_detonate(Vector3(next_pos.x, ground_y, next_pos.z))
			return
	elif next_pos.y <= 0.05:
		_detonate(Vector3(next_pos.x, 0.1, next_pos.z), is_flak_shell)
		return

	global_position = next_pos
	if velocity.length_squared() > 0.1:
		var look_target := global_position + velocity
		if absf(velocity.normalized().dot(Vector3.UP)) < 0.99:
			look_at(look_target, Vector3.UP)
	_smoke_timer -= delta

func _find_flak88_swept_hit(from_pos: Vector3, to_pos: Vector3) -> Dictionary:
	var segment := to_pos - from_pos
	var segment_length_sq := segment.length_squared()
	if segment_length_sq <= 0.000001:
		return {}
	var best_enemy: Node3D = null
	var best_point := Vector3.ZERO
	var best_distance_sq := INF
	for candidate in EnemyScript.get_active_enemies():
		if not is_instance_valid(candidate) or not candidate.is_inside_tree() or candidate.is_queued_for_deletion():
			continue
		if not candidate.is_in_group("enemies") or candidate.get("_is_dead") == true:
			continue
		var hp_value: Variant = candidate.get("hp")
		if hp_value != null and float(hp_value) <= 0.0:
			continue
		var enemy_type_value: Variant = candidate.get("enemy_type")
		var enemy_type := int(enemy_type_value) if enemy_type_value != null else -1
		var target_center := candidate.global_position
		if enemy_type not in [3, 6]:
			target_center += Vector3(0.0, 1.25, 0.0)
		var t := clampf((target_center - from_pos).dot(segment) / segment_length_sq, 0.0, 1.0)
		var closest_point := from_pos + segment * t
		var hit_radius := 1.35
		if enemy_type == 1:
			hit_radius = 2.65
		elif enemy_type == 7:
			hit_radius = 4.0
		elif enemy_type in [3, 6]:
			hit_radius = 2.2
		var distance_sq := closest_point.distance_squared_to(target_center)
		if distance_sq <= hit_radius * hit_radius and distance_sq < best_distance_sq:
			best_distance_sq = distance_sq
			best_enemy = candidate
			best_point = closest_point
	if not is_instance_valid(best_enemy):
		return {}
	return {"enemy": best_enemy, "position": best_point}


static func resolve_enemy_node(collider: Object) -> Node:
	var cur := collider as Node
	var depth := 0
	while cur != null and depth < 6:
		# Only enemy roots use the three-argument armor-aware damage call.
		# Friendly supply airdrops also expose take_damage(), but accept two arguments.
		if cur.is_in_group("enemies"):
			return cur
		cur = cur.get_parent()
		depth += 1
	return null

static func resolve_supply_node(collider: Object) -> Node:
	var cur := collider as Node
	var depth := 0
	while cur != null and depth < 6:
		if cur.is_in_group("airdrops") or cur.is_in_group("supply_airdrop"):
			return cur
		cur = cur.get_parent()
		depth += 1
	return null


func _is_air_enemy(enemy: Object) -> bool:
	if enemy == null or not is_instance_valid(enemy) or not enemy is Node:
		return false
	var enemy_node := enemy as Node
	if not enemy_node.is_in_group("enemies"):
		return false
	var enemy_type_value: Variant = enemy_node.get("enemy_type")
	return int(enemy_type_value) == 3 or int(enemy_type_value) == 6


func _build_heavy_aa_kinetic_visual() -> void:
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
	_heavy_aa_tracer = MeshInstance3D.new()
	_heavy_aa_tracer.name = "HeavyAAKineticTracer"
	_heavy_aa_tracer.mesh = _heavy_aa_tracer_mesh
	_heavy_aa_tracer.material_override = _heavy_aa_tracer_material
	_heavy_aa_tracer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_heavy_aa_tracer_length = randf_range(1.6, 2.6)
	_heavy_aa_tracer.scale.y = _heavy_aa_tracer_length / 2.2
	if randf() < 0.33:
		_heavy_aa_tracer.transparency = 0.28
	add_child(_heavy_aa_tracer)
	_update_heavy_aa_tracer_orientation()

func _update_heavy_aa_tracer_orientation() -> void:
	if not is_instance_valid(_heavy_aa_tracer) or velocity.length_squared() < 0.001:
		return
	var direction := velocity.normalized()
	_heavy_aa_tracer.basis = Basis(Quaternion(Vector3.UP, direction))
	_heavy_aa_tracer.position = -direction * (_heavy_aa_tracer_length * 0.5)

func _physics_process_heavy_kinetic(delta: float) -> void:
	lifetime -= delta
	if lifetime <= 0.0:
		_return_to_pool()
		return
	velocity.y -= _heavy_aa_gravity * delta
	var previous_position := global_position
	var next_position := previous_position + velocity * delta

	# Flakvierling gets a helicopter-only swept proximity envelope, checked every physics tick.
	if is_flakvierling_round:
		var segment := next_position - previous_position
		var segment_length_sq := segment.length_squared()
		for enemy_variant in EnemyScript.get_active_enemies():
			if not _is_valid_flak_heli_target(enemy_variant):
				continue
			var heli := enemy_variant as Node3D
			var collider_node := heli.get("_collider") as CollisionShape3D
			var target_center := collider_node.global_position if is_instance_valid(collider_node) else heli.global_position
			var t := 0.0 if segment_length_sq <= 0.000001 else clampf((target_center - previous_position).dot(segment) / segment_length_sq, 0.0, 1.0)
			var closest_point := previous_position + segment * t
			if closest_point.distance_squared_to(target_center) <= 2.5 * 2.5:
				VFX.spawn_flak_heli_hit_puff(get_parent(), closest_point)
				_exploded = true
				exploded.emit(closest_point, 0.0, damage, armor_pen, false, heli, true)
				_return_to_pool()
				return

	var query := PhysicsRayQueryParameters3D.create(previous_position, next_position, 0xFFFFFFFF)
	query.collide_with_areas = true
	query.collide_with_bodies = true
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		var collider: Object = hit.get("collider")
		var supply := resolve_supply_node(collider)
		var enemy := resolve_enemy_node(collider)
		var hit_position: Vector3 = hit.get("position", next_position)
		var hit_normal: Vector3 = hit.get("normal", Vector3.UP)
		if is_instance_valid(supply) and not ignore_supply_drops:
			supply.call("take_damage", damage, armor_pen)
		var armored_hit := false
		if is_instance_valid(enemy):
			var enemy_type_value: Variant = enemy.get("enemy_type")
			armored_hit = enemy_type_value != null and int(enemy_type_value) not in [0, 4]
		var is_flak_heli_hit := is_flakvierling_round and _is_valid_flak_heli_target(enemy)
		var is_water := false
		var terrain := get_parent().find_child("TerrainSystem", true, false) if is_instance_valid(get_parent()) else null
		if is_instance_valid(terrain):
			if terrain.has_method("is_water_position"):
				is_water = terrain.call("is_water_position", hit_position) == true
			else:
				is_water = terrain.get("_has_ocean") == true and hit_position.z > 44.0 and hit_position.y <= 1.5
		if is_flak_heli_hit:
			VFX.spawn_flak_heli_hit_puff(get_parent(), hit_position)
		else:
			VFX.spawn_kinetic_impact(get_parent(), hit_position, hit_normal, armored_hit, is_water)
		_exploded = true
		exploded.emit(hit_position, 0.0, damage, armor_pen, false, enemy, false)
		_return_to_pool()
		return
	if next_position.y <= 0.05:
		var ground_position := Vector3(next_position.x, 0.05, next_position.z)
		var terrain_node := get_parent().find_child("TerrainSystem", true, false) if is_instance_valid(get_parent()) else null
		var water_hit: bool = false
		if is_instance_valid(terrain_node):
			if terrain_node.has_method("is_water_position"):
				water_hit = terrain_node.call("is_water_position", ground_position) == true
			else:
				water_hit = terrain_node.get("_has_ocean") == true and ground_position.z > 44.0
		VFX.spawn_kinetic_impact(get_parent(), ground_position, Vector3.UP, false, water_hit)
		_exploded = true
		exploded.emit(ground_position, 0.0, damage, armor_pen, false, null, false)
		_return_to_pool()
		return
	global_position = next_position
	_update_heavy_aa_tracer_orientation()


func _is_valid_flak_heli_target(candidate: Variant) -> bool:
	if not is_flakvierling_round or not is_instance_valid(candidate) or not candidate is Node3D:
		return false
	var heli := candidate as Node3D
	if not heli.is_inside_tree() or heli.is_queued_for_deletion():
		return false
	if heli.get_script() != HelicopterControllerScript:
		return false
	if not heli.is_in_group("enemies") or not heli.is_in_group("helicopters"):
		return false
	var enemy_type_value: Variant = heli.get("enemy_type")
	if enemy_type_value == null or int(enemy_type_value) != 3:
		return false
	if heli.get("_is_dead") == true:
		return false
	var hp_value: Variant = heli.get("hp")
	return hp_value != null and float(hp_value) > 0.0

func _detonate(pos: Vector3, airburst: bool = false, direct_target: Node = null, proximity_trigger: bool = false) -> void:
	if _exploded:
		return
	_exploded = true
	var effect_parent := get_parent()
	if is_instance_valid(effect_parent):
		if is_flak88_round:
			VFX.spawn_flak88_explosion(effect_parent, pos, splash_radius)
		elif is_flak_shell:
			VFX.spawn_flak_burst(effect_parent, pos, splash_radius)
		elif splash_radius > 0.1:
			VFX.spawn_explosion(effect_parent, pos, splash_radius)
		else:
			# High-rate chain-gun impacts reuse the prewarmed particle ring buffer.
			VFX.spawn_impact(effect_parent, pos, Vector3.UP, false)
	exploded.emit(pos, splash_radius, damage, armor_pen, airburst, direct_target, proximity_trigger)
	_return_to_pool()
