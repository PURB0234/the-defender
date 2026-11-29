extends Node3D

# Efek visual prosedural: ledakan, tracer peluru, dan asap roket.

static func spawn_explosion(parent: Node, pos: Vector3, radius: float = 6.0) -> void:
	var root := Node3D.new()
	root.position = pos
	parent.add_child(root)

	# Bola api inti
	var core := MeshInstance3D.new()
	var sp := SphereMesh.new()
	sp.radius = maxf(0.8, radius * 0.25)
	sp.height = sp.radius * 2.0
	core.mesh = sp
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.62, 0.12, 0.95)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.48, 0.08)
	mat.emission_energy_multiplier = 3.2
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	core.material_override = mat
	root.add_child(core)

	# Cincin asap luar
	var smoke := MeshInstance3D.new()
	var sp2 := SphereMesh.new()
	sp2.radius = maxf(1.0, radius * 0.32)
	sp2.height = sp2.radius * 2.0
	smoke.mesh = sp2
	var smat := StandardMaterial3D.new()
	smat.albedo_color = Color(0.22, 0.20, 0.18, 0.72)
	smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	smoke.material_override = smat
	root.add_child(smoke)

	# Kilatan cahaya ledakan
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.65, 0.25)
	light.light_energy = 5.5
	light.omni_range = radius * 2.2
	root.add_child(light)

	var tw := root.create_tween()
	tw.set_parallel(true)
	tw.tween_property(core, "scale", Vector3.ONE * 2.8, 0.32).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.34)
	tw.tween_property(smoke, "scale", Vector3.ONE * 3.6, 0.58).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(smoke, "position:y", 2.8, 0.58)
	tw.tween_property(smat, "albedo_color:a", 0.0, 0.62)
	tw.tween_property(light, "light_energy", 0.0, 0.28)
	tw.chain().tween_callback(root.queue_free)

static func spawn_tracer(parent: Node, from_pos: Vector3, to_pos: Vector3, color: Color = Color(1.0, 0.9, 0.45)) -> void:
	var dist := from_pos.distance_to(to_pos)
	if dist < 0.2:
		return
	var beam := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.055, 0.055, minf(dist, 90.0))
	beam.mesh = bm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 2.6
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	beam.material_override = mat
	parent.add_child(beam)

	var mid := from_pos.lerp(to_pos, 0.5)
	beam.global_position = mid
	var dir := (to_pos - from_pos).normalized()
	if absf(dir.dot(Vector3.UP)) < 0.99:
		beam.look_at(to_pos, Vector3.UP)

	var tw := beam.create_tween()
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.07)
	tw.tween_callback(beam.queue_free)

static func spawn_smoke_puff(parent: Node, pos: Vector3) -> void:
	var puff := MeshInstance3D.new()
	var sp := SphereMesh.new()
	sp.radius = 0.35
	sp.height = 0.7
	puff.mesh = sp
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.75, 0.75, 0.72, 0.55)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	puff.material_override = mat
	puff.position = pos
	parent.add_child(puff)

	var tw := puff.create_tween()
	tw.set_parallel(true)
	tw.tween_property(puff, "scale", Vector3.ONE * 2.5, 0.45)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.45)
	tw.chain().tween_callback(puff.queue_free)
