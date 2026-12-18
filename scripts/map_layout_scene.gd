@tool
extends Node3D
class_name MapLayoutScene

const EnvironmentBuilderScript = preload("res://scripts/environment_builder.gd")
const MapPresetsScript = preload("res://scripts/map_presets.gd")
const DayNightManagerScript = preload("res://scripts/day_night_manager.gd")
const GraphicsSettingsScript = preload("res://scripts/graphics_settings.gd")
const WeaponDataScript = preload("res://scripts/weapon_data.gd")
const WeaponMeshesScript = preload("res://scripts/weapon_meshes.gd")
const AssetLoaderScript = preload("res://scripts/asset_loader.gd")

const PREVIEW_ROOT_NAME: StringName = &"_TransientPreviewRoot"
const FLAK38_HIP_SIGHT_TARGET: Vector3 = Vector3(0.0, -0.15, -0.48)
const WEAPON_OPTIONS: Array[String] = [
	"M249 (LMG)", "Minigun", "Cannon", "Missile", "Mortar",
	"PDA Strike", "Dual Autocannon", "Flakvierling 38", "Flak 88 Station"
]

@export var preview_enabled: bool = true:
	set(value):
		preview_enabled = value
		if _is_ready and Engine.is_editor_hint():
			if preview_enabled:
				_preview_rebuild_failed = false
				_schedule_rebuild()
			else:
				_clear_preview()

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

@export_enum("M249 (LMG)", "Minigun", "Cannon", "Missile", "Mortar", "PDA Strike", "Dual Autocannon", "Flakvierling 38", "Flak 88 Station")
var preview_weapon_index: int = 8:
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
var _preview_root: Node3D
var _preview_rebuild_failed: bool = false
var _preview_weapon_root: Node3D
var _flak88_emplacement_preview: Node3D
var _yaw_pivot: Node3D
var _pitch_pivot: Node3D
var _flak_elevation_pivot: Node3D
var _flak88_preview: bool = false
var _flak88_turret_base_rotation: Vector3 = Vector3.ZERO
var _flak88_elevation_base_rotation: Vector3 = Vector3.ZERO
var _terrain: Node3D
var _last_anchor_transform: Transform3D
var _last_dual_anchor_transform: Transform3D
var _last_flak88_anchor_transform: Transform3D
var _drag_pending: bool = false
var _dual_drag_pending: bool = false
var _flak88_drag_pending: bool = false
var _drag_idle_time: float = 0.0
var _dual_drag_idle_time: float = 0.0
var _flak88_drag_idle_time: float = 0.0

func _ready() -> void:
	if not Engine.is_editor_hint():
		_clear_preview()
		set_process(false)
		return
	_is_ready = true
	set_process(true)
	_rebuild_queued = true
	call_deferred("_rebuild_preview")

func _exit_tree() -> void:
	_is_ready = false
	_clear_preview()

func _process(delta: float) -> void:
	if not Engine.is_editor_hint() or not preview_enabled:
		return

	# @tool scripts can be reloaded after external edits without another _ready().
	# Restore the editor lifecycle and rebuild a lost transient preview exactly once.
	if not _is_ready:
		_is_ready = true
		_rebuild_queued = false
		_is_rebuilding = false
		set_process(true)

	if not preview_enabled:
		return
	var preview_missing := (
		not is_instance_valid(_preview_root)
		or _preview_root.get_child_count() == 0
	)
	if preview_missing and not _is_rebuilding and not _rebuild_queued and not _preview_rebuild_failed:
		_rebuild_queued = true
		call_deferred("_rebuild_preview")
		return

	var dual_anchor := get_node_or_null("DualAABunkerAnchor") as Marker3D
	if is_instance_valid(dual_anchor):
		if dual_anchor.transform != _last_dual_anchor_transform:
			_last_dual_anchor_transform = dual_anchor.transform
			_dual_drag_pending = true
			_dual_drag_idle_time = 0.0
			_update_dual_aa_preview_position()
		elif _dual_drag_pending:
			_dual_drag_idle_time += delta
			if _dual_drag_idle_time >= 0.35:
				_dual_drag_pending = false
				_schedule_rebuild()
	var flak88_anchor := get_node_or_null("Flak88BunkerAnchor") as Marker3D
	if map_preset_id.strip_edges().to_upper() == "BEACHHEAD" and is_instance_valid(flak88_anchor):
		if flak88_anchor.transform != _last_flak88_anchor_transform:
			_last_flak88_anchor_transform = flak88_anchor.transform
			_flak88_drag_pending = true
			_flak88_drag_idle_time = 0.0
			_update_flak88_preview_position()
		elif _flak88_drag_pending:
			_flak88_drag_idle_time += delta
			if _flak88_drag_idle_time >= 0.35:
				_flak88_drag_pending = false
				_schedule_rebuild()
	var anchor := _get_flak_anchor()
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
			_schedule_rebuild()

