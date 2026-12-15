extends Node3D

# Layered short-lived effects. Particle nodes and decals are explicitly bounded.
const GraphicsSettings = preload("res://scripts/graphics_settings.gd")
static var _scorch_nodes: Array[WeakRef] = []
static var _impact_nodes: Array[WeakRef] = []
static var _impact_particle_pool: Array[CPUParticles3D] = []
static var _impact_particle_cursor: int = 0
static var _impact_pool_parent_id: int = -1
static var _large_burst_nodes: Array[WeakRef] = []
static var _scorch_texture: Texture2D
static var _muzzle_star_tex: Texture2D
static var _muzzle_plume_tex: Texture2D
static var _soft_glow_tex: Texture2D
static var _spark_quad_mesh: QuadMesh
static var _spark_color_ramp: Gradient
static var _smoke_quad_mesh: QuadMesh
static var _smoke_color_ramp: Gradient
static var _spark_scale_curve: Curve
static var _smoke_scale_curve: Curve
static var _heavy_aa_plume_mesh: QuadMesh
static var _heavy_aa_core_mesh: QuadMesh
static var _heavy_aa_star_mesh: QuadMesh
static var _heavy_aa_ring_mesh: TorusMesh
static var _heavy_aa_plume_material: StandardMaterial3D
static var _heavy_aa_core_material: StandardMaterial3D
static var _heavy_aa_star_material: StandardMaterial3D
static var _heavy_aa_ring_material: StandardMaterial3D
static var _tracer_mesh: CylinderMesh
static var _tracer_mat: Dictionary = {}
static var _heli_damage_mesh: SphereMesh
static var _heli_smoke_material: StandardMaterial3D
static var _heli_black_smoke_material: StandardMaterial3D
static var _heli_fire_material: StandardMaterial3D
static var _heli_smoke_nodes: Array[MeshInstance3D] = []
static var _heli_fire_nodes: Array[MeshInstance3D] = []
static var _heli_debris_mesh: BoxMesh
static var _heli_debris_material: StandardMaterial3D
static var _heli_debris_nodes: Array[MeshInstance3D] = []
static var _heli_debris_cursor: int = 0
static var _heli_smoke_cursor: int = 0
static var _heli_fire_cursor: int = 0
const HELI_SMOKE_POOL_SIZE: int = 24
const HELI_FIRE_POOL_SIZE: int = 12
const MUZZLE_POOL_META: String = "_vfx_muzzle_particle_pool_v1"

static func _track_limited_effect(node: Node, refs: Array[WeakRef], capacity: int) -> void:
	for i in range(refs.size() - 1, -1, -1):
		if refs[i].get_ref() == null:
			refs.remove_at(i)
	while refs.size() >= capacity:
		var old_ref: WeakRef = refs.pop_front()
		var old_node: Object = old_ref.get_ref()
		if is_instance_valid(old_node) and old_node is Node:
			(old_node as Node).queue_free()
	refs.append(weakref(node))

static func spawn_explosion(parent: Node, pos: Vector3, radius: float = 6.0) -> void:
	# Any explosion over Beachhead water also creates a separate, short-lived water column.
	var terrain_node := parent.find_child("TerrainSystem", true, false) if is_instance_valid(parent) else null
	var has_ocean := is_instance_valid(terrain_node) and bool(terrain_node.get("_has_ocean"))
	var water_level := float(terrain_node.get("_water_level")) if has_ocean else -INF
	var is_water_impact := has_ocean and pos.z > 44.0 and absf(pos.y - water_level) < 1.5
	if is_water_impact:
		spawn_water_splash(parent, Vector3(pos.x, water_level, pos.z), clampf(radius / 6.0, 0.75, 1.6))
	var root := Node3D.new()
	root.position = pos
	parent.add_child(root)
	root.add_to_group("transient_vfx")
	_track_limited_effect(root, _large_burst_nodes, 6)

	var flash := MeshInstance3D.new()
	var flash_mesh := SphereMesh.new()
	flash_mesh.radius = maxf(0.7, radius * 0.20)
	flash_mesh.height = flash_mesh.radius * 2.0
	flash.mesh = flash_mesh
	var flash_mat := StandardMaterial3D.new()
	flash_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flash_mat.albedo_color = Color(1.0, 0.82, 0.48, 0.9)
	flash_mat.emission_enabled = true
	flash_mat.emission = Color(1.0, 0.48, 0.12)
	flash_mat.emission_energy_multiplier = 7.0
	flash_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	flash.material_override = flash_mat
	root.add_child(flash)


	# Kurangi beban ledakan; detail utama tetap dipertahankan pada semua preset.
	_add_particle_layer(root, 16, 0.72, Color(1.0, 0.32, 0.055, 0.95), 2.0, 9.0, 0.10, 0.24, radius * 0.10, 28.0)
	_add_particle_layer(root, 12, 3.2, Color(0.18, 0.17, 0.16, 0.58), 1.0, 5.5, 0.12, 0.38, radius * 0.12, 18.0)
	_add_particle_layer(root, 14, 1.05, Color(1.0, 0.76, 0.28, 1.0), 5.0, 16.0, 0.035, 0.09, radius * 0.08, 42.0)

	var shock := MeshInstance3D.new()
	var ring := TorusMesh.new()
	ring.inner_radius = maxf(0.25, radius * 0.22)
	ring.outer_radius = maxf(0.4, radius * 0.28)
	ring.rings = 4
	ring.ring_segments = 24
	shock.mesh = ring
	shock.position.y = 0.18
	var ring_mat := StandardMaterial3D.new()
	ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring_mat.albedo_color = Color(1.0, 0.68, 0.28, 0.75)
	ring_mat.emission_enabled = true
	ring_mat.emission = Color(1.0, 0.34, 0.08)
	ring_mat.emission_energy_multiplier = 2.4
	ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	shock.material_override = ring_mat
	root.add_child(shock)

	var tw := root.create_tween()
	tw.set_parallel(true)
	tw.tween_property(flash, "scale", Vector3.ONE * 2.8, 0.14)
	tw.tween_property(flash_mat, "albedo_color:a", 0.0, 0.16)
	tw.tween_property(shock, "scale", Vector3.ONE * 3.8, 0.42)
	tw.tween_property(ring_mat, "albedo_color:a", 0.0, 0.42)
	if _is_valid_scorch_impact(parent, pos):
		_add_scorch_decal(parent, pos, radius)
	_free_after(root, 3.8)

static func _ensure_helicopter_damage_pool(parent: Node) -> void:
	if not is_instance_valid(parent) or not (parent is Node3D):
		return
	if not _heli_smoke_nodes.is_empty() and is_instance_valid(_heli_smoke_nodes[0]) and _heli_smoke_nodes[0].get_parent() == parent:
		return
	_heli_smoke_nodes.clear()
	_heli_fire_nodes.clear()
	_heli_debris_nodes.clear()
	_heli_smoke_cursor = 0
	_heli_fire_cursor = 0
	_heli_debris_cursor = 0
	if _heli_damage_mesh == null:
		_heli_damage_mesh = SphereMesh.new()
		_heli_damage_mesh.radius = 0.34
		_heli_damage_mesh.height = 0.68
		_heli_damage_mesh.radial_segments = 7
		_heli_damage_mesh.rings = 4
	if _heli_smoke_material == null:
		_heli_smoke_material = StandardMaterial3D.new()
		_heli_smoke_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_heli_smoke_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_heli_smoke_material.albedo_color = Color(0.16, 0.17, 0.17, 0.62)
		_heli_smoke_material.roughness = 1.0
	if _heli_fire_material == null:
		_heli_fire_material = StandardMaterial3D.new()
		_heli_fire_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_heli_fire_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_heli_fire_material.albedo_color = Color(1.0, 0.24, 0.035, 0.94)
		_heli_fire_material.emission_enabled = true
		_heli_fire_material.emission = Color(1.0, 0.16, 0.015)
		_heli_fire_material.emission_energy_multiplier = 2.8
	if _heli_black_smoke_material == null:
		_heli_black_smoke_material = StandardMaterial3D.new()
		_heli_black_smoke_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_heli_black_smoke_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_heli_black_smoke_material.albedo_color = Color(0.025, 0.03, 0.035, 0.90)
		_heli_black_smoke_material.roughness = 1.0
	if _heli_debris_mesh == null:
		_heli_debris_mesh = BoxMesh.new()
		_heli_debris_mesh.size = Vector3(0.13, 0.10, 0.34)
	if _heli_debris_material == null:
		_heli_debris_material = StandardMaterial3D.new()
		_heli_debris_material.albedo_color = Color(0.16, 0.13, 0.10)
		_heli_debris_material.metallic = 0.72
		_heli_debris_material.roughness = 0.62
		_heli_debris_material.emission_enabled = true
		_heli_debris_material.emission = Color(1.0, 0.19, 0.025)
		_heli_debris_material.emission_energy_multiplier = 1.4
	for i in range(HELI_SMOKE_POOL_SIZE):
		var puff := MeshInstance3D.new()
		puff.name = "HeliSmokePuff_%02d" % i
		puff.mesh = _heli_damage_mesh
		puff.material_override = _heli_smoke_material
		puff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		puff.visible = false
		puff.add_to_group("transient_vfx")
		(parent as Node3D).add_child(puff)
		_heli_smoke_nodes.append(puff)
	for i in range(HELI_FIRE_POOL_SIZE):
		var puff := MeshInstance3D.new()
		puff.name = "HeliFirePuff_%02d" % i
		puff.mesh = _heli_damage_mesh
		puff.material_override = _heli_fire_material
		puff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		puff.visible = false
		puff.add_to_group("transient_vfx")
		(parent as Node3D).add_child(puff)
		_heli_fire_nodes.append(puff)
	for i in range(12):
		var debris := MeshInstance3D.new()
		debris.name = "HeliDebris_%02d" % i
		debris.mesh = _heli_debris_mesh
		debris.material_override = _heli_debris_material
		debris.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		debris.visible = false
		debris.add_to_group("transient_vfx")
		(parent as Node3D).add_child(debris)
		_heli_debris_nodes.append(debris)

