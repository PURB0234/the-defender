extends RefCounted

# ==============================================================================
# ENEMIES / BOSS JET — BANKING ELLIPTICAL ORBIT, AFTERBURNERS & NAV LIGHTS
# ==============================================================================

const EnemyTerrainUtils = preload("res://scripts/enemies/shared/enemy_terrain_utils.gd")

var orbit_dir: float = 1.0
var orbit_angle: float = 0.0
var pass_radius: float = 48.0
var altitude: float = 27.0

var afterburners: Array[MeshInstance3D] = []
var nav_lights: Array[MeshInstance3D] = []

func reset(spawn_pos: Vector3, bunker_position: Vector3) -> void:
	orbit_dir = -1.0 if randf() < 0.5 else 1.0
	altitude = 27.0
	orbit_angle = atan2(spawn_pos.z - bunker_position.z, spawn_pos.x - bunker_position.x)
	pass_radius = 48.0
	afterburners.clear()
	nav_lights.clear()

func bind_visuals(parts: Dictionary) -> void:
	afterburners.assign(parts.get("afterburners", []))
	nav_lights.assign(parts.get("nav_lights", []))

func step_lights_and_afterburners(anim_time: float, visual_lod_tick: bool) -> void:
	if not nav_lights.is_empty():
		var blink: bool = fmod(anim_time, 1.1) < 0.55
		for nav in nav_lights:
			if is_instance_valid(nav):
				nav.visible = blink
	if not afterburners.is_empty() and visual_lod_tick:
		var pulse_z: float = 0.85 + sin(anim_time * 38.0) * 0.25
		for ab in afterburners:
			if is_instance_valid(ab):
				ab.scale = Vector3(1.0, pulse_z, 1.0)

func step_flight(
	unit: CharacterBody3D,
	terrain: Node3D,
	bunker_position: Vector3,
	move_speed: float,
	anim_time: float,
	visual_root: Node3D,
	delta: float
) -> void:
	var angular_speed: float = (move_speed / maxf(pass_radius, 24.0)) * orbit_dir
	orbit_angle += angular_speed * delta
	var dyn_radius: float = pass_radius + sin(anim_time * 0.65) * 18.0
	var next_x: float = bunker_position.x + cos(orbit_angle) * dyn_radius
	var next_z: float = bunker_position.z + sin(orbit_angle) * dyn_radius
	var next_y: float = EnemyTerrainUtils.terrain_height_at(terrain, next_x, next_z) + altitude + sin(anim_time * 1.4) * 5.5
	var next_pos := Vector3(next_x, next_y, next_z)
	var vel: Vector3 = next_pos - unit.global_position
	unit.global_position = next_pos
	if vel.length_squared() > 0.001:
		unit.look_at(unit.global_position + vel.normalized() * 10.0, Vector3.UP)
		if is_instance_valid(visual_root):
			visual_root.rotation.z = lerpf(visual_root.rotation.z, 0.48 * orbit_dir, delta * 3.5)
