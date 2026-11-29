extends Node3D
class_name TerrainSystem

# Terrain klasik: disk lapangan + cincin radial pegunungan.
# Publik API get_terrain_height/get_terrain_normal dipertahankan.
const FIELD_RADIUS := 115.0
const MOUNTAIN_INNER_RADIUS := 112.0
const MOUNTAIN_OUTER_RADIUS := 245.0
const FIELD_ANGULAR_SEGMENTS := 80
const FIELD_RADIAL_RINGS := 8
const MOUNTAIN_ANGULAR_SEGMENTS := 80
const MOUNTAIN_RADIAL_RINGS := 10

var _field_noise := FastNoiseLite.new()
var _ridge_noise := FastNoiseLite.new()
var _ground_material: ShaderMaterial
var _rock_material: ShaderMaterial

func _ready() -> void:
	_field_noise.seed = 4217
	_field_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	_field_noise.frequency = 0.024
	_field_noise.fractal_octaves = 2
	_field_noise.fractal_gain = 0.45
	_ridge_noise.seed = 9137
	_ridge_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	_ridge_noise.frequency = 0.035
	_ridge_noise.fractal_octaves = 2
	_ridge_noise.fractal_gain = 0.5

func build(_generated_maps: Dictionary = {}) -> void:
	var field_texture := load("res://assets/textures/terrain/ground_field.png") as Texture2D
	var macro_texture := load("res://assets/textures/terrain/ground_macro.png") as Texture2D
	var rock_texture := load("res://assets/textures/terrain/mountain_rock.png") as Texture2D
	_ground_material = ShaderMaterial.new()
	_ground_material.shader = load("res://shaders/classic_terrain.gdshader") as Shader
	_ground_material.set_shader_parameter("ground_field", field_texture)
	_ground_material.set_shader_parameter("ground_macro", macro_texture)
	_ground_material.set_shader_parameter("mountain_rock", rock_texture)

	var field_mesh := _create_field_mesh()
	var field_instance := MeshInstance3D.new()
	field_instance.name = "ClassicBattlefield"
	field_instance.mesh = field_mesh
	field_instance.material_override = _ground_material
	add_child(field_instance)

	var collision_body := StaticBody3D.new()
	collision_body.name = "TerrainCollision"
	collision_body.collision_layer = 1
	collision_body.collision_mask = 0
	var collision_shape := CollisionShape3D.new()
	collision_shape.shape = field_mesh.create_trimesh_shape()
	collision_body.add_child(collision_shape)
	add_child(collision_body)

	var mountain_mesh := _create_mountain_ring()
	var mountain_instance := MeshInstance3D.new()
	mountain_instance.name = "DistantMountainRing"
	mountain_instance.mesh = mountain_mesh
	mountain_instance.material_override = _ground_material
	mountain_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mountain_instance)

func _create_field_mesh() -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for ring in range(FIELD_RADIAL_RINGS + 1):
		var radius := FIELD_RADIUS * float(ring) / float(FIELD_RADIAL_RINGS)
		for segment in range(FIELD_ANGULAR_SEGMENTS):
			var angle := TAU * float(segment) / float(FIELD_ANGULAR_SEGMENTS)
			var x := cos(angle) * radius
			var z := sin(angle) * radius
			surface.set_color(Color(1.0, 1.0, 1.0, 0.0))
			surface.set_uv(Vector2(x, z) / 4.0)
			surface.add_vertex(Vector3(x, get_terrain_height(x, z), z))
	for ring in range(FIELD_RADIAL_RINGS):
		for segment in range(FIELD_ANGULAR_SEGMENTS):
			var next_segment := (segment + 1) % FIELD_ANGULAR_SEGMENTS
			var a := ring * FIELD_ANGULAR_SEGMENTS + segment
			var b := ring * FIELD_ANGULAR_SEGMENTS + next_segment
			var c := (ring + 1) * FIELD_ANGULAR_SEGMENTS + segment
			var d := (ring + 1) * FIELD_ANGULAR_SEGMENTS + next_segment
			surface.add_index(a)
			surface.add_index(b)
			surface.add_index(c)
			surface.add_index(c)
			surface.add_index(b)
			surface.add_index(d)
	surface.generate_normals()
	return surface.commit()

