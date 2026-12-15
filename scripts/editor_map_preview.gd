@tool
extends Node3D
class_name EditorMapPreview

const EnvironmentBuilderScript = preload("res://scripts/environment_builder.gd")
const DayNightManagerScript = preload("res://scripts/day_night_manager.gd")
const GraphicsSettingsScript = preload("res://scripts/graphics_settings.gd")
const MapPresetsScript = preload("res://scripts/map_presets.gd")
const WeaponDataScript = preload("res://scripts/weapon_data.gd")
const WeaponMeshesScript = preload("res://scripts/weapon_meshes.gd")
const AssetLoaderScript = preload("res://scripts/asset_loader.gd")

const MAP_IDS: Array[String] = MapPresetsScript.MAP_ORDER
const LIGHTING_MODES: Array[String] = ["DAY", "DUSK", "NIGHT"]
const PREVIEW_ROOT_NAME: StringName = &"_TransientPreviewRoot"
const FLAK38_HIP_SIGHT_TARGET: Vector3 = Vector3(0.0, -0.15, -0.48)
const WEAPON_OPTIONS: Array[String] = [
	"M249 (LMG)",
	"Minigun",
	"Cannon",
	"Missile",
	"Mortar",
	"PDA Strike",
	"Dual Autocannon",
	"Flakvierling 38"
]

@export var preview_enabled: bool = @tool
extends Node3D
class_name EditorMapPreview

const EnvironmentBuilderScript = preload("res://scripts/environment_builder.gd")
const DayNightManagerScript = preload("res://scripts/day_night_manager.gd")
const GraphicsSettingsScript = preload("res://scripts/graphics_settings.gd")
const MapPresetsScript = preload("res://scripts/map_presets.gd")
const WeaponDataScript = preload("res://scripts/weapon_data.gd")
const WeaponMeshesScript = preload("res://scripts/weapon_meshes.gd")
const AssetLoaderScript = preload("res://scripts/asset_loader.gd")

const MAP_IDS: Array[String] = MapPresetsScript.MAP_ORDER
const LIGHTING_MODES: Array[String] = ["DAY", "DUSK", "NIGHT"]
const PREVIEW_ROOT_NAME: StringName = &"_TransientPreviewRoot"
const FLAK38_HIP_SIGHT_TARGET: Vector3 = Vector3(0.0, -0.15, -0.48)
const WEAPON_OPTIONS: Array[String] = [
	"M249 (LMG)",
	"Minigun",
	"Cannon",
	"Missile",
	"Mortar",
	"PDA Strike",
	"Dual Autocannon",
	"Flakvierling 38"
]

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
		_schedule_weapon_rebuild()

@export var show_airspace_guides: bool = false:
	set(value):
		if show_airspace_guides == value:
			return
		show_airspace_guides = value
		if not _is_ready or not Engine.is_editor_hint():
			return
		_schedule_rebuild()

@export var show_weapon_preview: bool = true:
	set(value):
		if show_weapon_preview == value:
			return
		show_weapon_preview = value
		if not _is_ready or not Engine.is_editor_hint():
			return
		_schedule_weapon_rebuild()

@export_enum("M249 (LMG)", "Minigun", "Cannon", "Missile", "Mortar", "PDA Strike", "Dual Autocannon", "Flakvierling 38")
var preview_weapon_index: int = 7:
	set(value):
		var next_value := clampi(value, 0, WEAPON_OPTIONS.size() - 1)
		if preview_weapon_index == next_value:
			return
		preview_weapon_index = next_value
		if not _is_ready or not Engine.is_editor_hint():
			return
		_schedule_weapon_rebuild()

@export_range(-180.0, 180.0, 1.0)
var preview_turret_yaw_deg: float = 0.0:
	set(value):
		if is_equal_approx(preview_turret_yaw_deg, value):
			return
		preview_turret_yaw_deg = clampf(value, -180.0, 180.0)
		if not _is_ready or not Engine.is_editor_hint():
			return
		_apply_weapon_preview_angles()

@export_range(-15.0, 75.0, 1.0)
var preview_turret_pitch_deg: float = 8.0:
	set(value):
		if is_equal_approx(preview_turret_pitch_deg, value):
			return
		preview_turret_pitch_deg = clampf(value, -15.0, 75.0)
		if not _is_ready or not Engine.is_editor_hint():
			return
		_apply_weapon_preview_angles()

