extends Node3D
class_name TerrainSystem

const TextureBaker = preload("res://scripts/texture_baker.gd")

const TERRAIN_SIZE := 460.0
const GRID_SEGMENTS := 180
const HALF_SIZE := TERRAIN_SIZE * 0.5

var _height_noise := FastNoiseLite.new()
var _ridge_noise := FastNoiseLite.new()
var _terrain_material: ShaderMaterial

func _ready() -> void:
	_height_noise.seed = 4217
	_height_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	_height_noise.frequency = 0.018
	_height_noise.fractal_octaves = 4
	_height_noise.fractal_lacunarity = 2.1
	_height_noise.fractal_gain = 0.48
	_ridge_noise.seed = 9137
	_ridge_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	_ridge_noise.frequency = 0.009
	_ridge_noise.fractal_octaves = 5
	_ridge_noise.fractal_lacunarity = 2.0
	_ridge_noise.fractal_gain = 0.52

func build(generated_maps: Dictionary = {}) -> void:
	if generated_maps.is_empty():
		generated_maps = TextureBaker.get_or_bake()
	_terrain_material = ShaderMaterial.new()
	_terrain_material.shader = load("res://shaders/terrain.gdshader") as Shader
	_terrain_material.set_shader_parameter("grass_albedo", generated_maps["grass_albedo"])
	_terrain_material.set_shader_parameter("grass_normal", generated_maps["grass_normal"])
	_terrain_material.set_shader_parameter("grass_roughness", generated_maps["grass_roughness"])
	_terrain_material.set_shader_parameter("dirt_albedo", generated_maps["dirt_albedo"])
	_terrain_material.set_shader_parameter("dirt_normal", generated_maps["dirt_normal"])
	_terrain_material.set_shader_parameter("dirt_roughness", generated_maps["dirt_roughness"])
	_terrain_material.set_shader_parameter("rock_albedo", generated_maps["rock_albedo"])
	_terrain_material.set_shader_parameter("rock_normal", generated_maps["rock_normal"])
	_terrain_material.set_shader_parameter("rock_roughness", generated_maps["rock_roughness"])
	_terrain_material.set_shader_parameter("asphalt_albedo", generated_maps["asphalt_albedo"])
	_terrain_material.set_shader_parameter("asphalt_normal", generated_maps["asphalt_normal"])
	_terrain_material.set_shader_parameter("asphalt_roughness", generated_maps["asphalt_roughness"])

	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for z_index in range(GRID_SEGMENTS + 1):
		for x_index in range(GRID_SEGMENTS + 1):
			var x := -HALF_SIZE + TERRAIN_SIZE * float(x_index) / float(GRID_SEGMENTS)
			var z := -HALF_SIZE + TERRAIN_SIZE * float(z_index) / float(GRID_SEGMENTS)
			surface.set_uv(Vector2(float(x_index), float(z_index)) / 12.0)
			surface.add_vertex(Vector3(x, get_terrain_height(x, z), z))
	for z_index in range(GRID_SEGMENTS):
		for x_index in range(GRID_SEGMENTS):
			var a := z_index * (GRID_SEGMENTS + 1) + x_index
			var b := a + 1
			var c := a + GRID_SEGMENTS + 1
			var d := c + 1
			surface.add_index(a)
			surface.add_index(c)
			surface.add_index(b)
			surface.add_index(b)
			surface.add_index(c)
			surface.add_index(d)
	surface.generate_normals()
	surface.generate_tangents()
	var terrain_mesh := surface.commit()
	var terrain_body := StaticBody3D.new()
	terrain_body.name = "TerrainCollision"
	terrain_body.collision_layer = 1
	terrain_body.collision_mask = 0
	var collision := CollisionShape3D.new()
	collision.shape = terrain_mesh.create_trimesh_shape()
	terrain_body.add_child(collision)
	add_child(terrain_body)
	var visual := MeshInstance3D.new()
	visual.name = "ContouredTerrain"
	visual.mesh = terrain_mesh
	visual.material_override = _terrain_material
	add_child(visual)

func get_terrain_height(x: float, z: float) -> float:
	var distance := Vector2(x, z).length()
	if distance <= 10.0:
		return 0.0
	var field_noise := _height_noise.get_noise_2d(x, z)
	var height := field_noise * 1.25
	if distance > 105.0:
		var ring := clampf((distance - 105.0) / 125.0, 0.0, 1.0)
		var ridge := 1.0 - absf(_ridge_noise.get_noise_2d(x, z))
		var mountain_profile := pow(smoothstep(0.0, 1.0, ring), 1.35)
		height += mountain_profile * (34.0 + ridge * 43.0 + _ridge_noise.get_noise_2d(x * 1.8, z * 1.8) * 8.0)
	# Dua jalur pangkalan dibuat rata dan bertransisi lembut ke medan sekitar.
	var road_x := 1.0 - smoothstep(6.5, 10.0, absf(x + 28.0))
	var road_z := 1.0 - smoothstep(6.5, 10.0, absf(z + 46.0))
	var road_mask := maxf(road_x, road_z)
	height = lerpf(height, 0.0, road_mask)
	return height

func get_terrain_normal(x: float, z: float) -> Vector3:
	var sample := 0.65
	var left := get_terrain_height(x - sample, z)
	var right := get_terrain_height(x + sample, z)
	var back := get_terrain_height(x, z - sample)
	var front := get_terrain_height(x, z + sample)
	return Vector3(left - right, sample * 2.0, back - front).normalized()
