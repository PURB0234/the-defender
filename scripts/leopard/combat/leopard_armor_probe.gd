extends RefCounted

# ==============================================================================
# LEOPARD 2A7A1 — SHERMAN ARMOR PENETRATION PROBE & LASER RANGEFINDER
# ==============================================================================

const EnemyScript = preload("res://scripts/enemy.gd")
const LeopardAmmoData = preload("res://scripts/leopard/config/leopard_ammo_data.gd")

var _probe_timer: float = 0.0
var has_armor_probe: bool = false
var armor_probe_color: Color = Color(0.28, 0.98, 0.45, 0.94)
var armor_probe_text: String = ""
var aim_range_m: float = 0.0

func reset() -> void:
	_probe_timer = 0.0
	has_armor_probe = false
	armor_probe_text = ""
	aim_range_m = 0.0

func update(dt: float, world: World3D, muzzle_marker: Node3D, active_ammo_type: String) -> void:
	_probe_timer -= dt
	if _probe_timer > 0.0:
		return
	_probe_timer = 0.08
	has_armor_probe = false
	armor_probe_text = ""
	if not is_instance_valid(muzzle_marker):
		return
	var origin: Vector3 = muzzle_marker.global_position
	var fwd: Vector3 = (-muzzle_marker.global_transform.basis.z).normalized()
	var ray_to: Vector3 = origin + fwd * 500.0

	var best_sherman: Node3D = null
	var best_hit: Dictionary = {}
	var best_t: float = INF
	for candidate in EnemyScript.get_active_enemies():
		if not is_instance_valid(candidate) or candidate.get("_is_dead") == true:
			continue
		var et: Variant = candidate.get("enemy_type")
		if et == null or int(et) != 1:
			continue
		var h: Dictionary = LeopardAmmoData.evaluate_sherman_ray_hit(candidate, origin, ray_to)
		if not h.is_empty() and float(h["t_enter"]) < best_t:
			best_t = float(h["t_enter"])
			best_sherman = candidate
			best_hit = h

	if is_instance_valid(best_sherman):
		var dist: float = origin.distance_to(best_hit["world_pos"] as Vector3)
		aim_range_m = dist
		var eval: Dictionary = LeopardAmmoData.resolve_sherman_ballistics(active_ammo_type, best_sherman, origin, ray_to, dist, false, best_hit)
		if bool(eval.get("hit", false)):
			has_armor_probe = true
			armor_probe_color = eval.get("pen_chance_color", Color(0.28, 0.98, 0.45)) as Color
			var tag: String = "RICOCHET" if str(eval["outcome"]) == "RICOCHET" else ("EFF %dmm" % int(round(float(eval["effective_mm"]))))
			armor_probe_text = "M4 SHERMAN %s (%dmm @ %d° -> %s | 120MM PEN %dmm)" % [
				str(eval["zone_name"]),
				int(round(float(eval["nominal_mm"]))),
				int(round(float(eval["impact_angle_deg"]))),
				tag,
				int(round(float(eval["pen_nominal"])))
			]
		return

	if world != null:
		var space_state: PhysicsDirectSpaceState3D = world.direct_space_state
		if space_state != null:
			var q := PhysicsRayQueryParameters3D.create(origin, ray_to, 3)
			var res: Dictionary = space_state.intersect_ray(q)
			aim_range_m = origin.distance_to(res["position"] as Vector3) if not res.is_empty() else 0.0
