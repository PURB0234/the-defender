@tool
extends Node3D
class_name TerrainSystem

# Lightweight Classic 3D Terrain dengan dukungan Multi-Map Preset:
# - Lapangan tempur terbuka rata-landai (radius 0..96m) dengan garis pandang bersih
# - Kaki bukit & cincin pegunungan 360 derajat berlekuk tajam (radius 96..235m) ala The Last Defender
# - Winding segitiga Godot CW (+Y up) terverifikasi

const MapPresets = preload("res://scripts/world/map_presets.gd")

const TERRAIN_SIZE := 470.0
const GRID_SEGMENTS := 148
const COLLISION_SEGMENTS := 56
const HALF_SIZE := TERRAIN_SIZE * 0.5

var _field_noise := FastNoiseLite.new()
var _mountain_noise := FastNoiseLite.new()
var _ridge_noise := FastNoiseLite.new()
var _erosion_noise := FastNoiseLite.new()
var _crater_noise := FastNoiseLite.new()
var _has_ocean: bool = false
var _water_level: float = 0.0
var _terrain_material: ShaderMaterial
var _preset: Dictionary = {}
var _mountain_height_mult: float = 1.08
var _mountain_ridge_sharpness: float = 1.25
var bunker_origin_xz: Vector2 = Vector2.ZERO
var extra_bunker_pads: Array[Vector2] = []

const BEACHHEAD_GLB_PATH: String = "res://assets/models/maps/beachhead_terrain.glb"
const BEACHHEAD_GRID_RESOLUTION_X: int = 512
const BEACHHEAD_GRID_RESOLUTION_Z: int = 256

var _uses_glb_beachhead: bool = false
var _warned_legacy_beachhead_shoreline: bool = false
var _height_grid: PackedFloat32Array = PackedFloat32Array()
var _shoreline_grid: PackedFloat32Array = PackedFloat32Array()
var _glb_min_x: float = 0.0
var _glb_max_x: float = 0.0
var _glb_min_z: float = 0.0
var _glb_max_z: float = 0.0
var _grid_step_x: float = 0.0
var _grid_step_z: float = 0.0
var _grid_step: float = 1.0

func _init() -> void:
	_setup_noises(4217)

func _setup_noises(base_seed: int) -> void:
	_field_noise.seed = base_seed
	_field_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_field_noise.frequency = 0.015
	_field_noise.fractal_octaves = 2

	_mountain_noise.seed = base_seed + 4614
	_mountain_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_mountain_noise.frequency = 0.0095
	_mountain_noise.fractal_octaves = 3
	_mountain_noise.fractal_lacunarity = 2.05
	_mountain_noise.fractal_gain = 0.48

	_ridge_noise.seed = base_seed + 4920
	_ridge_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_ridge_noise.frequency = 0.0125
	_ridge_noise.fractal_octaves = 3
	_ridge_noise.fractal_lacunarity = 2.15
	_ridge_noise.fractal_gain = 0.52

	_erosion_noise.seed = base_seed + 7731
	_erosion_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_erosion_noise.frequency = 0.028
	_erosion_noise.fractal_octaves = 3

	_crater_noise.seed = base_seed + 9187
	_crater_noise.noise_type = FastNoiseLite.TYPE_PERLIN
	_crater_noise.frequency = 0.045
	_crater_noise.fractal_octaves = 2

func build(map_preset: Dictionary = {}, bunker_origin: Vector2 = Vector2.ZERO, extra_pads: Array[Vector2] = [], terrain_instance: Node3D = null) -> void:
	bunker_origin_xz = bunker_origin
	extra_bunker_pads = extra_pads.duplicate()
	for child in get_children():
		remove_child(child)
		child.queue_free()

	_height_grid = PackedFloat32Array()
	_shoreline_grid = PackedFloat32Array()
	_uses_glb_beachhead = false
	_preset = map_preset if not map_preset.is_empty() else MapPresets.get_preset("AIRFIELD")
	_mountain_height_mult = float(_preset.get("mountain_height_mult", 1.08))
	_mountain_ridge_sharpness = float(_preset.get("mountain_ridge_sharpness", 1.25))
	_has_ocean = _preset.get("has_ocean", false) == true
	_water_level = float(_preset.get("water_height", 0.0))
	_setup_noises(int(_preset.get("noise_seed", 4217)))

	if str(_preset.get("id", "")).to_upper() == "BEACHHEAD" and ResourceLoader.exists(BEACHHEAD_GLB_PATH):
		if _build_glb_beachhead(terrain_instance):
			return
		push_error("[TerrainSystem] Beachhead GLB exists but could not be initialized. Procedural terrain is suppressed to avoid a duplicate surface.")
		return

	_build_procedural_terrain()