func _schedule_rebuild() -> void:
	if not _is_ready or not Engine.is_editor_hint() or not is_inside_tree() or _rebuild_queued:
		return
	_rebuild_queued = true
	call_deferred("_rebuild_preview")

func _rebuild_preview() -> void:
	_rebuild_queued = false
	if not Engine.is_editor_hint() or not preview_enabled or not is_inside_tree() or _is_rebuilding:
		return
	_is_ready = true
	_preview_rebuild_failed = false
	_is_rebuilding = true
	_drag_pending = false
	_dual_drag_pending = false
	_flak88_drag_pending = false
	_drag_idle_time = 0.0
	_dual_drag_idle_time = 0.0
	_flak88_drag_idle_time = 0.0
	AssetLoaderScript.clear_runtime_caches()
	_clear_preview()

	var preset_id := map_preset_id.strip_edges().to_upper()
	if not MapPresetsScript.MAP_ORDER.has(preset_id):
		_fail_preview_rebuild("preset lookup", "unknown map_preset_id '%s'" % map_preset_id)
		return
	var preset: Dictionary = MapPresetsScript.get_preset(preset_id)
	if preset.is_empty() or str(preset.get("id", "")) != preset_id:
		_fail_preview_rebuild("preset lookup", "preset '%s' returned empty or mismatched data" % preset_id)
		return

	var preview_root := Node3D.new()
	preview_root.name = PREVIEW_ROOT_NAME
	preview_root.owner = null
	add_child(preview_root)
	_preview_root = preview_root

	var builder := EnvironmentBuilderScript.new() as Node3D
	if not is_instance_valid(builder):
		_fail_preview_rebuild("environment creation", "EnvironmentBuilder could not be instantiated")
		return
	builder.name = "LayoutPreviewEnvironment"
	builder.set("graphics_quality", "MEDIUM")
	preview_root.add_child(builder)
	if not builder.has_method("build_arena"):
		_fail_preview_rebuild("environment build", "EnvironmentBuilder is missing build_arena(String, Vector2)")
		return
	var extra_pads: Array[Vector2] = []
	var extra_pad_ground_y: Array[float] = []
	var extra_pad_yaw: Array[float] = []
	if has_dual_aa_bunker():
		extra_pads.append(get_dual_aa_bunker_xz())
		var dual_anchor_for_build := get_node_or_null("DualAABunkerAnchor") as Marker3D
		extra_pad_ground_y.append(dual_anchor_for_build.global_position.y if is_instance_valid(dual_anchor_for_build) else 0.0)
		extra_pad_yaw.append(get_dual_aa_bunker_initial_yaw())
	var main_anchor_for_build := _get_flak_anchor()
	var main_anchor_y: float = main_anchor_for_build.global_position.y if is_instance_valid(main_anchor_for_build) else 0.0
	var terrain_instance: Node3D = get_terrain_instance() if preset_id == "BEACHHEAD" else null
	builder.call("build_arena", preset_id, get_bunker_xz(), extra_pads, Vector2(-99999.0, -99999.0), terrain_instance, main_anchor_y, auto_snap_bunker_to_terrain, extra_pad_ground_y, extra_pad_yaw)
	GraphicsSettingsScript.apply("MEDIUM", builder)

	_terrain = builder.get("terrain") as Node3D
	if not is_instance_valid(_terrain):
		_fail_preview_rebuild("terrain build", "preset '%s' did not create TerrainSystem" % preset_id)
		return
	var terrain_mesh := _terrain.get_node_or_null("ClassicTerrainMesh") as MeshInstance3D
	var has_terrain_geometry: bool = is_instance_valid(terrain_mesh) and terrain_mesh.mesh != null
	if preset_id == "BEACHHEAD" and is_instance_valid(get_terrain_instance()):
		has_terrain_geometry = true
	if not has_terrain_geometry:
		_fail_preview_rebuild("terrain mesh", "preset '%s' has no valid terrain geometry" % preset_id)
		return
	var world_env := builder.get_node_or_null("WorldEnvironment") as WorldEnvironment
	if not is_instance_valid(world_env) or world_env.environment == null:
		_fail_preview_rebuild("environment lighting", "preset '%s' has no configured WorldEnvironment" % preset_id)
		return
	if not is_instance_valid(builder.get_node_or_null("Sun")):
		_fail_preview_rebuild("environment lighting", "preset '%s' has no Sun light" % preset_id)
		return
	var bunker_floor := builder.get_node_or_null("BunkerFloor")
	var bunker_floor_mesh := bunker_floor.find_child("*", true, false) as MeshInstance3D if is_instance_valid(bunker_floor) else null
	if not is_instance_valid(bunker_floor_mesh) or bunker_floor_mesh.mesh == null:
		_fail_preview_rebuild("bunker geometry", "preset '%s' has no renderable BunkerFloor mesh" % preset_id)
		return

	var day_manager := DayNightManagerScript.new() as Node
	if not is_instance_valid(day_manager):
		_fail_preview_rebuild("day/night setup", "DayNightManager could not be instantiated")
		return
	day_manager.name = "LayoutPreviewDayNight"
	preview_root.add_child(day_manager)
	day_manager.call("setup", builder, ["DAY", "DUSK", "NIGHT"][clampi(lighting_mode_index, 0, 2)])

	if has_dual_aa_bunker():
		_build_dual_aa_weapon_preview(preview_root)

	if show_weapon_preview and preset_id == "BEACHHEAD" and has_flak88_bunker():
		if not _build_flak88_emplacement_preview(preview_root):
			_fail_preview_rebuild("Flak 88 emplacement preview", "could not create visible Flak 88 model at Flak88BunkerAnchor")
			return

	if show_weapon_preview and not _build_weapon_preview(preview_root):
		_fail_preview_rebuild("bunker/weapon preview", "preset '%s' could not create the selected weapon preview" % preset_id)
		return

	_clear_generated_owners(preview_root)
	var anchor_after := _get_flak_anchor()
	if is_instance_valid(anchor_after):
		_last_anchor_transform = anchor_after.transform
	var dual_anchor_after := get_node_or_null("DualAABunkerAnchor") as Marker3D
	if is_instance_valid(dual_anchor_after):
		_last_dual_anchor_transform = dual_anchor_after.transform
	var flak88_anchor_after := get_node_or_null("Flak88BunkerAnchor") as Marker3D
	if is_instance_valid(flak88_anchor_after):
		_last_flak88_anchor_transform = flak88_anchor_after.transform

	var geometry_counts := _count_preview_geometry(preview_root)
	var mesh_count: int = int(geometry_counts[0])
	var multimesh_count: int = int(geometry_counts[1])
	if mesh_count <= 0:
		_fail_preview_rebuild("geometry validation", "preset '%s' generated zero mesh instances" % preset_id)
		return
	if show_weapon_preview:
		if not is_instance_valid(_preview_weapon_root):
			_fail_preview_rebuild("bunker/weapon preview", "preset '%s' is missing LiveBunkerWeaponPreview" % preset_id)
			return
		var weapon_counts := _count_preview_geometry(_preview_weapon_root)
		if int(weapon_counts[0]) <= 0:
			_fail_preview_rebuild("bunker/weapon preview", "preset '%s' created a weapon rig without renderable meshes" % preset_id)
			return

	_is_rebuilding = false
	print("[MapLayoutScene] Built %s | bunker=%s meshes=%d multimeshes=%d" % [
		preset_id, str(get_bunker_xz()), mesh_count, multimesh_count
	])


