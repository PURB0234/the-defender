extends RefCounted

# ==============================================================================
# CORE — BEACHHEAD AMPHIBIOUS LAUNCHER (LCVP-24 & LCM-3 SHERMAN CARRIERS)
# ==============================================================================

const LCM3CarrierScript = preload("res://scripts/enemies/lcm/lcm3_sherman_carrier.gd")
const DEFAULT_LANDING_LANES: Array[float] = [-49.0, -35.0, -21.0, -7.0, 7.0, 21.0, 35.0, 49.0]

var boat_manifests: Array[Dictionary] = []
var lcm_manifests: Array[Dictionary] = []
var landing_lanes: Array[Vector3] = []
var lane_cursor: int = 0
var boat_launch_timer: float = 0.0
var lcm_launch_timer: float = 2.5

func reset_session() -> void:
	boat_manifests.clear()
	lcm_manifests.clear()
	boat_launch_timer = 0.0
	lcm_launch_timer = 2.5
	lane_cursor = 0

func set_landing_lanes(lanes: Array) -> void:
	landing_lanes.clear()
	for lane_value in lanes:
		if lane_value is Vector3:
			landing_lanes.append(lane_value)

func sync_lanes_from_layout(map_layout: Node3D, built_terrain: Node3D) -> void:
	if not is_instance_valid(map_layout):
		return
	if map_layout.has_method("sync_landing_lanes_to_shoreline"):
		map_layout.call("sync_landing_lanes_to_shoreline", built_terrain)
	landing_lanes.clear()
	if map_layout.has_method("get_landing_lanes"):
		var synced_lane_result: Variant = map_layout.call("get_landing_lanes")
		if synced_lane_result is Array:
			for synced_lane_value in synced_lane_result:
				if synced_lane_value is Vector3:
					landing_lanes.append(synced_lane_value)

func prepare_wave(boat_plan: Array, lcm_plan: Array) -> void:
	boat_launch_timer = 1.5
	lcm_launch_timer = 2.5
	lane_cursor = 0
	boat_manifests.assign(boat_plan)
	lcm_manifests.assign(lcm_plan)

func get_pending_count() -> int:
	var pending_troops: int = 0
	for manifest in boat_manifests:
		var troops: Array = manifest.get("troops", [])
		pending_troops += troops.size()
	return pending_troops + lcm_manifests.size()

func has_pending_manifests() -> bool:
	return not boat_manifests.is_empty() or not lcm_manifests.is_empty()

func get_next_lane_x() -> float:
	if not landing_lanes.is_empty():
		var marker: Vector3 = landing_lanes[lane_cursor % landing_lanes.size()]
		return marker.x
	return DEFAULT_LANDING_LANES[lane_cursor % DEFAULT_LANDING_LANES.size()]

func step(delta: float, is_beachhead: bool, active_enemies: int, max_active: int, ctx: Dictionary) -> bool:
	if not is_beachhead:
		return false
	var launched_or_retried: bool = false

	if not boat_manifests.is_empty():
		if active_enemies >= max_active:
			boat_launch_timer = 0.5
		else:
			boat_launch_timer -= delta
			if boat_launch_timer <= 0.0:
				var next_manifest: Dictionary = boat_manifests.pop_front()
				var launch_succeeded: bool = launch_lcvp_manifest(next_manifest, ctx)
				if launch_succeeded:
					boat_launch_timer = randf_range(7.0, 10.0) if not boat_manifests.is_empty() else 0.0
				else:
					boat_manifests.push_front(next_manifest)
					boat_launch_timer = 2.0
				launched_or_retried = true

	if not lcm_manifests.is_empty():
		if active_enemies >= max_active:
			lcm_launch_timer = 0.5
		else:
			lcm_launch_timer -= delta
			if lcm_launch_timer <= 0.0:
				var lcm_manifest: Dictionary = lcm_manifests.pop_front()
				if launch_lcm_manifest(lcm_manifest, ctx):
					lcm_launch_timer = randf_range(7.0, 10.0) if not lcm_manifests.is_empty() else 0.0
				else:
					lcm_manifests.push_front(lcm_manifest)
					lcm_launch_timer = 2.0
				launched_or_retried = true

	return launched_or_retried

func launch_lcm_manifest(_manifest: Dictionary, ctx: Dictionary) -> bool:
	var world_node: Node3D = ctx["world_node"] as Node3D
	var env_builder: Node3D = ctx["env_builder"] as Node3D
	var current_wave: int = int(ctx["current_wave"])
	var bunker_pos: Vector3 = ctx["bunker_pos"] as Vector3
	var sfx: Node = ctx["sfx"] as Node

	var lane_x: float = get_next_lane_x()
	lane_cursor += 1
	var terrain_ref: Node3D = env_builder.get("terrain") as Node3D
	var map_preset: Dictionary = env_builder.get("current_map_preset")
	var water_y: float = float(map_preset.get("water_height", 0.0))
	var craft: Node3D = LCM3CarrierScript.new() as Node3D
	if not is_instance_valid(craft):
		return false
	craft.name = "LCM3_Wave%d_Sherman" % current_wave
	world_node.add_child(craft)
	if not craft.has_signal("passenger_spawned") or not craft.has_signal("died") or not craft.has_signal("retreated") or not craft.has_method("launch"):
		craft.queue_free()
		push_error("[Beachhead][LCM3] Controller is missing required signals or launch().")
		return false
	craft.connect("passenger_spawned", ctx["on_lcm_passenger"] as Callable)
	craft.connect("died", ctx["on_enemy_died"] as Callable)
	craft.connect("retreated", ctx["on_lcm_retreated"] as Callable)
	var setup_ok: bool = craft.call("launch", terrain_ref, water_y, current_wave, lane_x, bunker_pos, sfx) == true
	if not setup_ok:
		craft.queue_free()
		push_error("[Beachhead][LCM3] Launch failed; manifest will be retried.")
		return false
	(ctx["on_register_director"] as Callable).call(craft)
	(ctx["on_register_ticket"] as Callable).call(craft, "lcm3_carrier", "beachhead_lcm_manifest")
	print("[Beachhead][LCM3] Launched one Sherman carrier for wave %d at lane %.1f." % [current_wave, lane_x])
	return true

