extends RefCounted

# ==============================================================================
# CORE — LEOPARD 2A7A1 SESSION BRIDGE (SPAWN, ENTER/EXIT VEHICLE, HUD SYNC)
# ==============================================================================

const LeopardTankScript = preload("res://scripts/leopard_tank_controller.gd")

var leopard_tank: Node3D = null
var is_driving: bool = false
var _pre_tank_weapon_index: int = 0

static func prewarm() -> void:
	LeopardTankScript.prewarm_fx_resources()

func spawn_tank(
	world_node: Node3D,
	env_builder: Node3D,
	player: Node3D,
	hud: CanvasLayer,
	sfx: Node,
	shell_pool: Node3D,
	save_data: Dictionary,
	bunker_origin_xz: Vector2,
	bunker_initial_yaw: float,
	is_beachhead: bool,
	on_destroyed_cb: Callable,
	allow_controls_on_exit: bool
) -> Node3D:
	if is_driving:
		exit_mode(player, hud, sfx, allow_controls_on_exit, false)
	if is_instance_valid(leopard_tank):
		leopard_tank.queue_free()
		leopard_tank = null
	if not is_instance_valid(world_node):
		return null
	var terrain_ref: Node3D = env_builder.get("terrain") as Node3D if is_instance_valid(env_builder) else null
	var right_dir: Vector3 = Vector3(cos(bunker_initial_yaw), 0.0, -sin(bunker_initial_yaw)).normalized()
	var fwd_dir: Vector3 = Vector3(-sin(bunker_initial_yaw), 0.0, -cos(bunker_initial_yaw)).normalized()
	var spawn_pos: Vector3 = Vector3(bunker_origin_xz.x, 0.0, bunker_origin_xz.y) + right_dir * 14.0 + fwd_dir * 8.0
	if is_instance_valid(terrain_ref) and terrain_ref.has_method("get_terrain_height"):
		spawn_pos.y = float(terrain_ref.call("get_terrain_height", spawn_pos.x, spawn_pos.z))
	leopard_tank = LeopardTankScript.new() as Node3D
	leopard_tank.name = "PlayerLeopard2A7A1"
	leopard_tank.call("configure", world_node, terrain_ref, sfx, shell_pool, spawn_pos, bunker_initial_yaw, is_beachhead)
	world_node.add_child(leopard_tank)
	if is_instance_valid(player):
		leopard_tank.set("damage_multiplier", float(player.get("damage_multiplier")))
	var saved_leo: Variant = save_data.get("leopard_ammo", null)
	if typeof(saved_leo) == TYPE_DICTIONARY:
		leopard_tank.call("load_ammo_save_data", saved_leo)
	if is_instance_valid(hud) and leopard_tank.has_signal("hit_confirmed"):
		leopard_tank.connect("hit_confirmed", Callable(hud, "show_hitmarker"))
	if leopard_tank.has_signal("tank_destroyed") and on_destroyed_cb.is_valid():
		leopard_tank.connect("tank_destroyed", on_destroyed_cb)
	return leopard_tank

func toggle_mode(player: Node3D, hud: CanvasLayer, sfx: Node, allow_controls_after_exit: bool) -> void:
	if not is_instance_valid(leopard_tank):
		if is_instance_valid(hud):
			hud.call("show_banner", "LEOPARD 2A7A1 BELUM TERSEDIA!", 1.8)
		return
	if is_driving:
		exit_mode(player, hud, sfx, allow_controls_after_exit, true)
	else:
		enter_mode(player, hud, sfx)

func enter_mode(player: Node3D, hud: CanvasLayer, sfx: Node) -> void:
	if is_driving or not is_instance_valid(leopard_tank) or not is_instance_valid(player):
		return
	if float(leopard_tank.get("hp")) <= 0.0:
		if is_instance_valid(hud):
			hud.call("show_banner", "LEOPARD 2A7A1 RUSAK! MENUNGGU PERBAIKAN DI WAVE BERIKUTNYA", 2.2)
		return
	_pre_tank_weapon_index = int(player.get("current_index"))
	# Jika sedang di Flak 88, matikan stasiun Flak 88 dengan bersih sebelum masuk tank
	if str(player.call("get_current_weapon_id")) == "flak88_station":
		player.call("select_weapon", 0)
	player.set("controls_enabled", false)
	var w_mount: Node3D = player.get("weapon_mount") as Node3D
	if is_instance_valid(w_mount):
		w_mount.visible = false
	var crosshair_root: Control = hud.get("crosshair_root") as Control if is_instance_valid(hud) else null
	if is_instance_valid(crosshair_root):
		crosshair_root.visible = false
	if leopard_tank.call("activate") == true:
		is_driving = true
		if is_instance_valid(hud) and hud.has_method("set_leopard_driving_mode"):
			hud.call("set_leopard_driving_mode", true)
		if is_instance_valid(sfx) and sfx.has_method("play"):
			sfx.call("play", "switch", -5.0, 0.04)
		if is_instance_valid(hud):
			hud.call("show_banner", "LEOPARD 2A7A1 AKTIF (120MM L/55) — [WASD] JALAN | [E] PELURU | [T] KELUAR", 2.6)
	else:
		player.set("controls_enabled", true)
		if is_instance_valid(w_mount):
			w_mount.visible = true
		if is_instance_valid(crosshair_root):
			crosshair_root.visible = true