@export_tool_button("Rebuild Preview")
var rebuild_preview_button: Callable = _rebuild_preview

var _transient_root: Node3D
var _is_ready: bool = false
var _is_rebuilding: bool = false
var _rebuild_queued: bool = false
var _weapon_rebuild_queued: bool = false
var _weapon_preview_root: Node3D
var _weapon_yaw_pivot: Node3D
var _weapon_pitch_pivot: Node3D
var _weapon_mount: Node3D
var _weapon_angle_tween: Tween
var _preview_bunker_xz: Vector2 = Vector2.ZERO
var _preview_bunker_yaw: float = 0.0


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

	var layout_data := _load_layout_preview_data(_get_selected_map_id())
	_preview_bunker_xz = layout_data.get("bunker_xz", Vector2.ZERO)
	_preview_bunker_yaw = float(layout_data.get("bunker_yaw", PI if _get_selected_map_id() == "BEACHHEAD" else 0.0))

	var builder := EnvironmentBuilderScript.new() as Node3D
	builder.name = "PreviewEnvironment"
	builder.set("graphics_quality", "MEDIUM")
	preview_root.add_child(builder)
	builder.call("build_arena", _get_selected_map_id(), _preview_bunker_xz)
	var custom_props := layout_data.get("custom_props") as Node3D
	if is_instance_valid(custom_props):
		builder.add_child(custom_props)
		_clear_generated_owners(custom_props)
	# Match main.gd: build the arena, apply quality, then configure lighting.
	GraphicsSettingsScript.apply("MEDIUM", builder)

	var day_manager := DayNightManagerScript.new() as Node
	day_manager.name = "PreviewDayNightManager"
	preview_root.add_child(day_manager)
	day_manager.call("setup", builder, _get_selected_lighting_mode())

	var terrain := builder.get("terrain") as Node3D
	if is_instance_valid(terrain):
		_rebuild_weapon_preview()
	if show_airspace_guides and is_instance_valid(terrain):
		_build_airspace_guides(preview_root, terrain)

	_set_preview_visibility(preview_root)
	_clear_generated_owners(preview_root)
	_is_rebuilding = false


func _load_layout_preview_data(map_id: String) -> Dictionary:
	var result: Dictionary = {
		"bunker_xz": Vector2.ZERO,
		"bunker_yaw": PI if map_id == "BEACHHEAD" else 0.0,
		"custom_props": null
	}
	var preset: Dictionary = MapPresetsScript.get_preset(map_id)
	var layout_path := str(preset.get("layout_scene", ""))
	if layout_path.is_empty() or not ResourceLoader.exists(layout_path):
		return result
	var packed := load(layout_path) as PackedScene
	if packed == null:
		return result
	var layout_root := packed.instantiate() as Node3D
	if not is_instance_valid(layout_root):
		return result
	var anchor := layout_root.get_node_or_null("BunkerAnchor") as Marker3D
	if is_instance_valid(anchor):
		result["bunker_xz"] = Vector2(anchor.position.x, anchor.position.z)
		result["bunker_yaw"] = anchor.rotation.y
	var props := layout_root.get_node_or_null("CustomProps") as Node3D
	if is_instance_valid(props):
		result["custom_props"] = props.duplicate() as Node3D
	layout_root.free()
	return result

func _schedule_weapon_rebuild() -> void:
	if not _is_ready or not Engine.is_editor_hint() or not is_inside_tree():
		return
	if _weapon_rebuild_queued or _is_rebuilding:
		return
	_weapon_rebuild_queued = true
	call_deferred("_rebuild_weapon_preview")


