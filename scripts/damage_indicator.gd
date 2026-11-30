extends Control

# Indikator arah datangnya tembakan musuh (busur merah melengkung di sekitar crosshair)
# Relatif terhadap player_yaw agar pemain di bunker 360 derajat langsung tahu arah serangan!

var player_yaw: float = 0.0
var _hits: Array[Dictionary] = []

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_CENTER)
	offset_left = -120
	offset_top = -120
	offset_right = 120
	offset_bottom = 120

func register_hit(source_world_pos: Vector3) -> void:
	# Sudut dunia ke arah penyerang (dalam koordinat XZ Godot)
	var world_ang := atan2(source_world_pos.x, -source_world_pos.z)
	_hits.append({"world_angle": world_ang, "alpha": 1.0})
	if _hits.size() > 8:
		_hits.pop_front()
	queue_redraw()

func _process(delta: float) -> void:
	if _hits.is_empty():
		return
	for i in range(_hits.size() - 1, -1, -1):
		_hits[i]["alpha"] = float(_hits[i]["alpha"]) - delta * 1.15
		if float(_hits[i]["alpha"]) <= 0.0:
			_hits.remove_at(i)
	queue_redraw()

func _draw() -> void:
	if _hits.is_empty():
		return
	var center := size * 0.5
	var radius := 82.0
	for hit in _hits:
		var alpha := clampf(float(hit["alpha"]), 0.0, 1.0)
		var world_ang := float(hit["world_angle"])
		# Di Godot, saat player berputar ke kiri (yaw positif), arah depan bergeser ke -yaw di atan2(x, -z)
		var rel_ang := world_ang + player_yaw
		# Di layar 2D: atas = -PI/2, kanan = 0, bawah = +PI/2, kiri = PI
		var screen_ang := -PI * 0.5 + rel_ang
		var col := Color(1.0, 0.16, 0.12, alpha * 0.88)
		draw_arc(center, radius, screen_ang - 0.32, screen_ang + 0.32, 16, col, 6.0, true)
		# Ujung panah segitiga kecil menunjuk tepat ke arah musuh
		var tip := center + Vector2(cos(screen_ang), sin(screen_ang)) * (radius + 14.0)
		var p1 := center + Vector2(cos(screen_ang - 0.12), sin(screen_ang - 0.12)) * (radius + 2.0)
		var p2 := center + Vector2(cos(screen_ang + 0.12), sin(screen_ang + 0.12)) * (radius + 2.0)
		draw_colored_polygon(PackedVector2Array([tip, p1, p2]), col)