func _create_mountain_ring() -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for ring in range(MOUNTAIN_RADIAL_RINGS + 1):
		var radial_t := float(ring) / float(MOUNTAIN_RADIAL_RINGS)
		var radius := lerpf(MOUNTAIN_INNER_RADIUS, MOUNTAIN_OUTER_RADIUS, radial_t)
		for segment in range(MOUNTAIN_ANGULAR_SEGMENTS):
			var angle := TAU * float(segment) / float(MOUNTAIN_ANGULAR_SEGMENTS)
			var x := cos(angle) * radius
			var z := sin(angle) * radius
			var height := _mountain_height(angle, radial_t)
			var foot_blend := smoothstep(0.0, 0.20, radial_t)
			var far_tint := smoothstep(0.45, 1.0, radial_t)
			var baked_shade := 0.88 + 0.12 * smoothstep(0.0, 0.7, height / 52.0)
			var tint := Color(0.82, 0.80, 0.71).lerp(Color(0.62, 0.68, 0.74), far_tint)
			tint = tint.lerp(Color(0.70, 0.68, 0.58), 1.0 - foot_blend)
			tint *= baked_shade
			surface.set_color(Color(tint.r, tint.g, tint.b, 1.0))
			surface.set_uv(Vector2(x, z) / 7.5)
			surface.add_vertex(Vector3(x, height, z))
	for ring in range(MOUNTAIN_RADIAL_RINGS):
		for segment in range(MOUNTAIN_ANGULAR_SEGMENTS):
			var next_segment := (segment + 1) % MOUNTAIN_ANGULAR_SEGMENTS
			var a := ring * MOUNTAIN_ANGULAR_SEGMENTS + segment
			var b := ring * MOUNTAIN_ANGULAR_SEGMENTS + next_segment
			var c := (ring + 1) * MOUNTAIN_ANGULAR_SEGMENTS + segment
			var d := (ring + 1) * MOUNTAIN_ANGULAR_SEGMENTS + next_segment
			surface.add_index(a)
			surface.add_index(b)
			surface.add_index(c)
			surface.add_index(c)
			surface.add_index(b)
			surface.add_index(d)
	surface.generate_normals()
	return surface.commit()

func _mountain_height(angle: float, radial_t: float) -> float:
	var broad := sin(angle * 3.0 + 0.7) * 0.30
	broad += sin(angle * 5.0 - 1.4) * 0.22
	broad += sin(angle * 9.0 + 2.1) * 0.11
	var noise_value := _ridge_noise.get_noise_2d(cos(angle) * 190.0, sin(angle) * 190.0)
	var ridge_profile := clampf(0.62 + broad + noise_value * 0.34, 0.0, 1.0)
	var radial_profile := lerpf(0.18, 1.0, smoothstep(0.0, 0.22, radial_t))
	radial_profile *= lerpf(1.0, 0.72, smoothstep(0.72, 1.0, radial_t))
	return lerpf(0.0, 18.0 + ridge_profile * 34.0, radial_profile)

func get_terrain_height(x: float, z: float) -> float:
	var distance := Vector2(x, z).length()
	if distance <= 18.0:
		return 0.0
	if distance <= FIELD_RADIUS:
		var fade := smoothstep(18.0, FIELD_RADIUS, distance)
		var wave := _field_noise.get_noise_2d(x, z) * 0.38
		wave += _field_noise.get_noise_2d(x * 2.7 + 41.0, z * 2.7 - 17.0) * 0.13
		return wave * fade
	if distance < MOUNTAIN_OUTER_RADIUS:
		var angle := atan2(z, x)
		var radial_t := clampf((distance - MOUNTAIN_INNER_RADIUS) / (MOUNTAIN_OUTER_RADIUS - MOUNTAIN_INNER_RADIUS), 0.0, 1.0)
		return _mountain_height(angle, radial_t)
	return 18.0

func get_terrain_normal(x: float, z: float) -> Vector3:
	var sample := 1.25
	var left := get_terrain_height(x - sample, z)
	var right := get_terrain_height(x + sample, z)
	var back := get_terrain_height(x, z - sample)
	var front := get_terrain_height(x, z + sample)
	return Vector3(left - right, sample * 2.0, back - front).normalized()