static func prepare_helicopter_damage_pool(parent: Node) -> void:
	_ensure_helicopter_damage_pool(parent)

static func spawn_helicopter_damage_puff(parent: Node, pos: Vector3, critical: bool = false) -> void:
	if not is_instance_valid(parent) or not (parent is Node3D):
		return
	_ensure_helicopter_damage_pool(parent)
	if critical:
		_emit_helicopter_puff(_heli_smoke_nodes, true, pos, _heli_black_smoke_material, randf_range(0.30, 0.42), randf_range(0.82, 1.05), 2.8, 1.45)
		_emit_helicopter_puff(_heli_fire_nodes, false, pos, _heli_fire_material, randf_range(0.20, 0.34), randf_range(0.30, 0.46), 2.0, 0.75)
	else:
		_emit_helicopter_puff(_heli_smoke_nodes, true, pos, _heli_smoke_material, randf_range(0.25, 0.42), randf_range(0.72, 0.96), 2.8, 1.25)

static func _emit_helicopter_puff(slots: Array[MeshInstance3D], smoke_pool: bool, pos: Vector3, material: Material, start_scale: float, life: float, scale_multiplier: float, rise: float) -> void:
	if slots.is_empty():
		return
	var index := _heli_smoke_cursor % slots.size() if smoke_pool else _heli_fire_cursor % slots.size()
	if smoke_pool:
		_heli_smoke_cursor = (index + 1) % slots.size()
	else:
		_heli_fire_cursor = (index + 1) % slots.size()
	var puff := slots[index]
	if not is_instance_valid(puff):
		return
	var old_tween: Variant = puff.get_meta("heli_puff_tween", null)
	if old_tween is Tween and old_tween.is_valid():
		old_tween.kill()
	puff.material_override = material
	puff.visible = true
	puff.transparency = 0.0
	puff.global_position = pos
	puff.scale = Vector3.ONE * start_scale
	var tween := puff.create_tween()
	tween.set_parallel(true)
	tween.tween_property(puff, "transparency", 1.0, life)
	tween.tween_property(puff, "scale", Vector3.ONE * (start_scale * scale_multiplier), life)
	tween.tween_property(puff, "global_position:y", pos.y + rise, life)
	tween.chain().tween_callback(Callable(puff, "hide"))
	puff.set_meta("heli_puff_tween", tween)

static func _spawn_helicopter_debris(pos: Vector3) -> void:
	if _heli_debris_nodes.is_empty():
		return
	var index := _heli_debris_cursor % _heli_debris_nodes.size()
	_heli_debris_cursor = (index + 1) % _heli_debris_nodes.size()
	var debris := _heli_debris_nodes[index]
	if not is_instance_valid(debris):
		return
	var old_tween: Variant = debris.get_meta("heli_debris_tween", null)
	if old_tween is Tween and old_tween.is_valid():
		old_tween.kill()
	debris.visible = true
	debris.transparency = 0.0
	debris.global_position = pos
	debris.rotation = Vector3(randf_range(-PI, PI), randf_range(-PI, PI), randf_range(-PI, PI))
	debris.scale = Vector3.ONE * randf_range(0.75, 1.35)
	var velocity := Vector3(randf_range(-5.5, 5.5), randf_range(3.0, 7.0), randf_range(-5.5, 5.5))
	var apex := pos + velocity * 0.42 + Vector3(0.0, 0.85, 0.0)
	var landing := pos + velocity * 0.9 + Vector3(0.0, -3.97, 0.0)
	var tween := debris.create_tween()
	tween.tween_property(debris, "global_position", apex, 0.42)
	tween.parallel().tween_property(debris, "rotation", debris.rotation + Vector3(2.8, 3.4, 2.1), 0.42)
	tween.tween_property(debris, "global_position", landing, 0.48)
	tween.parallel().tween_property(debris, "rotation", debris.rotation + Vector3(5.6, 6.8, 4.2), 0.48)
	tween.tween_interval(0.45)
	tween.tween_property(debris, "transparency", 1.0, 0.75)
	tween.tween_callback(Callable(debris, "hide"))
	debris.set_meta("heli_debris_tween", tween)


static var _heli_cloud_mesh_cache: Array[ArrayMesh] = []
static var _heli_spark_mesh_cache: CylinderMesh
static var _heli_shrapnel_mesh_cache: Array[Mesh] = []

static func _get_cloud_puff_mesh(variant_idx: int) -> ArrayMesh:
	while _heli_cloud_mesh_cache.size() <= variant_idx:
		var idx: int = _heli_cloud_mesh_cache.size()
		var sphere := SphereMesh.new()
		sphere.radius = 1.0
		sphere.height = 2.0
		sphere.radial_segments = 16
		sphere.rings = 10
		var arrays: Array = sphere.get_mesh_arrays()
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var noise := FastNoiseLite.new()
		noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		noise.fractal_octaves = 3
		noise.frequency = 1.25
		noise.seed = 48127 + idx * 7919
		for i in range(verts.size()):
			var dir: Vector3 = verts[i].normalized()
			var n: float = noise.get_noise_3dv(dir * 1.45)
			var bump: float = 1.0 + n * 0.42
			verts[i] = dir * bump
		arrays[Mesh.ARRAY_VERTEX] = verts
		var temp_mesh := ArrayMesh.new()
		temp_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var surface_tool := SurfaceTool.new()
		surface_tool.create_from(temp_mesh, 0)
		surface_tool.generate_normals()
		var result: ArrayMesh = surface_tool.commit()
		_heli_cloud_mesh_cache.append(result)
	return _heli_cloud_mesh_cache[variant_idx]

static func _get_spark_streak_mesh() -> CylinderMesh:
	if _heli_spark_mesh_cache == null:
		_heli_spark_mesh_cache = CylinderMesh.new()
		_heli_spark_mesh_cache.top_radius = 0.015
		_heli_spark_mesh_cache.bottom_radius = 0.055
		_heli_spark_mesh_cache.height = 1.0
		_heli_spark_mesh_cache.radial_segments = 5
		_heli_spark_mesh_cache.rings = 1
	return _heli_spark_mesh_cache

static func _get_shrapnel_mesh(variant_idx: int) -> Mesh:
	while _heli_shrapnel_mesh_cache.size() <= variant_idx:
		var idx: int = _heli_shrapnel_mesh_cache.size()
		var shard := BoxMesh.new()
		match idx % 3:
			0:
				shard.size = Vector3(0.45, 0.09, 0.24)
			1:
				shard.size = Vector3(0.32, 0.16, 0.30)
			_:
				shard.size = Vector3(0.24, 0.11, 0.48)
		_heli_shrapnel_mesh_cache.append(shard)
	return _heli_shrapnel_mesh_cache[variant_idx]