func _fail_preview_rebuild(step: String, detail: String) -> void:
	push_error("[MapLayoutScene] Preview failed for preset '%s' at %s: %s" % [map_preset_id, step, detail])
	_preview_rebuild_failed = true
	_is_rebuilding = false


func _count_preview_geometry(node: Node) -> Array[int]:
	var mesh_count := 0
	var multimesh_count := 0
	if node is MeshInstance3D:
		var mesh_instance := node as MeshInstance3D
		if mesh_instance.mesh != null:
			mesh_count += 1
	elif node is MultiMeshInstance3D:
		var multimesh_instance := node as MultiMeshInstance3D
		if multimesh_instance.multimesh != null and multimesh_instance.multimesh.mesh != null:
			mesh_count += 1
			multimesh_count += 1
	for child in node.get_children():
		var child_counts := _count_preview_geometry(child)
		mesh_count += child_counts[0]
		multimesh_count += child_counts[1]
	var counts: Array[int] = [mesh_count, multimesh_count]
	return counts


func _force_preview_model_visible(model_root: Node3D) -> int:
	if not is_instance_valid(model_root):
		return 0
	model_root.visible = true
	var node3d_list: Array[Node] = model_root.find_children("*", "Node3D", true, false)
	for node in node3d_list:
		var visual_node := node as Node3D
		if is_instance_valid(visual_node):
			visual_node.visible = true
	var mesh_nodes: Array[Node] = model_root.find_children("*", "MeshInstance3D", true, false)
	var visible_mesh_count: int = 0
	for node in mesh_nodes:
		var mesh_instance := node as MeshInstance3D
		if not is_instance_valid(mesh_instance) or mesh_instance.mesh == null:
			continue
		mesh_instance.visible = true
		mesh_instance.layers = 1
		mesh_instance.extra_cull_margin = 100.0
		mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		visible_mesh_count += 1
	return visible_mesh_count


