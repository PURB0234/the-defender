extends RefCounted

# ==============================================================================
# CORE — WAVE TICKET TRACKER & WATCHDOG RECONCILIATION
# ==============================================================================

var active_tickets: Dictionary = {}
var _watchdog_timer: float = 0.0
var _watchdog_reported: bool = false

func reset() -> void:
	active_tickets.clear()
	_watchdog_timer = 0.0
	_watchdog_reported = false

func get_active_count() -> int:
	return active_tickets.size()

func mark_progress() -> void:
	_watchdog_timer = 0.0
	_watchdog_reported = false

func register_ticket(node: Node3D, kind: String, source: String, current_wave: int, elapsed_time: float) -> void:
	if not is_instance_valid(node):
		return
	var ticket_id := node.get_instance_id()
	if active_tickets.has(ticket_id):
		return
	active_tickets[ticket_id] = {
		"kind": kind,
		"node_ref": weakref(node),
		"spawn_wave": current_wave,
		"source": source,
		"registered_at": elapsed_time
	}
	mark_progress()
	print("[WaveTicket][REGISTER] id=%d kind=%s wave=%d source=%s node=%s" % [
		ticket_id, kind, current_wave, source, node.name
	])

func resolve_ticket(node: Node3D, reason: String, current_wave: int) -> void:
	if not is_instance_valid(node):
		return
	var ticket_id := node.get_instance_id()
	if not active_tickets.has(ticket_id):
		return
	var metadata: Dictionary = active_tickets[ticket_id]
	active_tickets.erase(ticket_id)
	mark_progress()
	print("[WaveTicket][RESOLVE] id=%d kind=%s wave=%d reason=%s" % [
		ticket_id, str(metadata.get("kind", "unknown")),
		int(metadata.get("spawn_wave", current_wave)), reason
	])

func reconcile(delta: float, current_wave: int, enemies_pending: int, boat_manifests_count: int, lcm_manifests_count: int) -> void:
	_watchdog_timer += delta
	var stale_ids: Array[int] = []
	for ticket_id_variant in active_tickets.keys():
		var ticket_id := int(ticket_id_variant)
		var metadata: Dictionary = active_tickets[ticket_id]
		var node_ref: WeakRef = metadata.get("node_ref") as WeakRef
		var node_obj: Object = node_ref.get_ref() if is_instance_valid(node_ref) else null
		if not is_instance_valid(node_obj):
			push_warning("[WaveTicket][STALE] id=%d kind=%s wave=%d source=%s registered_at=%.2f node_ref=freed_or_invalid; removing stale ticket." % [
				ticket_id, str(metadata.get("kind", "unknown")),
				int(metadata.get("spawn_wave", -1)), str(metadata.get("source", "unknown")),
				float(metadata.get("registered_at", 0.0))
			])
			stale_ids.append(ticket_id)
	for stale_id: int in stale_ids:
		active_tickets.erase(stale_id)
	if not stale_ids.is_empty():
		mark_progress()
		return

	if _watchdog_reported or _wave_watchdog_ready():
		return
	var has_pending_manifests := boat_manifests_count > 0 or lcm_manifests_count > 0
	var has_pending_work := enemies_pending > 0 or has_pending_manifests or not active_tickets.is_empty()
	if not has_pending_work:
		return
	_watchdog_reported = true
	var ticket_details: Array[String] = []
	for ticket_id_variant in active_tickets.keys():
		var ticket_id := int(ticket_id_variant)
		var metadata: Dictionary = active_tickets[ticket_id]
		var node_ref: WeakRef = metadata.get("node_ref") as WeakRef
		var node_obj: Object = node_ref.get_ref() if is_instance_valid(node_ref) else null
		var validity := "freed"
		var position_text := "n/a"
		var state_text := "n/a"
		if is_instance_valid(node_obj) and node_obj is Node3D:
			var ticket_node := node_obj as Node3D
			validity = "valid"
			position_text = str(ticket_node.global_position)
			state_text = _get_ticket_state(ticket_node, str(metadata.get("kind", "unknown")))
		ticket_details.append("id=%d kind=%s %s pos=%s state=%s source=%s" % [
			ticket_id, str(metadata.get("kind", "unknown")), validity,
			position_text, state_text, str(metadata.get("source", "unknown"))
		])
	print("[WaveWatchdog] wave=%d enemies_to_spawn=%d lcvp_manifests=%d lcm_manifests=%d active_tickets=%d tickets=[%s]" % [
		current_wave, enemies_pending, boat_manifests_count,
		lcm_manifests_count, active_tickets.size(),
		"; ".join(ticket_details)
	])

func _wave_watchdog_ready() -> bool:
	return _watchdog_timer < 12.0

static func _get_ticket_state(node: Node3D, kind: String) -> String:
	if kind == "lcvp_craft" or kind == "lcm3_carrier":
		match int(node.get("motion_state")):
			0: return "approaching"
			1: return "beaching"
			2: return "ramp_opening"
			3: return "disembarking"
			4: return "retreating"
			5: return "destroyed"
	if kind == "lcvp_passenger" or kind == "lcm3_passenger":
		match int(node.get("carrier_state")):
			1: return "embarked"
			2: return "disembarking"
		return "ground_combat"
	if kind == "helicopter":
		match int(node.get("state")):
			7: return "crashing"
			8: return "destroyed"
			_: return "flying"
	if kind == "boss_jet":
		return "flying_or_attacking"
	return "active"