func _build_procedural_terrain() -> void:
	_terrain_material = ShaderMaterial.new()
	_terrain_material.shader = load("res://shaders/terrain.gdshader") as Shader
	_terrain_material.set_shader_parameter("tex_primary", _load_tex(str(_preset.get("tex_primary", ""))))
	_terrain_material.set_shader_parameter("tex_secondary", _load_tex(str(_preset.get("tex_secondary", ""))))
	_terrain_material.set_shader_parameter("tex_dark", _load_tex(str(_preset.get("tex_dark", ""))))
	_terrain_material.set_shader_parameter("tex_mountain", _load_tex(str(_preset.get("tex_mountain", ""))))
	_terrain_material.set_shader_parameter("tex_asphalt", _load_tex(str(_preset.get("tex_asphalt", ""))))
	_terrain_material.set_shader_parameter("tex_splat", _load_tex("res://assets/textures/terrain/ground_splat_macro.png"))
	_terrain_material.set_shader_parameter("tex_normal", _load_tex("res://assets/textures/terrain/ground_normal.png"))
	_terrain_material.set_shader_parameter("tex_beach_normal", _load_tex(str(_preset.get("wet_sand_normal", ""))))
	_terrain_material.set_shader_parameter("tex_cliff_normal", _load_tex("res://assets/textures/terrain/cliff_rock_normal.png", Color(0.5, 0.5, 1.0)))
	_terrain_material.set_shader_parameter("tex_detail_normal", _load_tex("res://assets/textures/terrain/terrain_detail_normal.png", Color(0.5, 0.5, 1.0)))
	_terrain_material.set_shader_parameter("tex_macro_ao", _load_tex("res://assets/textures/terrain/terrain_macro_ao.png", Color(0.72, 0.78, 0.72)))
	_terrain_material.set_shader_parameter("has_ocean", 1.0 if _has_ocean else 0.0)
	_terrain_material.set_shader_parameter("water_level", _water_level)
	_terrain_material.set_shader_parameter("field_tile", float(_preset.get("field_tile", 0.10)))
	_terrain_material.set_shader_parameter("rock_tile", float(_preset.get("rock_tile", 0.028)))
	_terrain_material.set_shader_parameter("road_enabled", float(_preset.get("road_enabled", 1.0)))
	var rt: Color = _preset.get("road_tint", Color(0.92, 0.92, 0.90))
	var sh: Color = _preset.get("shoulder_color", Color(0.32, 0.29, 0.22))
	_terrain_material.set_shader_parameter("road_tint", Vector3(rt.r, rt.g, rt.b))
	_terrain_material.set_shader_parameter("shoulder_color", Vector3(sh.r, sh.g, sh.b))
	_terrain_material.set_shader_parameter("normal_strength", 0.55)

	var visual_mesh := _create_terrain_mesh(GRID_SEGMENTS, true)
	var visual := MeshInstance3D.new()
	visual.name = "ClassicTerrainMesh"
	visual.mesh = visual_mesh
	visual.material_override = _terrain_material
	visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	add_child(visual)

	var collision_mesh := _create_terrain_mesh(COLLISION_SEGMENTS, false)
	var terrain_body := StaticBody3D.new()
	terrain_body.name = "TerrainCollision"
	terrain_body.collision_layer = 1
	terrain_body.collision_mask = 0
	var collision := CollisionShape3D.new()
	collision.shape = collision_mesh.create_trimesh_shape()
	terrain_body.add_child(collision)
	add_child(terrain_body)