func _build_flak88_emplacement_preview(parent: Node3D) -> bool:
	var flak88_anchor := get_node_or_null("Flak88BunkerAnchor") as Marker3D
	var builder := parent.get_node_or_null("LayoutPreviewEnvironment") as Node3D
	if not is_instance_valid(flak88_anchor) or not is_instance_valid(builder) or not builder.has_method("build_flak88_emplacement"):
		push_error("[MapLayoutScene] Cannot build Flak 88 preview: anchor or EnvironmentBuilder method is missing.")
		return false
	var flak88_position := Vector3(flak88_anchor.global_position.x, _resolve_anchor_ground_y(flak88_anchor), flak88_anchor.global_position.z)
	var emplacement := builder.call("build_flak88_emplacement", flak88_position, flak88_anchor.global_rotation.y) as Node3D
	if not is_instance_valid(emplacement):
		push_error("[MapLayoutScene] EnvironmentBuilder returned no Flak 88 emplacement.")
		return false

	# build_flak88_emplacement() is called on a nested preview builder, while
	# flak88_position is already in world space. Re-apply the anchor transform
	# globally after the emplacement has been parented so a transformed map
	# root / preview root cannot offset the entire GLB outside the editor view.
	emplacement.global_position = flak88_position
	emplacement.global_rotation = Vector3(0.0, flak88_anchor.global_rotation.y, 0.0)
	emplacement.visible = true
	emplacement.name = "Flak88IndependentBunkerPreview"
	_flak88_emplacement_preview = emplacement
	var model_root := emplacement.get_node_or_null("Flak88WeaponMount/Flak88ModelRoot") as Node3D
	if not is_instance_valid(model_root):
		push_error("[MapLayoutScene] Flak 88 emplacement exists but Flak88ModelRoot is missing.")
		return false
	var visible_mesh_count: int = _force_preview_model_visible(model_root)
	if visible_mesh_count < 5:
		push_error("[MapLayoutScene] Flak 88 GLB preview has only %d visible mesh instances; expected at least 5 from flak_88.glb." % visible_mesh_count)
		return false
	print("[MapLayoutScene] Flak 88 preview loaded: %d visible GLB meshes at %s." % [visible_mesh_count, str(flak88_position)])
	_clear_generated_owners(emplacement)
	return true


