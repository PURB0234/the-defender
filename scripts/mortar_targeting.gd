extends Node3D
class_name MortarTargeting

const MP = preload("res://scripts/mesh_primitives.gd")

var _requested_visible: bool = false
var _pulse_time: float = 0.0
var _target_root: Node3D
var _ring_instance: MeshInstance3D
var _ring_plane: PlaneMesh
var _ring_material: StandardMaterial3D
var _laser_instance: MeshInstance3D
var _laser_mesh: ImmediateMesh
var _laser_material: StandardMaterial3D
var _apex_marker: MeshInstance3D
var _center_marker: MeshInstance3D

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_target_visuals()
	visible = false

func set_targeting_enabled(enabled: bool) -> void:
	_requested_visible = enabled
	visible = enabled and not get_tree().paused

func _process(delta: float) -> void:
	_pulse_time += delta
	visible = _requested_visible and not get_tree().paused
	if is_instance_valid(_laser_material):
		var uv_offset := _laser_material.uv1_offset
		uv_offset.x = fposmod(uv_offset.x - delta * 2.4, 1.0)
		_laser_material.uv1_offset = uv_offset
	if is_instance_valid(_apex_marker):
		var pulse := 1.0 + sin(_pulse_time * 5.0) * 0.10
		_apex_marker.scale = Vector3.ONE * pulse

func _build_target_visuals() -> void:
	_target_root = Node3D.new()
	_target_root.name = "MortarGroundTarget"
	add_child(_target_root)

	_ring_plane = PlaneMesh.new()
	_ring_plane.size = Vector2(29.0, 29.0)
	_ring_instance = MeshInstance3D.new()
	_ring_instance.name = "BlastRadiusRing"
	_ring_instance.mesh = _ring_plane
	_ring_material = MP.make_mortar_target_ring().duplicate() as StandardMaterial3D
	_ring_instance.material_override = _ring_material
	_ring_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_target_root.add_child(_ring_instance)

	var center_mesh := SphereMesh.new()
	center_mesh.radius = 0.24
	center_mesh.height = 0.48
	center_mesh.radial_segments = 12
	center_mesh.rings = 6
	_center_marker = MeshInstance3D.new()
	_center_marker.name = "MortarImpactCenter"
	_center_marker.mesh = center_mesh
	_center_marker.scale = Vector3(1.0, 0.14, 1.0)
	var center_mat := StandardMaterial3D.new()
	center_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	center_mat.albedo_color = Color(1.0, 0.68, 0.16, 0.96)
	center_mat.emission_enabled = true
	center_mat.emission = Color(1.0, 0.34, 0.04)
	center_mat.emission_energy_multiplier = 2.8
	center_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_center_marker.material_override = center_mat
	_center_marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_target_root.add_child(_center_marker)

	_laser_mesh = ImmediateMesh.new()
	_laser_instance = MeshInstance3D.new()
	_laser_instance.name = "MortarAimingLaserA"
	_laser_instance.mesh = _laser_mesh
	_laser_material = MP.make_mortar_laser_mat().duplicate() as StandardMaterial3D
	_laser_instance.material_override = _laser_material
	_laser_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_laser_instance)

	var apex_sphere := SphereMesh.new()
	apex_sphere.radius = 0.13
	apex_sphere.height = 0.26
	apex_sphere.radial_segments = 12
	apex_sphere.rings = 6
	_apex_marker = MeshInstance3D.new()
	_apex_marker.name = "MortarLaserApex"
	_apex_marker.mesh = apex_sphere
	var apex_mat := StandardMaterial3D.new()
	apex_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	apex_mat.albedo_color = Color(1.0, 0.62, 0.12)
	apex_mat.emission_enabled = true
	apex_mat.emission = Color(1.0, 0.30, 0.035)
	apex_mat.emission_energy_multiplier = 3.8
	_apex_marker.material_override = apex_mat
	_apex_marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_apex_marker)