func _build_glb_beachhead(existing_instance: Node3D) -> bool:
	var terrain_root: Node3D = existing_instance
	if not is_instance_valid(terrain_root):
		var packed: PackedScene = load(BEACHHEAD_GLB_PATH) as PackedScene
		if packed == null:
			return false
		terrain_root = packed.instantiate() as Node3D
		if not is_instance_valid(terrain_root):
			return false
		terrain_root.name = "BeachheadTerrain"
		add_child(terrain_root)

	var walkable_mesh: MeshInstance3D = _find_mesh_instance(terrain_root, "Beachhead_Terrain-col")
	var flank_mesh: MeshInstance3D = _find_mesh_instance(terrain_root, "Beachhead_Flank_Rocks-col")
	if not is_instance_valid(walkable_mesh) or walkable_mesh.mesh == null:
		push_warning("[TerrainSystem] GLB is missing MeshInstance3D 'Beachhead_Terrain-col'.")
		if terrain_root.get_parent() == self:
			terrain_root.queue_free()
		return false
	if not is_instance_valid(flank_mesh) or flank_mesh.mesh == null:
		push_warning("[TerrainSystem] GLB is missing MeshInstance3D 'Beachhead_Flank_Rocks-col'; flank collision cannot be prepared.")

	_ensure_mesh_collision(walkable_mesh)
	if is_instance_valid(flank_mesh) and flank_mesh.mesh != null:
		_ensure_mesh_collision(flank_mesh)
	for body_node in terrain_root.find_children("*", "StaticBody3D", true, false):
		var world_body: StaticBody3D = body_node as StaticBody3D
		world_body.collision_layer = 1
		world_body.collision_mask = 0

	_uses_glb_beachhead = _bake_beachhead_height_grid(walkable_mesh)
	if not _uses_glb_beachhead:
		return false
	_bake_beachhead_shoreline()
	print("[Beachhead GLB] Bake OK bounds=X[%.2f..%.2f] Z[%.2f..%.2f] shore_z(x=-49/0/+49)=%.2f/%.2f/%.2f" % [
		_glb_min_x, _glb_max_x, _glb_min_z, _glb_max_z,
		_sample_beachhead_shoreline(-49.0),
		_sample_beachhead_shoreline(0.0),
		_sample_beachhead_shoreline(49.0)
	])
	_print_beachhead_layout_samples(terrain_root)
	return true

func _print_beachhead_layout_samples(terrain_root: Node3D) -> void:
	var layout_node: Node = terrain_root.get_parent()
	if not is_instance_valid(layout_node):
		return
	for anchor_name in ["FlakBunkerAnchor", "DualAABunkerAnchor", "Flak88BunkerAnchor"]:
		var anchor: Marker3D = layout_node.get_node_or_null(anchor_name) as Marker3D
		if is_instance_valid(anchor):
			var anchor_world: Vector3 = anchor.global_position
			var sampled_height: float = get_terrain_height(anchor_world.x, anchor_world.z)
			print("[Beachhead GLB] %s pos=%s sampled_height=%.3f delta_y=%.3f" % [anchor_name, str(anchor_world), sampled_height, anchor_world.y - sampled_height])
	var lanes_node: Node = layout_node.get_node_or_null("LandingLanes")
	if is_instance_valid(lanes_node):
		for lane_child in lanes_node.get_children():
			if lane_child is Marker3D and lane_child.name.begins_with("LandingLane_"):
				var lane: Marker3D = lane_child as Marker3D
				var lane_world: Vector3 = lane.global_position
				var shoreline_z: float = get_beachhead_shoreline_z(lane_world.x)
				print("[Beachhead GLB] %s x=%.3f marker_z=%.3f shoreline_z=%.3f delta_z=%.3f" % [str(lane.name), lane_world.x, lane_world.z, shoreline_z, lane_world.z - shoreline_z])

func _find_mesh_instance(root: Node, target_name: String) -> MeshInstance3D:
	if root is MeshInstance3D and root.name == target_name:
		return root as MeshInstance3D
	for child in root.get_children():
		var found: MeshInstance3D = _find_mesh_instance(child, target_name)
		if is_instance_valid(found):
			return found
	return null