class _HeliExplosion3D:
	extends Node3D

	var _elapsed: float = 0.0
	var _max_lifetime: float = 3.15
	var _scale_mult: float = 1.0
	var _light: OmniLight3D
	var _flash: MeshInstance3D
	var _flash_material: StandardMaterial3D
	var _fire_items: Array[Dictionary] = []
	var _smoke_items: Array[Dictionary] = []
	var _spark_items: Array[Dictionary] = []
	var _shard_items: Array[Dictionary] = []

	func setup(scale_factor: float, is_midair: bool, cloud_meshes: Array[ArrayMesh], spark_mesh: CylinderMesh, shard_meshes: Array[Mesh]) -> void:
		_scale_mult = scale_factor
		_max_lifetime = 3.15 if is_midair else 3.35
		_build_flash()
		_build_fire(cloud_meshes)
		_build_smoke(cloud_meshes)
		_build_sparks(spark_mesh)
		_build_shrapnel(shard_meshes)

	func _new_material(color: Color, alpha: bool = false, unshaded: bool = false) -> StandardMaterial3D:
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED if unshaded else BaseMaterial3D.SHADING_MODE_PER_PIXEL
		material.roughness = 1.0
		material.metallic = 0.0
		material.albedo_color = color
		if alpha:
			material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		return material

	func _add_mesh(mesh: Mesh, material: StandardMaterial3D, node_name: String) -> MeshInstance3D:
		var instance := MeshInstance3D.new()
		instance.name = node_name
		instance.mesh = mesh
		instance.material_override = material
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(instance)
		return instance

	func _build_flash() -> void:
		_light = OmniLight3D.new()
		_light.name = "InternalDetonationLight"
		_light.light_color = Color(1.0, 0.46, 0.12)
		_light.omni_range = 36.0 * _scale_mult
		_light.light_energy = 16.0
		_light.shadow_enabled = false
		add_child(_light)

		var flash_mesh := SphereMesh.new()
		flash_mesh.radius = 1.0
		flash_mesh.height = 2.0
		flash_mesh.radial_segments = 16
		flash_mesh.rings = 10
		_flash_material = _new_material(Color(1.0, 0.92, 0.72, 0.95), true, true)
		_flash_material.emission_enabled = true
		_flash_material.emission = Color(1.0, 0.75, 0.3)
		_flash_material.emission_energy_multiplier = 4.0
		_flash = _add_mesh(flash_mesh, _flash_material, "IncandescentCoreFlash")
		_flash.scale = Vector3.ONE * (0.6 * _scale_mult)

	func _build_fire(cloud_meshes: Array[ArrayMesh]) -> void:
		for i in range(10):
			var mesh: ArrayMesh = cloud_meshes[i % cloud_meshes.size()]
			var material := _new_material(Color(0.95, 0.35, 0.06, 1.0), true)
			material.emission_enabled = true
			material.emission = Color(1.0, 0.42, 0.05)
			material.emission_energy_multiplier = 3.8
			var puff := _add_mesh(mesh, material, "FirePocket_%02d" % i)
			var offset := Vector3(randf_range(-1.0, 1.0), randf_range(-0.8, 0.8), randf_range(-1.0, 1.0)).normalized() * randf_range(0.4, 1.8) * _scale_mult
			puff.position = offset
			var direction := (offset.normalized() + Vector3(randf_range(-0.6, 0.6), randf_range(-0.25, 0.8), randf_range(-0.6, 0.6))).normalized()
			_fire_items.append({"node": puff, "material": material, "velocity": direction * randf_range(6.0, 15.0), "life": 0.0, "max_life": randf_range(0.58, 0.85), "base_scale": randf_range(0.65, 1.05) * _scale_mult})

	func _build_smoke(cloud_meshes: Array[ArrayMesh]) -> void:
		for i in range(26):
			var core_puff: bool = i < 10
			var size: float = randf_range(1.6, 3.0) if core_puff else randf_range(0.7, 1.5)
			var material := _new_material(Color(randf_range(0.08, 0.20), randf_range(0.075, 0.17), randf_range(0.07, 0.14), 0.95), true)
			var puff := _add_mesh(cloud_meshes[(i + 1) % cloud_meshes.size()], material, "SootCloudPuff_%02d" % i)
			var direction := Vector3(randf_range(-1.0, 1.0), randf_range(-0.65, 0.8), randf_range(-1.0, 1.0)).normalized()
			var spread: float = randf_range(0.2, 1.2) if core_puff else randf_range(1.2, 3.4)
			puff.position = direction * spread * _scale_mult
			puff.rotation = Vector3(randf_range(-PI, PI), randf_range(-PI, PI), randf_range(-PI, PI))
			var nonuniform := Vector3(randf_range(0.8, 1.3), randf_range(0.8, 1.3), randf_range(0.8, 1.3))
			puff.scale = nonuniform * size * _scale_mult
			_smoke_items.append({"node": puff, "material": material, "velocity": direction * randf_range(10.0, 24.0), "life": 0.0, "max_life": randf_range(1.8, 3.1), "base_scale": puff.scale, "spin": Vector3(randf_range(-0.35, 0.35), randf_range(-0.35, 0.35), randf_range(-0.35, 0.35)), "alpha": 0.95})

	func _build_sparks(spark_mesh: CylinderMesh) -> void:
		for i in range(29):
			var material := _new_material(Color(1.0, 0.95, 0.78, 1.0), true, true)
			material.emission_enabled = true
			material.emission = Color(1.0, 0.68, 0.22)
			material.emission_energy_multiplier = 4.5
			var streak := _add_mesh(spark_mesh, material, "IncandescentStreak_%02d" % i)
			var direction := Vector3(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)).normalized()
			_spark_items.append({"node": streak, "material": material, "velocity": direction * randf_range(22.0, 58.0), "life": 0.0, "max_life": randf_range(0.35, 0.95), "scale_mult": randf_range(0.65, 1.35)})

	func _build_shrapnel(shard_meshes: Array[Mesh]) -> void:
		var dark_material := _new_material(Color(0.06, 0.06, 0.065, 1.0))
		dark_material.roughness = 0.75
		dark_material.metallic = 0.4
		for i in range(22):
			var shard := _add_mesh(shard_meshes[i % shard_meshes.size()], dark_material, "AirframeShard_%02d" % i)
			shard.scale = Vector3.ONE * randf_range(0.45, 0.95) * _scale_mult
			shard.rotation = Vector3(randf_range(-PI, PI), randf_range(-PI, PI), randf_range(-PI, PI))
			var direction := Vector3(randf_range(-1.0, 1.0), randf_range(-0.7, 1.0), randf_range(-1.0, 1.0)).normalized()
			_shard_items.append({"node": shard, "velocity": direction * randf_range(18.0, 46.0), "life": 0.0, "max_life": randf_range(1.5, 2.2), "spin": Vector3(randf_range(-18.0, 18.0), randf_range(-18.0, 18.0), randf_range(-18.0, 18.0)), "base_scale": shard.scale})

	func _process(delta: float) -> void:
		_elapsed += delta
		if _elapsed <= 0.20 and is_instance_valid(_flash):
			var t: float = clampf(_elapsed / 0.20, 0.0, 1.0)
			_flash.scale = Vector3.ONE * lerpf(0.6, 3.6, t) * _scale_mult
			var flash_color: Color = _flash_material.albedo_color
			flash_color.a = 0.95 * (1.0 - t)
			_flash_material.albedo_color = flash_color
		elif is_instance_valid(_flash):
			_flash.visible = false
		if is_instance_valid(_light):
			_light.light_energy = 16.0 * (1.0 - clampf(_elapsed / 0.5, 0.0, 1.0)) * _scale_mult

		_update_fire(delta)
		_update_smoke(delta)
		_update_sparks(delta)
		_update_shrapnel(delta)
		if _elapsed >= _max_lifetime:
			queue_free()

	func _update_fire(delta: float) -> void:
		for item in _fire_items:
			var node: MeshInstance3D = item["node"]
			var material: StandardMaterial3D = item["material"]
			item["life"] = float(item["life"]) + delta
			var life: float = float(item["life"])
			var max_life: float = float(item["max_life"])
			var t: float = clampf(life / max_life, 0.0, 1.0)
			var velocity: Vector3 = item["velocity"]
			velocity *= exp(-4.2 * delta)
			item["velocity"] = velocity
			node.position += velocity * delta
			var base_scale: float = float(item["base_scale"])
			node.scale = Vector3.ONE * lerpf(base_scale, base_scale * 1.45, t)
			material.emission_energy_multiplier = 3.8 * (1.0 - clampf(life / 0.45, 0.0, 1.0))
			material.albedo_color = Color(lerpf(0.95, 0.10, t), lerpf(0.35, 0.08, t), lerpf(0.06, 0.07, t), 1.0 - t)
			node.visible = t < 1.0

	func _update_smoke(delta: float) -> void:
		for item in _smoke_items:
			var node: MeshInstance3D = item["node"]
			var material: StandardMaterial3D = item["material"]
			item["life"] = float(item["life"]) + delta
			var life: float = float(item["life"])
			var max_life: float = float(item["max_life"])
			var t: float = clampf(life / max_life, 0.0, 1.0)
			var velocity: Vector3 = item["velocity"]
			velocity *= exp(-4.8 * delta)
			item["velocity"] = velocity
			node.position += (velocity + Vector3.UP * 1.15) * delta
			var base_scale: Vector3 = item["base_scale"]
			node.scale = base_scale * (1.0 + 0.45 * t)
			var spin: Vector3 = item["spin"]
			node.rotation += spin * delta
			var fade: float = 1.0 - smoothstep(0.55, 1.0, t)
			var color: Color = material.albedo_color
			color.a = 0.95 * fade
			material.albedo_color = color
			node.visible = t < 1.0

	func _update_sparks(delta: float) -> void:
		for item in _spark_items:
			var node: MeshInstance3D = item["node"]
			var material: StandardMaterial3D = item["material"]
			item["life"] = float(item["life"]) + delta
			var life: float = float(item["life"])
			var max_life: float = float(item["max_life"])
			var t: float = clampf(life / max_life, 0.0, 1.0)
			var velocity: Vector3 = item["velocity"]
			velocity *= exp(-1.6 * delta)
			velocity.y -= 15.0 * delta
			item["velocity"] = velocity
			node.position += velocity * delta
			var direction: Vector3 = velocity.normalized()
			var up: Vector3 = Vector3.UP
			if absf(direction.dot(up)) > 0.96:
				up = Vector3.FORWARD
			var x_axis: Vector3 = up.cross(direction).normalized()
			var z_axis: Vector3 = x_axis.cross(direction).normalized()
			node.basis = Basis(x_axis, direction, z_axis)
			var length_scale: float = clampf(velocity.length() * 0.085, 0.45, 4.8) * float(item["scale_mult"]) * _scale_mult
			var thickness: float = maxf(0.015, 1.0 - t) * 0.10 * _scale_mult
			node.scale = Vector3(thickness, length_scale, thickness)
			material.emission_energy_multiplier = lerpf(4.5, 0.15, t)
			material.albedo_color = Color(1.0, lerpf(0.95, 0.12, t), lerpf(0.78, 0.025, t), 1.0 - t)
			node.visible = t < 1.0

	func _update_shrapnel(delta: float) -> void:
		for item in _shard_items:
			var node: MeshInstance3D = item["node"]
			item["life"] = float(item["life"]) + delta
			var t: float = clampf(float(item["life"]) / float(item["max_life"]), 0.0, 1.0)
			var velocity: Vector3 = item["velocity"]
			velocity.y -= 18.0 * delta
			item["velocity"] = velocity
			node.position += velocity * delta
			node.rotation += item["spin"] * delta
			var base_scale: Vector3 = item["base_scale"]
			node.scale = base_scale * (1.0 - t)
			node.visible = t < 1.0

