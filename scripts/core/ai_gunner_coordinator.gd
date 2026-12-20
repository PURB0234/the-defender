extends RefCounted

# ==============================================================================
# CORE — DUAL BUNKER AI GUNNER COORDINATOR (MAIN BUNKER & DUAL AA TOWER)
# ==============================================================================

const EnvironmentBuilder = preload("res://scripts/environment_builder.gd")
const AIBunkerGunnerScript = preload("res://scripts/player/ai_bunker_gunner.gd")

var ai_main_gunner: Node3D = null
var ai_dual_gunner: Node3D = null
var dual_aa_ground_y: float = 0.0
var flakvierling_assist_enabled: bool = true

func configure_dual_bunker(
	world_node: Node3D,
	player: Node3D,
	env_builder: Node3D,
	sfx: Node,
	bunker_initial_yaw: float,
	has_dual: bool,
	dual_xz: Vector2,
	dual_yaw: float,
	dual_anchor_y: float,
	auto_snap: bool
) -> void:
	if not is_instance_valid(player) or not is_instance_valid(env_builder):
		return
	var terrain_ref: Node3D = env_builder.get("terrain") as Node3D
	if has_dual and is_instance_valid(terrain_ref):
		dual_aa_ground_y = float(terrain_ref.call("get_terrain_height", dual_xz.x, dual_xz.y)) if auto_snap else dual_anchor_y
		player.call("configure_dual_aa_station", Vector3(dual_xz.x, dual_aa_ground_y + EnvironmentBuilder.DUAL_AA_PLAYER_CAMERA_Y, dual_xz.y), dual_yaw, true)
	else:
		player.call("configure_dual_aa_station", Vector3.ZERO, 0.0, false)
	remove_gunners()
	if not has_dual:
		return
	ai_main_gunner = AIBunkerGunnerScript.new()
	ai_main_gunner.name = "AIMainBunkerGunner"
	ai_main_gunner.position = player.global_position - Vector3(0.0, 1.85, 0.0)
	ai_main_gunner.call("setup", "main_bunker", bunker_initial_yaw, sfx)
	world_node.add_child(ai_main_gunner)
	ai_dual_gunner = AIBunkerGunnerScript.new()
	ai_dual_gunner.name = "AIDualAABunkerGunner"
	ai_dual_gunner.position = Vector3(dual_xz.x, dual_aa_ground_y + EnvironmentBuilder.DUAL_AA_WEAPON_MOUNT_Y, dual_xz.y)
	ai_dual_gunner.call("setup", "dual_aa", dual_yaw, sfx)
	world_node.add_child(ai_dual_gunner)
	on_player_station_changed(player, has_dual, false, false)

func remove_gunners() -> void:
	for gunner in [ai_main_gunner, ai_dual_gunner]:
		if is_instance_valid(gunner):
			gunner.queue_free()
	ai_main_gunner = null
	ai_dual_gunner = null

func on_player_station_changed(player: Node3D, has_dual: bool, is_dual_station: bool, transitioning: bool) -> void:
	if not has_dual:
		return
	var player_yaw: float = float(player.get("yaw_rad")) if is_instance_valid(player) else 0.0
	var player_pitch: float = float(player.get("pitch_rad")) if is_instance_valid(player) else 0.0
	if is_instance_valid(ai_main_gunner):
		var main_yaw: float = float(ai_main_gunner.call("get_turret_yaw"))
		var main_pitch: float = float(ai_main_gunner.call("get_turret_pitch"))
		if transitioning and not is_dual_station:
			main_yaw = player_yaw
			main_pitch = player_pitch
		elif not transitioning and is_dual_station:
			main_yaw = player_yaw
			main_pitch = player_pitch
		var player_on_flak88: bool = player.get("_station_is_flak88") == true if is_instance_valid(player) else false
		var main_gunner_is_ai: bool = is_dual_station or player_on_flak88
		ai_main_gunner.call("set_active_ai", not transitioning and main_gunner_is_ai and flakvierling_assist_enabled, main_yaw, main_pitch)
		ai_main_gunner.call("set_turret_visible", transitioning or main_gunner_is_ai)
	if is_instance_valid(ai_dual_gunner):
		var dual_yaw: float = float(ai_dual_gunner.call("get_turret_yaw"))
		var dual_pitch: float = float(ai_dual_gunner.call("get_turret_pitch"))
		if transitioning and is_dual_station:
			dual_yaw = player_yaw
			dual_pitch = player_pitch
		elif not transitioning and not is_dual_station:
			dual_yaw = player_yaw
			dual_pitch = player_pitch
		ai_dual_gunner.call("set_active_ai", not transitioning and not is_dual_station, dual_yaw, dual_pitch)
		ai_dual_gunner.call("set_turret_visible", transitioning or not is_dual_station)

func set_enabled(player: Node3D, has_dual: bool, enabled: bool) -> void:
	if enabled:
		on_player_station_changed(player, has_dual, str(player.call("get_current_weapon_id")) == "dual_autocannon", false)
		return
	var yaw_val: float = float(player.get("yaw_rad")) if is_instance_valid(player) else 0.0
	var pitch_val: float = float(player.get("pitch_rad")) if is_instance_valid(player) else 0.0
	for gunner in [ai_main_gunner, ai_dual_gunner]:
		if is_instance_valid(gunner):
			gunner.call("set_active_ai", false, yaw_val, pitch_val)
			gunner.call("set_turret_visible", false)

func toggle_flakvierling_assist(player: Node3D, hud: CanvasLayer, sfx: Node) -> void:
	flakvierling_assist_enabled = not flakvierling_assist_enabled
	apply_flakvierling_assist_state(player)
	if is_instance_valid(hud):
		if hud.has_method("update_ai_assist_status"):
			hud.call("update_ai_assist_status", flakvierling_assist_enabled)
		hud.call("show_banner", "BANTUAN AI FLAKVIERLING 38: %s" % ("ON" if flakvierling_assist_enabled else "OFF"), 1.8)
	if is_instance_valid(sfx) and sfx.has_method("play"):
		sfx.call("play", "switch", -6.0, 0.04)

func apply_flakvierling_assist_state(player: Node3D) -> void:
	if not is_instance_valid(ai_main_gunner) or not is_instance_valid(player):
		return
	var is_dual: bool = player.call("is_dual_station_active") == true
	var is_flak88: bool = player.get("_station_is_flak88") == true
	var transitioning: bool = player.get("_station_transitioning") == true
	var main_gunner_is_ai: bool = is_dual or is_flak88
	var cur_yaw: float = float(ai_main_gunner.call("get_turret_yaw"))
	var cur_pitch: float = float(ai_main_gunner.call("get_turret_pitch"))
	ai_main_gunner.call("set_active_ai", not transitioning and main_gunner_is_ai and flakvierling_assist_enabled, cur_yaw, cur_pitch)