func _rebuild_weapon_preview() -> void:
	_weapon_rebuild_queued = false
	if not _is_ready or not Engine.is_editor_hint() or not is_inside_tree():
		return
	if not is_instance_valid(_transient_root):
		return
	if is_instance_valid(_weapon_preview_root):
		var old_weapon_root := _weapon_preview_root
		_weapon_preview_root = null
		if old_weapon_root.get_parent() != null:
			old_weapon_root.get_parent().remove_child(old_weapon_root)
		old_weapon_root.free()
	var old_marker := _transient_root.get_node_or_null("BunkerReferenceMarker")
	if is_instance_valid(old_marker):
		_transient_root.remove_child(old_marker)
		old_marker.free()
	_weapon_yaw_pivot = null
	_weapon_pitch_pivot = null
	_weapon_mount = null

	var builder := _transient_root.get_node_or_null("PreviewEnvironment")
	var terrain := builder.get("terrain") as Node3D if is_instance_valid(builder) else null
	if not is_instance_valid(terrain):
		return

	if not show_weapon_preview:
		if show_bunker_marker:
			_build_bunker_marker(_transient_root, terrain, _get_selected_map_id())
		return

	var ground_y := 0.0
	if terrain.has_method("get_terrain_height"):
		ground_y = float(terrain.call("get_terrain_height", _preview_bunker_xz.x, _preview_bunker_xz.y))

	# Runtime PlayerBunker._ready() places its yaw pivot at terrain + 1.85m.
	var rig_root := Node3D.new()
	rig_root.name = "LiveBunkerWeaponPreview"
	rig_root.position = Vector3(_preview_bunker_xz.x, ground_y + 1.85, _preview_bunker_xz.y)
	rig_root.rotation.y = _preview_bunker_yaw
	_transient_root.add_child(rig_root)
	_weapon_preview_root = rig_root

	_weapon_yaw_pivot = Node3D.new()
	_weapon_yaw_pivot.name = "TurretYawPivot"
	rig_root.add_child(_weapon_yaw_pivot)

	_weapon_pitch_pivot = Node3D.new()
	_weapon_pitch_pivot.name = "TurretPitchPivot"
	_weapon_yaw_pivot.add_child(_weapon_pitch_pivot)

	_weapon_mount = Node3D.new()
	_weapon_mount.name = "RuntimeWeaponMount"
	_weapon_pitch_pivot.add_child(_weapon_mount)

	var weapons: Array[Dictionary] = WeaponDataScript.get_weapons()
	if weapons.is_empty():
		return
	var selected_index := clampi(preview_weapon_index, 0, weapons.size() - 1)
	var weapon: Dictionary = weapons[selected_index]
	var weapon_id := str(weapon.get("id", ""))
	var model_root := Node3D.new()
	model_root.name = "Viewmodel_%s" % weapon_id
	_weapon_mount.add_child(model_root)

	# Match PlayerBunker._get_weapon_base_mount_pos() exactly for each weapon.
	var base_mount_pos := _get_runtime_weapon_mount_position(weapon_id)
	var loaded_external := AssetLoaderScript.try_add_model(model_root, "weapons", weapon_id, 1.0)
	if loaded_external:
		if weapon_id == "flakvierling_38":
			# Runtime aligns the Flakvierling's authored sight to its hip sight target.
			var sight := model_root.find_child("AASightPoint", true, false) as Node3D
			if is_instance_valid(sight):
				var sight_local := _get_node_local_position(model_root, sight)
				base_mount_pos = FLAK38_HIP_SIGHT_TARGET - sight_local
	else:
		var parts: Dictionary = WeaponMeshesScript.build_weapon(model_root, weapon_id)
		base_mount_pos = parts.get("viewmodel_offset", base_mount_pos)

	_weapon_mount.position = base_mount_pos
	_set_preview_visibility(rig_root)
	_clear_generated_owners(rig_root)
	_apply_weapon_preview_angles()


func _get_runtime_weapon_mount_position(weapon_id: String) -> Vector3:
	match weapon_id:
		"mortar":
			return Vector3(0.42, -0.40, -0.74)
		"dual_autocannon":
			return Vector3(0.0, -0.40, -0.74)
		"flakvierling_38":
			return Vector3(0.0, -0.43, -0.84)
		"minigun":
			return Vector3(0.0, -0.45, -0.78)
		"cannon":
			return Vector3(0.0, -0.46, -0.80)
		_:
			return Vector3(0.40, -0.33, -0.66)


func _get_node_local_position(root: Node3D, node: Node3D) -> Vector3:
	var relative := Transform3D.IDENTITY
	var cursor: Node = node
	while cursor != null and cursor != root:
		if cursor is Node3D:
			relative = (cursor as Node3D).transform * relative
		cursor = cursor.get_parent()
	return relative.origin


func _apply_weapon_preview_angles() -> void:
	if not Engine.is_editor_hint():
		return
	if not is_instance_valid(_weapon_yaw_pivot) or not is_instance_valid(_weapon_pitch_pivot):
		return
	var map_yaw := _preview_bunker_yaw
	if is_instance_valid(_weapon_angle_tween):
		_weapon_angle_tween.kill()
	_weapon_angle_tween = create_tween()
	_weapon_angle_tween.set_parallel(true)
	_weapon_angle_tween.set_trans(Tween.TRANS_SINE)
	_weapon_angle_tween.set_ease(Tween.EASE_OUT)
	_weapon_angle_tween.tween_property(
		_weapon_yaw_pivot,
		"rotation:y",
		map_yaw + deg_to_rad(preview_turret_yaw_deg),
		0.16
	)
	_weapon_angle_tween.tween_property(
		_weapon_pitch_pivot,
		"rotation:x",
		deg_to_rad(preview_turret_pitch_deg),
		0.16
	)