static func spawn_helicopter_explosion(parent: Node, world_pos: Vector3, scale_mult: float = 1.0, is_midair: bool = true) -> void:
	if not is_instance_valid(parent) or not (parent is Node3D):
		return
	var scale_factor: float = clampf(scale_mult, 0.45, 1.6)
	var explosion := _HeliExplosion3D.new()
	explosion.name = "HelicopterDetonation3D"
	(parent as Node3D).add_child(explosion)
	explosion.global_position = world_pos
	explosion.add_to_group("transient_vfx")
	_track_limited_effect(explosion, _large_burst_nodes, 6)
	var clouds: Array[ArrayMesh] = [_get_cloud_puff_mesh(0), _get_cloud_puff_mesh(1), _get_cloud_puff_mesh(2)]
	var shards: Array[Mesh] = [_get_shrapnel_mesh(0), _get_shrapnel_mesh(1), _get_shrapnel_mesh(2)]
	explosion.setup(scale_factor, is_midair, clouds, _get_spark_streak_mesh(), shards)

static func spawn_helicopter_crash(parent: Node, pos: Vector3, radius: float = 10.5) -> void:
	if not is_instance_valid(parent):
		return
	var terrain_node := parent.find_child("TerrainSystem", true, false)
	var has_ocean := is_instance_valid(terrain_node) and bool(terrain_node.get("_has_ocean"))
	var water_level := float(terrain_node.get("_water_level")) if has_ocean else -INF
	if has_ocean and pos.z > 44.0 and absf(pos.y - water_level) < 1.5:
		spawn_water_splash(parent, Vector3(pos.x, water_level, pos.z), clampf(radius / 6.0, 0.75, 1.6))
	spawn_helicopter_explosion(parent, pos, 1.35, false)
	spawn_burning_wreck(parent, pos)
	if _is_valid_scorch_impact(parent, pos):
		_add_scorch_decal(parent, pos, minf(radius, 10.0))

static func spawn_flak_burst(parent: Node, pos: Vector3, radius: float = 6.0) -> void:
	if not is_instance_valid(parent):
		return
	var burst_root := Node3D.new()
	burst_root.name = "FlakAirburst"
	parent.add_child(burst_root)
	burst_root.add_to_group("transient_vfx")
	_track_limited_effect(burst_root, _large_burst_nodes, 6)
	burst_root.global_position = pos

	var flash := MeshInstance3D.new()
	var flash_mesh := SphereMesh.new()
	var visual_radius := minf(radius * 1.55, 18.0)
	flash_mesh.radius = maxf(0.45, visual_radius * 0.16)
	flash_mesh.height = flash_mesh.radius * 2.0
	flash.mesh = flash_mesh
	var flash_mat := StandardMaterial3D.new()
	flash_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flash_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	flash_mat.albedo_color = Color(1.0, 0.78, 0.42, 0.96)
	flash_mat.emission_enabled = true
	flash_mat.emission = Color(1.0, 0.34, 0.055)
	flash_mat.emission_energy_multiplier = 8.0
	flash.material_override = flash_mat
	burst_root.add_child(flash)

	var shockwave := MeshInstance3D.new()
	var shock_mesh := TorusMesh.new()
	shock_mesh.inner_radius = maxf(0.18, visual_radius * 0.27)
	shock_mesh.outer_radius = maxf(0.24, visual_radius * 0.34)
	shock_mesh.rings = 4
	shock_mesh.ring_segments = 28
	shockwave.mesh = shock_mesh
	shockwave.rotation_degrees.x = 90.0
	var shock_mat := _make_additive_flash_mat(null, Color(1.0, 0.66, 0.28, 0.86))
	shockwave.material_override = shock_mat
	shockwave.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	burst_root.add_child(shockwave)


	_add_particle_layer(burst_root, 18, 1.4, Color(0.14, 0.14, 0.15, 0.82), 0.8, 3.8, 0.18, 0.48, visual_radius * 0.13, 32.0)
	_add_particle_layer(burst_root, 22, 1.4, Color(1.0, 0.62, 0.18, 1.0), 4.0, 13.0, 0.035, 0.10, visual_radius * 0.085, 48.0)

	var burst_tween := burst_root.create_tween()
	burst_tween.set_parallel(true)
	burst_tween.tween_property(flash, "scale", Vector3.ONE * 2.2, 0.14)
	burst_tween.tween_property(flash_mat, "albedo_color:a", 0.0, 0.16)
	burst_tween.tween_property(shockwave, "scale", Vector3.ONE * 1.9, 0.48)
	burst_tween.tween_property(shock_mat, "albedo_color:a", 0.0, 0.48)

	if _is_valid_scorch_impact(parent, pos):
		_add_scorch_decal(parent, pos, minf(visual_radius, 10.0))
	_free_after(burst_root, 1.6)

