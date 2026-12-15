@tool
extends Node3D
class_name EditorMapPreview

const EnvironmentBuilderScript = preload("res://scripts/environment_builder.gd")
const DayNightManagerScript = preload("res://scripts/day_night_manager.gd")
const GraphicsSettingsScript = preload("res://scripts/graphics_settings.gd")
const MapPresetsScript = preload("res://scripts/map_presets.gd")

const MAP_IDS: Array[String] = MapPresetsScript.MAP_ORDER
const LIGHTING_MODES: Array[String] = ["DAY", "DUSK", "NIGHT"]
const PREVIEW_ROOT_NAME: StringName = &"_TransientPreviewRoot"

@export var preview_enabled: bool = true:
	set(value):
		if preview_enabled == value:
			return
		preview_enabled = value
		if not _is_ready or not Engine.is_editor_hint():
			return
		_schedule_rebuild()

@export_enum("MAINLAND DEFENSE (Airfield)", "GURUN PERBATASAN (Desert)", "DATARAN TINGGI (Highland)", "BEACHHEAD ASSAULT (Coastal Landing)")
var map_preset_index: int = 0:
	set(value):
		var next_value := clampi(value, 0, MAP_IDS.size() - 1)
		if map_preset_index == next_value:
			return
		map_preset_index = next_value
		if not _is_ready or not Engine.is_editor_hint():
			return
		_schedule_rebuild()

@export_enum("Day", "Dust / Dusk", "Night")
var lighting_mode_index: int = 0:
	set(value):
		var next_value := clampi(value, 0, LIGHTING_MODES.size() - 1)
		if lighting_mode_index == next_value:
			return
		lighting_mode_index = next_value
		if not _is_ready or not Engine.is_editor_hint():
			return
		_schedule_rebuild()

@export var show_bunker_marker: bool = true:
	set(value):
		if show_bunker_marker == value:
			return
		show_bunker_marker = value
		if not _is_ready or not Engine.is_editor_hint():
			return
		_schedule_rebuild()

@export var show_airspace_guides: bool = false:
	set(value):
		if show_airspace_guides == value:
			return
		show_airspace_guides = value
		if not _is_ready or not Engine.is_editor_hint():
			return
		_schedule_rebuild()

@export_tool_button("Rebuild Preview")
var rebuild_preview_button: Callable = _rebuild_preview

var _transient_root: Node3D
var _is_ready: bool = false
var _is_rebuilding: bool = false
var _rebuild_queued: bool = false


func _ready() -> void:
	if not Engine.is_editor_hint():
		_clear_preview()
		queue_free()
		return
	_is_ready = true
	call_deferred("_schedule_rebuild")


func _exit_tree() -> void:
	_is_ready = false
	_rebuild_queued = false
	_clear_preview()


func _schedule_rebuild() -> void:
	if not _is_ready or not Engine.is_editor_hint() or not is_inside_tree():
		return
	if _rebuild_queued or _is_rebuilding:
		return
	_rebuild_queued = true
	call_deferred("_rebuild_preview")


func _rebuild_preview() -> void:
	_rebuild_queued = false
	if not _is_ready or not Engine.is_editor_hint() or not is_inside_tree() or _is_rebuilding:
		return
	_is_rebuilding = true
	_clear_preview()
	if not preview_enabled:
		_is_rebuilding = false
		return

	var preview_root := Node3D.new()
	preview_root.name = PREVIEW_ROOT_NAME
	preview_root.owner = null
	add_child(preview_root)
	_transient_root = preview_root

	var builder := EnvironmentBuilderScript.new() as Node3D
	builder.name = "PreviewEnvironment"
	builder.set("graphics_quality", "MEDIUM")
	preview_root.add_child(builder)
	builder.call("build_arena", _get_selected_map_id())
	# Match main.gd: build the arena, apply quality, then configure lighting.
	GraphicsSettingsScript.apply("MEDIUM", builder)

	var day_manager := DayNightManagerScript.new() as Node
	day_manager.name = "PreviewDayNightManager"
	preview_root.add_child(day_manager)
	day_manager.call("setup", builder, _get_selected_lighting_mode())

	var terrain := builder.get("terrain") as Node3D
	if show_bunker_marker and is_instance_valid(terrain):
		_build_bunker_marker(preview_root, terrain, _get_selected_map_id())
	if show_airspace_guides and is_instance_valid(terrain):
		_build_airspace_guides(preview_root, terrain)

	_set_preview_visibility(preview_root)
	_clear_generated_owners(preview_root)
	_is_rebuilding = false


func _clear_preview() -> void:
	if is_instance_valid(_transient_root):
		var old_root: Node3D = _transient_root
		_transient_root = null
		if old_root.get_parent() != null:
			old_root.get_parent().remove_child(old_root)
		old_root.free()
	var existing := get_node_or_null(NodePath(String(PREVIEW_ROOT_NAME)))
	if is_instance_valid(existing):
		remove_child(existing)
		existing.free()


