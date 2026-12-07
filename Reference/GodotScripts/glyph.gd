extends Control
var kind = ""
var ink = Color("eeeade")

func line(points, width = 2.4):
	for i in range(points.size() - 1): draw_line(points[i], points[i + 1], ink, width, true)

func _draw():
	var size = min(rect_size.x, rect_size.y)
	draw_set_transform((rect_size - Vector2(size, size)) * 0.5, 0, Vector2.ONE * size / 32.0)
	match kind:
		"mark":
			draw_colored_polygon(PoolVector2Array([Vector2(0, 25), Vector2(12, 6), Vector2(17, 12), Vector2(20, 8), Vector2(32, 25), Vector2(26, 25), Vector2(20, 16), Vector2(17, 21), Vector2(12, 14), Vector2(5.5, 25)]), ink)
		"flag":
			line([Vector2(7, 28), Vector2(7, 5)], 2.8)
			for y in range(3):
				for x in range(5):
					if (x + y) % 2 == 0: draw_rect(Rect2(8 + x * 3.25, 6 + y * 3.5, 3.4, 3.65), ink)
		"wifi":
			for r in [6, 11, 16]: draw_arc(Vector2(16, 25), r, PI * 1.19, PI * 1.81, 16, ink, 2.2, true)
			draw_circle(Vector2(16, 25), 1.7, ink)
		"settings":
			draw_arc(Vector2(16, 16), 8, 0, TAU, 32, ink, 3, true)
			draw_arc(Vector2(16, 16), 3, 0, TAU, 16, ink, 1.6, true)
			for i in range(8):
				var d = Vector2(cos(i * PI / 4), sin(i * PI / 4))
				draw_line(Vector2(16, 16) + d * 8, Vector2(16, 16) + d * 12, ink, 3.1, true)
		"left", "right", "back":
			var flip = 1 if kind == "right" else - 1
			line([Vector2(16 - flip * 4, 8), Vector2(16 + flip * 4, 16), Vector2(16 - flip * 4, 24)], 2.8)
		"pause":
			draw_rect(Rect2(9, 7, 4, 18), ink)
			draw_rect(Rect2(19, 7, 4, 18), ink)
		"reset":
			draw_arc(Vector2(16, 17), 8.4, - PI * 0.8, PI * 0.85, 27, ink, 2.4, true)
			line([Vector2(8, 6), Vector2(8, 12), Vector2(14, 12)], 2.25)
		"fuel":
			draw_rect(Rect2(8, 7, 14, 20), ink, false, 2)
			draw_rect(Rect2(11, 11, 8, 6), ink)
			line([Vector2(22, 13), Vector2(25, 15), Vector2(25, 23), Vector2(27, 24), Vector2(27, 12), Vector2(24, 9)], 1.8)
		"sound", "mute":
			draw_colored_polygon(PoolVector2Array([Vector2(4, 13), Vector2(10, 13), Vector2(16, 7), Vector2(16, 25), Vector2(10, 19), Vector2(4, 19)]), ink)
			if kind == "sound":
				for r in [6, 10]: draw_arc(Vector2(15, 16), r, - 0.85, 0.85, 12, ink, 2, true)
			else:
				line([Vector2(20, 12), Vector2(27, 20)], 2)
				line([Vector2(27, 12), Vector2(20, 20)], 2)
		"wheel":
			draw_arc(Vector2(16, 16), 10, 0, TAU, 28, ink, 2, true)
			for i in range(3):
				var d = Vector2(cos(i * TAU / 3 + PI / 2), sin(i * TAU / 3 + PI / 2))
				draw_line(Vector2(16, 16), Vector2(16, 16) + d * 9, ink, 2, true)
		"camera":
			draw_rect(Rect2(5, 10, 22, 14), ink, false, 2.2)
			draw_colored_polygon(PoolVector2Array([Vector2(11, 10), Vector2(13, 6), Vector2(19, 6), Vector2(21, 10)]), ink)
			draw_arc(Vector2(16, 17), 4.2, 0, TAU, 20, ink, 2.0, true)