static func spawn_water_splash(parent: Node, pos: Vector3, scale_mult: float = 1.0) -> void:
	if not is_instance_valid(parent):
		return
	var splash_root := Node3D.new()
	splash_root.name = "WaterImpactSplash"
	parent.add_child(splash_root)
	splash_root.add_to_group("transient_vfx")
	splash_root.global_position = pos

	var particles := CPUParticles3D.new()
	particles.name = "WhiteWaterColumn"
	particles.amount = 34
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	particles.lifetime = 1.15
	particles.one_shot = true
	particles.explosiveness = 0.92
	particles.direction = Vector3(0.0, 1.0, 0.0)
	particles.spread = 24.0
	particles.initial_velocity_min = 6.5 * scale_mult
	particles.initial_velocity_max = 11.5 * scale_mult
	particles.gravity = Vector3(0.0, -13.5, 0.0)
	particles.scale_amount_min = 0.16 * scale_mult
	particles.scale_amount_max = 0.42 * scale_mult
	particles.color = Color(0.92, 0.96, 1.0, 0.90)
	var droplet_mesh := SphereMesh.new()
	droplet_mesh.radius = 0.16
	droplet_mesh.height = 0.38
	var droplet_mat := StandardMaterial3D.new()
	droplet_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	droplet_mat.albedo_color = Color(0.92, 0.97, 1.0, 0.88)
	droplet_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	droplet_mat.roughness = 0.18
	droplet_mesh.material = droplet_mat
	particles.mesh = droplet_mesh
	particles.position.y = 0.9
	splash_root.add_child(particles)
	particles.emitting = true

	var foam_ring := MeshInstance3D.new()
	var ring_mesh := TorusMesh.new()
	ring_mesh.inner_radius = 1.45 * scale_mult
	ring_mesh.outer_radius = 2.15 * scale_mult
	ring_mesh.rings = 4
	ring_mesh.ring_segments = 28
	foam_ring.mesh = ring_mesh
	foam_ring.position.y = 0.08
	var foam_mat := StandardMaterial3D.new()
	foam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	foam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	foam_mat.albedo_color = Color(0.90, 0.97, 1.0, 0.82)
	foam_mat.roughness = 0.28
	foam_ring.material_override = foam_mat
	foam_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	splash_root.add_child(foam_ring)

	var ring_tween := splash_root.create_tween()
	ring_tween.set_parallel(true)
	ring_tween.tween_property(foam_ring, "scale", Vector3.ONE * 2.25, 1.1)
	ring_tween.tween_property(foam_mat, "albedo_color:a", 0.0, 1.1)
	_free_after(splash_root, 1.5)

static func spawn_tracer(parent: Node, from_pos: Vector3, to_pos: Vector3, color: Color = Color(1.0, 0.86, 0.35)) -> void:
	var dist := from_pos.distance_to(to_pos)
	if dist < 0.2 or parent == null:
		return
	if _tracer_mesh == null:
		_tracer_mesh = CylinderMesh.new()
		_tracer_mesh.top_radius = 0.008
		_tracer_mesh.bottom_radius = 0.026
		_tracer_mesh.height = 1.25
		_tracer_mesh.radial_segments = 6
	var color_key := color.to_html(false)
	if not _tracer_mat.has(color_key):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = color
		mat.emission_enabled = true
		mat.emission = color
		mat.emission_energy_multiplier = 4.2
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_tracer_mat[color_key] = mat
	var beam := MeshInstance3D.new()
	beam.mesh = _tracer_mesh
	beam.material_override = _tracer_mat[color_key] as StandardMaterial3D
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(beam)
	beam.add_to_group("transient_vfx")
	beam.global_position = from_pos
	var dir := (to_pos - from_pos).normalized()
	beam.look_at(from_pos + dir, Vector3.UP)
	beam.rotate_object_local(Vector3.RIGHT, PI * 0.5)
	var tw := beam.create_tween()
	tw.tween_property(beam, "global_position", to_pos, clampf(dist / 900.0, 0.025, 0.16))
	tw.tween_callback(beam.queue_free)


static func _ensure_impact_particle_pool(parent: Node) -> void:
	if not is_instance_valid(parent) or not (parent is Node3D):
		return
	var parent_id := parent.get_instance_id()
	if _impact_pool_parent_id == parent_id and not _impact_particle_pool.is_empty() and is_instance_valid(_impact_particle_pool[0]):
		return
	_impact_particle_pool.clear()
	_impact_particle_cursor = 0
	_impact_pool_parent_id = parent_id
	_ensure_muzzle_particle_assets()
	for i in range(32):
		var particles := CPUParticles3D.new()
		particles.name = "ImpactSparkPool_%02d" % i
		particles.local_coords = false
		particles.one_shot = true
		particles.explosiveness = 0.96
		particles.lifetime = 0.48
		particles.amount = 8
		particles.mesh = _spark_quad_mesh
		particles.color_ramp = _spark_color_ramp
		particles.scale_amount_curve = _spark_scale_curve
		particles.scale_amount_min = 0.035
		particles.scale_amount_max = 0.085
		particles.initial_velocity_min = 1.5
		particles.initial_velocity_max = 6.0
		particles.gravity = Vector3(0.0, -9.8, 0.0)
		particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		particles.emitting = false
		particles.add_to_group("transient_vfx")
		(parent as Node3D).add_child(particles)
		_impact_particle_pool.append(particles)

static func prepare_impact_pool(parent: Node) -> void:
	_ensure_impact_particle_pool(parent)

static func spawn_impact(parent: Node, pos: Vector3, normal: Vector3, armored: bool = false) -> void:
	if not is_instance_valid(parent):
		return
	_ensure_impact_particle_pool(parent)
	if _impact_particle_pool.is_empty():
		return
	var index := _impact_particle_cursor % _impact_particle_pool.size()
	_impact_particle_cursor = (index + 1) % _impact_particle_pool.size()
	var particles := _impact_particle_pool[index]
	if not is_instance_valid(particles):
		return
	particles.global_position = pos
	particles.direction = normal.normalized() if normal.length_squared() > 0.001 else Vector3.UP
	particles.spread = 28.0 if armored else 36.0
	particles.amount = GraphicsSettings.scale_particle_count(10 if armored else 8)
	particles.color = Color(1.0, 0.72, 0.25, 1.0) if armored else Color(0.56, 0.48, 0.34, 0.85)
	particles.initial_velocity_min = 1.5 if armored else 1.1
	particles.initial_velocity_max = 6.0 if armored else 4.8
	particles.restart()
	particles.emitting = true

static func get_muzzle_star_texture() -> Texture2D:
	if _muzzle_star_tex != null:
		return _muzzle_star_tex
	var size := 128
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var half := float(size - 1) * 0.5
	for y in range(size):
		for x in range(size):
			var dx := (float(x) - half) / half
			var dy := (float(y) - half) / half
			var r := sqrt(dx * dx + dy * dy)
			if r >= 1.0:
				img.set_pixel(x, y, Color(0.0, 0.0, 0.0, 0.0))
				continue
			var ang := atan2(dy, dx)
			var rays := 0.56 + 0.24 * pow(maxf(0.0, cos(ang * 5.0 + 0.4)), 2.0) + 0.16 * pow(maxf(0.0, cos(ang * 7.0 - 1.1)), 3.0) + 0.10 * sin(ang * 11.0 + 0.7)
			var norm_r := r / maxf(0.22, rays)
			var flame := exp(-norm_r * norm_r * 4.4)
			var core := exp(-r * r * 14.5)
			var edge_fade := clampf((1.0 - r) * 3.2, 0.0, 1.0)
			var intensity := clampf((flame * 0.85 + core * 0.95) * edge_fade, 0.0, 1.0)
			var col_g := clampf(0.42 + core * 0.56 + flame * 0.25, 0.0, 1.0)
			var col_b := clampf(0.06 + core * 0.72, 0.0, 1.0)
			img.set_pixel(x, y, Color(1.0, col_g, col_b, intensity))
	_muzzle_star_tex = ImageTexture.create_from_image(img)
	return _muzzle_star_tex

static func get_muzzle_plume_texture() -> Texture2D:
	if _muzzle_plume_tex != null:
		return _muzzle_plume_tex
	var w := 128
	var h := 128
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in range(h):
		var v := float(y) / float(h - 1)
		for x in range(w):
			var u := (float(x) / float(w - 1)) * 2.0 - 1.0
			var width_profile := sin(pow(clampf(v, 0.0, 1.0), 0.55) * PI) * (1.0 - v * 0.35)
			var flicker := 1.0 + 0.14 * sin(v * 18.0) + 0.08 * cos(v * 29.0)
			var half_w := maxf(0.04, width_profile * 0.72 * flicker)
			var lateral := absf(u) / half_w
			var radial_soft := exp(-lateral * lateral * 3.0)
			var axial_soft := clampf(v * 6.5, 0.0, 1.0) * pow(maxf(0.0, 1.0 - v), 1.35)
			var core := exp(-lateral * lateral * 8.0) * exp(-v * 3.8)
			var alpha := clampf((radial_soft * axial_soft * 1.35 + core * 0.65), 0.0, 1.0)
			var col_g := clampf(0.38 + core * 0.58 + (1.0 - v) * 0.28, 0.0, 1.0)
			var col_b := clampf(0.04 + core * 0.75, 0.0, 1.0)
			img.set_pixel(x, y, Color(1.0, col_g, col_b, alpha))
	_muzzle_plume_tex = ImageTexture.create_from_image(img)
	return _muzzle_plume_tex