func launch_lcvp_manifest(manifest: Dictionary, ctx: Dictionary) -> bool:
	var world_node: Node3D = ctx["world_node"] as Node3D
	var env_builder: Node3D = ctx["env_builder"] as Node3D
	var current_wave: int = int(ctx["current_wave"])
	var bunker_pos: Vector3 = ctx["bunker_pos"] as Vector3
	var sfx: Node = ctx["sfx"] as Node

	var troops: Array = manifest.get("troops", [])
	var lane_x: float = get_next_lane_x()
	lane_cursor += 1
	var launch_manifest: Dictionary = manifest.duplicate(true)
	launch_manifest["lane_x"] = lane_x
	var terrain_ref: Node3D = env_builder.get("terrain") as Node3D
	var map_preset: Dictionary = env_builder.get("current_map_preset")
	var water_y: float = float(map_preset.get("water_height", 0.0))
	var craft_script: Script = load("res://scripts/enemies/lcvp/landing_craft.gd") as Script
	if craft_script == null:
		push_error("[Beachhead][LCVP] Cannot load res://scripts/enemies/lcvp/landing_craft.gd; troop manifest will be retried.")
		return false
	if not craft_script.can_instantiate():
		push_error("[Beachhead][LCVP] landing_craft.gd cannot instantiate; troop manifest will be retried.")
		return false

	var craft_object: Object = craft_script.new()
	if not is_instance_valid(craft_object) or not (craft_object is Node3D):
		push_error("[Beachhead][LCVP] Script.new() did not return a valid Node3D; troop manifest will be retried.")
		return false
	var craft: Node3D = craft_object as Node3D
	craft.name = "LCVP24_Wave%d_Lane%d" % [current_wave, lane_cursor]
	world_node.add_child(craft)
	if not craft.is_inside_tree():
		push_error("[Beachhead][LCVP] Craft failed to enter the scene tree; troop manifest will be retried.")
		craft.queue_free()
		return false
	if not (craft.has_signal("passenger_spawned") and craft.has_signal("died") and craft.has_signal("retreated") and craft.has_method("launch_manifest")):
		push_error("[Beachhead][LCVP] Craft is missing required signals or launch_manifest(); troop manifest will be retried.")
		craft.queue_free()
		return false

	craft.connect("passenger_spawned", ctx["on_lcvp_passenger"] as Callable)
	craft.connect("died", ctx["on_enemy_died"] as Callable)
	craft.connect("retreated", ctx["on_lcvp_retreated"] as Callable)
	var setup_ok: bool = craft.call("launch_manifest", launch_manifest, terrain_ref, water_y, current_wave, bunker_pos, sfx) == true
	var craft_z: float = craft.global_position.z
	print("[Beachhead][LCVP_DIAG] setup_ok=%s inside_tree=%s sync_to_physics=%s position=%s global_z=%.2f troop_count=%d" % [
		str(setup_ok), str(craft.is_inside_tree()), str(craft.get("sync_to_physics")),
		str(craft.position), craft_z, troops.size()
	])
	if setup_ok and craft.is_inside_tree() and craft_z >= 140.0:
		(ctx["on_register_ticket"] as Callable).call(craft, "lcvp_craft", "beachhead_boat_manifest")
		print("[Beachhead][LCVP] Launched lane_x=%.1f pos=%s shore_z=%.1f stop_z=%.1f troops=%d" % [
			lane_x, str(craft.global_position),
			float(craft.get("_shore_z")), float(craft.get("_stop_z")), troops.size()
		])
		return true

	if not setup_ok:
		push_error("[Beachhead][LCVP] launch_manifest() failed for lane_x=%.1f with %d troops; manifest will be retried. Check preceding [Stage1_LCVP_DIAG] output." % [lane_x, troops.size()])
	else:
		push_error("[Beachhead][LCVP] Post-setup validation failed: inside_tree=%s global_z=%.2f (expected >= 140); manifest will be retried." % [str(craft.is_inside_tree()), craft_z])
		var failed_passengers: Array = craft.get("_passengers")
		for passenger_variant in failed_passengers:
			var passenger: Node3D = passenger_variant as Node3D
			if is_instance_valid(passenger):
				(ctx["on_unregister_director"] as Callable).call(passenger)
				(ctx["on_resolve_ticket"] as Callable).call(passenger, "lcvp_launch_validation_failed")
	craft.queue_free()
	return false
