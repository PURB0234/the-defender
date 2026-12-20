extends Node3D

# ==============================================================================
# 8.8 CM FLAK 36 — GPU-INSTANCED VFX CONTROLLER (MULTIMESH + DYNAMIC LIGHT)
# Mengelola 5 MultiMeshInstance3D (api, bola api, asap/debu tanah, shockwave, bara).
# ==============================================================================

const Flak88Config = preload("res://scripts/weapons/flak_88/config/flak88_config.gd")
const Flak88VfxResources = preload("res://scripts/weapons/flak_88/vfx/flak88_vfx_resources.gd")

var world_root: Node3D = null
var muzzle_marker: Node3D = null
var recoil_pivot: Node3D = null

var _barrel_smoke_timer: float = 0.0
var _barrel_smoke_tick: float = 0.0
var _active_smoke_puffs: Array[Dictionary] = []
var _active_fire_puffs: Array[Dictionary] = []
var _active_lances: Array[Dictionary] = []
var _active_shockwaves: Array[Dictionary] = []
var _active_sparks: Array[Dictionary] = []
var _smoke_mmi: MultiMeshInstance3D = null
var _fire_mmi: MultiMeshInstance3D = null
var _lance_mmi: MultiMeshInstance3D = null
var _shockwave_mmi: MultiMeshInstance3D = null
var _spark_mmi: MultiMeshInstance3D = null
var _fx_prewarm_frames: int = 0
var _fire_light: OmniLight3D = null
var _fire_light_age: float = 1.0

func setup(world_ref: Node3D, muzzle_ref: Node3D, recoil_ref: Node3D) -> void:
	world_root = world_ref
	muzzle_marker = muzzle_ref
	recoil_pivot = recoil_ref
	_ensure_fire_light()
	_ensure_fx_multimeshes()

func reset_burst_fx() -> void:
	_barrel_smoke_timer = 0.0
	_barrel_smoke_tick = 0.0
	clear_fire_puffs()

func _ensure_fire_light() -> void:
	if not is_instance_valid(world_root) or is_instance_valid(_fire_light):
		return
	_fire_light = OmniLight3D.new()
	_fire_light.name = "Flak88MuzzleFireLight"
	_fire_light.light_color = Color(1.0, 0.88, 0.65)
	_fire_light.light_energy = 0.0
	_fire_light.omni_range = 56.0
	_fire_light.omni_attenuation = 1.25
	_fire_light.shadow_enabled = false
	_fire_light.visible = false
	world_root.add_child(_fire_light)

# --- GPU HARDWARE-INSTANCED MULTIMESH SYSTEM (5 DRAW CALLS TOTAL!) ---
func _create_fx_mmi(node_name: String, mesh_res: Mesh, mat_res: ShaderMaterial, max_count: int, use_colors: bool) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = use_colors
	mm.use_custom_data = true
	mm.mesh = mesh_res
	mm.instance_count = max_count
	# Pre-warm 1 invisible micro-instance for 2 frames so GPU compiles shaders at load, NOT on first shot!
	mm.visible_instance_count = 1
	mm.set_instance_transform(0, Transform3D(Basis.from_scale(Vector3(0.001, 0.001, 0.001)), global_position + Vector3(0.0, 1.5, 0.0)))
	if use_colors:
		mm.set_instance_color(0, Color(0.5, 0.5, 0.5, 0.0))
	mm.set_instance_custom_data(0, Color(0.999, 0.0, 0.0, 0.0))

	var mmi := MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.multimesh = mm
	mmi.material_override = mat_res
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.ignore_occlusion_culling = true
	mmi.custom_aabb = AABB(Vector3(-2500.0, -500.0, -2500.0), Vector3(5000.0, 1500.0, 5000.0))
	world_root.add_child(mmi)
	mmi.global_transform = Transform3D.IDENTITY
	return mmi