static func get_soft_glow_texture() -> Texture2D:
	if _soft_glow_tex != null:
		return _soft_glow_tex
	var size := 64
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var half := float(size - 1) * 0.5
	for y in range(size):
		for x in range(size):
			var dx := (float(x) - half) / half
			var dy := (float(y) - half) / half
			var r := sqrt(dx * dx + dy * dy)
			var a := clampf(exp(-r * r * 5.2) * maxf(0.0, 1.0 - r), 0.0, 1.0)
			img.set_pixel(x, y, Color(1.0, 0.92, 0.72, a))
	_soft_glow_tex = ImageTexture.create_from_image(img)
	return _soft_glow_tex

static func _make_additive_flash_mat(tex: Texture2D, tint: Color, billboard: bool = false) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.albedo_texture = tex
	mat.albedo_color = tint
	if billboard:
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		mat.billboard_keep_scale = true
	return mat

static func build_player_muzzle_flash(parent: Node3D) -> Node3D:
	var rig := Node3D.new()
	rig.name = "MuzzleFlashRig"
	rig.visible = false
	parent.add_child(rig)

	var star_mat := _make_additive_flash_mat(get_muzzle_star_texture(), Color(1.0, 0.92, 0.70, 0.96), false)
	var plume_mat := _make_additive_flash_mat(get_muzzle_plume_texture(), Color(1.0, 0.80, 0.42, 0.92), false)
	var glow_mat := _make_additive_flash_mat(get_soft_glow_texture(), Color(1.0, 0.86, 0.52, 0.88), true)

	var front_quad := MeshInstance3D.new()
	var fq_mesh := QuadMesh.new()
	fq_mesh.size = Vector2(0.42, 0.42)
	front_quad.mesh = fq_mesh
	front_quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	front_quad.position = Vector3(0.0, 0.0, -0.05)
	front_quad.material_override = star_mat
	rig.add_child(front_quad)

	for i in range(3):
		var plume := MeshInstance3D.new()
		var pq := QuadMesh.new()
		pq.size = Vector2(0.28, 0.58)
		plume.mesh = pq
		plume.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		plume.position = Vector3(0.0, 0.0, -0.29)
		plume.basis = Basis(Vector3.FORWARD, float(i) * (PI / 3.0)) * Basis(Vector3.RIGHT, PI * 0.5)
		plume.material_override = plume_mat
		rig.add_child(plume)

	var core_glow := MeshInstance3D.new()
	var cg := QuadMesh.new()
	cg.size = Vector2(0.30, 0.30)
	core_glow.mesh = cg
	core_glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	core_glow.position = Vector3(0.0, 0.0, -0.04)
	core_glow.material_override = glow_mat
	rig.add_child(core_glow)

	return rig

static func _ensure_muzzle_particle_assets() -> void:
	if _spark_color_ramp == null:
		var spark_gradient := Gradient.new()
		spark_gradient.set_color(0, Color(1.0, 0.96, 0.78, 1.0))
		spark_gradient.set_color(1, Color(1.0, 0.35, 0.05, 0.0))
		_spark_color_ramp = spark_gradient
	if _smoke_color_ramp == null:
		var smoke_gradient := Gradient.new()
		smoke_gradient.set_color(0, Color(0.72, 0.74, 0.72, 0.30))
		smoke_gradient.set_color(1, Color(0.52, 0.54, 0.52, 0.0))
		_smoke_color_ramp = smoke_gradient
	if _spark_quad_mesh == null:
		_spark_quad_mesh = QuadMesh.new()
		_spark_quad_mesh.size = Vector2(1.0, 1.0)
		_spark_quad_mesh.material = _make_additive_flash_mat(get_soft_glow_texture(), Color.WHITE, true)
	if _smoke_quad_mesh == null:
		_smoke_quad_mesh = QuadMesh.new()
		_smoke_quad_mesh.size = Vector2(1.0, 1.0)
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
		material.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		material.albedo_texture = get_soft_glow_texture()
		material.albedo_color = Color(0.62, 0.64, 0.62, 0.48)
		_smoke_quad_mesh.material = material
	if _spark_scale_curve == null:
		_spark_scale_curve = Curve.new()
		_spark_scale_curve.add_point(Vector2(0.0, 1.0))
		_spark_scale_curve.add_point(Vector2(1.0, 0.0))
	if _smoke_scale_curve == null:
		_smoke_scale_curve = Curve.new()
		_smoke_scale_curve.add_point(Vector2(0.0, 0.45))
		_smoke_scale_curve.add_point(Vector2(1.0, 1.0))


static func _get_muzzle_particle_pool(parent: Node3D, pool_kind: String) -> Dictionary:
	_ensure_muzzle_particle_assets()
	var pools: Dictionary = parent.get_meta(MUZZLE_POOL_META, {})
	if not pools.has(pool_kind):
		var slots: Array[CPUParticles3D] = []
		var slot_count := 4 if pool_kind == "sparks" else 3
		for slot_index in range(slot_count):
			var particles := CPUParticles3D.new()
			particles.name = "Muzzle_%s_Pool_%d" % [pool_kind, slot_index]
			particles.add_to_group("transient_vfx")
			particles.local_coords = false
			particles.one_shot = true
			particles.explosiveness = 0.95 if pool_kind == "sparks" else 0.85
			particles.lifetime = 0.16 if pool_kind == "sparks" else 0.48
			particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			particles.emitting = false
			if pool_kind == "sparks":
				particles.mesh = _spark_quad_mesh
				particles.color_ramp = _spark_color_ramp
				particles.scale_amount_curve = _spark_scale_curve
				particles.scale_amount_min = 0.045
				particles.scale_amount_max = 0.085
				particles.gravity = Vector3(0.0, -6.5, 0.0)
				particles.color = Color.WHITE
			else:
				particles.mesh = _smoke_quad_mesh
				particles.color_ramp = _smoke_color_ramp
				particles.scale_amount_curve = _smoke_scale_curve
				particles.scale_amount_min = 0.12
				particles.scale_amount_max = 0.28
				particles.gravity = Vector3(0.0, 0.35, 0.0)
				particles.color = Color.WHITE
			parent.add_child(particles)
			slots.append(particles)
		pools[pool_kind] = {"slots": slots, "cursor": 0}
		parent.set_meta(MUZZLE_POOL_META, pools)
	return pools[pool_kind]



static func _ensure_heavy_aa_flash_assets() -> void:
	if _heavy_aa_plume_mesh == null:
		_heavy_aa_plume_mesh = QuadMesh.new()
		_heavy_aa_plume_mesh.size = Vector2(0.34, 0.92)
	if _heavy_aa_core_mesh == null:
		_heavy_aa_core_mesh = QuadMesh.new()
		_heavy_aa_core_mesh.size = Vector2(0.19, 0.38)
	if _heavy_aa_star_mesh == null:
		_heavy_aa_star_mesh = QuadMesh.new()
		_heavy_aa_star_mesh.size = Vector2(0.78, 0.78)
	if _heavy_aa_ring_mesh == null:
		_heavy_aa_ring_mesh = TorusMesh.new()
		_heavy_aa_ring_mesh.inner_radius = 0.12
		_heavy_aa_ring_mesh.outer_radius = 0.24
		_heavy_aa_ring_mesh.rings = 4
		_heavy_aa_ring_mesh.ring_segments = 16
	if _heavy_aa_plume_material == null:
		_heavy_aa_plume_material = _make_additive_flash_mat(get_muzzle_plume_texture(), Color(1.0, 0.82, 0.48, 0.96), false)
	if _heavy_aa_core_material == null:
		_heavy_aa_core_material = _make_additive_flash_mat(get_muzzle_plume_texture(), Color(1.0, 0.98, 0.76, 1.0), false)
	if _heavy_aa_star_material == null:
		_heavy_aa_star_material = _make_additive_flash_mat(get_muzzle_star_texture(), Color(1.0, 0.91, 0.68, 0.92), false)
	if _heavy_aa_ring_material == null:
		_heavy_aa_ring_material = _make_additive_flash_mat(get_soft_glow_texture(), Color(1.0, 0.62, 0.25, 0.72), false)