func _clear_preview() -> void:
	_weapon_preview_root = null
	_weapon_yaw_pivot = null
	_weapon_pitch_pivot = null
	_weapon_mount = null
	_weapon_angle_tween = null
	_weapon_rebuild_queued = false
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
		ground_y = float(terrain.call("get_terrain_height", _preview_bunker_xz.x, _preview_bunker_xz.y))

	var marker := Node3D.new()
	marker.name = "BunkerReferenceMarker"
	marker.position = Vector3(_preview_bunker_xz.x, ground_y + 0.07, _preview_bunker_xz.y)
	marker.rotation.y = _preview_bunker_yaw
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
		ground_y = float(terrain.call("get_terrain_height", _preview_bunker_xz.x, _preview_bunker_xz.y))
	var guide_root := Node3D.new()
	guide_root.name = "AirspaceGuides"
	guide_root.position = Vector3(_preview_bunker_xz.x, ground_y + 0.16, _preview_bunker_xz.y)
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
:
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
		_schedule_weapon_rebuild()

@export var show_airspace_guides: bool = false:
	set(value):
		if show_airspace_guides == value:
			return
		show_airspace_guides = value
		if not _is_ready or not Engine.is_editor_hint():
			return
		_schedule_rebuild()

@export var show_weapon_preview: bool = true:
	set(value):
		if show_weapon_preview == value:
			return
		show_weapon_preview = value
		if not _is_ready or not Engine.is_editor_hint():
			return
		_schedule_weapon_rebuild()

@export_enum("M249 (LMG)", "Minigun", "Cannon", "Missile", "Mortar", "PDA Strike", "Dual Autocannon", "Flakvierling 38")
var preview_weapon_index: int = 7:
	set(value):
		var next_value := clampi(value, 0, WEAPON_OPTIONS.size() - 1)
		if preview_weapon_index == next_value:
			return
		preview_weapon_index = next_value
		if not _is_ready or not Engine.is_editor_hint():
			return
		_schedule_weapon_rebuild()

@export_range(-180.0, 180.0, 1.0)
var preview_turret_yaw_deg: float = 0.0:
	set(value):
		if is_equal_approx(preview_turret_yaw_deg, value):
			return
		preview_turret_yaw_deg = clampf(value, -180.0, 180.0)
		if not _is_ready or not Engine.is_editor_hint():
			return
		_apply_weapon_preview_angles()

@export_range(-15.0, 75.0, 1.0)
var preview_turret_pitch_deg: float = 8.0:
	set(value):
		if is_equal_approx(preview_turret_pitch_deg, value):
			return
		preview_turret_pitch_deg = clampf(value, -15.0, 75.0)
		if not _is_ready or not Engine.is_editor_hint():
			return
		_apply_weapon_preview_angles()

@export_tool_button("Rebuild Preview")
var rebuild_preview_button: Callable = _rebuild_preview

var _transient_root: Node3D
var _is_ready: bool = false
var _is_rebuilding: bool = false
var _rebuild_queued: bool = false
var _weapon_rebuild_queued: bool = false
var _weapon_preview_root: Node3D
var _weapon_yaw_pivot: Node3D
var _weapon_pitch_pivot: Node3D
var _weapon_mount: Node3D
var _weapon_angle_tween: Tween
var _preview_bunker_xz: Vector2 = Vector2.ZERO
var _preview_bunker_yaw: float = 0.0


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

	var layout_data := _load_layout_preview_data(_get_selected_map_id())
	_preview_bunker_xz = layout_data.get("bunker_xz", Vector2.ZERO)
	_preview_bunker_yaw = float(layout_data.get("bunker_yaw", PI if _get_selected_map_id() == "BEACHHEAD" else 0.0))

	var builder := EnvironmentBuilderScript.new() as Node3D
	builder.name = "PreviewEnvironment"
	builder.set("graphics_quality", "MEDIUM")
	preview_root.add_child(builder)
	builder.call("build_arena", _get_selected_map_id(), _preview_bunker_xz)
	var custom_props := layout_data.get("custom_props") as Node3D
	if is_instance_valid(custom_props):
		builder.add_child(custom_props)
		_clear_generated_owners(custom_props)
	# Match main.gd: build the arena, apply quality, then configure lighting.
	GraphicsSettingsScript.apply("MEDIUM", builder)

	var day_manager := DayNightManagerScript.new() as Node
	day_manager.name = "PreviewDayNightManager"
	preview_root.add_child(day_manager)
	day_manager.call("setup", builder, _get_selected_lighting_mode())

	var terrain := builder.get("terrain") as Node3D
	if is_instance_valid(terrain):
		_rebuild_weapon_preview()
	if show_airspace_guides and is_instance_valid(terrain):
		_build_airspace_guides(preview_root, terrain)

	_set_preview_visibility(preview_root)
	_clear_generated_owners(preview_root)
	_is_rebuilding = false


