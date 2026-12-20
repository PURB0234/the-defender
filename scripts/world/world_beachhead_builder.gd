@tool
extends RefCounted

# ==============================================================================
# WORLD — BEACHHEAD COAST, OCEAN SHADER, NAVAL FLEET & HEDGEHOGS BUILDER
# ==============================================================================

const PBRMaterials = preload("res://scripts/pbr_materials.gd")
const WorldBasePropsBuilder = preload("res://scripts/world/world_base_props_builder.gd")

static func build_beachhead_coast(env: Node3D) -> void:
	# The authored Blender/Godot ocean owns its appearance and material. Only create
	# the legacy visual fallback when neither supported authored node is present.
	env._surf_foam_nodes.clear()
	env._fleet_pivots.clear()
	env._ocean_material = null
	if has_authored_beachhead_ocean(env):
		_apply_beachhead_ocean_shader(env)
		return

	push_warning("[Beachhead] No authored Beachhead_Ocean or OceanSurface found; falling back to legacy CoastalOcean.")
	var water_height := float(env.current_map_preset.get("water_height", 0.0))
	env._ocean_material = StandardMaterial3D.new()
	env._ocean_material.albedo_texture = env._load_tex(str(env.current_map_preset.get("ocean_albedo", "res://assets/textures/terrain/ocean_water_albedo.png")))
	env._ocean_material.normal_enabled = true
	env._ocean_material.normal_texture = env._load_tex(str(env.current_map_preset.get("ocean_normal", "res://assets/textures/terrain/ocean_water_normal.png")))
	env._ocean_material.albedo_color = Color(0.68, 0.78, 0.88)
	env._ocean_material.normal_scale = 0.55
	env._ocean_material.roughness = 0.42
	env._ocean_material.metallic = 0.08
	env._ocean_material.metallic_specular = 0.22
	env._ocean_material.uv1_scale = Vector3(36.0, 20.0, 1.0)
	env._ocean_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	var ocean := MeshInstance3D.new()
	ocean.name = "CoastalOcean"
	var ocean_mesh := PlaneMesh.new()
	ocean_mesh.size = Vector2(1200.0, 560.0)
	ocean.mesh = ocean_mesh
	ocean.material_override = env._ocean_material
	ocean.position = Vector3(0.0, water_height, 315.0)
	ocean.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	env.add_child(ocean)

	# Three thin surf bands are legacy-only and are omitted with an authored ocean.
	var foam_mat := StandardMaterial3D.new()
	foam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	foam_mat.albedo_color = Color(0.86, 0.94, 0.96, 0.34)
	foam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	foam_mat.roughness = 0.95
	foam_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	foam_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	for i in range(3):
		var foam := MeshInstance3D.new()
		foam.name = "SurfFoam_%d" % i
		var foam_mesh := PlaneMesh.new()
		foam_mesh.size = Vector2(245.0 - float(i) * 12.0, 0.62)
		foam.mesh = foam_mesh
		foam.material_override = foam_mat
		foam.position = Vector3(0.0, water_height + 0.055 + float(i) * 0.003, 44.5 + float(i) * 2.6)
		foam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		env.add_child(foam)
		env._surf_foam_nodes.append(foam)