static func build_heavy_aa_muzzle_flash(parent: Node3D) -> Node3D:
	_ensure_heavy_aa_flash_assets()
	var rig := Node3D.new()
	rig.name = "Flak38ConicalMuzzleFlash"
	rig.visible = false
	parent.add_child(rig)
	var star := MeshInstance3D.new()
	star.mesh = _heavy_aa_star_mesh
	star.material_override = _heavy_aa_star_material
	star.position.z = -0.025
	star.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rig.add_child(star)
	# Four crossed tapered planes create a directional 0.9 m flame cone along -Z.
	for i in range(4):
		var plume := MeshInstance3D.new()
		plume.mesh = _heavy_aa_plume_mesh
		plume.material_override = _heavy_aa_plume_material
		plume.position.z = -0.43
		plume.basis = Basis(Vector3.FORWARD, float(i) * (PI / 4.0)) * Basis(Vector3.RIGHT, -PI * 0.5)
		plume.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		rig.add_child(plume)
	var core := MeshInstance3D.new()
	core.mesh = _heavy_aa_core_mesh
	core.material_override = _heavy_aa_core_material
	core.position.z = -0.18
	core.basis = Basis(Vector3.RIGHT, -PI * 0.5)
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rig.add_child(core)
	# Short lateral gas-port tongues, kept inside the muzzle flash envelope.
	for side_index in range(2):
		var side: float = -1.0 if side_index == 0 else 1.0
		var flare := MeshInstance3D.new()
		flare.mesh = _heavy_aa_plume_mesh
		flare.material_override = _heavy_aa_plume_material
		flare.position = Vector3(side * 0.12, 0.0, -0.12)
		flare.scale = Vector3(0.34, 0.42, 0.34)
		flare.basis = Basis(Vector3.FORWARD, side * 0.62) * Basis(Vector3.RIGHT, -PI * 0.5)
		flare.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		rig.add_child(flare)
	var blast_ring := MeshInstance3D.new()
	blast_ring.mesh = _heavy_aa_ring_mesh
	blast_ring.material_override = _heavy_aa_ring_material
	blast_ring.rotation.x = PI * 0.5
	blast_ring.position.z = -0.015
	blast_ring.scale = Vector3.ONE * 1.15
	blast_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rig.add_child(blast_ring)
	return rig

static func spawn_kinetic_impact(parent: Node, pos: Vector3, normal: Vector3, armored: bool = false, water: bool = false) -> void:
	if not is_instance_valid(parent) or not (parent is Node3D):
		return
	if water:
		var splash_root := Node3D.new()
		splash_root.name = "Heavy20mmWaterImpact"
		parent.add_child(splash_root)
		splash_root.add_to_group("transient_vfx")
		splash_root.global_position = pos
		var droplets := CPUParticles3D.new()
		droplets.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		droplets.amount = GraphicsSettings.scale_particle_count(9)
		droplets.lifetime = 0.42
		droplets.one_shot = true
		droplets.explosiveness = 0.95
		droplets.direction = Vector3.UP
		droplets.spread = 32.0
		droplets.initial_velocity_min = 2.2
		droplets.initial_velocity_max = 5.2
		droplets.gravity = Vector3(0.0, -9.8, 0.0)
		droplets.scale_amount_min = 0.045
		droplets.scale_amount_max = 0.12
		droplets.color = Color(0.82, 0.93, 1.0, 0.78)
		var droplet_mesh := SphereMesh.new()
		droplet_mesh.radius = 0.045
		droplet_mesh.height = 0.09
		droplets.mesh = droplet_mesh
		splash_root.add_child(droplets)
		droplets.emitting = true
		_free_after(splash_root, 0.55)
		return
	var root := Node3D.new()
	root.name = "Heavy20mmKineticImpact"
	parent.add_child(root)
	root.add_to_group("transient_vfx")
	root.global_position = pos
	var tint := Color(1.0, 0.78, 0.36, 1.0) if armored else Color(0.72, 0.62, 0.46, 0.82)
	_add_particle_layer(root, 10 if armored else 7, 0.34, tint, 2.8, 8.5, 0.025, 0.065, 0.045, 38.0)
	_free_after(root, 0.48)

static func spawn_muzzle_sparks(parent: Node, pos: Vector3, forward_dir: Vector3, weapon_id: String = "lmg") -> void:
	if parent == null or not (parent is Node3D):
		return
	var spark_count := 8
	var speed_max := 9.0
	var spread_deg := 26.0
	match weapon_id:
		"minigun":
			spark_count = 6
			speed_max = 10.5
			spread_deg = 22.0
		"shotgun":
			spark_count = 14
			speed_max = 11.5
			spread_deg = 42.0
		"cannon":
			spark_count = 18
			speed_max = 15.0
			spread_deg = 48.0
		"mortar":
			spark_count = 16
			speed_max = 12.0
			spread_deg = 52.0
		"missile":
			spark_count = 14
			speed_max = 8.5
			spread_deg = 36.0
		"flakvierling_38":
			spark_count = 11
			speed_max = 13.5
			spread_deg = 32.0
	var pool := _get_muzzle_particle_pool(parent as Node3D, "sparks")
	var slots: Array = pool["slots"]
	var cursor := int(pool["cursor"]) % slots.size()
	var particles := slots[cursor] as CPUParticles3D
	pool["cursor"] = (cursor + 1) % slots.size()
	var pools: Dictionary = parent.get_meta(MUZZLE_POOL_META, {})
	pools["sparks"] = pool
	parent.set_meta(MUZZLE_POOL_META, pools)
	particles.global_position = pos
	particles.direction = forward_dir.normalized() if forward_dir.length_squared() > 0.001 else Vector3.FORWARD
	particles.spread = spread_deg
	particles.initial_velocity_min = speed_max * 0.42
	particles.initial_velocity_max = speed_max
	particles.amount = GraphicsSettings.scale_particle_count(spark_count)
	particles.restart()
	particles.emitting = true


static func spawn_muzzle_smoke(parent: Node, pos: Vector3) -> void:
	if parent == null or not (parent is Node3D):
		return
	var pool := _get_muzzle_particle_pool(parent as Node3D, "smoke")
	var slots: Array = pool["slots"]
	var cursor := int(pool["cursor"]) % slots.size()
	var particles := slots[cursor] as CPUParticles3D
	pool["cursor"] = (cursor + 1) % slots.size()
	var pools: Dictionary = parent.get_meta(MUZZLE_POOL_META, {})
	pools["smoke"] = pool
	parent.set_meta(MUZZLE_POOL_META, pools)
	particles.global_position = pos
	particles.direction = Vector3.UP
	particles.spread = 12.0
	particles.initial_velocity_min = 0.25
	particles.initial_velocity_max = 1.2
	particles.amount = GraphicsSettings.scale_particle_count(5)
	particles.restart()
	particles.emitting = true


static func spawn_enemy_muzzle(parent: Node, pos: Vector3, tint: Color) -> void:
	var flash := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(0.85, 0.85)
	flash.mesh = q
	var material := _make_additive_flash_mat(get_muzzle_star_texture(), Color(tint.r, tint.g, tint.b, 0.95), true)
	flash.material_override = material
	parent.add_child(flash)
	flash.add_to_group("transient_vfx")
	flash.global_position = pos
	var tw := flash.create_tween()
	tw.set_parallel(true)
	tw.tween_property(flash, "scale", Vector3.ONE * 1.45, 0.08)
	tw.tween_property(material, "albedo_color:a", 0.0, 0.085)
	_free_after(flash, 0.11)

static func spawn_burning_wreck(parent: Node, pos: Vector3) -> void:
	var root := Node3D.new()
	parent.add_child(root)
	root.add_to_group("transient_vfx")
	root.global_position = pos
	var smoke := GPUParticles3D.new()
	smoke.amount = GraphicsSettings.scale_particle_count(22)
	smoke.set_meta("base_amount", 22)
	smoke.add_to_group("performance_particles")
	smoke.lifetime = 2.8
	smoke.emitting = true
	var smoke_process := ParticleProcessMaterial.new()
	smoke_process.direction = Vector3.UP
	smoke_process.spread = 24.0
	smoke_process.initial_velocity_min = 0.8
	smoke_process.initial_velocity_max = 2.8
	smoke_process.gravity = Vector3(0.0, -0.6, 0.0)
	smoke_process.scale_min = 0.22
	smoke_process.scale_max = 0.52
	smoke_process.color = Color(0.12, 0.11, 0.10, 0.66)
	smoke.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	smoke.process_material = smoke_process
	var smoke_mesh := SphereMesh.new()
	smoke_mesh.radius = 0.22
	smoke_mesh.height = 0.44
	var smoke_material := StandardMaterial3D.new()
	smoke_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	smoke_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smoke_material.albedo_color = Color(0.18, 0.17, 0.16, 0.68)
	smoke_mesh.material = smoke_material
	smoke.draw_pass_1 = smoke_mesh
	root.add_child(smoke)
	var fire := GPUParticles3D.new()
	fire.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fire.amount = GraphicsSettings.scale_particle_count(14)
	fire.set_meta("base_amount", 14)
	fire.add_to_group("performance_particles")
	fire.lifetime = 0.8
	fire.emitting = true
	var fire_process := ParticleProcessMaterial.new()
	fire_process.direction = Vector3.UP
	fire_process.spread = 42.0
	fire_process.initial_velocity_min = 0.4
	fire_process.initial_velocity_max = 2.0
	fire_process.scale_min = 0.10
	fire_process.scale_max = 0.25
	fire_process.color = Color(1.0, 0.28, 0.035, 0.9)
	fire.process_material = fire_process
	var fire_mesh := SphereMesh.new()
	fire_mesh.radius = 0.13
	fire_mesh.height = 0.26
	var fire_material := StandardMaterial3D.new()
	fire_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fire_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fire_material.emission_enabled = true
	fire_material.emission = Color(1.0, 0.22, 0.025)
	fire_material.emission_energy_multiplier = 2.8
	fire_mesh.material = fire_material
	fire.draw_pass_1 = fire_mesh
	fire.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(fire)
	_free_after(root, 4.6)

