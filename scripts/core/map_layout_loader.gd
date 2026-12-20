extends RefCounted

# ==============================================================================
# CORE — MAP LAYOUT LOADER & PROPS MOUNTING
# ==============================================================================

const MapPresetsScript = preload("res://scripts/world/map_presets.gd")

static func load_layout(world_node: Node3D, map_id: String) -> Dictionary:
	var normalized_map_id := MapPresetsScript.normalize_id(map_id)
	var empty_lanes: Array[Vector3] = []
	var data: Dictionary = {
		"map_layout": null,
		"beachhead_landing_lanes": empty_lanes,
		"bunker_origin_xz": Vector2.ZERO,
		"bunker_initial_yaw": PI if normalized_map_id == "BEACHHEAD" else 0.0,
		"bunker_anchor_y": 0.0,
		"auto_snap_bunker_to_terrain": true,
		"has_dual_aa_bunker": false,
		"dual_aa_origin_xz": Vector2.ZERO,
		"dual_aa_initial_yaw": 0.0,
		"dual_aa_anchor_y": 0.0,
		"has_flak88_bunker": false,
		"flak88_origin_xz": Vector2.ZERO,
		"flak88_initial_yaw": 0.0,
		"flak88_anchor_y": 0.0,
	}
	var preset: Dictionary = MapPresetsScript.get_preset(normalized_map_id)
	var layout_path := str(preset.get("layout_scene", ""))
	if layout_path.is_empty() or not ResourceLoader.exists(layout_path):
		return data
	var packed := load(layout_path) as PackedScene
	if packed == null:
		push_warning("[MapLayoutLoader] Map layout scene could not be loaded: " + layout_path)
		return data
	var layout := packed.instantiate() as Node3D
	if not is_instance_valid(layout):
		return data
	world_node.add_child(layout)
	data["map_layout"] = layout

	var lanes: Array[Vector3] = []
	if normalized_map_id == "BEACHHEAD" and layout.has_method("get_landing_lanes"):
		var lane_result: Variant = layout.call("get_landing_lanes")
		if lane_result is Array:
			for lane_value in lane_result:
				if lane_value is Vector3:
					lanes.append(lane_value)
	data["beachhead_landing_lanes"] = lanes

	var layout_anchor := layout.get_node_or_null("FlakBunkerAnchor") as Marker3D
	if not is_instance_valid(layout_anchor):
		layout_anchor = layout.get_node_or_null("BunkerAnchor") as Marker3D
	if is_instance_valid(layout_anchor):
		data["bunker_anchor_y"] = layout_anchor.global_position.y
	data["auto_snap_bunker_to_terrain"] = layout.get("auto_snap_bunker_to_terrain") == true
	if layout.has_method("get_bunker_xz"):
		data["bunker_origin_xz"] = layout.call("get_bunker_xz") as Vector2
	if layout.has_method("get_bunker_initial_yaw"):
		data["bunker_initial_yaw"] = float(layout.call("get_bunker_initial_yaw"))
	if layout.has_method("has_flak88_bunker") and layout.call("has_flak88_bunker") == true:
		data["has_flak88_bunker"] = true
		data["flak88_origin_xz"] = layout.call("get_flak88_bunker_xz") as Vector2
		data["flak88_initial_yaw"] = float(layout.call("get_flak88_bunker_initial_yaw"))
		var f88_pos: Vector3 = layout.call("get_flak88_bunker_world_position", null)
		data["flak88_anchor_y"] = f88_pos.y
	if layout.has_method("has_dual_aa_bunker") and layout.call("has_dual_aa_bunker") == true:
		data["has_dual_aa_bunker"] = true
		data["dual_aa_origin_xz"] = layout.call("get_dual_aa_bunker_xz") as Vector2
		data["dual_aa_initial_yaw"] = float(layout.call("get_dual_aa_bunker_initial_yaw"))
		var dual_pos: Vector3 = layout.call("get_dual_aa_bunker_world_position", null)
		data["dual_aa_anchor_y"] = dual_pos.y
	return data

static func mount_custom_props(map_layout: Node3D, env_builder: Node3D) -> void:
	if not is_instance_valid(map_layout) or not is_instance_valid(env_builder):
		return
	var props: Node3D = null
	if map_layout.has_method("get_custom_props_container"):
		props = map_layout.call("get_custom_props_container") as Node3D
	else:
		props = map_layout.get_node_or_null("CustomProps") as Node3D
	if is_instance_valid(props):
		_clear_layout_node_owners(props)
		props.reparent(env_builder, true)
		_set_world_cover_collision_layers(props)

static func _set_world_cover_collision_layers(node: Node) -> void:
	if node is CollisionObject3D:
		(node as CollisionObject3D).collision_layer = 1
	for child in node.get_children():
		_set_world_cover_collision_layers(child)

static func _clear_layout_node_owners(node: Node) -> void:
	node.owner = null
	for child in node.get_children():
		_clear_layout_node_owners(child)