static func _apply_beachhead_ocean_shader(env: Node3D) -> void:
	var ocean_mesh := _find_authored_beachhead_ocean_mesh(env)
	if not is_instance_valid(ocean_mesh):
		push_warning("[Beachhead] Authored ocean node was found, but no MeshInstance3D named Beachhead_Ocean or OceanSurface was available.")
		return

	# A scene-authored ShaderMaterial is intentional user configuration; never replace it.
	if ocean_mesh.material_override is ShaderMaterial:
		return
	var active_material := ocean_mesh.get_active_material(0)
	if active_material is ShaderMaterial:
		return

	var ocean_shader := load("res://shaders/beachhead_ocean.gdshader") as Shader
	if ocean_shader == null:
		push_error("[Beachhead] Could not load res://shaders/beachhead_ocean.gdshader.")
		return

	# Imported materials can be supplied by either the active instance or the mesh surface.
	var source_material := active_material as BaseMaterial3D
	if source_material == null and ocean_mesh.mesh != null and ocean_mesh.mesh.get_surface_count() > 0:
		source_material = ocean_mesh.mesh.surface_get_material(0) as BaseMaterial3D

	var ocean_material := ShaderMaterial.new()
	ocean_material.shader = ocean_shader

	var has_uv2: bool = ocean_mesh.mesh != null and ocean_mesh.mesh.get_surface_count() > 0 and (ocean_mesh.mesh.surface_get_format(0) & Mesh.ARRAY_FORMAT_TEX_UV2) != 0
	ocean_material.set_shader_parameter("use_uv2_depth", has_uv2)

	var albedo_tex: Texture2D = source_material.albedo_texture if source_material != null else null
	var normal_tex: Texture2D = source_material.normal_texture if source_material != null else null
	var missing_texture: bool = false
	if albedo_tex == null:
		albedo_tex = env._load_tex("res://assets/textures/terrain/ocean_water_albedo.png")
		missing_texture = true
	if normal_tex == null:
		normal_tex = env._load_tex("res://assets/textures/terrain/ocean_water_normal.png")
		missing_texture = true
	ocean_material.set_shader_parameter("albedo_tex", albedo_tex)
	ocean_material.set_shader_parameter("normal_tex", normal_tex)
	if missing_texture:
		push_warning("[Beachhead] Ocean GLB material is missing an albedo and/or enabled normal texture; safe ocean_water fallback texture(s) were bound.")

	ocean_mesh.material_override = ocean_material
	ocean_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


static func _find_authored_beachhead_ocean_mesh(env: Node3D) -> MeshInstance3D:
	var ocean_mesh := _find_beachhead_ocean_mesh_in_root(env.terrain)
	if is_instance_valid(ocean_mesh):
		return ocean_mesh
	return _find_beachhead_ocean_mesh_in_root(env._beachhead_layout_root)


static func _find_beachhead_ocean_mesh_in_root(search_root: Node) -> MeshInstance3D:
	if not is_instance_valid(search_root):
		return null
	var candidate := search_root.find_child("Beachhead_Ocean", true, false)
	if candidate is MeshInstance3D:
		return candidate as MeshInstance3D
	candidate = search_root.find_child("OceanSurface", true, false)
	if candidate is MeshInstance3D:
		return candidate as MeshInstance3D
	return null


static func has_authored_beachhead_ocean(env: Node3D) -> bool:
	if is_instance_valid(env.terrain):
		if is_instance_valid(env.terrain.find_child("Beachhead_Ocean", true, false)):
			return true
		if is_instance_valid(env.terrain.find_child("OceanSurface", true, false)):
			return true

	# In map-layout previews the GLB instance is a sibling of the transient builder,
	# so inspect the active layout root captured from terrain_instance as well.
	if is_instance_valid(env._beachhead_layout_root):
		if is_instance_valid(env._beachhead_layout_root.find_child("Beachhead_Ocean", true, false)):
			return true
		if is_instance_valid(env._beachhead_layout_root.find_child("OceanSurface", true, false)):
			return true
	return false

static func _build_naval_invasion_fleet(env: Node3D) -> void:
	env._fleet_pivots.clear()
	var hull_mat := StandardMaterial3D.new()
	hull_mat.albedo_texture = env._load_tex("res://assets/textures/weapons/landing_craft_metal.png")
	hull_mat.albedo_color = Color(0.32, 0.36, 0.40)
	hull_mat.normal_enabled = true
	hull_mat.normal_texture = env._load_tex("res://assets/textures/weapons/landing_craft_normal.png")
	hull_mat.normal_scale = 0.45
	hull_mat.metallic = 0.62
	hull_mat.roughness = 0.66
	var deck_mat := StandardMaterial3D.new()
	deck_mat.albedo_texture = env._load_tex("res://assets/textures/weapons/receiver_detail.png")
	deck_mat.albedo_color = Color(0.40, 0.46, 0.48)
	deck_mat.metallic = 0.48
	deck_mat.roughness = 0.76
	var detail_mat: Material = env._make_mat(Color(0.30, 0.35, 0.37), 0.72)
	var dark_mat: Material = env._make_mat(Color(0.20, 0.25, 0.27), 0.72)

	_create_naval_ship(env, "Battleship", Vector3(-68.0, 0.0, 178.0), 62.0, 15.0, "battleship", hull_mat, deck_mat, detail_mat, dark_mat)
	_create_naval_ship(env, "AircraftCarrier", Vector3(12.0, 0.0, 235.0), 72.0, 18.0, "carrier", hull_mat, deck_mat, detail_mat, dark_mat)
	_create_naval_ship(env, "Destroyer_Left", Vector3(-125.0, 0.0, 215.0), 36.0, 8.5, "destroyer", hull_mat, deck_mat, detail_mat, dark_mat)
	_create_naval_ship(env, "Destroyer_Right", Vector3(78.0, 0.0, 195.0), 36.0, 8.5, "destroyer", hull_mat, deck_mat, detail_mat, dark_mat)
	_create_naval_ship(env, "Cruiser_FarRight", Vector3(135.0, 0.0, 225.0), 40.0, 9.5, "destroyer", hull_mat, deck_mat, detail_mat, dark_mat)