static func spawn_smoke_puff(parent: Node, pos: Vector3) -> void:
	var root := Node3D.new()
	root.position = pos
	parent.add_child(root)
	root.add_to_group("transient_vfx")
	_add_particle_layer(root, 8, 0.8, Color(0.68, 0.69, 0.66, 0.42), 0.5, 2.4, 0.12, 0.26, 0.08, 8.0)
	_free_after(root, 1.1)

static func _add_particle_layer(parent: Node3D, count: int, life: float, tint: Color, velocity_min: float, velocity_max: float, scale_min: float, scale_max: float, sphere_radius: float, spread_degrees: float) -> void:
	var particles := GPUParticles3D.new()
	particles.amount = GraphicsSettings.scale_particle_count(count)
	particles.set_meta("base_amount", count)
	particles.add_to_group("performance_particles")
	particles.lifetime = life
	particles.one_shot = true
	particles.explosiveness = 0.92
	particles.emitting = true
	particles.draw_order = GPUParticles3D.DRAW_ORDER_LIFETIME
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var process := ParticleProcessMaterial.new()
	process.direction = Vector3.UP
	process.spread = spread_degrees
	process.initial_velocity_min = velocity_min
	process.initial_velocity_max = velocity_max
	process.gravity = Vector3(0.0, -9.8, 0.0)
	process.scale_min = scale_min
	process.scale_max = scale_max
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	process.emission_sphere_radius = sphere_radius
	process.color = tint
	var fade_gradient := Gradient.new()
	fade_gradient.set_color(0, Color(1.0, 1.0, 1.0, tint.a))
	fade_gradient.set_color(1, Color(1.0, 1.0, 1.0, 0.0))
	var fade_texture := GradientTexture1D.new()
	fade_texture.gradient = fade_gradient
	process.color_ramp = fade_texture
	particles.process_material = process
	var particle_mesh := SphereMesh.new()
	particle_mesh.radius = 0.13
	particle_mesh.height = 0.26
	particle_mesh.radial_segments = 6
	particle_mesh.rings = 3
	var particle_material := StandardMaterial3D.new()
	particle_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	particle_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	particle_material.albedo_color = Color.WHITE
	particle_mesh.material = particle_material
	particles.draw_pass_1 = particle_mesh
	parent.add_child(particles)

static func _is_valid_scorch_impact(parent: Node, impact_pos: Vector3) -> bool:
	if not is_instance_valid(parent):
		return false
	var terrain_node := parent.find_child("TerrainSystem", true, false)
	if not is_instance_valid(terrain_node) or not terrain_node.has_method("get_terrain_height"):
		return false
	var ground_y := float(terrain_node.call("get_terrain_height", impact_pos.x, impact_pos.z))
	var has_ocean := bool(terrain_node.get("_has_ocean"))
	var water_y := float(terrain_node.get("_water_level")) if has_ocean else -INF
	if has_ocean and impact_pos.z > 44.0 and impact_pos.y <= water_y + 1.5:
		return false
	return impact_pos.y > water_y and absf(impact_pos.y - ground_y) < 1.5

static func _add_scorch_decal(parent: Node, pos: Vector3, radius: float) -> void:
	if not is_instance_valid(parent) or not parent is Node3D:
		return
	if _scorch_texture == null:
		var gradient := Gradient.new()
		gradient.set_color(0, Color(0.035, 0.03, 0.025, 0.82))
		gradient.set_color(1, Color(0.035, 0.03, 0.025, 0.0))
		var texture := GradientTexture2D.new()
		texture.width = 128
		texture.height = 128
		texture.fill = GradientTexture2D.FILL_RADIAL
		texture.fill_from = Vector2(0.5, 0.5)
		texture.fill_to = Vector2(0.5, 0.0)
		texture.gradient = gradient
		_scorch_texture = texture
	var scorch_node: Node3D
	if GraphicsSettings.use_scorch_quad():
		var quad := MeshInstance3D.new()
		var plane := PlaneMesh.new()
		plane.size = Vector2(radius * 2.0, radius * 2.0)
		quad.mesh = plane
		quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
		material.albedo_texture = _scorch_texture
		material.albedo_color = Color(0.58, 0.55, 0.50, 0.86)
		quad.material_override = material
		parent.add_child(quad)
		quad.global_position = pos + Vector3(0.0, 0.04, 0.0)
		scorch_node = quad
	else:
		var decal := Decal.new()
		decal.size = Vector3(radius * 2.0, 3.0, radius * 2.0)
		decal.texture_albedo = _scorch_texture
		decal.modulate = Color(0.6, 0.58, 0.54, 0.82)
		parent.add_child(decal)
		decal.global_position = pos + Vector3(0.0, 1.2, 0.0)
		scorch_node = decal

	scorch_node.add_to_group("transient_vfx")
	# Remove expired weak references before enforcing the strict world-wide cap.
	for i in range(_scorch_nodes.size() - 1, -1, -1):
		var scorch_ref: WeakRef = _scorch_nodes[i]
		if scorch_ref.get_ref() == null:
			_scorch_nodes.remove_at(i)
	while _scorch_nodes.size() >= 12:
		var old_ref: WeakRef = _scorch_nodes.pop_front()
		var old_node: Object = old_ref.get_ref()
		if is_instance_valid(old_node) and old_node is Node:
			(old_node as Node).queue_free()
	_scorch_nodes.append(weakref(scorch_node))

	# Keep the mark readable for 3.0 seconds, then fade only this instance.
	var fade_tween := scorch_node.create_tween()
	fade_tween.tween_interval(3.0)
	if scorch_node is MeshInstance3D:
		fade_tween.tween_property(scorch_node, "transparency", 1.0, 1.2)
		fade_tween.parallel().tween_property(scorch_node, "scale", Vector3.ONE * 0.92, 1.2)
	elif scorch_node is Decal:
		fade_tween.tween_property(scorch_node, "modulate:a", 0.0, 1.2)
	fade_tween.tween_callback(scorch_node.queue_free)


static func clear_transient_effects(parent: Node) -> void:
	if not is_instance_valid(parent):
		return
	_scorch_nodes.clear()
	_impact_nodes.clear()
	_impact_particle_pool.clear()
	_impact_particle_cursor = 0
	_impact_pool_parent_id = -1
	_large_burst_nodes.clear()
	_heli_smoke_nodes.clear()
	_heli_fire_nodes.clear()
	_heli_debris_nodes.clear()
	_heli_smoke_cursor = 0
	_heli_debris_cursor = 0
	_heli_fire_cursor = 0
	if parent.has_meta(MUZZLE_POOL_META):
		parent.remove_meta(MUZZLE_POOL_META)
	var tree := parent.get_tree()
	if tree == null:
		return
	for effect_node in tree.get_nodes_in_group("transient_vfx"):
		if is_instance_valid(effect_node):
			effect_node.queue_free()


static func clear_scorch_decals() -> void:
	for scorch_ref in _scorch_nodes:
		var scorch_obj: Object = scorch_ref.get_ref()
		if is_instance_valid(scorch_obj) and scorch_obj is Node:
			(scorch_obj as Node).queue_free()
	_scorch_nodes.clear()

static func _free_after(node: Node, seconds: float) -> void:
	if not is_instance_valid(node) or not node.is_inside_tree():
		return
	# A node-owned tween is cancelled automatically if the effect is cleared early.
	var lifetime_tween := node.create_tween()
	lifetime_tween.tween_interval(maxf(0.01, seconds))
	lifetime_tween.tween_callback(node.queue_free)
