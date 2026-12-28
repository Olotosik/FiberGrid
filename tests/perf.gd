extends SceneTree
## Pomiar plynnosci przy duzej sieci. Uzycie: -s tests/perf.gd -- <plik zapisu> [miesiace, gdy zapisu jeszcze nie ma]

const Simulation := preload("res://core/simulation.gd")
const Autopilot := preload("res://core/autopilot.gd")
const B := preload("res://core/balance.gd")
var g: Node


func lap(name: String, times: int, f: Callable) -> void:
	var t := Time.get_ticks_usec()
	var top := 0
	for i in times:
		var a := Time.get_ticks_usec()
		f.call()
		top = maxi(top, Time.get_ticks_usec() - a)
	print("%-34s srednio %8.2f ms, najgorzej %8.2f ms" % [name, (Time.get_ticks_usec() - t) / 1000.0 / times, top / 1000.0])


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	Engine.max_fps = 0
	DirAccess.remove_absolute("user://autopilot.json")
	g = load("res://game/game.tscn").instantiate()
	root.add_child(g)
	await process_frame
	await process_frame
	if not FileAccess.file_exists(a[0]):
		var s := Simulation.new()
		s.world = g.map
		s.jobs.path_finder = g.planner.crew_path
		s.start_new(0, "Autopilot")
		var p := Autopilot.new(s, g.planner)
		while s.month() < int(a[1]):
			s.tick(0.5)
			p.tick(0.5)
		g.save.path = a[0]
		g.save.save(s, 0)
		print("zapis gotowy, klienci ", s.client_units)
		quit()
		return
	DirAccess.copy_absolute(a[0], ProjectSettings.globalize_path("user://autopilot.json"))
	g.config.guide = true
	g.begin_pilot(-1)
	for i in 60:
		await process_frame
	var s: RefCounted = g.sim
	print("klienci %d, wezly %d, kable %d, miesiac %d" % [s.client_units, s.graph.nodes.size(), s.graph.edges.size(), s.month()])
	s.incidents.rate_mult = 1.0
	lap("symulacja, jeden krok", 200, func() -> void: s._step(Simulation.STEP))
	var dt: float = Simulation.STEP
	var ctx := {"age": s.time_s, "clients": s.subscribers.size(), "storm": false, "blizzard": false, "frost": false, "disaster": false}
	for x in [["jobs", func() -> void: s.jobs.tick(dt)], ["weather", s._tick_weather], ["usage", s._tick_usage], ["events", func() -> void: s.events.tick(dt, s)],
		["contracts", func() -> void: s.contracts.tick(dt, s)], ["services", func() -> void: s.services.tick(dt, s)], ["orders", func() -> void: s.orders.tick(dt, s)],
		["rival", func() -> void: s.rival.tick(dt, s)], ["homes", func() -> void: s.homes.tick(dt, s)], ["incidents", func() -> void: s.incidents.tick(dt, ctx)],
		["dispatch", s._auto_dispatch], ["maintenance", func() -> void: s.maintenance.tick(dt, s)], ["disaster", func() -> void: s.disaster.tick(dt, s)],
		["reviews", func() -> void: s.reviews.tick(dt, s)], ["requests", func() -> void: s._tick_requests(dt)], ["satisfaction", func() -> void: s._tick_satisfaction(dt)],
		["missions", s._tick_missions], ["achievements", func() -> void: s.achievements.tick(dt, s)], ["finish", s._tick_finish], ["history", func() -> void: s.history.tick(dt, s)]]:
		lap("  krok/" + x[0], 60, x[1])
	var p: RefCounted = g.pilot
	var sum := {}
	for i in 150:
		for k in 6:
			s._step(dt)
		for name in ["_check_load", "_first_hub", "_disaster", "_incidents", "_continue_plan", "_flats", "_contracts", "_orders", "_connect", "_skills", "_upgrades", "_crews", "_shop", "_expand", "_new_hub", "_new_region", "_campaign", "_care", "_rival"]:
			var t := Time.get_ticks_usec()
			var did = p.call(name)
			t = Time.get_ticks_usec() - t
			var q: Array = sum.get(name, [0, 0])
			sum[name] = [q[0] + t, maxi(q[1], t)]
			if did == true:
				break
	for k in sum:
		if sum[k][0] > 50000:
			print("  mysl/%-16s suma %6.1f ms na mysl, najgorzej %.0f ms" % [k, sum[k][0] / 150000.0, sum[k][1] / 1000.0])
	lap("autopilot, jedna mysl", 60, func() -> void:
		for i in 13:
			s._step(0.25)
		var t := Time.get_ticks_usec()
		g.pilot.think()
		set_meta("mysl", int(get_meta("mysl", 0)) + Time.get_ticks_usec() - t))
	print("   sama mysl: %.2f ms" % (int(get_meta("mysl")) / 60000.0))
	lap("graf: recompute", 20, func() -> void: s.graph.recompute())
	lap("ekonomia: refresh_economy", 20, func() -> void: s.refresh_economy())
	lap("widok sieci: refresh", 10, func() -> void: g.net.refresh())
	lap("drzewa: _clear_trees", 5, func() -> void: g._clear_trees())
	lap("pasek: hud.refresh", 20, func() -> void: g.hud.refresh())
	lap("zasieg: compute", 3, func() -> void: g.Coverage.compute(s))
	g.set_speed(0.0)
	for i in 30:
		await process_frame
	var parts := {"nic": null, "markers": g.markers, "net": g.net, "hud": g.hud, "view": g.view, "gra": g, "nap": g.nap}
	for k in parts:
		var n: Node = parts[k]
		var vis: bool = n is CanvasItem and k in ["markers", "net", "hud", "view"]
		if n != null:
			n.process_mode = Node.PROCESS_MODE_DISABLED
			if vis:
				n.visible = false
		await process_frame
		var t := Time.get_ticks_usec()
		for i in 20:
			await process_frame
		print("pauza bez: %-10s %.1f ms" % [k, (Time.get_ticks_usec() - t) / 20000.0])
		if n != null:
			n.process_mode = Node.PROCESS_MODE_INHERIT
			if vis:
				n.visible = true
	for z in [["_draw_places"], ["_draw_pois"], ["_draw_devices"], ["_draw_work"]]:
		pass
	for v in [1.0, 20.0]:
		g.set_speed(v)
		var list: Array = []
		for i in 200:
			var t := Time.get_ticks_usec()
			await process_frame
			list.append((Time.get_ticks_usec() - t) / 1000.0)
		list.sort()
		print("klatka przy x%d: srednio %.1f ms, mediana %.1f, 95%% %.1f, najgorsza %.1f" % [int(v), list.reduce(func(x: float, y: float) -> float: return x + y, 0.0) / 200.0, list[100], list[190], list[199]])
	quit()