func _configure_flak88_weapon_preview() -> bool:
	if not is_instance_valid(_flak88_emplacement_preview):
		return false
	var model_root := _flak88_emplacement_preview.get_node_or_null("Flak88WeaponMount/Flak88ModelRoot") as Node3D
	if not is_instance_valid(model_root):
		return false
	var turret := model_root.find_child("Turret_Pivot", true, false) as Node3D
	var elevation := model_root.find_child("Gun_Elevation_Pivot", true, false) as Node3D
	if not is_instance_valid(turret) or not is_instance_valid(elevation):
		push_error("[MapLayoutScene] flak_88.glb is missing Turret_Pivot or Gun_Elevation_Pivot.")
		return false
	_preview_weapon_root = _flak88_emplacement_preview
	_flak88_preview = true
	_yaw_pivot = turret
	_pitch_pivot = elevation
	_flak_elevation_pivot = elevation
	_flak88_turret_base_rotation = turret.rotation
	_flak88_elevation_base_rotation = elevation.rotation
	_update_weapon_angles()
	return true


func _build_weapon_preview(parent: Node3D) -> bool:
	if not is_instance_valid(_terrain):
		return false
	if preview_weapon_index == WEAPON_OPTIONS.size() - 1 and map_preset_id.strip_edges().to_upper() == "BEACHHEAD":
		return _configure_flak88_weapon_preview()

	var anchor := _get_flak_anchor()
	if not is_instance_valid(anchor):
		return false
	var xz := get_bunker_xz()
	var bunker_base_y := _resolve_anchor_ground_y(anchor)
	var rig := Node3D.new()
	rig.name = "LiveBunkerWeaponPreview"
	rig.position = Vector3(xz.x, bunker_base_y + 1.85, xz.y)
	rig.rotation.y = anchor.global_rotation.y
	parent.add_child(rig)
	_preview_weapon_root = rig

	if preview_weapon_index == WEAPON_OPTIONS.size() - 1:
		rig.position.y = bunker_base_y
		var flak88_model_root := Node3D.new()
		flak88_model_root.name = "Flak88StationModelPreview"
		flak88_model_root.position.y = 0.42
		rig.add_child(flak88_model_root)
		if not AssetLoaderScript.try_add_model(flak88_model_root, "weapons", "flak_88", 1.0):
			push_warning("[MapLayoutScene] Could not load flak_88.glb for the Flak 88 editor preview.")
			return false
		var turret := flak88_model_root.find_child("Turret_Pivot", true, false) as Node3D
		var elevation := flak88_model_root.find_child("Gun_Elevation_Pivot", true, false) as Node3D
		if not is_instance_valid(turret) or not is_instance_valid(elevation):
			return false
		_flak88_preview = true
		_yaw_pivot = turret
		_pitch_pivot = elevation
		_flak_elevation_pivot = elevation
		_flak88_turret_base_rotation = turret.rotation
		_flak88_elevation_base_rotation = elevation.rotation
		_update_weapon_angles()
		_clear_generated_owners(rig)
		return true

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
		return false
	var weapon: Dictionary = weapons[clampi(preview_weapon_index, 0, weapons.size() - 1)]
	var weapon_id := str(weapon.get("id", ""))
	var model_root := Node3D.new()
	model_root.name = "Viewmodel_" + weapon_id
	mount.add_child(model_root)
	var mount_pos := _runtime_mount_position(weapon_id)
	if AssetLoaderScript.try_add_model(model_root, "weapons", weapon_id, 1.0):
		if weapon_id == "flakvierling_38":
			AssetLoaderScript.set_flakvierling_first_person_mode(model_root, false)
			_flak_elevation_pivot = model_root.find_child("Elevation_Pivot", true, false) as Node3D
			if is_instance_valid(_flak_elevation_pivot):
				mount.reparent(_yaw_pivot, true)
			var sight := model_root.find_child("AASightPoint", true, false) as Node3D
			if is_instance_valid(sight):
				mount_pos = FLAK38_HIP_SIGHT_TARGET - _node_local_position(model_root, sight)
	else:
		var parts: Dictionary = WeaponMeshesScript.build_weapon(model_root, weapon_id)
		mount_pos = parts.get("viewmodel_offset", mount_pos)
	mount.position = mount_pos
	_update_weapon_angles()
	_clear_generated_owners(rig)
	return true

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
	if _flak88_preview:
		_yaw_pivot.rotation = _flak88_turret_base_rotation + Vector3(0.0, deg_to_rad(preview_turret_yaw_deg), 0.0)
		_flak_elevation_pivot.rotation = _flak88_elevation_base_rotation + Vector3(deg_to_rad(preview_turret_pitch_deg), 0.0, 0.0)
	else:
		_yaw_pivot.rotation.y = deg_to_rad(preview_turret_yaw_deg)
		if is_instance_valid(_flak_elevation_pivot):
			_flak_elevation_pivot.rotation.x = deg_to_rad(preview_turret_pitch_deg)
		else:
			_pitch_pivot.rotation.x = deg_to_rad(preview_turret_pitch_deg)