func _ensure_fx_multimeshes() -> void:
	if not is_instance_valid(world_root):
		return
	Flak88VfxResources.ensure_ready()
	if not is_instance_valid(_smoke_mmi):
		_smoke_mmi = _create_fx_mmi("Flak88SmokeMMI", Flak88VfxResources.unit_quad_mesh, Flak88VfxResources.smoke_volumetric_mat, Flak88Config.MAX_ACTIVE_SMOKE_PUFFS, true)
		_fx_prewarm_frames = 2
	if not is_instance_valid(_fire_mmi):
		_fire_mmi = _create_fx_mmi("Flak88FireMMI", Flak88VfxResources.unit_quad_mesh, Flak88VfxResources.fire_billboard_mat, Flak88Config.MAX_ACTIVE_FIRE_PUFFS, false)
	if not is_instance_valid(_lance_mmi):
		_lance_mmi = _create_fx_mmi("Flak88LanceMMI", Flak88VfxResources.crossed_lance_mesh, Flak88VfxResources.flame_lance_mat, Flak88Config.MAX_ACTIVE_LANCES, false)
	if not is_instance_valid(_shockwave_mmi):
		_shockwave_mmi = _create_fx_mmi("Flak88ShockwaveMMI", Flak88VfxResources.unit_quad_mesh, Flak88VfxResources.shockwave_mat, Flak88Config.MAX_ACTIVE_SHOCKWAVES, true)
	if not is_instance_valid(_spark_mmi):
		_spark_mmi = _create_fx_mmi("Flak88SparkMMI", Flak88VfxResources.crossed_spark_mesh, Flak88VfxResources.spark_mat, Flak88Config.MAX_ACTIVE_SPARKS, false)

func _spawn_flame_lance(pos: Vector3, dir: Vector3, start_w: float, end_w: float, start_l: float, end_l: float, lifetime: float, intensity: float, is_side_wing: bool, roll_rad: float) -> void:
	if _active_lances.size() >= Flak88Config.MAX_ACTIVE_LANCES:
		_active_lances.pop_front()
	var ndir := dir.normalized()
	var b := Basis.looking_at(ndir, Flak88VfxResources.safe_up_for_dir(ndir)).rotated(ndir, roll_rad)
	_active_lances.append({
		"pos": pos, "basis": b, "vel": ndir * (4.5 if not is_side_wing else 3.2),
		"age": 0.0, "lifetime": lifetime,
		"start_w": start_w, "end_w": end_w, "start_l": start_l, "end_l": end_l,
		"seed": randf(), "intensity": intensity, "side_wing": 1.0 if is_side_wing else 0.0
	})

func _spawn_fire_billboard(pos: Vector3, vel: Vector3, start_scale: float, end_scale: float, lifetime: float, intensity: float, drag: float = 11.0) -> void:
	if _active_fire_puffs.size() >= Flak88Config.MAX_ACTIVE_FIRE_PUFFS:
		_active_fire_puffs.pop_front()
	_active_fire_puffs.append({
		"pos": pos, "vel": vel, "start_scale": start_scale, "end_scale": end_scale,
		"age": 0.0, "lifetime": lifetime, "drag": drag,
		"seed": randf(), "rot": randf_range(0.0, TAU), "rot_speed": randf_range(-1.4, 1.4), "intensity": intensity
	})

func _spawn_shockwave_ring(pos: Vector3, normal_dir: Vector3, start_scale: float, end_scale: float, lifetime: float, peak_alpha: float, tint: Color, forward_speed: float = 0.0) -> void:
	if _active_shockwaves.size() >= Flak88Config.MAX_ACTIVE_SHOCKWAVES:
		_active_shockwaves.pop_front()
	var n_dir := normal_dir.normalized()
	_active_shockwaves.append({
		"pos": pos, "basis": Basis.looking_at(n_dir, Flak88VfxResources.safe_up_for_dir(n_dir)), "vel": n_dir * forward_speed,
		"age": 0.0, "lifetime": lifetime, "start_scale": start_scale, "end_scale": end_scale,
		"seed": randf(), "peak_alpha": peak_alpha, "tint": tint
	})

func _spawn_volumetric_smoke(pos: Vector3, vel: Vector3, start_scale: float, end_scale: float, lifetime: float, peak_alpha: float, base_col: Color, fire_glow: float = 0.0, drag: float = 2.6, rise_bias: float = 1.0) -> void:
	if _active_smoke_puffs.size() >= Flak88Config.MAX_ACTIVE_SMOKE_PUFFS:
		_active_smoke_puffs.pop_front()
	_active_smoke_puffs.append({
		"pos": pos, "vel": vel, "start_scale": start_scale, "end_scale": end_scale,
		"age": 0.0, "lifetime": lifetime, "fire_glow": fire_glow, "drag": drag, "rise_bias": rise_bias,
		"seed": randf(), "rot": randf_range(0.0, TAU), "rot_speed": randf_range(-0.55, 0.55),
		"col": Color(base_col.r, base_col.g, base_col.b, peak_alpha), "dist_sq": 0.0
	})

func _spawn_cordite_spark(pos: Vector3, vel: Vector3, thickness: float, streak_len: float, lifetime: float) -> void:
	if _active_sparks.size() >= Flak88Config.MAX_ACTIVE_SPARKS:
		_active_sparks.pop_front()
	_active_sparks.append({
		"pos": pos, "vel": vel, "thickness": thickness, "streak_len": streak_len,
		"age": 0.0, "lifetime": lifetime, "flicker_phase": randf_range(0.0, TAU)
	})