func _ensure_mesh_collision(mesh_instance: MeshInstance3D) -> void:
	var has_body: bool = false
	for body_node in mesh_instance.find_children("*", "StaticBody3D", true, false):
		has_body = true
		break
	if not has_body and is_instance_valid(mesh_instance.get_parent()):
		for sibling_body_node in mesh_instance.get_parent().find_children("*", "StaticBody3D", true, false):
			var sibling_body: StaticBody3D = sibling_body_node as StaticBody3D
			if sibling_body.name == mesh_instance.name or sibling_body.name == mesh_instance.name.trim_suffix("-col"):
				has_body = true
				break
	if not has_body:
		mesh_instance.create_trimesh_collision()
	for body_node in mesh_instance.find_children("*", "StaticBody3D", true, false):
		var body: StaticBody3D = body_node as StaticBody3D
		body.collision_layer = 1
		body.collision_mask = 0
	if is_instance_valid(mesh_instance.get_parent()):
		for sibling_body_node in mesh_instance.get_parent().find_children("*", "StaticBody3D", true, false):
			var sibling_body: StaticBody3D = sibling_body_node as StaticBody3D
			if sibling_body.name == mesh_instance.name or sibling_body.name == mesh_instance.name.trim_suffix("-col"):
				sibling_body.collision_layer = 1
				sibling_body.collision_mask = 0

func _bake_beachhead_height_grid(walkable_mesh: MeshInstance3D) -> bool:
	var resolution_x: int = BEACHHEAD_GRID_RESOLUTION_X
	var resolution_z: int = BEACHHEAD_GRID_RESOLUTION_Z
	var total_samples: int = resolution_x * resolution_z
	var triangle_count: int = 0
	var local_bounds: AABB = walkable_mesh.get_aabb()
	var local_min: Vector3 = local_bounds.position
	var local_max: Vector3 = local_bounds.position + local_bounds.size
	var mesh_transform: Transform3D = walkable_mesh.global_transform
	_glb_min_x = INF
	_glb_max_x = -INF
	_glb_min_z = INF
	_glb_max_z = -INF
	for corner_x in range(2):
		for corner_y in range(2):
			for corner_z in range(2):
				var local_corner := Vector3(local_min.x if corner_x == 0 else local_max.x, local_min.y if corner_y == 0 else local_max.y, local_min.z if corner_z == 0 else local_max.z)
				var world_corner: Vector3 = mesh_transform * local_corner
				_glb_min_x = minf(_glb_min_x, world_corner.x)
				_glb_max_x = maxf(_glb_max_x, world_corner.x)
				_glb_min_z = minf(_glb_min_z, world_corner.z)
				_glb_max_z = maxf(_glb_max_z, world_corner.z)
	if not is_finite(_glb_min_x) or not is_finite(_glb_max_x) or not is_finite(_glb_min_z) or not is_finite(_glb_max_z):
		_push_beachhead_bake_error(triangle_count, 0, total_samples)
		return false
	if _glb_max_x - _glb_min_x < 0.01 or _glb_max_z - _glb_min_z < 0.01:
		_push_beachhead_bake_error(triangle_count, 0, total_samples)
		return false
	_grid_step_x = (_glb_max_x - _glb_min_x) / float(resolution_x - 1)
	_grid_step_z = (_glb_max_z - _glb_min_z) / float(resolution_z - 1)
	_grid_step = minf(_grid_step_x, _grid_step_z)
	_height_grid.resize(resolution_x * resolution_z)
	_height_grid.fill(INF)
	var source_mesh: Mesh = walkable_mesh.mesh
	for surface_index in range(source_mesh.get_surface_count()):
		var arrays: Array = source_mesh.surface_get_arrays(surface_index)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		if indices.is_empty():
			for vertex_index in range(0, vertices.size() - 2, 3):
				var a: Vector3 = mesh_transform * vertices[vertex_index]
				var b: Vector3 = mesh_transform * vertices[vertex_index + 1]
				var c: Vector3 = mesh_transform * vertices[vertex_index + 2]
				_rasterize_height_triangle(a, b, c)
				triangle_count += 1
		else:
			for index in range(0, indices.size() - 2, 3):
				var a: Vector3 = mesh_transform * vertices[indices[index]]
				var b: Vector3 = mesh_transform * vertices[indices[index + 1]]
				var c: Vector3 = mesh_transform * vertices[indices[index + 2]]
				_rasterize_height_triangle(a, b, c)
				triangle_count += 1
	var valid_samples: int = 0
	for sample_height in _height_grid:
		if not is_inf(sample_height):
			valid_samples += 1
	var bake_success: bool = triangle_count > 0 and valid_samples > total_samples / 3
	if not bake_success:
		_push_beachhead_bake_error(triangle_count, valid_samples, total_samples)
		return false
	print("[TerrainSystem] Beachhead GLB sampler bounds X[%.2f..%.2f] Z[%.2f..%.2f], grid=%dx%d, step=%.2f/%.2f" % [_glb_min_x, _glb_max_x, _glb_min_z, _glb_max_z, resolution_x, resolution_z, _grid_step_x, _grid_step_z])
	return true