func _resolve_anchor_ground_y(anchor: Node3D) -> float:
	if not is_instance_valid(anchor):
		return 0.0
	if auto_snap_bunker_to_terrain and is_instance_valid(_terrain) and _terrain.has_method("get_terrain_height"):
		return float(_terrain.call("get_terrain_height", anchor.global_position.x, anchor.global_position.z))
	return anchor.global_position.y


func _update_preview_anchor_position() -> void:
	var anchor := _get_flak_anchor()
	if not is_instance_valid(anchor):
		return
	var ground_y := _resolve_anchor_ground_y(anchor)
	var bunker_floor := _preview_root.find_child("BunkerFloor", true, false) as Node3D if is_instance_valid(_preview_root) else null
	if is_instance_valid(bunker_floor):
		bunker_floor.global_position = Vector3(anchor.global_position.x, ground_y, anchor.global_position.z)
		bunker_floor.global_rotation.y = anchor.global_rotation.y
	if not is_instance_valid(_preview_weapon_root):
		return
	var use_independent_flak88: bool = _flak88_preview and map_preset_id.strip_edges().to_upper() == "BEACHHEAD"
	var weapon_anchor: Marker3D
	if use_independent_flak88:
		weapon_anchor = get_node_or_null("Flak88BunkerAnchor") as Marker3D
	else:
		weapon_anchor = anchor
	if not is_instance_valid(weapon_anchor):
		return
	var weapon_ground_y := _resolve_anchor_ground_y(weapon_anchor)
	var height_offset: float = 0.0 if _flak88_preview else 1.85
	_preview_weapon_root.global_position = Vector3(weapon_anchor.global_position.x, weapon_ground_y + height_offset, weapon_anchor.global_position.z)
	_preview_weapon_root.global_rotation.y = weapon_anchor.global_rotation.y


func _update_flak88_preview_position() -> void:
	if map_preset_id.strip_edges().to_upper() != "BEACHHEAD" or not is_instance_valid(_flak88_emplacement_preview):
		return
	var anchor := get_node_or_null("Flak88BunkerAnchor") as Marker3D
	if not is_instance_valid(anchor):
		return
	_flak88_emplacement_preview.global_position = Vector3(anchor.global_position.x, _resolve_anchor_ground_y(anchor), anchor.global_position.z)
	_flak88_emplacement_preview.global_rotation.y = anchor.global_rotation.y