func _load_layout_preview_data(map_id: String) -> Dictionary:
	var result: Dictionary = {
		"bunker_xz": Vector2.ZERO,
		"bunker_yaw": PI if map_id == "BEACHHEAD" else 0.0,
		"custom_props": null
	}
	var preset: Dictionary = MapPresetsScript.get_preset(map_id)
	var layout_path := str(preset.get("layout_scene", ""))
	if layout_path.is_empty() or not ResourceLoader.exists(layout_path):
		return result
	var packed := load(layout_path) as PackedScene
	if packed == null:
		return result
	var layout_root := packed.instantiate() as Node3D
	if not is_instance_valid(layout_root):
		return result
	var anchor := layout_root.get_node_or_null("BunkerAnchor") as Marker3D
	if is_instance_valid(anchor):
		result["bunker_xz"] = Vector2(anchor.position.x, anchor.position.z)
		result["bunker_yaw"] = anchor.rotation.y
	var props := layout_root.get_node_or_null("CustomProps") as Node3D
	if is_instance_valid(props):
		result["custom_props"] = props.duplicate() as Node3D
	layout_root.free()
	return result

func _schedule_weapon_rebuild() -> void:
	if not _is_ready or not Engine.is_editor_hint() or not is_inside_tree():
		return
	if _weapon_rebuild_queued or _is_rebuilding:
		return
	_weapon_rebuild_queued = true
	call_deferred("_rebuild_weapon_preview")


func _rebuild_weapon_preview() -> void:
	_weapon_rebuild_queued = false
	if not _is_ready or not Engine.is_editor_hint() or not is_inside_tree():
		return
	if not is_instance_valid(_transient_root):
		return
	if is_instance_valid(_weapon_preview_root):
		var old_weapon_root := _weapon_preview_root
		_weapon_preview_root = null
		if old_weapon_root.get_parent() != null:
			old_weapon_root.get_parent().remove_child(old_weapon_root)
		old_weapon_root.free()
	var old_marker := _transient_root.get_node_or_null("BunkerReferenceMarker")
	if is_instance_valid(old_marker):
		_transient_root.remove_child(old_marker)
		old_marker.free()
	_weapon_yaw_pivot = null
	_weapon_pitch_pivot = null
	_weapon_mount = null

	var builder := _transient_root.get_node_or_null("PreviewEnvironment")
	var terrain := builder.get("terrain") as Node3D if is_instance_valid(builder) else null
	if not is_instance_valid(terrain):
		return

	if not show_weapon_preview:
		if show_bunker_marker:
			_build_bunker_marker(_transient_root, terrain, _get_selected_map_id())
		return

	var ground_y := 0.0
	if terrain.has_method("get_terrain_height"):
		ground_y = float(terrain.call("get_terrain_height", _preview_bunker_xz.x, _preview_bunker_xz.y))

	# Runtime PlayerBunker._ready() places its yaw pivot at terrain + 1.85m.
	var rig_root := Node3D.new()
	rig_root.name = "LiveBunkerWeaponPreview"
	rig_root.position = Vector3(_preview_bunker_xz.x, ground_y + 1.85, _preview_bunker_xz.y)
	rig_root.rotation.y = _preview_bunker_yaw
	_transient_root.add_child(rig_root)
	_weapon_preview_root = rig_root

	_weapon_yaw_pivot = Node3D.new()
	_weapon_yaw_pivot.name = "TurretYawPivot"
	rig_root.add_child(_weapon_yaw_pivot)

	_weapon_pitch_pivot = Node3D.new()
	_weapon_pitch_pivot.name = "TurretPitchPivot"
	_weapon_yaw_pivot.add_child(_weapon_pitch_pivot)

	_weapon_mount = Node3D.new()
	_weapon_mount.name = "RuntimeWeaponMount"
	_weapon_pitch_pivot.add_child(_weapon_mount)

	var weapons: Array[Dictionary] = WeaponDataScript.get_weapons()
	if weapons.is_empty():
		return
	var selected_index := clampi(preview_weapon_index, 0, weapons.size() - 1)
	var weapon: Dictionary = weapons[selected_index]
	var weapon_id := str(weapon.get("id", ""))
	var model_root := Node3D.new()
	model_root.name = "Viewmodel_%s" % weapon_id
	_weapon_mount.add_child(model_root)

	# Match PlayerBunker._get_weapon_base_mount_pos() exactly for each weapon.
	var base_mount_pos := _get_runtime_weapon_mount_position(weapon_id)
	var loaded_external := AssetLoaderScript.try_add_model(model_root, "weapons", weapon_id, 1.0)
	if loaded_external:
		if weapon_id == "flakvierling_38":
			# Runtime aligns the Flakvierling's authored sight to its hip sight target.
			var sight := model_root.find_child("AASightPoint", true, false) as Node3D
			if is_instance_valid(sight):
				var sight_local := _get_node_local_position(model_root, sight)
				base_mount_pos = FLAK38_HIP_SIGHT_TARGET - sight_local
	else:
		var parts: Dictionary = WeaponMeshesScript.build_weapon(model_root, weapon_id)
		base_mount_pos = parts.get("viewmodel_offset", base_mount_pos)

	_weapon_mount.position = base_mount_pos
	_set_preview_visibility(rig_root)
	_clear_generated_owners(rig_root)
	_apply_weapon_preview_angles()


