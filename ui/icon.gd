extends Control
## Ikony rysowane kodem w siatce 24 x 24.

var icon := "hub":
	set(v):
		icon = v
		queue_redraw()
var color := Color.WHITE:
	set(v):
		color = v
		queue_redraw()


func _draw() -> void:
	var s := minf(size.x, size.y) / 24.0
	if s < 0.02:
		return  # przed ulozeniem okna ikona ma jeszcze zerowy rozmiar
	paint(self, icon, (size - Vector2(24, 24) * s) * 0.5, s, color)


static func paint(ci: CanvasItem, name: String, o: Vector2, s: float, c: Color) -> void:
	var w := 2.0 * s
	var p := func(a: Array) -> PackedVector2Array:
		var r := PackedVector2Array()
		for i in range(0, a.size(), 2):
			r.append(o + Vector2(a[i], a[i + 1]) * s)
		return r
	var line := func(a: Array) -> void: ci.draw_polyline(p.call(a), c, w, true)
	var fill := func(a: Array) -> void: ci.draw_colored_polygon(p.call(a), c)
	var dot := func(x: float, y: float, r: float) -> void: ci.draw_circle(o + Vector2(x, y) * s, r * s, c, true, -1.0, true)
	var ring := func(x: float, y: float, r: float, a0 := 0.0, a1 := TAU) -> void:
		ci.draw_arc(o + Vector2(x, y) * s, r * s, a0, a1, 24, c, w, true)
	match name:
		"hub":
			fill.call([4, 9, 12, 5, 20, 9, 12, 13])
			line.call([4, 9, 4, 17, 12, 21, 20, 17, 20, 9])
			line.call([12, 13, 12, 21])
		"pop":
			line.call([5, 21, 5, 8, 14, 8, 14, 21, 5, 21])
			line.call([14, 12, 19, 12, 19, 21, 14, 21])
			line.call([9.5, 8, 9.5, 3])
			for y in [12, 16]:
				dot.call(8, y, 1.1)
				dot.call(11, y, 1.1)
		"cable":
			ring.call(12, 12, 8.5)
			for a in 3:
				dot.call(12 + cos(a * TAU / 3 - PI / 2) * 3.6, 12 + sin(a * TAU / 3 - PI / 2) * 3.6, 2.0)
		"mufa":
			line.call([18, 3, 18, 22])
			line.call([14.5, 6, 21.5, 6])
			fill.call([5, 17, 5, 9.5, 6.2, 7, 8.5, 6, 10.8, 7, 12, 9.5, 12, 17])
			line.call([3.5, 18, 13.5, 18])
			line.call([12, 12, 18, 12])
		"block":
			line.call([5, 21, 5, 4, 19, 4, 19, 21, 5, 21])
			for y in [8, 12, 16]:
				dot.call(9, y, 1.3)
				dot.call(15, y, 1.3)
		"splitter":
			line.call([2, 12, 9, 12])
			for y in [5, 12, 19]:
				line.call([9, 12, 15, y, 19, y])
				dot.call(20, y, 1.9)
		"crew":
			fill.call([5, 11, 6, 7, 9.5, 4.5, 14.5, 4.5, 18, 7, 19, 11])
			fill.call([3, 11, 21, 11, 21, 13, 3, 13])
			ring.call(12, 13, 6, 0.0, PI)
		"mole":
			fill.call([4, 19, 4.5, 12, 7.5, 7.5, 12, 6, 16.5, 7.5, 19.5, 12, 20, 19])
			line.call([1.5, 20, 22.5, 20])
			ci.draw_circle(o + Vector2(12, 14.5) * s, 2.6 * s, Color(c.inverted(), 0.55), true, -1.0, true)
			for x in [8.8, 15.2]:
				ci.draw_circle(o + Vector2(x, 11) * s, 1.1 * s, Color(c.inverted(), 0.75), true, -1.0, true)
		"ads":
			fill.call([3, 10, 7, 10, 17, 5, 17, 19, 7, 14, 3, 14])
			line.call([8, 14, 10, 20])
			ring.call(17, 12, 4, -PI / 3, PI / 3)
		"map":
			line.call([3, 6, 9, 4, 15, 6, 21, 4, 21, 18, 15, 20, 9, 18, 3, 20, 3, 6])
			line.call([9, 4, 9, 18])
			line.call([15, 6, 15, 20])
		"stats":
			fill.call([4, 13, 8, 13, 8, 20, 4, 20])
			fill.call([10, 8, 14, 8, 14, 20, 10, 20])
			fill.call([16, 4, 20, 4, 20, 20, 16, 20])
		"gear":
			ring.call(12, 12, 5)
			for a in 8:
				var v := Vector2.from_angle(a * TAU / 8)
				line.call([12 + v.x * 6, 12 + v.y * 6, 12 + v.x * 9.5, 12 + v.y * 9.5])
		"alert":
			line.call([12, 3, 22, 20.5, 2, 20.5, 12, 3, 13, 4.7])
			line.call([12, 9, 12, 14.5])
			dot.call(12, 17.5, 1.2)
		"money":
			line.call([2, 6, 22, 6, 22, 18, 2, 18, 2, 6])
			ring.call(12, 12, 3)
		"people":
			dot.call(9, 8, 3.6)
			fill.call([2.5, 20, 3.5, 15, 7, 13, 11, 13, 14.5, 15, 15.5, 20])
			dot.call(17, 9, 2.7)
			fill.call([16.5, 19, 16, 14.5, 15, 13, 19, 13, 21.5, 15, 22, 19])
		"speed":
			ring.call(12, 14, 9, PI, TAU)
			line.call([12, 14, 16.5, 8.5])
			dot.call(12, 14, 1.8)
		"smile":
			ring.call(12, 12, 9)
			dot.call(9, 9.5, 1.3)
			dot.call(15, 9.5, 1.3)
			ring.call(12, 12.5, 4.5, 0.2, PI - 0.2)
		"sad":
			ring.call(12, 12, 9)
			dot.call(9, 9.5, 1.3)
			dot.call(15, 9.5, 1.3)
			ring.call(12, 18, 4.2, PI + 0.3, TAU - 0.3)
		"lock":
			fill.call([5, 11, 19, 11, 19, 21, 5, 21])
			ring.call(12, 11, 4.5, PI, TAU)
		"close":
			line.call([6, 6, 18, 18])
			line.call([18, 6, 6, 18])
		"play":
			fill.call([7, 4, 20, 12, 7, 20])
		"pause":
			fill.call([6, 4, 10, 4, 10, 20, 6, 20])
			fill.call([14, 4, 18, 4, 18, 20, 14, 20])
		"fast":
			fill.call([3, 5, 12, 12, 3, 19])
			fill.call([12, 5, 21, 12, 12, 19])
		"wifi":
			for r in [4.5, 8.5, 12.5]:
				ring.call(12, 19, r, -PI * 0.75, -PI * 0.25)
			dot.call(12, 18.5, 1.8)
		"pole":
			line.call([12, 3, 12, 21])
			line.call([5, 7, 19, 7])
			line.call([7, 11, 17, 11])
			line.call([8, 21, 16, 21])
		"shovel":
			line.call([19, 4, 10, 13])
			line.call([16.5, 2.5, 21, 7])
			fill.call([7, 11.5, 12.5, 17, 9, 21, 3.5, 20.5, 3, 15])
		"wrench":
			line.call([5, 19, 13.5, 10.5])
			ring.call(16, 8, 4.4, 0.0, PI * 1.5)
			dot.call(5, 19, 2.2)
		"consent":
			line.call([3, 8, 12, 3.5, 21, 8, 12, 12.5, 3, 8, 3, 15, 9, 18])
			line.call([11.5, 17, 15, 20.5, 21.5, 13])
		"help":
			ring.call(12, 8.5, 4.6, -PI * 0.95, PI * 0.45)
			line.call([13.4, 12.8, 12, 14, 12, 16])
			dot.call(12, 20, 1.5)
		"check":
			line.call([4, 13, 10, 19, 20, 6])
		"reroute":
			line.call([3, 8, 19, 8, 15, 4])
			line.call([21, 16, 5, 16, 9, 20])
		"task":
			line.call([5, 4, 19, 4, 19, 21, 5, 21, 5, 4])
			line.call([8, 12, 11, 15, 16, 9])
		"sun":
			dot.call(12, 12, 4.5)
			for a in 8:
				var v := Vector2.from_angle(a * TAU / 8)
				line.call([12 + v.x * 7, 12 + v.y * 7, 12 + v.x * 10, 12 + v.y * 10])
		"tv":
			line.call([3, 7, 21, 7, 21, 18, 3, 18, 3, 7])
			line.call([8, 2.5, 12, 7, 16, 2.5])
			line.call([8, 21, 16, 21])
		"phone":
			line.call([5, 4, 9, 4, 10.5, 9, 8, 11, 13, 16, 15, 13.5, 20, 15, 20, 19, 18, 20.5, 12, 18.5, 5.5, 12, 3.5, 6, 5, 4])
		"trophy":
			fill.call([7, 3, 17, 3, 16.2, 10, 14, 13, 10, 13, 7.8, 10])
			ring.call(7, 6.5, 3.2, PI * 0.5, PI * 1.5)
			ring.call(17, 6.5, 3.2, -PI * 0.5, PI * 0.5)
			line.call([12, 13, 12, 18])
			fill.call([7.5, 18, 16.5, 18, 16.5, 21, 7.5, 21])
		"contract":
			line.call([5, 8, 19, 8, 19, 19, 5, 19, 5, 8])
			line.call([9, 8, 9, 5, 15, 5, 15, 8])
			line.call([5, 13, 19, 13])
		"star":
			var pts: Array = []
			for i in 10:
				var v := Vector2.from_angle(-PI / 2.0 + i * PI / 5.0) * (10.0 if i % 2 == 0 else 4.4)
				pts.append_array([12.0 + v.x, 12.8 + v.y])
			fill.call(pts)
		"tree":
			line.call([12, 21, 12, 9])
			line.call([5, 9, 5, 14, 19, 14, 19, 9])
			for v in [[12.0, 6.0], [5.0, 6.5], [19.0, 6.5]]:
				dot.call(v[0], v[1], 3.0)
		"radar":
			dot.call(12.0, 12.0, 2.4)
			ring.call(12.0, 12.0, 6.0)
			ring.call(12.0, 12.0, 10.0)
		"flood":
			for y in [8.0, 13.5, 19.0]:
				line.call([2, y, 5, y - 2.5, 8.5, y, 12, y - 2.5, 15.5, y, 19, y - 2.5, 22, y])
		"wind":
			line.call([2, 9, 15, 9, 18, 7, 17, 4, 14, 4])
			line.call([2, 13.5, 20, 13.5])
			line.call([2, 18, 12, 18, 15, 19.5, 13.5, 22])
		"moon":
			fill.call([14.5, 2.5, 9, 4.2, 5.4, 8.6, 5, 13.6, 7.4, 18.2, 12, 20.8, 17, 20.4, 20.6, 17.4, 15.6, 16.8, 12.2, 13, 11.6, 8])
		"party":
			for a in 5:
				var u := Vector2.from_angle(-PI / 2 + a * TAU / 5)
				var w1 := Vector2.from_angle(-PI / 2 + (a + 0.5) * TAU / 5)
				var w0 := Vector2.from_angle(-PI / 2 + (a - 0.5) * TAU / 5)
				fill.call([12, 12, 12 + w0.x * 4.4, 12 + w0.y * 4.4, 12 + u.x * 10, 12 + u.y * 10, 12 + w1.x * 4.4, 12 + w1.y * 4.4])
		"rain", "storm", "snow", "blizzard":
			dot.call(8, 10, 4)
			dot.call(14, 8.5, 5)
			fill.call([5, 10, 19, 10, 18, 14, 6, 14])
			if name == "storm":
				line.call([13, 14, 10, 18, 14, 18, 11, 23])
			elif name == "rain":
				for x in [8, 12, 16]:
					line.call([x, 16, x - 1.5, 21])
			else:
				for x in [8, 12, 16]:
					dot.call(x, 18 + (x % 3), 1.3)