func clear_fire_puffs() -> void:
	_active_lances.clear()
	_active_fire_puffs.clear()
	_active_shockwaves.clear()
	if is_instance_valid(_lance_mmi) and _lance_mmi.multimesh != null:
		_lance_mmi.multimesh.visible_instance_count = 0
	if is_instance_valid(_fire_mmi) and _fire_mmi.multimesh != null:
		_fire_mmi.multimesh.visible_instance_count = 0
	if is_instance_valid(_shockwave_mmi) and _shockwave_mmi.multimesh != null:
		_shockwave_mmi.multimesh.visible_instance_count = 0
	if is_instance_valid(_fire_light):
		_fire_light.light_energy = 0.0
		_fire_light.visible = false

func destroy() -> void:
	_active_smoke_puffs.clear()
	_active_fire_puffs.clear()
	_active_lances.clear()
	_active_shockwaves.clear()
	_active_sparks.clear()
	var mmi_list: Array[MultiMeshInstance3D] = [_smoke_mmi, _fire_mmi, _lance_mmi, _shockwave_mmi, _spark_mmi]
	for mmi: MultiMeshInstance3D in mmi_list:
		if is_instance_valid(mmi):
			mmi.queue_free()
	_smoke_mmi = null
	_fire_mmi = null
	_lance_mmi = null
	_shockwave_mmi = null
	_spark_mmi = null
	if is_instance_valid(_fire_light):
		_fire_light.queue_free()
		_fire_light = null

func _probe_ground_height(muzzle_pos: Vector3, barrel_dir: Vector3) -> float:
	var fallback_y := global_position.y
	var flat_dir := Vector3(barrel_dir.x, 0.0, barrel_dir.z)
	if flat_dir.length_squared() < 0.01:
		flat_dir = Vector3.FORWARD
	else:
		flat_dir = flat_dir.normalized()
	var space_state := get_world_3d().direct_space_state
	if space_state != null:
		var probe_origin := Vector3(muzzle_pos.x + flat_dir.x * 4.2, muzzle_pos.y + 1.5, muzzle_pos.z + flat_dir.z * 4.2)
		var probe_end := probe_origin + Vector3(0.0, -14.0, 0.0)
		var q := PhysicsRayQueryParameters3D.create(probe_origin, probe_end, 1)
		var res := space_state.intersect_ray(q)
		if not res.is_empty():
			return clampf((res["position"] as Vector3).y, muzzle_pos.y - 7.0, muzzle_pos.y - 0.4)
	return minf(fallback_y, muzzle_pos.y - 1.2)

