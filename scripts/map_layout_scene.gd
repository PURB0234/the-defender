@tool
extends Node3D
class_name MapLayoutScene

const EnvironmentBuilderScript = preload("res://scripts/environment_builder.gd")
const DayNightManagerScript = preload("res://scripts/day_night_manager.gd")
const GraphicsSettingsScript = preload("res://scripts/graphics_settings.gd")
const WeaponDataScript = preload("res://scripts/weapon_data.gd")
const WeaponMeshesScript = preload("res://scripts/weapon_meshes.gd")
const AssetLoaderScript = preload("res://scripts/asset_loader.gd")

const PREVIEW_ROOT_NAME: StringName = &"_TransientPreviewRoot"
const FLAK38_HIP_SIGHT_TARGET: Vector3 = Vector3(0.0, -0.15, -0.48)
const WEAPON_OPTIONS: Array[String] = [
	"M249 (LMG)", "Minigun", "Cannon", "Missile", "Mortar",
	"PDA Strike", "Dual Autocannon", "Flakvierling 38"
]

@export var map_preset_id: String = "BEACHHEAD":
	set(value):
		map_preset_id = value.strip_edges().to_upper()
		if _is_ready and Engine.is_editor_hint():
			_schedule_rebuild()

@export_enum("Day", "Dust", "Night")
var lighting_mode_index: int = 0:
	set(value):
		lighting_mode_index = clampi(value, 0, 2)
		if _is_ready and Engine.is_editor_hint():
			_schedule_rebuild()

@export var show_weapon_preview: bool = true:
	set(value):
		show_weapon_preview = value
		if _is_ready and Engine.is_editor_hint():
			_schedule_rebuild()

@export_enum("M249 (LMG)", "Minigun", "Cannon", "Missile", "Mortar", "PDA Strike", "Dual Autocannon", "Flakvierling 38")
var preview_weapon_index: int = 7:
	set(value):
		preview_weapon_index = clampi(value, 0, WEAPON_OPTIONS.size() - 1)
		if _is_ready and Engine.is_editor_hint():
			_schedule_rebuild()

@export_range(-180.0, 180.0, 1.0)
var preview_turret_yaw_deg: float = 0.0:
	set(value):
		preview_turret_yaw_deg = clampf(value, -180.0, 180.0)
		if _is_ready and Engine.is_editor_hint():
			_update_weapon_angles()

@export_range(-15.0, 75.0, 1.0)
var preview_turret_pitch_deg: float = 8.0:
	set(value):
		preview_turret_pitch_deg = clampf(value, -15.0, 75.0)
		if _is_ready and Engine.is_editor_hint():
			_update_weapon_angles()

@export var auto_snap_bunker_to_terrain: bool = true:
	set(value):
		auto_snap_bunker_to_terrain = value
		if _is_ready and Engine.is_editor_hint():
			_schedule_rebuild()

@export_tool_button("Rebuild Map Preview")
var rebuild_map_preview_button: Callable = _rebuild_preview

var _is_ready: bool = false
var _rebuild_queued: bool = false
var _is_rebuilding: bool = false
var _transient_root: Node3D
var _preview_weapon_root: Node3D
var _yaw_pivot: Node3D
var _pitch_pivot: Node3D
var _terrain: Node3D
var _last_anchor_transform: Transform3D
var _drag_pending: bool = false
var _drag_idle_time: float = 0.0

func _ready() -> void:
	if not Engine.is_editor_hint():
		_clear_preview()
		set_process(false)
		return
	_is_ready = true
	set_process(true)
	call_deferred("_rebuild_preview")

func _exit_tree() -> void:
	_is_ready = false
	_clear_preview()

func _process(delta: float) -> void:
	if not Engine.is_editor_hint() or not _is_ready:
		return
	var anchor := get_node_or_null("BunkerAnchor") as Marker3D
	if not is_instance_valid(anchor):
		return
	if anchor.transform != _last_anchor_transform:
		_last_anchor_transform = anchor.transform
		_drag_pending = true
		_drag_idle_time = 0.0
		_update_preview_anchor_position()
	elif _drag_pending:
		_drag_idle_time += delta
		if _drag_idle_time >= 0.35:
			_drag_pending = false
			_rebuild_preview()

