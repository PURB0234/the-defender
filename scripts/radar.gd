extends Control

# Minimap Radar 360 derajat di pojok kanan atas (gaya The Last Defender).
# Menampilkan arah pandang pemain, semua musuh, Boss berkedip, dan Supply Airdrop (hijau)!

var player_yaw: float = 0.0
var radar_range: float = 115.0
var bunker_position: Vector3 = Vector3.ZERO
var _sweep_angle: float = 0.0
var _pulse_time: float = 0.0
var _redraw_timer: float = 0.0

func _process(delta: float) -> void:
	_sweep_angle = fmod(_sweep_angle + delta * 2.2, TAU)
	_pulse_time += delta
	_redraw_timer -= delta
	if _redraw_timer <= 0.0:
		_redraw_timer = 0.05
		queue_redraw()

func _draw() -> void:
	var rect := Rect2(Vector2.ZERO, size)
	var center := size * 0.5
	var max_r := minf(size.x, size.y) * 0.45

	# Latar kotak hijau militer transparan
	draw_rect(rect, Color(0.07, 0.15, 0.10, 0.80), true)
	draw_rect(rect, Color(0.38, 0.85, 0.48, 0.88), false, 2.0)

	# Cincin jarak radar & garis silang
	draw_arc(center, max_r, 0.0, TAU, 36, Color(0.32, 0.78, 0.42, 0.45), 1.5, true)
	draw_arc(center, max_r * 0.55, 0.0, TAU, 28, Color(0.32, 0.78, 0.42, 0.30), 1.0, true)
	draw_line(Vector2(center.x - max_r, center.y), Vector2(center.x + max_r, center.y), Color(0.3, 0.75, 0.4, 0.25), 1.0)
	draw_line(Vector2(center.x, center.y - max_r), Vector2(center.x, center.y + max_r), Color(0.3, 0.75, 0.4, 0.25), 1.0)

	# Garis sapuan radar berputar
	var sweep_end := center + Vector2(cos(_sweep_angle), sin(_sweep_angle)) * max_r
	draw_line(center, sweep_end, Color(0.45, 1.0, 0.55, 0.42), 1.8)

	# Arah pandang kamera (kerucut hijau muda)
	var aim_ang := -PI * 0.5 - player_yaw
	var fov_half := 0.36
	var p1 := center + Vector2(cos(aim_ang - fov_half), sin(aim_ang - fov_half)) * (max_r * 0.52)
	var p2 := center + Vector2(cos(aim_ang + fov_half), sin(aim_ang + fov_half)) * (max_r * 0.52)
	draw_colored_polygon(PackedVector2Array([center, p1, p2]), Color(0.42, 1.0, 0.42, 0.34))
	draw_line(center, center + Vector2(cos(aim_ang), sin(aim_ang)) * (max_r * 0.62), Color(0.6, 1.0, 0.5, 0.9), 2.0)

	var pulse := 0.65 + 0.35 * sin(_pulse_time * 7.5)

	# Titik Friendly Supply Airdrop (diamond hijau terang berkedip)
	for drop in get_tree().get_nodes_in_group("airdrops"):
		if not is_instance_valid(drop):
			continue
		var dpos: Vector3 = drop.global_position
		var drel := Vector2(dpos.x - bunker_position.x, dpos.z - bunker_position.z) / radar_range * max_r
		if drel.length() > max_r - 4.0:
			drel = drel.normalized() * (max_r - 4.0)
		var dc := center + drel
		var r_sz := 4.8 * pulse + 1.4
		draw_colored_polygon(PackedVector2Array([
			dc + Vector2(0.0, -r_sz),
			dc + Vector2(r_sz, 0.0),
			dc + Vector2(0.0, r_sz),
			dc + Vector2(-r_sz, 0.0)
		]), Color(0.28, 1.0, 0.50, 0.95))

	# Titik musuh pada radar
	for enemy in get_tree().get_nodes_in_group("enemies"):
		if not is_instance_valid(enemy):
			continue
		var pos: Vector3 = enemy.global_position
		var contact_range: float = 350.0 if enemy.is_in_group("helicopters") else radar_range
		var rel := Vector2(pos.x - bunker_position.x, pos.z - bunker_position.z) / contact_range * max_r
		if rel.length() > max_r - 3.0:
			rel = rel.normalized() * (max_r - 3.0)
		var dot_color: Color = enemy.get_radar_color() if enemy.has_method("get_radar_color") else Color.RED
		var is_boss_unit: bool = enemy.has_method("is_boss") and enemy.is_boss()
		if is_boss_unit:
			draw_arc(center + rel, 5.5 + pulse * 2.0, 0.0, TAU, 16, Color(1.0, 0.25, 0.15, 0.9), 1.6)
			draw_circle(center + rel, 4.4, dot_color)
		else:
			draw_circle(center + rel, 3.1, dot_color)

	# Posisi bunker di tengah
	draw_circle(center, 3.5, Color(0.55, 1.0, 0.45))