func _get_runtime_weapon_mount_position(weapon_id: String) -> Vector3:
	match weapon_id:
		"mortar":
			return Vector3(0.42, -0.40, -0.74)
		"dual_autocannon":
			return Vector3(0.0, -0.40, -0.74)
		"flakvierling_38":
			return Vector3(0.0, -0.43, -0.84)
		"minigun":
			return Vector3(0.0, -0.45, -0.78)
		"cannon":
			return Vector3(0.0, -0.46, -0.80)
		_:
			return Vector3(0.40, -0.33, -0.66)


func _get_node_local_position(root: Node3D, node: Node3D) -> Vector3:
	var relative := Transform3D.IDENTITY
	var cursor: Node = node
	while cursor != null and cursor != root:
		if cursor is Node3D:
			relative = (cursor as Node3D).transform * relative
		cursor = cursor.get_parent()
	return relative.origin


func _apply_weapon_preview_angles() -> void:
	if not Engine.is_editor_hint():
		return
	if not is_instance_valid(_weapon_yaw_pivot) or not is_instance_valid(_weapon_pitch_pivot):
		return
	var map_yaw := _preview_bunker_yaw
	if is_instance_valid(_weapon_angle_tween):
		_weapon_angle_tween.kill()
	_weapon_angle_tween = create_tween()
	_weapon_angle_tween.set_parallel(true)
	_weapon_angle_tween.set_trans(Tween.TRANS_SINE)
	_weapon_angle_tween.set_ease(Tween.EASE_OUT)
	_weapon_angle_tween.tween_property(
		_weapon_yaw_pivot,
		"rotation:y",
		map_yaw + deg_to_rad(preview_turret_yaw_deg),
		0.16
	)
	_weapon_angle_tween.tween_property(
		_weapon_pitch_pivot,
		"rotation:x",
		deg_to_rad(preview_turret_pitch_deg),
		0.16
	)


func _clear_preview() -> void:
	_weapon_preview_root = null
	_weapon_yaw_pivot = null
	_weapon_pitch_pivot = null
	_weapon_mount = null
	_weapon_angle_tween = null
	_weapon_rebuild_queued = false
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
		ground_y = float(terrain.call("get_terrain_height", _preview_bunker_xz.x, _preview_bunker_xz.y))

	var marker := Node3D.new()
	marker.name = "BunkerReferenceMarker"
	marker.position = Vector3(_preview_bunker_xz.x, ground_y + 0.07, _preview_bunker_xz.y)
	marker.rotation.y = _preview_bunker_yaw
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