func _clear_preview() -> void:
	_preview_weapon_root = null
	_flak88_emplacement_preview = null
	_yaw_pivot = null
	_pitch_pivot = null
	_flak_elevation_pivot = null
	_flak88_preview = false
	_flak88_turret_base_rotation = Vector3.ZERO
	_flak88_elevation_base_rotation = Vector3.ZERO
	_terrain = null
	if is_instance_valid(_preview_root):
		var old_root := _preview_root
		_preview_root = null
		if old_root.get_parent() != null:
			old_root.get_parent().remove_child(old_root)
		old_root.free()

	# The cached script field can be reset by an external @tool reload.
	var orphaned_root := get_node_or_null("_TransientPreviewRoot")
	if is_instance_valid(orphaned_root):
		remove_child(orphaned_root)
		orphaned_root.free()
	_preview_root = null

func _clear_generated_owners(node: Node) -> void:
	node.owner = null
	for child in node.get_children():
		_clear_generated_owners(child)


func has_dual_aa_bunker() -> bool:
	return is_instance_valid(get_node_or_null("DualAABunkerAnchor"))

func get_dual_aa_bunker_xz() -> Vector2:
	var anchor := get_node_or_null("DualAABunkerAnchor") as Marker3D
	return Vector2(anchor.global_position.x, anchor.global_position.z) if is_instance_valid(anchor) else Vector2.ZERO

func get_dual_aa_bunker_world_position(terrain_ref: Node) -> Vector3:
	var anchor := get_node_or_null("DualAABunkerAnchor") as Marker3D
	if not is_instance_valid(anchor):
		return Vector3.ZERO
	var result := anchor.global_position
	if auto_snap_bunker_to_terrain and is_instance_valid(terrain_ref) and terrain_ref.has_method("get_terrain_height"):
		result.y = float(terrain_ref.call("get_terrain_height", result.x, result.z))
	return result

func get_dual_aa_bunker_initial_yaw() -> float:
	var anchor := get_node_or_null("DualAABunkerAnchor") as Marker3D
	return anchor.global_rotation.y if is_instance_valid(anchor) else 0.0

func _build_dual_aa_weapon_preview(parent: Node3D) -> void:
	var anchor := get_node_or_null("DualAABunkerAnchor") as Marker3D
	if not is_instance_valid(anchor):
		return
	var rig := Node3D.new()
	rig.name = "DualAABunkerWeaponPreview"
	rig.position = Vector3(anchor.global_position.x, _resolve_anchor_ground_y(anchor) + EnvironmentBuilderScript.DUAL_AA_WEAPON_MOUNT_Y, anchor.global_position.z)
	rig.rotation.y = anchor.global_rotation.y
	parent.add_child(rig)
	var yaw := Node3D.new()
	yaw.name = "TurretYawPivot"
	rig.add_child(yaw)
	var pitch := Node3D.new()
	pitch.name = "TurretPitchPivot"
	yaw.add_child(pitch)
	var model := Node3D.new()
	model.name = "DualAutocannonModel"
	pitch.add_child(model)
	if not AssetLoaderScript.try_add_model(model, "weapons", "dual_autocannon", 1.0):
		WeaponMeshesScript.build_weapon(model, "dual_autocannon")
	_clear_generated_owners(rig)

func _update_dual_aa_preview_position() -> void:
	var anchor := get_node_or_null("DualAABunkerAnchor") as Marker3D
	if not is_instance_valid(anchor) or not is_instance_valid(_preview_root):
		return
	var tower := _preview_root.find_child("DualAABunkerTower", true, false) as Node3D
	if is_instance_valid(tower):
		var ground_y := _resolve_anchor_ground_y(anchor)
		tower.global_position = Vector3(anchor.global_position.x, ground_y, anchor.global_position.z)
		if map_preset_id.strip_edges().to_upper() == "BEACHHEAD":
			tower.global_rotation.y = anchor.global_rotation.y
	var weapon := _preview_root.find_child("DualAABunkerWeaponPreview", true, false) as Node3D
	if is_instance_valid(weapon):
		var weapon_ground_y := _resolve_anchor_ground_y(anchor)
		weapon.global_position = Vector3(anchor.global_position.x, weapon_ground_y + EnvironmentBuilderScript.DUAL_AA_WEAPON_MOUNT_Y, anchor.global_position.z)
		weapon.global_rotation.y = anchor.global_rotation.y