static func _create_naval_ship(env: Node3D, ship_name: String, world_pos: Vector3, length: float, beam: float, role: String, hull_mat: Material, deck_mat: Material, detail_mat: Material, dark_mat: Material) -> void:
	var pivot := Node3D.new()
	pivot.name = ship_name + "_SwayPivot"
	pivot.position = Vector3(world_pos.x, float(env.current_map_preset.get("water_height", 0.0)) - 0.2, world_pos.z)
	pivot.scale = Vector3.ONE * 1.25
	env.add_child(pivot)
	env._fleet_pivots.append(pivot)

	var hull: Node3D = env._add_box(pivot, Vector3(length, 2.8, beam), Vector3(0.0, 1.15, 0.0), hull_mat)
	hull.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var deck: Node3D = env._add_box(pivot, Vector3(length * 0.96, 0.34, beam * 0.94), Vector3(0.0, 2.68, 0.0), deck_mat)
	deck.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var bow: Node3D = env._add_box(pivot, Vector3(length * 0.16, 1.55, beam * 0.70), Vector3(-length * 0.43, 1.62, 0.0), hull_mat)
	bow.rotation.z = -0.10
	bow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	if role == "carrier":
		var flight_deck: Node3D = env._add_box(pivot, Vector3(length * 0.98, 0.22, beam * 1.16), Vector3(0.0, 2.98, 0.0), deck_mat)
		flight_deck.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		env._add_box(pivot, Vector3(9.0, 4.0, 5.0), Vector3(length * 0.22, 4.9, -beam * 0.24), hull_mat)
		env._add_box(pivot, Vector3(4.0, 0.65, 4.0), Vector3(length * 0.22, 7.2, -beam * 0.24), detail_mat)
		_add_ship_mast(env, pivot, Vector3(length * 0.22, 8.2, -beam * 0.24), detail_mat)
		return

	var bridge_w := 8.0 if role == "battleship" else 5.2
	var bridge_h := 3.0 if role == "battleship" else 2.2
	env._add_box(pivot, Vector3(bridge_w, bridge_h, beam * 0.48), Vector3(0.0, 4.25, 0.0), hull_mat)
	env._add_box(pivot, Vector3(bridge_w * 0.62, 1.6, beam * 0.38), Vector3(-1.0, 6.45, 0.0), detail_mat)
	_add_ship_mast(env, pivot, Vector3(1.0, 7.5, 0.0), detail_mat)

	if role == "battleship":
		for funnel_index in range(2):
			var funnel_x: float = -8.0 if funnel_index == 0 else 8.0
			var funnel := MeshInstance3D.new()
			var funnel_mesh := CylinderMesh.new()
			funnel_mesh.top_radius = 0.82
			funnel_mesh.bottom_radius = 1.0
			funnel_mesh.height = 3.2
			funnel_mesh.radial_segments = 8
			funnel.mesh = funnel_mesh
			funnel.position = Vector3(funnel_x, 5.0, -1.4)
			funnel.material_override = dark_mat
			funnel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			pivot.add_child(funnel)
		_create_ship_turret(env, pivot, Vector3(-length * 0.34, 3.05, 0.0), detail_mat, 2)
		_create_ship_turret(env, pivot, Vector3(length * 0.34, 3.05, 0.0), detail_mat, 2)
		_create_ship_turret(env, pivot, Vector3(length * 0.12, 3.05, 0.0), detail_mat, 2)
	else:
		_create_ship_turret(env, pivot, Vector3(-length * 0.32, 3.05, 0.0), detail_mat, 1)