func update_targeting(
	muzzle_world: Vector3,
	aim_pos: Vector3,
	ground_normal: Vector3,
	blast_radius: float,
	is_reloading: bool,
	delta: float
) -> void:
	if not _requested_visible:
		return

	var normal := ground_normal.normalized()
	if normal.length_squared() < 0.5:
		normal = Vector3.UP

	var tangent := Vector3.RIGHT - normal * normal.dot(Vector3.RIGHT)
	if tangent.length_squared() < 0.001:
		tangent = Vector3.FORWARD - normal * normal.dot(Vector3.FORWARD)
	tangent = tangent.normalized()
	var bitangent := tangent.cross(normal).normalized()
	_target_root.global_transform = Transform3D(Basis(tangent, normal, bitangent), aim_pos + normal * 0.22)

	var diameter := maxf(blast_radius * 2.0, 1.0)
	if not is_equal_approx(_ring_plane.size.x, diameter):
		_ring_plane.size = Vector2(diameter, diameter)

	_ring_instance.rotation.y += delta * 0.55
	var pulse := 1.0
	if is_reloading:
		_ring_material.albedo_color = Color(1.0, 0.34, 0.08, 0.45)
	else:
		pulse = 1.0 + sin(_pulse_time * 4.5) * 0.025
		_ring_material.albedo_color = Color(1.0, 0.95, 0.85, 0.94)
	_ring_instance.scale = Vector3(pulse, 1.0, pulse)
	_center_marker.scale = Vector3(pulse, 0.14, pulse)

	var solution := solve_ballistic(muzzle_world, aim_pos, 26.0 * 1.35)
	var apex_pos: Vector3 = solution["apex"]
	_apex_marker.global_position = apex_pos
	_rebuild_laser(muzzle_world, apex_pos, aim_pos)

static func solve_ballistic(start_pos: Vector3, end_pos: Vector3, gravity: float) -> Dictionary:
	var safe_gravity := maxf(gravity, 0.001)
	var horiz_dist := Vector2(end_pos.x - start_pos.x, end_pos.z - start_pos.z).length()
	var flight_time := clampf(sqrt(maxf(horiz_dist, 4.0)) * 0.24 + 0.62, 1.05, 2.55)
	var vx := (end_pos.x - start_pos.x) / flight_time
	var vz := (end_pos.z - start_pos.z) / flight_time
	var vy := (end_pos.y - start_pos.y + 0.5 * safe_gravity * flight_time * flight_time) / flight_time
	var velocity := Vector3(vx, vy, vz)
	var t_peak := clampf(vy / safe_gravity, 0.15 * flight_time, 0.85 * flight_time)
	var apex := start_pos + Vector3(
		vx * t_peak,
		vy * t_peak - 0.5 * safe_gravity * t_peak * t_peak,
		vz * t_peak
	)
	return {
		"velocity": velocity,
		"flight_time": flight_time,
		"apex": apex
	}

func _rebuild_laser(start_pos: Vector3, apex_pos: Vector3, end_pos: Vector3) -> void:
	_laser_mesh.clear_surfaces()
	_laser_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES, _laser_material)
	_add_beam_segment(start_pos, apex_pos, 0.052)
	_add_beam_segment(apex_pos, end_pos, 0.052)
	_laser_mesh.surface_end()
	_laser_instance.global_transform = Transform3D.IDENTITY

func _add_beam_segment(start_pos: Vector3, end_pos: Vector3, width: float) -> void:
	var direction := (end_pos - start_pos).normalized()
	if direction.length_squared() < 0.001:
		return
	var side := direction.cross(Vector3.UP)
	if side.length_squared() < 0.001:
		side = direction.cross(Vector3.RIGHT)
	side = side.normalized() * width
	var up := direction.cross(side.normalized()).normalized() * width
	_add_beam_quad(start_pos - side, start_pos + side, end_pos + side, end_pos - side)
	_add_beam_quad(start_pos - up, start_pos + up, end_pos + up, end_pos - up)

func _add_beam_quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	# U berjalan sepanjang sinar agar uv1_offset.x mengalir dari moncong ke target.
	_laser_mesh.surface_set_uv(Vector2(0.0, 0.0))
	_laser_mesh.surface_add_vertex(a)
	_laser_mesh.surface_set_uv(Vector2(0.0, 1.0))
	_laser_mesh.surface_add_vertex(b)
	_laser_mesh.surface_set_uv(Vector2(1.0, 1.0))
	_laser_mesh.surface_add_vertex(c)
	_laser_mesh.surface_set_uv(Vector2(0.0, 0.0))
	_laser_mesh.surface_add_vertex(a)
	_laser_mesh.surface_set_uv(Vector2(1.0, 1.0))
	_laser_mesh.surface_add_vertex(c)
	_laser_mesh.surface_set_uv(Vector2(1.0, 0.0))
	_laser_mesh.surface_add_vertex(d)
