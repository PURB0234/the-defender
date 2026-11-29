extends Control

# Minimap Radar 360 derajat di pojok kanan atas (gaya The Last Defender).
# Menampilkan arah pandang pemain (kerucut hijau) & posisi semua musuh (titik merah/kuning/biru).

var player_yaw: float = 0.0
var radar_range: float = 115.0
var _sweep_angle: float = 0.0
var _redraw_timer: float = 0.0

func _process(delta: float) -> void:
	_sweep_angle = fmod(_sweep_angle + delta * 2.2, TAU)
	_redraw_timer -= delta
	if _redraw_timer <= 0.0:
		_redraw_timer = 0.08
		queue_redraw()

func _draw() -> void:
	var rect := Rect2(Vector2.ZERO, size)
	var center := size * 0.5
	var max_r := minf(size.x, size.y) * 0.45

	# Latar kotak hijau militer transparan
	draw_rect(rect, Color(0.09, 0.18, 0.12, 0.78), true)
	draw_rect(rect, Color(0.38, 0.85, 0.48, 0.85), false, 2.0)

	# Cincin jarak radar & garis silang
	draw_arc(center, max_r, 0.0, TAU, 36, Color(0.32, 0.78, 0.42, 0.45), 1.5, true)
	draw_arc(center, max_r * 0.55, 0.0, TAU, 28, Color(0.32, 0.78, 0.42, 0.30), 1.0, true)
	draw_line(Vector2(center.x - max_r, center.y), Vector2(center.x + max_r, center.y), Color(0.3, 0.75, 0.4, 0.25), 1.0)
	draw_line(Vector2(center.x, center.y - max_r), Vector2(center.x, center.y + max_r), Color(0.3, 0.75, 0.4, 0.25), 1.0)

	# Garis sapuan radar berputar
	var sweep_end := center + Vector2(cos(_sweep_angle), sin(_sweep_angle)) * max_r
	draw_line(center, sweep_end, Color(0.45, 1.0, 0.55, 0.42), 1.8)

	# Arah pandang kamera (kerucut hijau muda)
	# Di Godot 3D: yaw=0 menghadap -Z (ke atas di radar = sudut -PI/2)
	var aim_ang := -PI * 0.5 - player_yaw
	var fov_half := 0.36
	var p1 := center + Vector2(cos(aim_ang - fov_half), sin(aim_ang - fov_half)) * (max_r * 0.52)
	var p2 := center + Vector2(cos(aim_ang + fov_half), sin(aim_ang + fov_half)) * (max_r * 0.52)
	draw_colored_polygon(PackedVector2Array([center, p1, p2]), Color(0.42, 1.0, 0.42, 0.34))
	draw_line(center, center + Vector2(cos(aim_ang), sin(aim_ang)) * (max_r * 0.62), Color(0.6, 1.0, 0.5, 0.9), 2.0)

	# Titik musuh pada radar
	for enemy in get_tree().get_nodes_in_group("enemies"):
		if not is_instance_valid(enemy):
			continue
		var pos: Vector3 = enemy.global_position
		var rel := Vector2(pos.x, pos.z) / radar_range * max_r
		if rel.length() > max_r - 3.0:
			rel = rel.normalized() * (max_r - 3.0)
		var dot_color: Color = enemy.get_radar_color() if enemy.has_method("get_radar_color") else Color.RED
		draw_circle(center + rel, 3.2, dot_color)

	# Posisi bunker di tengah
	draw_circle(center, 3.5, Color(0.55, 1.0, 0.45))