static func _add_ship_mast(env: Node3D, parent: Node3D, pos: Vector3, mat: Material) -> void:
	var mast := MeshInstance3D.new()
	var mast_mesh := CylinderMesh.new()
	mast_mesh.top_radius = 0.07
	mast_mesh.bottom_radius = 0.12
	mast_mesh.height = 4.2
	mast_mesh.radial_segments = 6
	mast.mesh = mast_mesh
	mast.position = pos + Vector3(0.0, 2.1, 0.0)
	mast.material_override = mat
	mast.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mast)
	var crossbar: Node3D = env._add_box(parent, Vector3(2.2, 0.10, 0.10), pos + Vector3(0.0, 2.9, 0.0), mat)
	crossbar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

static func _create_ship_turret(env: Node3D, parent: Node3D, pos: Vector3, mat: Material, barrel_count: int) -> void:
	var turret := MeshInstance3D.new()
	var turret_mesh := CylinderMesh.new()
	turret_mesh.top_radius = 0.62
	turret_mesh.bottom_radius = 0.82
	turret_mesh.height = 0.75
	turret_mesh.radial_segments = 10
	turret.mesh = turret_mesh
	turret.position = pos
	turret.material_override = mat
	turret.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(turret)
	for i in range(barrel_count):
		var barrel := MeshInstance3D.new()
		var barrel_mesh := CylinderMesh.new()
		barrel_mesh.top_radius = 0.075
		barrel_mesh.bottom_radius = 0.10
		barrel_mesh.height = 2.8
		barrel_mesh.radial_segments = 6
		barrel.mesh = barrel_mesh
		barrel.rotation.z = -PI * 0.5
		barrel.position = pos + Vector3(-1.55, 0.16, (float(i) - float(barrel_count - 1) * 0.5) * 0.25)
		barrel.material_override = mat
		barrel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(barrel)

static func build_beachhead_props(env: Node3D) -> void:
	WorldBasePropsBuilder._create_watchtower(env, Vector3(-44.0, 0.0, -43.0))
	WorldBasePropsBuilder._create_watchtower(env, Vector3(44.0, 0.0, -43.0))
	WorldBasePropsBuilder._create_radar_dish(env)
	WorldBasePropsBuilder._create_concrete_barriers(env)
	_build_beachhead_hedgehogs(env)

static func _build_beachhead_hedgehogs(env: Node3D) -> void:
	var steel_mat := StandardMaterial3D.new()
	steel_mat.albedo_texture = env._load_tex("res://assets/textures/weapons/receiver_detail.png")
	steel_mat.albedo_color = Color(0.45, 0.42, 0.38)
	steel_mat.metallic = 0.55
	steel_mat.roughness = 0.78
	var positions: Array[float] = [-72.0, -55.0, -38.0, -21.0, -4.0, 13.0, 30.0, 47.0, 64.0]
	for i in range(positions.size()):
		var x: float = float(positions[i])
		var z: float = 25.0 + float(i % 3) * 4.2
		if env._is_inside_bunker_exclusion(Vector2(x, z), 2.0):
			continue
		var hedge := Node3D.new()
		hedge.name = "CzechHedgehog_%02d" % i
		hedge.position = Vector3(x, env._get_ground_height(x, z) + 1.18, z)
		hedge.rotation_degrees = Vector3(35.0, randf_range(0.0, 360.0), 45.0)
		env.add_child(hedge)

		# Three full-length steel beams intersect at their centers on X, Y and Z axes.
		var beam_y: Node3D = env._add_box(hedge, Vector3(0.22, 2.35, 0.22), Vector3.ZERO, steel_mat)
		var beam_x: Node3D = env._add_box(hedge, Vector3(0.22, 2.35, 0.22), Vector3.ZERO, steel_mat)
		beam_x.rotation.z = deg_to_rad(90.0)
		var beam_z: Node3D = env._add_box(hedge, Vector3(0.22, 2.35, 0.22), Vector3.ZERO, steel_mat)
		beam_z.rotation.x = deg_to_rad(90.0)
		beam_y.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		beam_x.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		beam_z.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	# Low bunker-side sandbag piles removed to keep the firing lane unobstructed.