func _schedule_rebuild() -> void:
	if not _is_ready or not Engine.is_editor_hint() or not is_inside_tree() or _rebuild_queued:
		return
	_rebuild_queued = true
	call_deferred("_rebuild_preview")

func _rebuild_preview() -> void:
	_rebuild_queued = false
	if not _is_ready or not Engine.is_editor_hint() or not is_inside_tree() or _is_rebuilding:
		return
	_is_rebuilding = true
	_clear_preview()
	var preview_root := Node3D.new()
	preview_root.name = PREVIEW_ROOT_NAME
	preview_root.owner = null
	add_child(preview_root)
	_transient_root = preview_root

	var builder := EnvironmentBuilderScript.new() as Node3D
	builder.name = "LayoutPreviewEnvironment"
	builder.set("graphics_quality", "MEDIUM")
	preview_root.add_child(builder)
	builder.call("build_arena", map_preset_id, get_bunker_xz())
	GraphicsSettingsScript.apply("MEDIUM", builder)
	var day_manager := DayNightManagerScript.new() as Node
	day_manager.name = "LayoutPreviewDayNight"
	preview_root.add_child(day_manager)
	var lighting_modes: Array[String] = ["DAY", "DUSK", "NIGHT"]
	day_manager.call("setup", builder, lighting_modes[clampi(lighting_mode_index, 0, 2)])
	_terrain = builder.get("terrain") as Node3D

	if is_instance_valid(_terrain) and auto_snap_bunker_to_terrain:
		var anchor := get_node_or_null("BunkerAnchor") as Marker3D
		if is_instance_valid(anchor):
			anchor.position.y = float(_terrain.call("get_terrain_height", anchor.global_position.x, anchor.global_position.z))

	if show_weapon_preview:
		_build_weapon_preview(preview_root)
	_clear_generated_owners(preview_root)
	var anchor_after := get_node_or_null("BunkerAnchor") as Marker3D
	if is_instance_valid(anchor_after):
		_last_anchor_transform = anchor_after.transform
	_is_rebuilding = false

func _build_weapon_preview(parent: Node3D) -> void:
	var anchor := get_node_or_null("BunkerAnchor") as Marker3D
	if not is_instance_valid(anchor) or not is_instance_valid(_terrain):
		return
	var xz := get_bunker_xz()
	var ground_y := float(_terrain.call("get_terrain_height", xz.x, xz.y))
	var bunker_base_y := ground_y if auto_snap_bunker_to_terrain else anchor.global_position.y
	var rig := Node3D.new()
	rig.name = "LiveBunkerWeaponPreview"
	rig.position = Vector3(xz.x, bunker_base_y + 1.85, xz.y)
	rig.rotation.y = anchor.global_rotation.y
	parent.add_child(rig)
	_preview_weapon_root = rig

	_yaw_pivot = Node3D.new()
	_yaw_pivot.name = "TurretYawPivot"
	rig.add_child(_yaw_pivot)
	_pitch_pivot = Node3D.new()
	_pitch_pivot.name = "TurretPitchPivot"
	_yaw_pivot.add_child(_pitch_pivot)
	var mount := Node3D.new()
	mount.name = "RuntimeWeaponMount"
	_pitch_pivot.add_child(mount)

	var weapons: Array[Dictionary] = WeaponDataScript.get_weapons()
	if weapons.is_empty():
		return
	var weapon: Dictionary = weapons[clampi(preview_weapon_index, 0, weapons.size() - 1)]
	var weapon_id := str(weapon.get("id", ""))
	var model_root := Node3D.new()
	model_root.name = "Viewmodel_" + weapon_id
	mount.add_child(model_root)
	var mount_pos := _runtime_mount_position(weapon_id)
	if AssetLoaderScript.try_add_model(model_root, "weapons", weapon_id, 1.0):
		if weapon_id == "flakvierling_38":
			var sight := model_root.find_child("AASightPoint", true, false) as Node3D
			if is_instance_valid(sight):
				mount_pos = FLAK38_HIP_SIGHT_TARGET - _node_local_position(model_root, sight)
	else:
		var parts: Dictionary = WeaponMeshesScript.build_weapon(model_root, weapon_id)
		mount_pos = parts.get("viewmodel_offset", mount_pos)
	mount.position = mount_pos
	_update_weapon_angles()
	_clear_generated_owners(rig)