func trigger_fire_burst(barrel_dir: Vector3) -> void:
	if not is_instance_valid(muzzle_marker):
		return
	_ensure_fire_light()
	_ensure_fx_multimeshes()
	_fx_prewarm_frames = 0
	var muzzle_pos := muzzle_marker.global_position
	var right_axis := barrel_dir.cross(Vector3.UP).normalized()
	if right_axis.length_squared() < 0.001:
		right_axis = Vector3.RIGHT
	var up_axis := right_axis.cross(barrel_dir).normalized()

	# 1. Blinding blackbody dynamic flash light
	if is_instance_valid(_fire_light):
		_fire_light.global_position = muzzle_pos + barrel_dir * 2.6
		_fire_light.light_color = Color(1.0, 0.92, 0.72)
		_fire_light.light_energy = Flak88Config.FIRE_LIGHT_PEAK_ENERGY
		_fire_light.visible = true
		_fire_light_age = 0.0

	# 2. HUGE Supersonic Forward Flame Lances (11-13.5m blasting out of barrel)
	_spawn_flame_lance(muzzle_pos - barrel_dir * 0.15, barrel_dir, 3.0, 5.4, 5.8, 13.2, 0.145, 1.35, false, randf_range(0.0, TAU))
	_spawn_flame_lance(muzzle_pos + barrel_dir * 0.35, barrel_dir, 4.2, 7.2, 4.6, 10.6, 0.185, 0.95, false, randf_range(0.0, TAU))

	# 3. Massive Muzzle-Brake Side Flame Wings (5.8-8.0m blasting left & right)
	var left_wing_dir := (-right_axis * 0.92 + barrel_dir * 0.36 + up_axis * randf_range(-0.08, 0.08)).normalized()
	var right_wing_dir := (right_axis * 0.92 + barrel_dir * 0.36 + up_axis * randf_range(-0.08, 0.08)).normalized()
	_spawn_flame_lance(muzzle_pos + barrel_dir * 0.15, left_wing_dir, 2.3, 4.5, 3.6, 7.8, 0.145, 1.15, true, randf_range(0.0, TAU))
	_spawn_flame_lance(muzzle_pos + barrel_dir * 0.15, right_wing_dir, 2.3, 4.5, 3.6, 7.8, 0.145, 1.15, true, randf_range(0.0, TAU))

	# 4. Turbulent Muzzle Throat Fireballs (calibrated count for minimal overdraw & identical punch)
	_spawn_fire_billboard(muzzle_pos + barrel_dir * 0.7, barrel_dir * 10.0, 2.8, 6.6, 0.125, 1.38, 10.0)
	for i in range(5):
		var frac := float(i) / 4.0
		var spread := right_axis * randf_range(-0.7, 0.7) + up_axis * randf_range(-0.55, 0.65)
		var fpos := muzzle_pos + barrel_dir * (1.1 + frac * 5.2) + spread * (0.5 + frac)
		var fvel := barrel_dir * lerpf(16.0, 32.0, frac) + spread * randf_range(4.0, 9.5)
		_spawn_fire_billboard(fpos, fvel, lerpf(2.6, 2.0, frac), lerpf(6.5, 8.6, frac), randf_range(0.13, 0.21), lerpf(1.18, 0.80, frac), 11.5)
	var side_signs: Array[float] = [-1.0, 1.0]
	for side_sign: float in side_signs:
		var sdir: Vector3 = (right_axis * side_sign * randf_range(0.88, 1.15) + barrel_dir * randf_range(0.28, 0.52) + up_axis * randf_range(-0.20, 0.28)).normalized()
		_spawn_fire_billboard(muzzle_pos + sdir * 1.8, sdir * randf_range(18.0, 26.0), 2.3, 6.4, randf_range(0.13, 0.19), 1.05, 11.5)

	# 5. Dual Mach Overpressure Shockwave Rings
	_spawn_shockwave_ring(muzzle_pos + barrel_dir * 1.3, barrel_dir, 2.2, 15.5, 0.16, 0.34, Color(0.95, 0.91, 0.84), 22.0)
	var ground_y := _probe_ground_height(muzzle_pos, barrel_dir)
	var flat_dir := Vector3(barrel_dir.x, 0.0, barrel_dir.z)
	flat_dir = flat_dir.normalized() if flat_dir.length_squared() > 0.01 else Vector3.FORWARD
	var ground_blast_strength := clampf(1.0 - maxf(barrel_dir.y, 0.0) * 1.35, 0.25, 1.0)
	if ground_blast_strength > 0.3:
		_spawn_shockwave_ring(Vector3(muzzle_pos.x + flat_dir.x * 3.8, ground_y + 0.28, muzzle_pos.z + flat_dir.z * 3.8), Vector3.UP, 3.2, 21.0 * ground_blast_strength, 0.24, 0.32 * ground_blast_strength, Color(0.72, 0.62, 0.48), 0.0)

	# 6. High-Velocity Incandescent Cordite Sparks (20 streaks in 1 instanced draw call)
	for i in range(20):
		var is_side := i >= 14
		var sp_dir: Vector3
		if is_side:
			var sgn := -1.0 if (i % 2 == 0) else 1.0
			sp_dir = (right_axis * sgn * randf_range(0.8, 1.4) + barrel_dir * randf_range(0.3, 0.9) + up_axis * randf_range(-0.25, 0.55)).normalized()
		else:
			sp_dir = (barrel_dir * randf_range(0.85, 1.55) + right_axis * randf_range(-0.55, 0.55) + up_axis * randf_range(-0.22, 0.48)).normalized()
		var sp_speed := randf_range(20.0, 42.0)
		_spawn_cordite_spark(
			muzzle_pos + barrel_dir * randf_range(0.4, 2.2) + right_axis * randf_range(-0.35, 0.35),
			sp_dir * sp_speed,
			randf_range(0.055, 0.115),
			randf_range(0.85, 2.10),
			randf_range(0.28, 0.82)
		)