func has_flak88_bunker() -> bool:
	return is_instance_valid(get_node_or_null("Flak88BunkerAnchor"))

func get_flak88_bunker_xz() -> Vector2:
	var anchor := get_node_or_null("Flak88BunkerAnchor") as Marker3D
	return Vector2(anchor.global_position.x, anchor.global_position.z) if is_instance_valid(anchor) else Vector2.ZERO

func get_flak88_bunker_world_position(terrain_ref: Node) -> Vector3:
	var anchor := get_node_or_null("Flak88BunkerAnchor") as Marker3D
	if not is_instance_valid(anchor):
		return Vector3.ZERO
	var result := anchor.global_position
	if auto_snap_bunker_to_terrain and is_instance_valid(terrain_ref) and terrain_ref.has_method("get_terrain_height"):
		result.y = float(terrain_ref.call("get_terrain_height", result.x, result.z))
	return result

func get_flak88_bunker_initial_yaw() -> float:
	var anchor := get_node_or_null("Flak88BunkerAnchor") as Marker3D
	return anchor.global_rotation.y if is_instance_valid(anchor) else 0.0


func get_bunker_xz() -> Vector2:
	var anchor := _get_flak_anchor()
	if not is_instance_valid(anchor):
		return Vector2.ZERO
	return Vector2(anchor.global_position.x, anchor.global_position.z)

func get_bunker_world_position(terrain_ref: Node) -> Vector3:
	var anchor := _get_flak_anchor()
	if not is_instance_valid(anchor):
		return Vector3.ZERO
	var result := anchor.global_position
	if auto_snap_bunker_to_terrain and is_instance_valid(terrain_ref) and terrain_ref.has_method("get_terrain_height"):
		result.y = float(terrain_ref.call("get_terrain_height", result.x, result.z))
	return result

func get_bunker_initial_yaw() -> float:
	var anchor := _get_flak_anchor()
	return anchor.global_rotation.y if is_instance_valid(anchor) else 0.0

func _get_flak_anchor() -> Marker3D:
	var anchor := get_node_or_null("FlakBunkerAnchor") as Marker3D
	if not is_instance_valid(anchor):
		anchor = get_node_or_null("BunkerAnchor") as Marker3D
	return anchor


func get_custom_props_container() -> Node3D:
	return get_node_or_null("CustomProps") as Node3D


func get_terrain_instance() -> Node3D:
	return get_node_or_null("BeachheadTerrain") as Node3D


func get_landing_lanes() -> Array[Vector3]:
	var result: Array[Vector3] = []
	var container: Node3D = get_node_or_null("LandingLanes") as Node3D
	if not is_instance_valid(container):
		return result
	var lane_nodes: Array[Node] = []
	for child in container.get_children():
		if child is Marker3D and child.name.begins_with("LandingLane_"):
			lane_nodes.append(child)
	lane_nodes.sort_custom(func(a: Node, b: Node) -> bool:
		return String(a.name) < String(b.name)
	)
	for lane_node in lane_nodes:
		var lane_marker: Marker3D = lane_node as Marker3D
		result.append(lane_marker.global_position)
	return result


func sync_landing_lanes_to_shoreline(terrain_ref: Node) -> void:
	if not is_instance_valid(terrain_ref) or not terrain_ref.has_method("get_beachhead_shoreline_z"):
		return
	var container: Node3D = get_node_or_null("LandingLanes") as Node3D
	if not is_instance_valid(container):
		return
	for child in container.get_children():
		if child is Marker3D and child.name.begins_with("LandingLane_"):
			var marker: Marker3D = child as Marker3D
			var marker_world: Vector3 = marker.global_position
			marker_world.z = float(terrain_ref.call("get_beachhead_shoreline_z", marker_world.x))
			marker.global_position = marker_world