func _runtime_mount_position(weapon_id: String) -> Vector3:
	match weapon_id:
		"mortar": return Vector3(0.42, -0.40, -0.74)
		"dual_autocannon": return Vector3(0.0, -0.40, -0.74)
		"flakvierling_38": return Vector3(0.0, -0.43, -0.84)
		"minigun": return Vector3(0.0, -0.45, -0.78)
		"cannon": return Vector3(0.0, -0.46, -0.80)
		_: return Vector3(0.40, -0.33, -0.66)

func _node_local_position(root: Node3D, node: Node3D) -> Vector3:
	var relative := Transform3D.IDENTITY
	var cursor: Node = node
	while cursor != null and cursor != root:
		if cursor is Node3D:
			relative = (cursor as Node3D).transform * relative
		cursor = cursor.get_parent()
	return relative.origin

func _update_weapon_angles() -> void:
	if not Engine.is_editor_hint() or not is_instance_valid(_yaw_pivot) or not is_instance_valid(_pitch_pivot):
		return
	_yaw_pivot.rotation.y = deg_to_rad(preview_turret_yaw_deg)
	_pitch_pivot.rotation.x = deg_to_rad(preview_turret_pitch_deg)

func _update_preview_anchor_position() -> void:
	if not is_instance_valid(_preview_weapon_root):
		return
	var anchor := get_node_or_null("BunkerAnchor") as Marker3D
	if not is_instance_valid(anchor):
		return
	var ground_y := anchor.global_position.y
	if auto_snap_bunker_to_terrain and is_instance_valid(_terrain) and _terrain.has_method("get_terrain_height"):
		ground_y = float(_terrain.call("get_terrain_height", anchor.global_position.x, anchor.global_position.z))
	_preview_weapon_root.global_position = Vector3(anchor.global_position.x, ground_y + 1.85, anchor.global_position.z)
	_preview_weapon_root.rotation.y = anchor.global_rotation.y

func _clear_preview() -> void:
	_preview_weapon_root = null
	_yaw_pivot = null
	_pitch_pivot = null
	_terrain = null
	if is_instance_valid(_transient_root):
		var old_root := _transient_root
		_transient_root = null
		if old_root.get_parent() != null:
			old_root.get_parent().remove_child(old_root)
		old_root.free()
	var existing := get_node_or_null(NodePath(String(PREVIEW_ROOT_NAME)))
	if is_instance_valid(existing):
		remove_child(existing)
		existing.free()

func _clear_generated_owners(node: Node) -> void:
	node.owner = null
	for child in node.get_children():
		_clear_generated_owners(child)

func get_bunker_xz() -> Vector2:
	var anchor := get_node_or_null("BunkerAnchor") as Marker3D
	if not is_instance_valid(anchor):
		return Vector2.ZERO
	return Vector2(anchor.global_position.x, anchor.global_position.z)

func get_bunker_world_position(terrain_ref: Node) -> Vector3:
	var anchor := get_node_or_null("BunkerAnchor") as Marker3D
	if not is_instance_valid(anchor):
		return Vector3.ZERO
	var result := anchor.global_position
	if auto_snap_bunker_to_terrain and is_instance_valid(terrain_ref) and terrain_ref.has_method("get_terrain_height"):
		result.y = float(terrain_ref.call("get_terrain_height", result.x, result.z))
	return result

func get_bunker_initial_yaw() -> float:
	var anchor := get_node_or_null("BunkerAnchor") as Marker3D
	return anchor.global_rotation.y if is_instance_valid(anchor) else 0.0

func get_custom_props_container() -> Node3D:
	return get_node_or_null("CustomProps") as Node3D