func trigger_smoke_burst(barrel_dir: Vector3) -> void:
	if not is_instance_valid(muzzle_marker):
		return
	_ensure_fx_multimeshes()
	_fx_prewarm_frames = 0
	var muzzle_pos := muzzle_marker.global_position
	var right_axis := barrel_dir.cross(Vector3.UP).normalized()
	if right_axis.length_squared() < 0.001:
		right_axis = Vector3.RIGHT
	var up_axis := right_axis.cross(barrel_dir).normalized()

	var cordite_lit := Color(0.50, 0.48, 0.44)
	var soot_lit := Color(0.32, 0.31, 0.29)

	# 1. MASSIVE Forward Gunpowder Smoke Wall (10 fuller clouds -> same massive wall, 30% less overdraw!)
	for i in range(10):
		var frac := float(i) / 9.0
		var spread := right_axis * randf_range(-1.35, 1.35) + up_axis * randf_range(-0.65, 1.15)
		var p_pos := muzzle_pos + barrel_dir * (0.8 + frac * 5.4) + spread * (0.45 + frac * 0.85)
		var p_vel := barrel_dir * lerpf(14.0, 34.0, frac) + spread * randf_range(2.5, 6.5) + Vector3.UP * randf_range(1.2, 3.6)
		var is_dark := (i % 3 == 0)
		_spawn_volumetric_smoke(
			p_pos, p_vel,
			randf_range(2.8, 4.0),
			randf_range(10.4, 15.2),
			randf_range(2.1, 3.6),
			randf_range(0.76, 0.92),
			soot_lit if is_dark else cordite_lit,
			lerpf(1.75, 0.95, frac),
			randf_range(2.9, 3.8),
			1.15
		)

	# 2. HUGE Muzzle-Brake Side Smoke Plumes (8 fuller clouds blasting 7-12m left & right)
	for i in range(8):
		var sgn := -1.0 if (i % 2 == 0) else 1.0
		var depth := float(i / 2) / 3.0
		var s_dir := (right_axis * sgn * randf_range(0.85, 1.25) + barrel_dir * randf_range(0.18, 0.52) + up_axis * randf_range(-0.25, 0.45)).normalized()
		var p_pos := muzzle_pos + s_dir * (1.0 + depth * 3.1)
		var p_vel := s_dir * lerpf(15.0, 29.0, depth) + Vector3.UP * randf_range(0.8, 3.0)
		_spawn_volumetric_smoke(
			p_pos, p_vel,
			randf_range(2.5, 3.6),
			randf_range(9.4, 13.4),
			randf_range(1.9, 3.2),
			randf_range(0.72, 0.88),
			cordite_lit,
			lerpf(1.55, 0.70, depth),
			randf_range(3.2, 4.1),
			1.05
		)

	# 3. Dense Dark Carbon Soot around the muzzle throat (4 clouds)
	for i in range(4):
		var jitter := right_axis * randf_range(-1.1, 1.1) + up_axis * randf_range(-0.5, 0.9)
		_spawn_volumetric_smoke(
			muzzle_pos + barrel_dir * randf_range(0.2, 1.8) + jitter,
			barrel_dir * randf_range(5.0, 12.0) + jitter * 2.2 + Vector3.UP * randf_range(1.0, 2.6),
			randf_range(2.1, 3.1),
			randf_range(7.4, 10.4),
			randf_range(2.2, 3.5),
			randf_range(0.70, 0.86),
			soot_lit,
			1.95,
			2.6,
			1.25
		)

	# 4. GROUND OVERPRESSURE DUST & DIRT SHOCKWAVE (12 wide clouds sweeping terrain)
	var ground_y := _probe_ground_height(muzzle_pos, barrel_dir)
	var flat_dir := Vector3(barrel_dir.x, 0.0, barrel_dir.z)
	flat_dir = flat_dir.normalized() if flat_dir.length_squared() > 0.01 else Vector3.FORWARD
	var flat_right := flat_dir.cross(Vector3.UP).normalized()
	if flat_right.length_squared() < 0.001:
		flat_right = Vector3.RIGHT
	var ground_blast_strength := clampf(1.0 - maxf(barrel_dir.y, 0.0) * 1.25, 0.25, 1.0)
	var dust_count := int(round(12.0 * ground_blast_strength))
	var dust_center := Vector3(muzzle_pos.x + flat_dir.x * 3.6, ground_y + 0.65, muzzle_pos.z + flat_dir.z * 3.6)
	var dust_lit := Color(0.60, 0.51, 0.39)

	for i in range(dust_count):
		var arc_t := (float(i) / maxf(float(dust_count - 1), 1.0)) * 2.0 - 1.0
		var ang := arc_t * PI * 0.78 + randf_range(-0.14, 0.14)
		var radial_dir := (flat_dir * cos(ang) + flat_right * sin(ang)).normalized()
		var d_pos := dust_center + radial_dir * randf_range(1.2, 4.4) + Vector3(0.0, randf_range(0.0, 0.75), 0.0)
		var d_vel := radial_dir * randf_range(11.0, 24.0) * ground_blast_strength + Vector3.UP * randf_range(1.6, 4.2) * ground_blast_strength
		_spawn_volumetric_smoke(
			d_pos, d_vel,
			randf_range(3.2, 4.6),
			randf_range(10.8, 16.0) * ground_blast_strength,
			randf_range(2.4, 4.0),
			randf_range(0.68, 0.86) * ground_blast_strength,
			dust_lit,
			0.75 * ground_blast_strength,
			randf_range(2.6, 3.4),
			0.45
		)

	_barrel_smoke_timer = Flak88Config.BARREL_SMOKE_DURATION
	_barrel_smoke_tick = 0.20