func _get_selected_map_id() -> String:
	return MAP_IDS[clampi(map_preset_index, 0, MAP_IDS.size() - 1)]


func _get_selected_lighting_mode() -> String:
	return LIGHTING_MODES[clampi(lighting_mode_index, 0, LIGHTING_MODES.size() - 1)]


func _build_bunker_marker(parent: Node3D, terrain: Node3D, map_id: String) -> void:
	var ground_y: float = 0.0
	if terrain.has_method("get_terrain_height"):
		ground_y = float(terrain.call("get_terrain_height", 0.0, 0.0))

	var marker := Node3D.new()
	marker.name = "BunkerReferenceMarker"
	marker.position = Vector3(0.0, ground_y + 0.07, 0.0)
	marker.rotation.y = PI if map_id == "BEACHHEAD" else 0.0
	parent.add_child(marker)

	var footprint_material := StandardMaterial3D.new()
	footprint_material.albedo_color = Color(0.16, 0.78, 0.92, 0.30)
	footprint_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	footprint_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	footprint_material.cull_mode = BaseMaterial3D.CULL_DISABLED

	var arrow_material := StandardMaterial3D.new()
	arrow_material.albedo_color = Color(1.0, 0.68, 0.18, 0.92)
	arrow_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	var footprint_mesh := BoxMesh.new()
	footprint_mesh.size = Vector3(4.8, 0.10, 3.6)
	var footprint := MeshInstance3D.new()
	footprint.name = "BunkerFootprint"
	footprint.mesh = footprint_mesh
	footprint.material_override = footprint_material
	footprint.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	marker.add_child(footprint)

	var center_mesh := BoxMesh.new()
	center_mesh.size = Vector3(0.16, 0.12, 0.16)
	var center := MeshInstance3D.new()
	center.name = "BunkerOrigin"
	center.mesh = center_mesh
	center.position.y = 0.08
	center.material_override = arrow_material
	center.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	marker.add_child(center)

	var arrow_stem_mesh := BoxMesh.new()
	arrow_stem_mesh.size = Vector3(0.18, 0.12, 2.25)
	var arrow_stem := MeshInstance3D.new()
	arrow_stem.name = "ForwardSightline"
	arrow_stem.mesh = arrow_stem_mesh
	arrow_stem.position = Vector3(0.0, 0.08, -1.75)
	arrow_stem.material_override = arrow_material
	arrow_stem.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	marker.add_child(arrow_stem)

	var arrow_tip_mesh := CylinderMesh.new()
	arrow_tip_mesh.top_radius = 0.0
	arrow_tip_mesh.bottom_radius = 0.48
	arrow_tip_mesh.height = 0.90
	var arrow_tip := MeshInstance3D.new()
	arrow_tip.name = "ForwardArrowTip"
	arrow_tip.mesh = arrow_tip_mesh
	arrow_tip.position = Vector3(0.0, 0.12, -3.0)
	arrow_tip.rotation.x = -PI * 0.5
	arrow_tip.material_override = arrow_material
	arrow_tip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	marker.add_child(arrow_tip)


func _build_airspace_guides(parent: Node3D, terrain: Node3D) -> void:
	var ground_y: float = 0.0
	if terrain.has_method("get_terrain_height"):
		ground_y = float(terrain.call("get_terrain_height", 0.0, 0.0))
	var guide_root := Node3D.new()
	guide_root.name = "AirspaceGuides"
	guide_root.position.y = ground_y + 0.16
	parent.add_child(guide_root)

	_add_airspace_ring(guide_root, "InnerExclusion48m", 48.0, Color(0.95, 0.24, 0.16, 0.52))
	_add_airspace_ring(guide_root, "MidCombat85m", 85.0, Color(0.96, 0.72, 0.20, 0.42))
	_add_airspace_ring(guide_root, "MidCombat185m", 185.0, Color(0.96, 0.72, 0.20, 0.30))
	_add_airspace_ring(guide_root, "IngressMin310m", 310.0, Color(0.22, 0.76, 0.96, 0.28))
	_add_airspace_ring(guide_root, "IngressMax690m", 690.0, Color(0.22, 0.76, 0.96, 0.16))


func _add_airspace_ring(parent: Node3D, node_name: String, radius: float, tint: Color) -> void:
	var torus := TorusMesh.new()
	torus.inner_radius = radius - 0.11
	torus.outer_radius = radius + 0.11
	torus.rings = 8
	torus.ring_segments = 128
	var material := StandardMaterial3D.new()
	material.albedo_color = tint
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	var ring := MeshInstance3D.new()
	ring.name = node_name
	ring.mesh = torus
	ring.material_override = material
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(ring)


func _set_preview_visibility(root: Node) -> void:
	if root is Node3D:
		(root as Node3D).visible = true
	if root is GeometryInstance3D:
		(root as GeometryInstance3D).layers = 1
	for child in root.get_children():
		_set_preview_visibility(child)


func _clear_generated_owners(root: Node) -> void:
	root.owner = null
	for child in root.get_children():
		_clear_generated_owners(child)