func _rasterize_height_triangle(a: Vector3, b: Vector3, c: Vector3) -> void:
	var min_x: float = minf(a.x, minf(b.x, c.x))
	var max_x: float = maxf(a.x, maxf(b.x, c.x))
	var min_z: float = minf(a.z, minf(b.z, c.z))
	var max_z: float = maxf(a.z, maxf(b.z, c.z))
	if max_x < _glb_min_x or min_x > _glb_max_x or max_z < _glb_min_z or min_z > _glb_max_z:
		return
	var min_ix: int = clampi(int(floor((min_x - _glb_min_x) / _grid_step_x)), 0, BEACHHEAD_GRID_RESOLUTION_X - 1)
	var max_ix: int = clampi(int(ceil((max_x - _glb_min_x) / _grid_step_x)), 0, BEACHHEAD_GRID_RESOLUTION_X - 1)
	var min_iz: int = clampi(int(floor((min_z - _glb_min_z) / _grid_step_z)), 0, BEACHHEAD_GRID_RESOLUTION_Z - 1)
	var max_iz: int = clampi(int(ceil((max_z - _glb_min_z) / _grid_step_z)), 0, BEACHHEAD_GRID_RESOLUTION_Z - 1)
	var denominator: float = (b.z - c.z) * (a.x - c.x) + (c.x - b.x) * (a.z - c.z)
	if absf(denominator) < 0.000001:
		return
	for iz in range(min_iz, max_iz + 1):
		var sample_z: float = _glb_min_z + float(iz) * _grid_step_z
		for ix in range(min_ix, max_ix + 1):
			var sample_x: float = _glb_min_x + float(ix) * _grid_step_x
			var wa: float = ((b.z - c.z) * (sample_x - c.x) + (c.x - b.x) * (sample_z - c.z)) / denominator
			var wb: float = ((c.z - a.z) * (sample_x - c.x) + (a.x - c.x) * (sample_z - c.z)) / denominator
			var wc: float = 1.0 - wa - wb
			if wa < -0.0001 or wb < -0.0001 or wc < -0.0001:
				continue
			var sample_y: float = wa * a.y + wb * b.y + wc * c.y
			var grid_index: int = iz * BEACHHEAD_GRID_RESOLUTION_X + ix
			if is_inf(_height_grid[grid_index]) or sample_y > _height_grid[grid_index]:
				_height_grid[grid_index] = sample_y


func _push_beachhead_bake_error(triangle_count: int, valid_samples: int, total_samples: int) -> void:
	push_error("[TerrainSystem] Beachhead GLB height-grid bake FAILED: triangle_count=%d valid_samples=%d total_samples=%d bounds=X[%.3f..%.3f] Z[%.3f..%.3f]" % [
		triangle_count, valid_samples, total_samples, _glb_min_x, _glb_max_x, _glb_min_z, _glb_max_z
	])

func _bake_beachhead_shoreline() -> void:
	_shoreline_grid.resize(BEACHHEAD_GRID_RESOLUTION_X)
	_shoreline_grid.fill(_glb_max_z)
	for ix in range(BEACHHEAD_GRID_RESOLUTION_X):
		var previous_height: float = 0.0
		var previous_z: float = _glb_min_z
		var has_previous: bool = false
		for iz in range(BEACHHEAD_GRID_RESOLUTION_Z):
			var sample_height: float = _height_grid[iz * BEACHHEAD_GRID_RESOLUTION_X + ix]
			if is_inf(sample_height):
				has_previous = false
				continue
			var sample_z: float = _glb_min_z + float(iz) * _grid_step_z
			if has_previous and previous_height > _water_level and sample_height <= _water_level:
				var denominator: float = previous_height - sample_height
				var blend: float = 0.0 if absf(denominator) < 0.00001 else (previous_height - _water_level) / denominator
				_shoreline_grid[ix] = lerpf(previous_z, sample_z, clampf(blend, 0.0, 1.0))
			previous_height = sample_height
			previous_z = sample_z
			has_previous = true