func update(dt: float) -> void:
	# Finish 2-frame invisible shader pre-warm cleanly
	if _fx_prewarm_frames > 0:
		_fx_prewarm_frames -= 1
		if _fx_prewarm_frames == 0:
			var prewarm_list: Array[MultiMeshInstance3D] = [_smoke_mmi, _fire_mmi, _lance_mmi, _shockwave_mmi, _spark_mmi]
			for mmi: MultiMeshInstance3D in prewarm_list:
				if is_instance_valid(mmi) and mmi.multimesh != null:
					mmi.multimesh.visible_instance_count = 0

	# Fast O(1) idle early-out when no FX are active
	var light_on := is_instance_valid(_fire_light) and _fire_light.visible
	if not light_on and _barrel_smoke_timer <= 0.0 and _active_smoke_puffs.is_empty() and _active_fire_puffs.is_empty() and _active_lances.is_empty() and _active_shockwaves.is_empty() and _active_sparks.is_empty():
		return

	# Dynamic blackbody flash light decay (disabled completely when energy drops to 0)
	if light_on:
		_fire_light_age += dt
		_fire_light.light_energy *= exp(-Flak88Config.FIRE_LIGHT_DECAY_RATE * dt)
		var cool := clampf(_fire_light_age / 0.16, 0.0, 1.0)
		_fire_light.light_color = Color(1.0, lerpf(0.92, 0.36, cool), lerpf(0.72, 0.06, cool))
		if _fire_light.light_energy < 0.05:
			_fire_light.light_energy = 0.0
			_fire_light.visible = false

	# 1. Update 3D Directional Flame Lances (1 MultiMesh draw call, forward swap-and-pop)
	if is_instance_valid(_lance_mmi) and _lance_mmi.multimesh != null:
		var mm := _lance_mmi.multimesh
		var i := 0
		while i < _active_lances.size():
			var e: Dictionary = _active_lances[i]
			var age: float = float(e["age"]) + dt
			var life: float = float(e["lifetime"])
			if age >= life:
				var last := _active_lances.size() - 1
				if i != last:
					_active_lances[i] = _active_lances[last]
				_active_lances.pop_back()
				continue
			e["age"] = age
			var t := clampf(age / life, 0.0, 1.0)
			var grow := 1.0 - pow(1.0 - t, 3.2)
			var w := lerpf(float(e["start_w"]), float(e["end_w"]), grow)
			var l := lerpf(float(e["start_l"]), float(e["end_l"]), grow)
			var pos: Vector3 = (e["pos"] as Vector3) + (e["vel"] as Vector3) * dt * (1.0 - t)
			e["pos"] = pos
			var b: Basis = e["basis"] as Basis
			mm.set_instance_transform(i, Transform3D(Basis(b.x * w, b.y * w, b.z * l), pos))
			mm.set_instance_custom_data(i, Color(t, float(e["seed"]), float(e["intensity"]), float(e["side_wing"])))
			i += 1
		mm.visible_instance_count = _active_lances.size()

	# 2. Update Turbulent Fireball Billboards (1 MultiMesh draw call, forward swap-and-pop)
	if is_instance_valid(_fire_mmi) and _fire_mmi.multimesh != null:
		var mm := _fire_mmi.multimesh
		var i := 0
		while i < _active_fire_puffs.size():
			var e: Dictionary = _active_fire_puffs[i]
			var age: float = float(e["age"]) + dt
			var life: float = float(e["lifetime"])
			if age >= life:
				var last := _active_fire_puffs.size() - 1
				if i != last:
					_active_fire_puffs[i] = _active_fire_puffs[last]
				_active_fire_puffs.pop_back()
				continue
			e["age"] = age
			var t := clampf(age / life, 0.0, 1.0)
			var vel: Vector3 = (e["vel"] as Vector3).lerp(Vector3.ZERO, 1.0 - exp(-float(e["drag"]) * dt))
			var pos: Vector3 = (e["pos"] as Vector3) + vel * dt
			var rot: float = float(e["rot"]) + float(e["rot_speed"]) * dt
			e["vel"] = vel
			e["pos"] = pos
			e["rot"] = rot
			var sc := lerpf(float(e["start_scale"]), float(e["end_scale"]), pow(t, 0.36))
			mm.set_instance_transform(i, Transform3D(Basis(Vector3(sc, 0.0, 0.0), Vector3(0.0, sc, 0.0), Vector3(0.0, 0.0, sc)), pos))
			mm.set_instance_custom_data(i, Color(t, float(e["seed"]), rot, float(e["intensity"])))
			i += 1
		mm.visible_instance_count = _active_fire_puffs.size()

	# 3. Update Mach Shockwave Rings (1 MultiMesh draw call, forward swap-and-pop)
	if is_instance_valid(_shockwave_mmi) and _shockwave_mmi.multimesh != null:
		var mm := _shockwave_mmi.multimesh
		var i := 0
		while i < _active_shockwaves.size():
			var e: Dictionary = _active_shockwaves[i]
			var age: float = float(e["age"]) + dt
			var life: float = float(e["lifetime"])
			if age >= life:
				var last := _active_shockwaves.size() - 1
				if i != last:
					_active_shockwaves[i] = _active_shockwaves[last]
				_active_shockwaves.pop_back()
				continue
			e["age"] = age
			var t := clampf(age / life, 0.0, 1.0)
			var pos: Vector3 = (e["pos"] as Vector3) + (e["vel"] as Vector3) * dt * (1.0 - t * 0.6)
			e["pos"] = pos
			var sc := lerpf(float(e["start_scale"]), float(e["end_scale"]), pow(t, 0.52))
			var b: Basis = e["basis"] as Basis
			mm.set_instance_transform(i, Transform3D(Basis(b.x * sc, b.y * sc, b.z), pos))
			mm.set_instance_color(i, e["tint"] as Color)
			mm.set_instance_custom_data(i, Color(t, float(e["seed"]), float(e["peak_alpha"]), 0.0))
			i += 1
		mm.visible_instance_count = _active_shockwaves.size()

	# 4. Update Velocity-Stretched Cordite Sparks (1 MultiMesh draw call, forward swap-and-pop)
	if is_instance_valid(_spark_mmi) and _spark_mmi.multimesh != null:
		var mm := _spark_mmi.multimesh
		var i := 0
		while i < _active_sparks.size():
			var e: Dictionary = _active_sparks[i]
			var age: float = float(e["age"]) + dt
			var life: float = float(e["lifetime"])
			if age >= life:
				var last := _active_sparks.size() - 1
				if i != last:
					_active_sparks[i] = _active_sparks[last]
				_active_sparks.pop_back()
				continue
			e["age"] = age
			var t := clampf(age / life, 0.0, 1.0)
			var vel: Vector3 = (e["vel"] as Vector3).lerp(Vector3.ZERO, 1.0 - exp(-2.8 * dt))
			vel.y -= 12.5 * dt
			var pos: Vector3 = (e["pos"] as Vector3) + vel * dt
			e["vel"] = vel
			e["pos"] = pos
			var speed := vel.length()
			var trail_dir := (-vel / speed) if speed > 0.25 else Vector3.BACK
			var b := Basis.looking_at(trail_dir, Flak88VfxResources.safe_up_for_dir(trail_dir))
			var slen: float = float(e["streak_len"])
			var dyn_len := clampf(slen * (speed / 24.0), 0.22, slen)
			var th := float(e["thickness"]) * lerpf(1.0, 0.45, t)
			var flicker: float = 0.72 + 0.28 * sin(age * 48.0 + float(e["flicker_phase"]))
			mm.set_instance_transform(i, Transform3D(Basis(b.x * th, b.y * th, b.z * dyn_len), pos))
			mm.set_instance_custom_data(i, Color(t, flicker, 0.0, 0.0))
			i += 1
		mm.visible_instance_count = _active_sparks.size()

	# 5. Update Volumetric Gunsmoke & Ground Dust (1 MultiMesh draw call + zero-alloc back-to-front sort)
	if is_instance_valid(_smoke_mmi) and _smoke_mmi.multimesh != null:
		var mm := _smoke_mmi.multimesh
		var active_cam := get_viewport().get_camera_3d()
		var cam_pos := active_cam.global_position if is_instance_valid(active_cam) else global_position
		var i := 0
		while i < _active_smoke_puffs.size():
			var e: Dictionary = _active_smoke_puffs[i]
			var age: float = float(e["age"]) + dt
			var life: float = float(e["lifetime"])
			if age >= life:
				var last := _active_smoke_puffs.size() - 1
				if i != last:
					_active_smoke_puffs[i] = _active_smoke_puffs[last]
				_active_smoke_puffs.pop_back()
				continue
			e["age"] = age
			var t := clampf(age / life, 0.0, 1.0)
			var drift := Vector3(Flak88Config.SMOKE_WIND_DRIFT.x, Flak88Config.SMOKE_WIND_DRIFT.y * float(e["rise_bias"]), Flak88Config.SMOKE_WIND_DRIFT.z)
			var vel: Vector3 = (e["vel"] as Vector3).lerp(drift, 1.0 - exp(-float(e["drag"]) * dt))
			var pos: Vector3 = (e["pos"] as Vector3) + vel * dt
			var rot: float = float(e["rot"]) + float(e["rot_speed"]) * dt * (1.0 - t * 0.5)
			e["vel"] = vel
			e["pos"] = pos
			e["rot"] = rot
			e["dist_sq"] = pos.distance_squared_to(cam_pos)
			i += 1

		# Zero-allocation insertion sort (descending dist_sq -> farthest drawn first)
		var count := _active_smoke_puffs.size()
		for k in range(1, count):
			var cur: Dictionary = _active_smoke_puffs[k]
			var cur_d: float = float(cur["dist_sq"])
			var j := k - 1
			while j >= 0 and float(_active_smoke_puffs[j]["dist_sq"]) < cur_d:
				_active_smoke_puffs[j + 1] = _active_smoke_puffs[j]
				j -= 1
			_active_smoke_puffs[j + 1] = cur

		for idx in range(count):
			var e: Dictionary = _active_smoke_puffs[idx]
			var age: float = float(e["age"])
			var t := clampf(age / float(e["lifetime"]), 0.0, 1.0)
			var sc := lerpf(float(e["start_scale"]), float(e["end_scale"]), pow(t, 0.46))
			var pos: Vector3 = e["pos"] as Vector3
			var init_glow: float = float(e["fire_glow"])
			var cur_glow := init_glow * pow(maxf(0.0, 1.0 - age / 0.26), 1.85) if (init_glow > 0.01 and age < 0.26) else 0.0
			mm.set_instance_transform(idx, Transform3D(Basis(Vector3(sc, 0.0, 0.0), Vector3(0.0, sc, 0.0), Vector3(0.0, 0.0, sc)), pos))
			mm.set_instance_color(idx, e["col"] as Color)
			mm.set_instance_custom_data(idx, Color(t, float(e["seed"]), float(e["rot"]), cur_glow))
		mm.visible_instance_count = count

	# Lingering hot barrel & breech smoke wisps
	if _barrel_smoke_timer <= 0.0:
		return
	_barrel_smoke_timer = maxf(0.0, _barrel_smoke_timer - dt)
	_barrel_smoke_tick -= dt
	if _barrel_smoke_tick > 0.0:
		return
	_barrel_smoke_tick = randf_range(Flak88Config.BARREL_SMOKE_INTERVAL_MIN, Flak88Config.BARREL_SMOKE_INTERVAL_MAX)
	if not is_instance_valid(muzzle_marker):
		return
	var fade := clampf(_barrel_smoke_timer / Flak88Config.BARREL_SMOKE_DURATION, 0.0, 1.0)
	var barrel_dir := -muzzle_marker.global_transform.basis.z.normalized()
	_spawn_volumetric_smoke(
		muzzle_marker.global_position + barrel_dir * randf_range(0.0, 0.45),
		barrel_dir * randf_range(0.55, 1.45) + Flak88Config.SMOKE_WIND_DRIFT * randf_range(0.75, 1.15),
		lerpf(0.55, 1.05, fade), lerpf(2.8, 5.2, fade), randf_range(1.4, 2.2),
		lerpf(0.18, 0.42, fade), Color(0.46, 0.45, 0.42), 0.0, 1.6, 1.25
	)
	if fade > 0.45 and randf() < 0.55 and is_instance_valid(recoil_pivot):
		_spawn_volumetric_smoke(
			recoil_pivot.global_position + Vector3(randf_range(-0.22, 0.22), 0.18, randf_range(-0.22, 0.22)),
			Flak88Config.SMOKE_WIND_DRIFT * 0.70 + Vector3(0.0, 0.65, 0.0),
			0.55, 2.6, 1.35, 0.30 * fade, Color(0.40, 0.39, 0.37), 0.0, 1.8, 1.2
		)
