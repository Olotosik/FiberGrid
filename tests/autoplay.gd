extends SceneTree
## Autopilot gra bez grafiki. Uzycie: godot --headless --path . -s tests/autoplay.gd -- <miesiace> <0 spokojny|1 trudny> [ziarno]

const B := preload("res://core/balance.gd")
const Simulation := preload("res://core/simulation.gd")
const MapData := preload("res://world/map_data.gd")
const Planner := preload("res://world/route_planner.gd")
const Autopilot := preload("res://core/autopilot.gd")


func _init() -> void:
	var a := OS.get_cmdline_user_args()
	var months := int(a[0]) if a.size() > 0 else 24
	var mode := int(a[1]) if a.size() > 1 else 0
	var map := MapData.new()
	map.load_all()
	var planner := Planner.new(map)
	planner.load_all()
	var s := Simulation.new()
	s.world = map
	s.jobs.path_finder = planner.crew_path
	s.start_new(mode, "Autopilot")
	var p := Autopilot.new(s, planner)
	if a.size() > 2:
		seed(int(a[2]))
		p.rng.seed = int(a[2])
		for r in [s.rng, s.consents.rng, s.jobs.rng, s.services.rng, s.homes.rng, s.disaster.rng, s.contracts.rng, s.orders.rng]:
			r.seed = int(a[2])
	var bad := {}
	s.message.connect(func(t: String, tone: String) -> void:
		if tone == "bad":
			var k := t.left(38)
			bad[k] = int(bad.get(k, 0)) + 1)
	var last := 0
	var t0 := Time.get_ticks_msec()
	while s.month() <= months and not s.over and s.finished_month == 0:
		s.tick(0.5)
		p.tick(0.5)
		if s.month() != last:
			last = s.month()
			if last <= 6 or last % 6 == 0:
				var inc := {"domy": 0.0, "firmy": 0.0, "bloki": 0.0, "duzi": 0.0, "tv_tel": 0.0}
				for c in s.subscribers.values():
					inc["duzi" if c.has("big") else "bloki" if c.has("flats") else "firmy" if c.kind >= 2 else "domy"] += s.internet_price(c)
					inc.tv_tel += s.services_price(c)
				for k in inc:
					inc[k] = int(inc[k])
				print("      ", inc, " utrzymanie ", int(s.upkeep_month))
				print("m%3d kasa %8d zysk %7d klienci %5d poziom %2d wezly %3d hub %d/%s zadow %d obszary %d w zasiegu %s awarie %d | %s | %d s" % [last, s.money, s.income_month - s.upkeep_month, s.client_units, s.level,
					s.count_nodes([1, 2, 3]), s.count_nodes([0]), s.graph.nodes.values().filter(func(n: Dictionary) -> bool: return n.kind == 0).map(func(n: Dictionary) -> int: return n.level), s.satisfaction, s.unlocked.size(),
					p._cover.get("count", []), s.incidents.active.size(), p.goal, (Time.get_ticks_msec() - t0) / 1000])
	print("CEL w miesiącu ", s.finished_month)
	print("AKCJE ", p.counts)
	print("BLEDY ", bad)
	for e in p.log.slice(0, 25 if months > 6 else 100):
		print(e.time, " | ", e.text, " | ", e.why)
	quit()