func _sample_beachhead_grid(x: float, z: float) -> float:
	if _height_grid.is_empty():
		return 0.0
	var clamped_x: float = clampf(x, _glb_min_x, _glb_max_x)
	var clamped_z: float = clampf(z, _glb_min_z, _glb_max_z)
	var gx: float = (clamped_x - _glb_min_x) / _grid_step_x
	var gz: float = (clamped_z - _glb_min_z) / _grid_step_z
	var x0: int = clampi(int(floor(gx)), 0, BEACHHEAD_GRID_RESOLUTION_X - 1)
	var z0: int = clampi(int(floor(gz)), 0, BEACHHEAD_GRID_RESOLUTION_Z - 1)
	var x1: int = mini(x0 + 1, BEACHHEAD_GRID_RESOLUTION_X - 1)
	var z1: int = mini(z0 + 1, BEACHHEAD_GRID_RESOLUTION_Z - 1)
	var tx: float = gx - float(x0)
	var tz: float = gz - float(z0)
	var indices: Array[int] = [z0 * BEACHHEAD_GRID_RESOLUTION_X + x0, z0 * BEACHHEAD_GRID_RESOLUTION_X + x1, z1 * BEACHHEAD_GRID_RESOLUTION_X + x0, z1 * BEACHHEAD_GRID_RESOLUTION_X + x1]
	var weights: Array[float] = [(1.0 - tx) * (1.0 - tz), tx * (1.0 - tz), (1.0 - tx) * tz, tx * tz]
	var weighted_height: float = 0.0
	var total_weight: float = 0.0
	for i in range(4):
		var value: float = _height_grid[indices[i]]
		if is_inf(value):
			continue
		weighted_height += value * weights[i]
		total_weight += weights[i]
	if total_weight > 0.0001:
		return weighted_height / total_weight
	for radius in range(1, 9):
		for iz in range(maxi(0, z0 - radius), mini(BEACHHEAD_GRID_RESOLUTION_Z - 1, z0 + radius) + 1):
			for ix in range(maxi(0, x0 - radius), mini(BEACHHEAD_GRID_RESOLUTION_X - 1, x0 + radius) + 1):
				var candidate: float = _height_grid[iz * BEACHHEAD_GRID_RESOLUTION_X + ix]
				if not is_inf(candidate):
					return candidate
	return 0.0


func _sample_beachhead_shoreline(x: float) -> float:
	if _shoreline_grid.is_empty():
		return _glb_max_z
	var clamped_x: float = clampf(x, _glb_min_x, _glb_max_x)
	var gx: float = clampf((clamped_x - _glb_min_x) / _grid_step_x, 0.0, float(BEACHHEAD_GRID_RESOLUTION_X - 1))
	var x0: int = clampi(int(floor(gx)), 0, BEACHHEAD_GRID_RESOLUTION_X - 1)
	var x1: int = mini(x0 + 1, BEACHHEAD_GRID_RESOLUTION_X - 1)
	return lerpf(_shoreline_grid[x0], _shoreline_grid[x1], gx - float(x0))

func _load_tex(path: String, fallback_color: Color = Color(0.30, 0.31, 0.22)) -> Texture2D:
	if path != "" and ResourceLoader.exists(path):
		return load(path) as Texture2D
	var fallback_img := Image.create(2, 2, false, Image.FORMAT_RGB8)
	fallback_img.fill(fallback_color)
	return ImageTexture.create_from_image(fallback_img)

func _create_terrain_mesh(segments: int, with_tangents: bool) -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for z_index in range(segments + 1):
		for x_index in range(segments + 1):
			var x := -HALF_SIZE + TERRAIN_SIZE * float(x_index) / float(segments)
			var z := -HALF_SIZE + TERRAIN_SIZE * float(z_index) / float(segments)
			surface.set_uv(Vector2(float(x_index), float(z_index)) / float(segments))
			surface.add_vertex(Vector3(x, get_terrain_height(x, z), z))
	for z_index in range(segments):
		for x_index in range(segments):
			var a := z_index * (segments + 1) + x_index
			var b := a + 1
			var c := a + segments + 1
			var d := c + 1
			# CW winding (+Y normal)
			surface.add_index(a)
			surface.add_index(b)
			surface.add_index(c)
			surface.add_index(b)
			surface.add_index(d)
			surface.add_index(c)
	surface.generate_normals()
	if with_tangents:
		surface.generate_tangents()
	return surface.commit()