func exit_mode(player: Node3D, hud: CanvasLayer, sfx: Node, allow_controls: bool, restore_weapon: bool = true) -> void:
	if not is_driving:
		return
	is_driving = false
	if is_instance_valid(hud) and hud.has_method("set_leopard_driving_mode"):
		hud.call("set_leopard_driving_mode", false)
	if is_instance_valid(leopard_tank):
		leopard_tank.call("deactivate")
	if is_instance_valid(player):
		player.set("controls_enabled", allow_controls)
		var p_cam: Camera3D = player.get("camera") as Camera3D
		if is_instance_valid(p_cam):
			p_cam.make_current()
		var w_mount: Node3D = player.get("weapon_mount") as Node3D
		if is_instance_valid(w_mount):
			w_mount.visible = true
		if restore_weapon:
			player.call("select_weapon", _pre_tank_weapon_index)
	if is_instance_valid(hud):
		var crosshair_root: Control = hud.get("crosshair_root") as Control
		if is_instance_valid(crosshair_root):
			crosshair_root.visible = true
		var radar: Control = hud.get("radar") as Control
		if is_instance_valid(radar) and is_instance_valid(player):
			radar.set("bunker_position", player.call("get_bunker_position"))
		if restore_weapon:
			hud.call("show_banner", "KEMBALI KE BUNKER — TEKAN [T] UNTUK NAIK LEOPARD 2A7A1", 1.8)
	if is_instance_valid(sfx) and restore_weapon and sfx.has_method("play"):
		sfx.call("play", "switch", -5.0, 0.04)

func reset_for_new_game(player: Node3D, hud: CanvasLayer, sfx: Node, save_data: Dictionary, allow_controls: bool) -> void:
	if is_driving:
		exit_mode(player, hud, sfx, allow_controls, false)
	if is_instance_valid(leopard_tank):
		leopard_tank.call("repair_full")
		if is_instance_valid(player):
			leopard_tank.set("damage_multiplier", float(player.get("damage_multiplier")))
		var saved_leo: Variant = save_data.get("leopard_ammo", null)
		if typeof(saved_leo) == TYPE_DICTIONARY:
			leopard_tank.call("load_ammo_save_data", saved_leo)

func repair_if_destroyed() -> void:
	if is_instance_valid(leopard_tank) and float(leopard_tank.get("hp")) <= 0.0:
		leopard_tank.call("repair_full")

func apply_damage_multiplier(mult: float) -> void:
	if is_instance_valid(leopard_tank):
		leopard_tank.set("damage_multiplier", mult)

func try_absorb_bunker_hit(dmg: float, source_pos: Vector3, hud: CanvasLayer, sfx: Node) -> bool:
	if not is_driving or not is_instance_valid(leopard_tank) or leopard_tank.call("is_active") != true:
		return false
	var leo_res: Dictionary = leopard_tank.call("apply_incoming_enemy_hit", dmg, source_pos)
	if float(leo_res.get("damage", 0.0)) > 0.0:
		if is_instance_valid(hud):
			hud.call("flash_damage")
			if source_pos.length_squared() > 0.1:
				hud.call("show_directional_damage", source_pos)
		if is_instance_valid(sfx) and sfx.has_method("play"):
			sfx.call("play", "bunker_hit", -8.0, 0.12)
	return true

func update_hud_navigation(hud: CanvasLayer) -> void:
	if not is_instance_valid(leopard_tank) or not is_instance_valid(hud):
		return
	var tp: Node3D = leopard_tank.get("turret_pivot") as Node3D
	var leo_yaw: float = tp.global_rotation.y if is_instance_valid(tp) else leopard_tank.global_rotation.y
	var radar: Control = hud.get("radar") as Control
	if is_instance_valid(radar):
		radar.set("player_yaw", leo_yaw)
		radar.set("bunker_position", leopard_tank.global_position)
	hud.call("update_damage_indicator_yaw", leo_yaw)
	hud.call("update_compass", leo_yaw)