func get_terrain_height(x: float, z: float) -> float:
	if _uses_glb_beachhead:
		return _sample_beachhead_grid(x, z)
	var height: float = _get_base_terrain_height(x, z)
	for pad in extra_bunker_pads:
		var pad_distance: float = Vector2(x, z).distance_to(pad)
		var pad_blend: float = 1.0 - smoothstep(7.5, 13.5, pad_distance)
		var pad_height: float = _get_base_terrain_height(pad.x, pad.y)
		height = lerpf(height, pad_height, pad_blend)
	return clampf(height, -2.0, 70.0)

func _get_base_terrain_height(x: float, z: float) -> float:
	var dist := Vector2(x, z).length()
	var ang := atan2(z, x)
	var field_noise := _field_noise.get_noise_2d(x, z)
	var erosion := _erosion_noise.get_noise_2d(x, z)

	if _has_ocean:
		# Beachhead faces +Z: bunker and low dunes are behind the shoreline.
		var shoreline_z := 42.0 + sin(x * 0.018) * 5.5 + cos(x * 0.043) * 2.2
		if z <= 12.0:
			var rear_t := 1.0 - smoothstep(-36.0, -12.0, z)
			var dune_wave := field_noise * 2.8 + sin(x * 0.052 + z * 0.031) * 0.42
			var rear_height := clampf(2.4 + rear_t * 3.4 + dune_wave * (0.38 + rear_t * 0.62), 2.4, 7.5)
			var bunker_distance := Vector2(x, z).distance_to(bunker_origin_xz)
			var bunker_flat := 1.0 - smoothstep(11.5, 16.0, bunker_distance)
			return lerpf(rear_height, 4.6, bunker_flat)
		if z <= shoreline_z:
			var beach_t := clampf((z - 12.0) / maxf(1.0, shoreline_z - 12.0), 0.0, 1.0)
			var beach_ripple := field_noise * 0.16 + sin(x * 0.11 + z * 0.08) * 0.10
			var beach_height := lerpf(4.6, 0.05, beach_t) + beach_ripple
			var crater_a := exp(-pow(Vector2(x + 58.0, z - 29.0).length() / 5.5, 2.0))
			var crater_b := exp(-pow(Vector2(x + 18.0, z - 36.0).length() / 6.0, 2.0))
			var crater_c := exp(-pow(Vector2(x - 27.0, z - 31.0).length() / 5.0, 2.0))
			var crater_d := exp(-pow(Vector2(x - 64.0, z - 39.0).length() / 6.5, 2.0))
			return beach_height - (crater_a + crater_b + crater_c + crater_d) * 0.45
		var sea_t := clampf((z - shoreline_z) / 50.0, 0.0, 1.0)
		return -6.0 * smoothstep(0.0, 1.0, sea_t)

	var height := 1.35 * (1.0 - smoothstep(18.0, 26.0, dist))
	var field_blend := smoothstep(20.0, 32.0, dist) * (1.0 - smoothstep(105.0, 124.0, dist))
	var broad_wave := field_noise * 2.4
	var elongated_berm := pow(absf(_ridge_noise.get_noise_2d(x * 0.78, z * 0.78)), 1.7) * 1.1
	var field_detail := erosion * 0.55 + _crater_noise.get_noise_2d(x, z) * 0.35
	height += (broad_wave + elongated_berm + field_detail) * field_blend

	var crater_centers := [
		Vector2(-48.0, 43.0), Vector2(56.0, 32.0), Vector2(-72.0, -16.0),
		Vector2(74.0, -42.0), Vector2(-24.0, -82.0), Vector2(24.0, 78.0)
	]
	for i in range(crater_centers.size()):
		var center: Vector2 = crater_centers[i]
		var crater_dist := Vector2(x, z).distance_to(center)
		var radius := 7.0 + float(i % 3) * 1.8
		var bowl := -1.15 * exp(-pow(crater_dist / radius, 2.0) * 1.35)
		var lip := 0.42 * exp(-pow((crater_dist - radius * 1.16) / 2.0, 2.0))
		var road_clear := maxf(1.0 - smoothstep(0.0, 18.0, absf(x + 28.0) - 7.0), 1.0 - smoothstep(0.0, 18.0, absf(z + 48.0) - 7.0))
		height += (bowl + lip) * field_blend * (1.0 - road_clear)

	var road_x := 1.0 - smoothstep(6.0, 13.0, absf(x + 28.0))
	var road_z := 1.0 - smoothstep(6.0, 13.0, absf(z + 48.0))
	var road_mask := maxf(road_x, road_z) * float(_preset.get("road_enabled", 1.0))
	var pads := 0.0
	for pad in [Vector2(-42.0, -56.0), Vector2(-64.0, -20.0), Vector2(54.0, -34.0), Vector2(-56.0, 42.0), Vector2(34.0, -76.0)]:
		pads = maxf(pads, 1.0 - smoothstep(11.0, 17.0, Vector2(x, z).distance_to(pad)))
	height = lerpf(height, 0.0, maxf(road_mask, pads) * 0.96)

	var mountain_start := 92.0 + 24.0 * sin(ang * 2.0 + 0.6) + 14.0 * cos(ang * 3.0 - 1.1)
	var mountain_t := clampf((dist - mountain_start) / 112.0, 0.0, 1.0)
	var foothills := smoothstep(0.0, 0.28, mountain_t) * (1.0 - smoothstep(0.25, 0.55, mountain_t))
	var stratified := smoothstep(0.16, 0.90, mountain_t)
	var ridge := pow(clampf(1.0 - absf(_ridge_noise.get_noise_2d(x, z)), 0.0, 1.0), _mountain_ridge_sharpness)
	var peak := 26.0 + ridge * 23.0 + absf(_mountain_noise.get_noise_2d(x, z)) * 13.0
	var valley_cut := pow(clampf(1.0 - absf(_erosion_noise.get_noise_2d(x * 0.72, z * 0.72)), 0.0, 1.0), 1.6)
	var foothill_height := (6.0 + absf(_mountain_noise.get_noise_2d(x * 1.2, z * 1.2)) * 8.0) * foothills
	var mountain_height := peak * stratified * valley_cut
	height += (foothill_height + mountain_height) * smoothstep(0.0, 1.0, mountain_t) * _mountain_height_mult
	if dist < 50.0:
		height = minf(height, 1.8)
	# Keep macro noise and landmarks world-anchored, but carve the bunker pad around its layout anchor.
	var bunker_distance := Vector2(x, z).distance_to(bunker_origin_xz)
	var bunker_flat := 1.0 - smoothstep(11.5, 16.0, bunker_distance)
	height = lerpf(height, 1.35, bunker_flat)
	return clampf(height, -2.0, 70.0)

func get_beachhead_shoreline_z(x: float) -> float:
	if _uses_glb_beachhead:
		return _sample_beachhead_shoreline(x)
	if str(_preset.get("id", "")).to_upper() == "BEACHHEAD" and not _warned_legacy_beachhead_shoreline:
		_warned_legacy_beachhead_shoreline = true
		push_warning("[TerrainSystem] BEACHHEAD is using the legacy shoreline fallback (42.0 +/- wave); GLB shoreline bake is unavailable.")
	return 42.0 + sin(x * 0.018) * 5.5 + cos(x * 0.043) * 2.2

func get_terrain_normal(x: float, z: float) -> Vector3:
	var sample: float = _grid_step if _uses_glb_beachhead else 1.5
	var left: float = get_terrain_height(x - sample, z)
	var right: float = get_terrain_height(x + sample, z)
	var back: float = get_terrain_height(x, z - sample)
	var front: float = get_terrain_height(x, z + sample)
	return Vector3(left - right, sample * 2.0, back - front).normalized()

func is_water_position(world_pos: Vector3) -> bool:
	return _has_ocean and world_pos.y <= _water_level + 0.35 and get_terrain_height(world_pos.x, world_pos.z) <= _water_level + 0.15
