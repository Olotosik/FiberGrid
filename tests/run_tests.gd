extends SceneTree
## Testy logiki na prawdziwej mapie: godot --headless --path . -s tests/run_tests.gd

const Release := preload("res://core/release.gd")
const B := preload("res://core/balance.gd")
const Graph := preload("res://core/network_graph.gd")
const Simulation := preload("res://core/simulation.gd")
const Staff := preload("res://core/staff.gd")
const Services := preload("res://core/services.gd")
const Achievements := preload("res://core/achievements.gd")
const SaveSystem := preload("res://core/save_system.gd")
const MapData := preload("res://world/map_data.gd")
const Planner := preload("res://world/route_planner.gd")
const Traffic := preload("res://view/traffic.gd")
const Iso := preload("res://view/iso.gd")

var fails := 0
var checks := 0
var map: MapData
var planner: Planner


func ok(cond: bool, what: String) -> void:
	checks += 1
	if not cond:
		fails += 1
		printerr("BŁĄD: ", what)


func near(a: float, b: float, what: String, eps := 0.01) -> void:
	ok(absf(a - b) <= eps, "%s: %f zamiast %f" % [what, a, b])


func _init() -> void:
	test_graph_loss()
	test_ports_and_roles()
	test_outage_and_backup()
	test_overload()
	var t := Time.get_ticks_msec()
	map = MapData.new()
	ok(map.load_all(), "wczytanie mapy")
	planner = Planner.new(map)
	ok(planner.load_all(), "wczytanie dróg")
	print("mapa wczytana w ", Time.get_ticks_msec() - t, " ms")
	test_map()
	test_cleared()
	test_routes()
	test_consents()
	test_gameplay()
	test_block_and_vat()
	test_day_and_events()
	test_self_repair()
	test_cables()
	test_contracts()
	test_orders()
	test_staff()
	test_workload()
	test_own_poles()
	test_rival()
	test_dig_time()
	test_new_homes()
	test_services()
	test_history()
	test_block_prices()
	test_headquarters()
	test_skills()
	test_disaster()
	test_reviews()
	test_coverage()
	test_maintenance()
	test_traffic()
	test_goals()
	test_requests()
	test_modes()
	test_save()
	test_quick_graph()
	test_growing_costs()
	test_shaders()
	test_release()
	test_local_ads()
	test_learner()
	test_autopilot()
	print("%d sprawdzeń, %d błędów" % [checks, fails])
	quit(1 if fails > 0 else 0)


func line(len_m: float) -> PackedVector2Array:
	return PackedVector2Array([Vector2.ZERO, Vector2(len_m, 0)])


func link(g: Graph, x: int, y: int, len_m: float) -> int:
	var p := g.link_plan(x, y)
	ok(p.ok, "połączenie %d-%d: %s" % [x, y, p.get("reason", "")])
	if not p.ok:
		return 0
	var id := g.add_edge(p.a, p.b, B.Medium.AERIAL, line(len_m), {"standby": p.standby, "state": Graph.EdgeState.OK})
	g.recompute()
	return id


func test_graph_loss() -> void:
	var g := Graph.new()
	var hub := g.add_node(B.Kind.HUB, Vector2.ZERO)
	var s8 := g.add_node(B.Kind.SPLIT8, Vector2.ZERO)
	var s16 := g.add_node(B.Kind.SPLIT16, Vector2.ZERO)
	var c := g.add_node(B.Kind.CLIENT, Vector2.ZERO)
	g.recompute()
	link(g, hub, s8, 1000)
	near(g.nodes[s8].loss, 0.35 + 0.2 + 0.5, "1 km kabla, 2 spawy, złącze")
	link(g, s8, s16, 500)
	near(g.nodes[s16].loss, 1.05 + 3.0 + 0.175 + 0.1 + 0.5, "przelot przez mufę 1:8 zabiera tylko 3 dB")
	link(g, s16, c, 100)
	ok(g.nodes[c].margin > 5.0, "dom za dwiema mufami ma dobry sygnał")
	# Lancuch muf: kilka dziala, ale nie bez konca.
	var last := s8
	var good := 1
	var chain := [s8]
	for i in 9:
		var m := g.add_node(B.Kind.SPLIT8, Vector2(0, 1000 + 300 * i))
		link(g, last, m, 200)
		if g.nodes[m].online and g.house_margin(m) >= B.WEAK_MARGIN_DB:
			good += 1
		last = m
		chain.append(m)
	ok(good >= 4 and good <= 6, "dobry sygnał na %d mufach z rzędu" % good)
	ok(g.house_margin(last) < 0.0, "bardzo długi łańcuch nie działa")
	# POP bez kabla wzmacnia mufy w promieniu, a dalsze korzystaja za nimi.
	var weak: int = chain[5]
	var before := g.house_margin(weak)
	var far := g.add_node(B.Kind.POP, g.nodes[weak].pos + Vector2(B.POP_RANGE_M + 5, 0))
	g.recompute()
	ok(is_equal_approx(g.house_margin(weak), before) and g.boosted_by(far).is_empty(), "POP poza zasięgiem nie pomaga")
	g.nodes[far].pos = g.nodes[weak].pos + Vector2(40, 0)
	g.recompute()
	ok(g.house_margin(weak) > 15.0 and g.boosted_by(far) == [weak], "POP obok sam wzmacnia mufę, bez kabla (%.1f → %.1f)" % [before, g.house_margin(weak)])
	ok(g.house_margin(last) > 0.0 and g.pops_for(weak) == [far], "mufy za wzmocnioną też zyskują")
	g.nodes[far].down = true
	g.recompute()
	ok(is_equal_approx(g.house_margin(weak), before), "wyłączony POP nie wzmacnia")
	g.nodes[far].down = false
	g.nodes[far].pos = Vector2(9000, 9000)
	link(g, weak, far, 20)
	ok(g.house_margin(weak) > 15.0, "POP podłączony kablem za mufą też ją wzmacnia")
	var alone := g.add_node(B.Kind.SPLIT8, Vector2(5000, 0))
	var near_pop := g.add_node(B.Kind.POP, Vector2(5010, 0))
	g.recompute()
	ok(not g.nodes[alone].online and not g.nodes[near_pop].online, "mufa bez kabla nie dostaje sygnału znikąd")
	near(g.margin_after(hub, 500, s8), 28.0 - (0.175 + 0.1 + 0.5) - 10.5 - (0.021 + 0.1 + 0.5), "prognoza dla nowej mufy")


func test_ports_and_roles() -> void:
	var g := Graph.new()
	var hub := g.add_node(B.Kind.HUB, Vector2.ZERO)
	var s8 := g.add_node(B.Kind.SPLIT8, Vector2.ZERO)
	g.recompute()
	ok(not g.link_plan(hub, g.add_node(B.Kind.CLIENT, Vector2.ZERO)).ok, "dom nie łączy się wprost z HUB")
	link(g, s8, hub, 100)
	ok(g.edges.values()[0].a == hub, "kierunek od centrali niezależnie od kolejności dotknięć")
	for i in 8:
		link(g, s8, g.add_node(B.Kind.CLIENT, Vector2.ZERO), 30)
	ok(g.ports_free(s8) == 0, "8 portów zajętych")
	ok(not g.link_plan(s8, g.add_node(B.Kind.CLIENT, Vector2.ZERO)).ok, "dziewiąty dom odrzucony")
	ok(g.online_clients() == 8, "8 klientów online")


func test_outage_and_backup() -> void:
	var g := Graph.new()
	var hub := g.add_node(B.Kind.HUB, Vector2.ZERO)
	var a := g.add_node(B.Kind.SPLIT8, Vector2.ZERO)
	var b := g.add_node(B.Kind.SPLIT8, Vector2.ZERO)
	g.recompute()
	var ea := link(g, hub, a, 300)
	link(g, hub, b, 300)
	var backup := link(g, a, b, 200)
	ok(g.edges[backup].standby, "druga droga zasilania jest rezerwowa")
	ok(g.edges[backup].signal == "standby", "rezerwa nie świeci")
	for i in 4:
		link(g, a, g.add_node(B.Kind.CLIENT, Vector2.ZERO), 30)
	g.edges[ea].state = Graph.EdgeState.CUT
	g.recompute()
	ok(g.online_clients() == 0, "przecięcie odcina klientów")
	var best := g.best_backup_for_outage()
	ok(best.edge == backup and best.gain == 4, "rezerwa przywraca 4 klientów")
	g.edges[backup].activated = true
	g.recompute()
	ok(g.online_clients() == 4 and g.edges[backup].signal == "reroute", "ruch idzie rezerwą na bursztynowo")
	ok(g.edges[ea].signal == "cut", "przecięta linia jest czerwona")


func test_overload() -> void:
	var g := Graph.new()
	var hub := g.add_node(B.Kind.HUB, Vector2.ZERO, {"level": 3})
	var p1 := g.add_node(B.Kind.POP, Vector2.ZERO)
	var p2 := g.add_node(B.Kind.POP, Vector2.ZERO)
	var s1 := g.add_node(B.Kind.SPLIT16, Vector2.ZERO)
	var s2 := g.add_node(B.Kind.SPLIT16, Vector2.ZERO)
	g.recompute()
	link(g, hub, p1, 100)
	link(g, hub, p2, 100)
	link(g, p1, s1, 100)
	link(g, p1, s2, 100)
	var bk := link(g, p2, s2, 100)
	for s in [s1, s2]:
		for i in 3:
			var c := g.add_node(B.Kind.CLIENT, Vector2.ZERO)
			g.demand[c] = 2000.0
			link(g, s, c, 20)
	near(g.nodes[p1].load, 12.0, "obciążenie POP 1")
	near(g.nodes[hub].load, 12.0, "ruch sumuje się w HUB")
	var best := g.best_backup_for_overload(p1)
	ok(best.edge == bk, "przeciążenie da się rozładować rezerwą")
	near(best.gain, 6.0, "odciążenie o 6 Gbps")


func test_cleared() -> void:
	var p: Vector2 = map.chunk_m * Vector2(4, 4) + Vector2(5, 200)
	var tiles: Array = map.set_cleared([p])
	ok(tiles.size() == 2 and Vector2i(3, 4) in tiles and Vector2i(4, 4) in tiles, "HUB przy granicy odświeża oba kafle")
	ok(map.set_cleared([p]).is_empty() and map.cleared_near(Vector2i(4, 4)) == [p] and map.cleared_near(Vector2i(6, 4)).is_empty(), "bez zmian nic się nie przerysowuje")
	ok(map.set_cleared([]).size() == 2, "po usunięciu drzewa wracają")


func test_map() -> void:
	ok(map.regions.size() == 9, "9 obszarów")
	ok(map.clients.size() > 11000, "ponad 11 tys. odbiorców")
	ok(map.region_at(map.regions[0].center) == 0, "środek Skołyszyna leży w Skołyszynie")
	ok(map.clients_near(map.regions[0].center, 300).size() > 10, "domy w centrum Skołyszyna")


func test_routes() -> void:
	var c := map.regions[0].center as Vector2
	var a: Vector2 = planner.nearest_road(c, 200, 3).point
	var b: Vector2 = planner.nearest_road(c + Vector2(500, 150), 300, 3).point
	var r := planner.along_roads(a, b, B.Medium.AERIAL, false)
	ok(not r.is_empty(), "trasa po drogach istnieje")
	ok(r.length >= a.distance_to(b) - 0.1 and r.length < a.distance_to(b) * 4.0, "rozsądna długość trasy: %f" % r.length)
	ok(r.path[0].is_equal_approx(a) and r.path[r.path.size() - 1].is_equal_approx(b), "trasa zaczyna i kończy się w węzłach")
	for i in range(1, r.path.size()):
		ok(r.path[i - 1].distance_to(r.path[i]) < 400.0, "ciągłość trasy")
	var d := planner.direct(a, b, B.Medium.AERIAL, false)
	ok(d.parcels.size() > r.parcels.size(), "skrót przecina więcej prywatnych działek (%d > %d)" % [d.parcels.size(), r.parcels.size()])
	ok(planner.crew_path(a, map.regions[8].center).size() > 10, "ekipa dojedzie ze Skołyszyna do Jasła")
	var t := Time.get_ticks_usec()
	for i in 20:
		planner.along_roads(a, b, B.Medium.AERIAL, false)
	print("trasa: ", (Time.get_ticks_usec() - t) / 20000.0, " ms")


func test_consents() -> void:
	var s := Simulation.new()
	s.world = map
	s.start_new(B.Mode.CALM, "Test")
	s.consents.rng.seed = 7
	var yes := [0, 0]
	for i in 400:
		for m in 2:
			if s.ask_consent("x.%d.%d" % [i, m], m):
				yes[m] += 1
	ok(yes[0] > yes[1] + 60, "na słupy zgadzają się częściej niż na przekop %s" % str(yes))
	s.consents.records["p"] = {"s": "no", "m": 0, "until": 50.0, "tries": 1}
	ok(not s.consents.can_ask("p", 0, 10.0) and s.consents.can_ask("p", 0, 51.0), "ponowna prośba po czasie")
	ok(s.pay_compensation("p", 1) and s.consents.has_consent("p", 0), "odszkodowanie daje zgodę")
	var parcel: String = map.clients.values()[0].parcel
	ok(s.offer_free_internet(parcel, 0) and s.requests.size() == 1, "darmowy internet tworzy zgłoszenie")


func new_sim(mode: int) -> Simulation:
	var s := Simulation.new()
	s.world = map
	s.rng.seed = 11
	s.incidents.rng.seed = 12
	s.consents.rng.seed = 13
	s.jobs.rng.seed = 14
	s.services.rng.seed = 15
	s.events.rng.seed = 16
	s.contracts.rng.seed = 17
	s.jobs.path_finder = planner.crew_path
	s.start_new(mode, "Test")
	return s


## Gra prostym automatem: HUB, splittery przy zgloszeniach, przylacza.
func autoplay(s: Simulation, seconds: float, repair := true) -> void:
	var t := 0.0
	while t < seconds:
		s.tick(1.0)
		t += 1.0
		if repair:
			for i in s.incidents.active.keys():
				s.incidents.dispatch(i)
		if int(t) % 5 != 0:
			continue
		for id in s.requests.keys():
			var c: Dictionary = map.clients[id]
			var best := 0
			var bd := 200.0
			for n in s.graph.nodes.values():
				if B.SPLIT_PORTS.has(n.kind) and s.graph.ports_free(n.id) > 0 and n.online and n.pos.distance_to(c.pos) < bd:
					bd = n.pos.distance_to(c.pos)
					best = n.id
			if best == 0:
				var hub: Dictionary = s.graph.nodes.values()[0]
				if s.money < 9000 or s.graph.ports_free(hub.id) < 1 or s.jobs.queue.size() > 1:
					continue
				var pole := map.nearest_pole(c.pos, 120.0)
				if pole.is_empty():
					continue
				var r := planner.along_roads(hub.pos, pole.pos, B.Medium.AERIAL, false)
				if r.is_empty():
					continue
				for p in r.parcels:
					s.consents.grant(p, 0)
				var sp := s.place_node(B.Kind.SPLIT8, pole.pos, 0)
				if sp != 0:
					s.build_edge(hub.id, sp, r)
			else:
				var r := planner.along_roads(s.graph.nodes[best].pos, c.pos, B.Medium.AERIAL, true, [c.parcel])
				if not r.is_empty() and r.length < B.MAX_DROP_M:
					for p in r.parcels:
						s.consents.grant(p, 0)
					s.connect_client(id, best, r)
		if s.graph.ports_free(s.graph.nodes.values()[0].id) == 0:
			if s.upgrade_cost(s.graph.nodes.values()[0].id) + 3000 < s.money:
				s.upgrade_node(s.graph.nodes.values()[0].id)


func test_gameplay() -> void:
	var s := new_sim(B.Mode.CALM)
	var pos: Vector2 = planner.nearest_road(map.regions[0].center, 200, 3).point
	ok(s.place_node(B.Kind.HUB, pos, 3) == 0, "nie można budować w zablokowanym obszarze")
	var hub := s.place_node(B.Kind.HUB, pos, 0)
	ok(hub != 0 and is_equal_approx(s.money, 52000.0), "HUB kosztuje 8000 zł")
	var clock := Time.get_ticks_msec()
	for minute in [5, 10, 20, 30, 45]:
		autoplay(s, minute * 60.0 - s.time_s)
		print("  %2d min: klienci %d, konto %s, przychód %s/mies., utrzymanie %s, poziom %d, zadowolenie %d%%, awarie %d, km %.1f" % [
			minute, s.subscribers.size(), B.money_text(s.money), B.money_text(s.income_month), B.money_text(s.upkeep_month),
			s.level, s.satisfaction, s.stats.outages, s.graph.total_length_km()])
	print("  30 min gry policzone w ", Time.get_ticks_msec() - clock, " ms")
	ok(s.subscribers.size() > 20, "sieć rośnie")
	ok(s.income_month > s.upkeep_month, "sieć zarabia")
	ok(s.stats.outages > 0 and s.stats.repairs > 0, "były awarie i naprawy")
	ok(s.mission_index >= 4, "zadania postępują")
	var before := s.graph.online_clients()
	var target := 0
	for e in s.graph.edges.values():
		if e.state == Graph.EdgeState.OK and s.graph.nodes[e.a].kind == B.Kind.HUB and s.graph.nodes[e.b].clients > 1:
			target = e.id
	for i in s.incidents.active.keys():
		s.incidents.resolve(i)
	var inc := s.incidents.start_cut(target, "excavator")
	ok(inc.clients > 1 and s.graph.online_clients() < before + 1, "awaria odcina klientów")
	s.money = maxf(s.money, 5000.0)
	var m := s.money
	ok(s.incidents.dispatch(inc.id) and is_equal_approx(s.money, m - 1800), "wysłanie ekipy kosztuje")
	ok(not s.incidents.dispatch(inc.id), "nie wysyła dwa razy")
	for i in 100:
		s.tick(1.0)
	ok(not s.incidents.active.has(inc.id), "ekipa naprawiła kabel")
	var seen := {}
	for i in 300:
		for k in s.incidents.active.keys():
			s.incidents.resolve(k)
		var x := s.incidents.spawn_random({"storm": false, "blizzard": i % 2 == 0, "frost": true})
		seen[x.type] = seen.get(x.type, 0) + 1
	ok(seen.has("snowstorm") and seen.has("marten"), "śnieżyca i kuna występują %s" % str(seen))
	for k in s.incidents.active.keys():
		s.incidents.resolve(k)


func test_block_and_vat() -> void:
	var s := new_sim(B.Mode.CALM)
	near(s.price_of({"plan": 0, "units": 1, "kind": 0}), 49.0, "dom płaci cennik")
	near(s.price_of({"plan": 0, "units": 1, "kind": 2}), 60.27, "firma płaci cennik + 23% VAT")
	var block := 0
	for id in map.clients:
		if map.clients[id].kind == 1 and map.clients[id].region == 0:
			ok(block == 0, "w Skołyszynie jest jeden blok")
			block = id
	ok(block != 0 and map.clients[block].units == 12, "blok ma 12 mieszkań")
	ok(str(map.clients[block].parcel).ends_with(".567/6"), "blok stoi na działce 567/6")
	var c: Dictionary = map.clients[block]
	s.money = 90000.0
	s.level = 3
	ok(s.place_node(B.Kind.SPLIT8, c.pos + Vector2(0, 7), 0) == 0, "mufa tylko na istniejącym słupie")
	var hub := s.place_node(B.Kind.HUB, planner.nearest_road(c.pos, 200, 3).point, 0)
	var pole := map.nearest_pole(c.pos, 120.0)
	var m := s.place_node(B.Kind.SPLIT8, pole.pos, 0)
	ok(m != 0, "mufa na słupie")
	var r := planner.along_roads(s.graph.nodes[hub].pos, pole.pos, 0, false)
	for p in r.parcels:
		s.consents.grant(p, 1)
	s.build_edge(hub, m, r)
	s.add_request(block, 0, false)
	r = planner.along_roads(pole.pos, c.pos, 0, true, [c.parcel])
	for p in r.parcels:
		s.consents.grant(p, 1)
	var before := s.money
	s.connect_client(block, m, r)
	ok(before - s.money >= B.CABINET_COST[0], "szafa kosztuje %d zł" % B.CABINET_COST[0])
	for i in 200:
		s.tick(1.0)
	for k in s.incidents.active.keys():
		s.incidents.resolve(k)
	ok(s.subscribers.has(block) and s.subscribers[block].wait.size() >= 2, "mieszkańcy czekają")
	var idle := func() -> void:
		for i in 400:
			for k in s.incidents.active.keys():
				s.incidents.resolve(k)
			if s.jobs.find("flats", block).is_empty() and s.jobs.find("szafa", block).is_empty():
				return
			s.tick(1.0)
	while s.subscribers[block].units + s.flats_going(s.subscribers[block]) < 8:
		s.subscribers[block].wait.append(1)
		s.connect_flat(block)
	ok(s.subscribers[block].units == 0 and s.jobs.queue.size() + s.jobs.crews.filter(func(c: Dictionary) -> bool: return not c.job.is_empty() and c.job.kind == "flats").size() >= 1, "najpierw ekipa musi dojechać")
	var mid := new_sim(B.Mode.CALM)
	mid.from_dict(JSON.parse_string(JSON.stringify(s.to_dict())))
	ok(mid.flats_going(mid.subscribers[block]) == 8 and not mid.jobs.find("flats", block).is_empty(), "montaż przetrwa zapis")
	idle.call()
	ok(s.subscribers[block].units == 8 and s.flats_going(s.subscribers[block]) == 0, "jeden wyjazd podłącza osiem mieszkań")
	s.subscribers[block].wait.append(1)
	ok(not s.connect_flat(block), "szafa ma 8 portów")
	ok(s.upgrade_cabinet(block) and not s.upgrade_cabinet(block) and s.subscribers[block].cab == 1, "szafę też montuje ekipa")
	idle.call()
	s.subscribers[block].wait.append(1)
	ok(s.connect_flat(block), "po rozbudowie są porty")
	idle.call()
	ok(s.subscribers[block].cab == 2 and s.subscribers[block].units == 9, "po rozbudowie wchodzi dziewiąte mieszkanie")
	ok(s.graph.online_clients() == 9, "9 mieszkań online: %d" % s.graph.online_clients())
	s.refresh_economy()
	ok(s.income_month > 9 * B.FLAT_PRICE[0] - 1 and s.income_month < 9 * B.PLANS[1].price, "mieszkania płacą mniej niż domy: %d" % s.income_month)
	var inc := s.incidents.start_cabinet(s.subscribers[block].node)
	ok(s.graph.online_clients() == 0 and inc.clients == 9, "awaria szafy odcina blok")
	s.incidents.dispatch(inc.id)
	for i in 80:
		s.tick(1.0)
	ok(s.graph.online_clients() >= 9, "szafa naprawiona")
	ok(s.swap_splitter(m) and s.graph.nodes[m].kind == B.Kind.SPLIT16, "wymiana splittera w mufie")
	var copy := new_sim(B.Mode.CALM)
	var data = JSON.parse_string(JSON.stringify(s.to_dict()))
	data.subs["5"] = data.subs[str(block)].duplicate()
	copy.from_dict(data)
	ok(copy.subscribers[block].flats == s.subscribers[block].flats and copy.graph.online_clients() == s.graph.online_clients(), "zapis bloku")
	ok(not copy.subscribers.has(5) and copy.map_refund > 0.0, "nieistniejący budynek znika ze zwrotem")


func test_day_and_events() -> void:
	var s := new_sim(B.Mode.CALM)
	near(s.hour(), 7.0, "dzień zaczyna się o 7:00", 0.01)
	s.time_s = B.MONTH_S * B.DAY_SHARE * 0.5
	near(s.hour(), 13.5, "środek dnia", 0.01)
	near(s.darkness(), 0.0, "w dzień jest jasno", 0.001)
	s.time_s = B.MONTH_S * 0.92
	ok(s.hour() < 5.0 and s.darkness() == 1.0, "w nocy jest ciemno (%.1f)" % s.hour())
	var ev: RefCounted = s.events
	var hub: int = s.graph.add_node(B.Kind.HUB, Vector2.ZERO)
	var mufa: int = s.graph.add_node(B.Kind.SPLIT16, Vector2.ZERO)
	s.graph.recompute()
	link(s.graph, hub, mufa, 100)
	for i in 10:
		var c: int = s.graph.add_node(B.Kind.CLIENT, Vector2(i, 0))
		s.graph.recompute()
		link(s.graph, mufa, c, 50)
		s.subscribers[-1 - i] = {"node": c, "plan": 0, "units": 1, "sat": 80.0, "kind": 0, "free_until": 0.0}
		s.graph.demand[c] = 100.0
	s.graph.usage = 1.0
	s.graph.recompute()
	near(s.graph.nodes[hub].load, 1.0, "ruch bez wydarzenia")
	ok(s.graph.root_of(s.subscribers[-1].node) == hub, "klient wie, z której centrali ma sygnał")
	for good in [true, false]:
		s.time_s = 1000.0
		ev.open("match", {"name": "Stadion", "pos": Vector2.ZERO}, ev._audience(s, Vector2.ZERO), s.time_s)
		var got: Array = []
		ev.finished.connect(func(e: Dictionary) -> void: got.append(e), CONNECT_ONE_SHOT)
		var before: float = s.money
		s.time_s += B.EVENT_NOTICE_S + 0.1
		ev.tick(0.5, s)
		near(s.graph.nodes[hub].load, 1.9, "mecz podnosi ruch o 90%")
		var kept: Dictionary = JSON.parse_string(JSON.stringify(ev.to_dict()))
		ev.from_dict(kept, s)
		s.graph.recompute()
		near(s.graph.nodes[hub].load, 1.9, "wydarzenie przeżywa zapis i wczytanie")
		if not good:
			for e in s.graph.edges.values():
				if e.b == mufa:
					e.state = Graph.EdgeState.CUT
			s.graph.recompute()
		for k in 120:
			s.time_s += 0.5
			if not ev.current.is_empty():
				ev.tick(0.5, s)
		ok(got.size() == 1 and got[0].success == good, "wydarzenie rozliczone: %s" % good)
		near(s.money - before, 300.0 if good else 0.0, "premia za wydarzenie", 0.5)
		ok(s.graph.boost.is_empty(), "po wydarzeniu ruch wraca do normy")


func test_self_repair() -> void:
	for mode in [B.Mode.CALM, B.Mode.HARD]:
		var s := new_sim(mode)
		var hub: int = s.graph.add_node(B.Kind.HUB, Vector2.ZERO)
		var mufa: int = s.graph.add_node(B.Kind.SPLIT8, Vector2(500, 0))
		s.graph.recompute()
		var e := link(s.graph, hub, mufa, 500)
		var before: float = s.graph.nodes[mufa].loss
		var inc: Dictionary = s.incidents.start_cut(e, "line_break")
		ok(not s.graph.nodes[mufa].online and s.can_self_repair(inc.id), "przerwę można naprawić samemu")
		var cash: float = s.money
		ok(s.self_repair(inc.id, 0.3), "spaw gotowy")
		near(s.money, cash - B.SELF_REPAIR_COST, "tylko koszt materiałów", 0.5)
		near(s.graph.nodes[mufa].loss - before, 0.0 if mode == B.Mode.CALM else 0.2, "strata po słabym spawie, tryb %d" % mode, 0.001)
		ok(s.incidents.active.is_empty() and s.graph.nodes[mufa].online, "internet wrócił")
		var g := Graph.new()
		g.from_dict(JSON.parse_string(JSON.stringify(s.graph.to_dict())))
		g.recompute()
		near(g.nodes[mufa].loss, s.graph.nodes[mufa].loss, "strata spawu zapisuje się", 0.002)
		inc = s.incidents.start_cut(e, "marten")
		s.incidents.dispatch(inc.id)
		ok(not s.can_self_repair(inc.id), "gdy jedzie ekipa, nie ma trybu montera")
	near(Simulation.self_repair_bonus(0.03), 300.0, "premia za mistrzowski spaw")
	near(Simulation.self_repair_bonus(0.2), 0.0, "słaby spaw bez premii")


## Trasa testowa po prostej, bez zgod.
func flat_route(a: Vector2, b: Vector2, medium := 0, drop := false) -> Dictionary:
	return {"path": PackedVector2Array([a, b]), "length": a.distance_to(b), "medium": medium, "poles": 0, "own_poles": 0, "drop": drop, "parcels": []}


func run(s: Simulation, seconds: float) -> void:
	for i in int(seconds * 2):
		s.time_s += 0.5
		s.jobs.tick(0.5)
		s.contracts.tick(0.5, s)
		s.orders.tick(0.5, s)


func reload(s: Simulation) -> Simulation:
	var t := new_sim(s.mode)
	t.from_dict(JSON.parse_string(JSON.stringify(s.to_dict())))
	return t


func test_cables() -> void:
	var s := new_sim(B.Mode.CALM)
	s.level = 5
	s.money = 90000.0
	var at := {"h": Vector2.ZERO, "a": Vector2(400, 0), "b": Vector2(400, 300)}
	var h: int = s.graph.add_node(B.Kind.HUB, at.h)
	var a: int = s.graph.add_node(B.Kind.SPLIT8, at.a)
	var b: int = s.graph.add_node(B.Kind.SPLIT8, at.b)
	s.graph.recompute()
	var ha: int = s.build_edge(h, a, flat_route(at.h, at.a))
	var hb: int = s.build_edge(h, b, flat_route(at.h, at.b))
	ok(s.salvage_of(hb) in [Simulation.route_cost(flat_route(at.h, at.b)), Simulation.route_cost(flat_route(at.h, at.b)) / 2], "zwrot za kabel w budowie")
	run(s, 200)
	var ids: Array = map.clients.keys().filter(func(i: int) -> bool: return map.clients[i].kind == 0).slice(0, 4)
	for i in 4:
		var c: int = s.graph.add_node(B.Kind.CLIENT, Vector2(420 + i, 10), {"ref": ids[i]})
		s.graph.recompute()
		link(s.graph, a, c, 30)
		s.subscribers[ids[i]] = {"node": c, "plan": 0, "units": 1, "sat": 80.0, "kind": 0, "free_until": 0.0}
	var ab: int = s.build_edge(a, b, flat_route(at.a, at.b))
	run(s, 120)
	ok(s.graph.edges[ab].standby and s.graph.online_clients() == 4, "pętla gotowa, 4 klientów")
	ok(s.removal_impact(ha) == 0 and s.graph.edges[ha].state == 1, "zapas przejmie ruch, podgląd niczego nie psuje")
	# Przebudowa na przekop: stary kabel dziala do konca.
	var ports: int = s.graph.ports_used(h)
	var cash: float = s.money
	var r := flat_route(at.h, at.a, B.Medium.BURIED)
	var price: int = s.rebuild_cost(ha, r)
	ok(price == Simulation.route_cost(r) - s.salvage_of(ha), "przebudowa kosztuje różnicę")
	var fresh: int = s.rebuild_cable(ha, h, r)
	near(cash - s.money, price, "pobrano koszt przebudowy", 0.5)
	ok(s.graph.ports_used(h) == ports and not s.can_rebuild(ha), "przebudowa nie zajmuje drugiego portu")
	ok(s.graph.online_clients() == 4, "stary kabel działa w trakcie prac")
	s = reload(s)
	ok(s.graph.edges[fresh].replaces == ha, "przebudowa przeżywa zapis i wczytanie")
	run(s, 300)
	ok(not s.graph.edges.has(ha) and s.graph.edges[fresh].medium == B.Medium.BURIED and s.graph.edges[fresh].replaces == 0, "nowy kabel zastąpił stary")
	ok(s.graph.online_clients() == 4 and s.graph.ports_used(h) == ports, "klienci mają internet po przebudowie")
	# Przebudowa przecietego kabla konczy awarie.
	s.incidents.start_cut(fresh, "excavator")
	ok(s.graph.online_clients() == 0, "awaria odcina klientów")
	var again: int = s.rebuild_cable(fresh, h, flat_route(at.h, at.a))
	run(s, 200)
	ok(s.incidents.active.is_empty() and s.graph.online_clients() == 4 and s.graph.edges.has(again), "przebudowa usuwa też awarię")
	# Usuniecie: zapas zostaje linia podstawowa.
	cash = s.money
	var back: int = s.salvage_of(again)
	ok(s.remove_cable(again), "kabel usunięty")
	near(s.money - cash, back, "zwrot za kabel", 0.5)
	ok(s.graph.online_clients() == 4 and not s.graph.edges[ab].standby, "linia zapasowa jest teraz podstawową")
	var c0: int = s.subscribers[ids[0]].node
	var drop: int = s.graph.adjacency[c0][0]
	ok(s.is_only_line(drop) and s.remove_cable(drop) and not s.subscribers.has(ids[0]) and not s.graph.nodes.has(c0), "usunięcie przyłącza kończy umowę")
	ok(not s.remove_device(a), "mufy z klientami nie da się usunąć")
	# Przepiecie domu do innej mufy.
	var c1: int = s.subscribers[ids[1]].node
	var free_a: int = s.graph.ports_free(a)
	ok(s.rebuild_cable(s.graph.adjacency[c1][0], b, flat_route(at.b, s.graph.nodes[c1].pos, 0, true)) != 0, "dom przepinany do drugiej mufy")
	run(s, 120)
	ok(s.graph.ports_free(a) == free_a + 1 and s.graph.other_end(s.graph.edges[s.graph.adjacency[c1][0]], c1) == b and s.graph.nodes[c1].online, "dom działa z drugiej mufy")
	ok(s.removal_impact(s.graph.adjacency[b].filter(func(e: int) -> bool: return s.graph.other_end(s.graph.edges[e], b) == h)[0]) == 3, "ostrzeżenie: 3 klientów straci internet")
	for id in [ids[2], ids[3]]:
		s.remove_cable(s.graph.adjacency[s.subscribers[id].node][0])
	s.remove_cable(ab)
	ok(s.can_remove_node(a) and s.remove_device(a) and not s.graph.nodes.has(a), "pusta mufa usunięta")
	ok(not s.can_remove_node(h), "jedynego HUB-a nie da się usunąć")
	# Przerwana budowa przylacza oddaje zgloszenie.
	s.add_request(ids[3], 1, false)
	var e: int = s.connect_client(ids[3], b, flat_route(at.b, map.clients[ids[3]].pos, 0, true))
	ok(e != 0 and s.pending.has(ids[3]) and s.remove_cable(e) and s.requests.has(ids[3]) and not s.pending.has(ids[3]), "przerwana budowa oddaje zgłoszenie")


func test_contracts() -> void:
	print("duże miejsca na mapie: ", map.big_places.size(), ", w Skołyszynie: ", map.big_places.keys().filter(func(i: int) -> bool: return map.clients[i].region == 0).map(func(i: int) -> String: return map.big_places[i]))
	ok(map.big_places.size() > 30, "są duzi klienci na mapie")
	for mode in [B.Mode.CALM, B.Mode.HARD]:
		var s := new_sim(mode)
		s.level = 5
		s.money = 200000.0
		var id: int = map.big_places.keys().filter(func(i: int) -> bool: return map.big_places[i] in ["Urząd", "Przychodnia", "Ośrodek zdrowia", "Straż pożarna"])[0]
		var p: Vector2 = map.clients[id].pos
		var h: int = s.graph.add_node(B.Kind.HUB, p + Vector2(200, 0))
		var h2: int = s.graph.add_node(B.Kind.HUB, p + Vector2(0, 250))
		s.graph.recompute()
		s.contracts.offer(id, s)
		ok(s.contracts.accept(id, s) and s.contracts.offers[id].state == "signed", "umowa podpisana")
		var e1: int = s.connect_big(id, h, flat_route(p + Vector2(200, 0), p))
		ok(e1 != 0 and s.pending.has(id), "kabel do dużego klienta w budowie")
		s = reload(s)
		run(s, 120)
		ok(s.subscribers.has(id) and s.subscribers[id].has("big") and s.contracts.offers.is_empty(), "umowa działa")
		var u: Dictionary = s.subscribers[id]
		near(s.price_of(u), u.big.pay, "bez linii zapasowej płaci całość", 0.5)
		var e2: int = s.build_edge(h2, u.node, flat_route(p + Vector2(0, 250), p))
		ok(e2 != 0 and s.graph.edges[e2].standby, "drugi kabel jest zapasem")
		run(s, 120)
		near(s.price_of(u), u.big.pay, "zapas nie zmienia zapłaty", 0.5)
		var inc: Dictionary = s.incidents.start_cut(e1, "line_break")
		ok(not s.graph.nodes[u.node].online, "awaria głównego kabla")
		run(s, 1)
		ok(s.graph.nodes[u.node].online and int(u.big.auto) == e2, "sam przełączył się na zapas")
		s = reload(s)
		u = s.subscribers[id]
		s.incidents.resolve(inc.id)
		run(s, 1)
		ok(s.graph.nodes[u.node].online and int(u.big.auto) == 0 and not s.graph.edges[e2].activated, "po naprawie wraca na główny kabel")
		s.graph.edges[e1].state = 2
		s.graph.edges[e2].state = 2
		s.graph.recompute()
		var cash: float = s.money
		run(s, B.MONTH_S + 1)
		near(cash - s.money, u.big.pay * B.BIG_FINE if mode == B.Mode.HARD else 0.0, "kara tylko w trybie trudnym", 0.5)
	var t := new_sim(B.Mode.CALM)
	var d := t.to_dict()
	d.erase("mission_id")
	d.mission = 9
	t.from_dict(JSON.parse_string(JSON.stringify(d)))
	ok(t.mission().id == "reg2", "stary zapis zachowuje bieżące zadanie")


## Siec przy stadionie w Skolyszynie z jednym HUB-em, gotowa na zlecenia.
func order_sim(mode: int) -> RefCounted:
	var s := new_sim(mode)
	s.level = 5
	s.money = 300000.0
	var c: Vector2 = map.pois.filter(func(p: Dictionary) -> bool: return p.name == "Stadion" and map.region_at(p.pos) == 0)[0].pos
	s.graph.add_node(B.Kind.HUB, c + Vector2(150, 40), {"level": 3, "name": "HUB-01"})
	s.graph.add_node(B.Kind.HUB, c + Vector2(-200, 60), {"level": 3, "name": "HUB-02"})
	s.graph.recompute()
	s.jobs.base_pos = c
	s.orders.next_at = 1e9
	s.contracts.next_at = 1e9
	s.events.next_at = 1e9
	s.incidents.rng.seed = 3
	return s


func test_orders() -> void:
	const Orders := preload("res://core/orders.gd")
	for mode in [B.Mode.CALM, B.Mode.HARD]:
		var s := order_sim(mode)
		var got: Array = []
		var watch := func(x: RefCounted) -> void: x.orders.finished.connect(func(o: Dictionary, paid: float) -> void: got.append([o.kind, paid]))
		watch.call(s)
		# Impreza: kabel, zapis w trakcie, zaplata i sprzatanie.
		ok(s.orders.offer("fete", s) and s.orders.waiting(), "propozycja imprezy")
		var full: float = Orders.gross(s.orders.current)
		near(full, s.orders.current.pay * 1.23, "zapłata z VAT", 1.0)
		ok(s.orders.accept(s) and s.orders.current.state == "work", "zlecenie przyjęte")
		var at := Vector2(s.orders.current.x, s.orders.current.y)
		var src: Dictionary = Orders.sources(at, s)[0]
		ok(map.obstacle_at(at, 2.0) == "" and s.orders.connect_place(src.id, flat_route(src.pos, at), s) != 0, "kabel do sceny")
		s = reload(s)
		watch.call(s)
		for i in 200:
			if s.orders.current.get("state", "") == "on":
				break
			run(s, 1)
		ok(s.orders.current.state == "on" and s.graph.nodes[s.orders.current.node].online, "impreza trwa")
		s = reload(s)
		watch.call(s)
		ok(s.graph.demand[s.orders.current.node] > 0.0, "ruch imprezy po wczytaniu")
		var units: int = s.graph.online_clients()
		ok(units == 0, "scena nie liczy się jako klient")
		run(s, B.ORDER_FETE_S + 5)
		ok(got == [["fete", full]] and s.orders.current.is_empty() and s.graph.edges.is_empty() and s.graph.nodes.size() == 2, "impreza opłacona, kabel zdjęty %s" % str(got))
		ok(s.stats.orders == 1, "licznik zleceń")
		# Kabel pod ziemie.
		var hubs: Array = s.graph.nodes.keys()
		var m: int = s.graph.add_node(B.Kind.SPLIT8, s.graph.nodes[hubs[0]].pos + Vector2(120, 0), {"name": "M-01"})
		wire(s.graph, hubs[0], m)
		ok(s.orders.offer("bury", s) and s.orders.accept(s), "zlecenie na przekop")
		var old: int = s.orders.current.edge
		var r := flat_route(s.graph.nodes[hubs[0]].pos, s.graph.nodes[m].pos)
		r.medium = B.Medium.BURIED
		ok(s.rebuild_cable(old, hubs[0], r) != 0, "przebudowa ruszyła")
		run(s, 10)
		s = reload(s)
		watch.call(s)
		run(s, 160)
		ok(got.size() == 2 and got[1][0] == "bury" and got[1][1] > 0.0, "kabel w ziemi opłacony")
		# Pomoc sasiadowi.
		ok(s.orders.offer("help", s) and s.orders.accept(s) and s.orders.send_crew(s) and not s.orders.send_crew(s), "ekipa do sąsiada")
		s = reload(s)
		watch.call(s)
		run(s, 150)
		ok(got.size() == 3 and got[2][1] > 0.0, "sąsiad zapłacił")
		# Wi-Fi zostaje na mapie.
		ok(s.orders.offer("wifi", s) and s.orders.accept(s), "zlecenie na Wi-Fi")
		at = Vector2(s.orders.current.x, s.orders.current.y)
		src = Orders.sources(at, s)[0]
		s.orders.connect_place(src.id, flat_route(src.pos, at), s)
		run(s, 60 + B.ORDER_WIFI_MONTHS * B.MONTH_S)
		ok(got.size() == 4 and got[3][1] > 0.0 and s.orders.spots.size() == 1 and s.graph.nodes.has(s.orders.spots[0]), "punkt Wi-Fi zostaje")
		s = reload(s)
		watch.call(s)
		ok(s.orders.spots.size() == 1, "punkt Wi-Fi po wczytaniu")
		# Termin.
		ok(s.orders.offer("help", s) and s.orders.accept(s), "zlecenie na czas")
		var pay: float = Orders.gross(s.orders.current)
		run(s, s.orders.current.total + 2)
		if mode == B.Mode.CALM:
			ok(s.orders.current.late and s.orders.send_crew(s), "w trybie spokojnym można dokończyć")
			run(s, 150)
			near(got[4][1], pay * 0.5, "spóźnione płaci połowę", 1.0)
		else:
			ok(s.orders.current.is_empty() and got[4][1] == 0.0, "w trybie trudnym przepada")
		s.orders.offer("help", s)
		s.orders.decline(s)
		ok(s.orders.current.is_empty() and got.size() == 5, "odmowa bez konsekwencji")
	# Kiedy przychodzi propozycja.
	var q := order_sim(B.Mode.CALM)
	q.client_units = 30
	ok(q.orders.can_offer(q), "spokojna sieć może dostać zlecenie")
	q.level = 3
	ok(not q.orders.can_offer(q), "nie przed 4. poziomem")
	q.level = 5
	for i in 5:
		q.jobs.add_job("ground", "test", i, Vector2.ZERO, 50.0)
	ok(not q.orders.can_offer(q), "nie, gdy ekipa jest przeciążona")
	# Drugi kabel dla waznego miejsca.
	var b := order_sim(B.Mode.CALM)
	var id: int = map.big_places.keys().filter(func(i: int) -> bool: return map.big_places[i] in ["Urząd", "Straż pożarna", "Ośrodek zdrowia"] and map.clients[i].region == 0)[0]
	var pos: Vector2 = map.clients[id].pos
	var h1: int = b.graph.add_node(B.Kind.HUB, pos + Vector2(180, 0), {"name": "A"})
	var h2: int = b.graph.add_node(B.Kind.HUB, pos + Vector2(0, 200), {"name": "B"})
	b.graph.recompute()
	b.contracts.offer(id, b)
	b.contracts.accept(id, b)
	b.connect_big(id, h1, flat_route(b.graph.nodes[h1].pos, pos))
	run(b, 110)
	ok(b.orders.offer("backup", b) and b.orders.accept(b), "zlecenie na zapas")
	ok(b.build_edge(h2, b.subscribers[id].node, flat_route(b.graph.nodes[h2].pos, pos)) != 0, "drugi kabel")
	run(b, 110)
	ok(b.orders.current.is_empty() and b.stats.orders == 1, "zapas opłacony")
	var d: Dictionary = b.to_dict()
	d.erase("orders")
	b.from_dict(JSON.parse_string(JSON.stringify(d)))
	ok(b.orders.current.is_empty(), "zapis bez zleceń się wczytuje")


## Gotowy kabel z pominieciem zasad laczenia, tylko do testow ekonomii.
func wire(g: RefCounted, a: int, b: int) -> void:
	g.edges[g.add_edge(a, b, 0, PackedVector2Array([g.nodes[a].pos, g.nodes[b].pos]), {})].state = 1
	g.recompute()


func test_staff() -> void:
	var s := new_sim(B.Mode.CALM)
	s.money = 500000.0
	ok(s.jobs.names().size() == 3 and s.jobs.crews.all(func(c: Dictionary) -> bool: return Staff.level_of(c.who) == 1), "trzech praktykantów na start")
	var list: Array = s.candidates("aerial")
	ok(list.size() == 3 and s.candidates("aerial") == list, "kandydaci nie zmieniają się przy ponownym otwarciu")
	ok(s.candidate_cost("aerial", list[2]) > s.hire_cost("aerial"), "lepszy monter jest droższy")
	var cash: float = s.money
	ok(s.hire("aerial", list[2]) and s.jobs.count("aerial") == 2, "zatrudniony")
	near(cash - s.money, int(round(6000 * (1.0 + (Staff.level_of(list[2]) - 1) * 0.45) / 100.0) * 100.0), "koszt zatrudnienia", 0.5)
	s.refresh_economy()
	near(s.upkeep_month, 160.0 + (Staff.level_of(list[2]) - 1) * 10.0, "płace zależą od poziomu", 0.5)
	var c: Dictionary = s.jobs.crews[2]
	c.who.trait = ""
	var slow: Dictionary = s.jobs.add_job("service", "test", 1, s.jobs.base_pos, 100.0)
	ok(is_equal_approx(slow.eta, 100.0 + B.CREW_DRIVE_MIN_S), "praktykant pracuje w zwykłym tempie")
	s.jobs.cancel("test", 1)
	var seen: Array = []
	s.jobs.promoted.connect(func(x: Dictionary) -> void: seen.append(x.id))
	c.who.exp = 12.0 - B.STAFF_LEARN
	s.jobs.add_job("service", "test", 2, s.jobs.base_pos, 10.0)
	for i in 60:
		s.jobs.tick(0.5)
	ok(Staff.level_of(c.who) == 2 and seen == [c.id] and c.who.jobs == 1, "zlecenie daje doświadczenie i awans")
	c.who.exp = 1000.0
	ok(is_equal_approx(Staff.pace(c.who), 1.48), "mistrz pracuje o 48% szybciej")
	ok(is_equal_approx(s.jobs.add_job("service", "test", 3, s.jobs.base_pos, 148.0).eta, 100.0 + B.CREW_DRIVE_MIN_S), "czas pracy skrócony")
	ok(not s.dismiss(c.id), "nie da się zwolnić jedynego ani zajętego")
	var t := reload(s)
	ok(t.jobs.names() == s.jobs.names() and Staff.level_of(t.jobs.crews[2].who) == 5, "monterzy przeżywają zapis")
	var d := s.to_dict()
	d.jobs.erase("people")
	for k in ["services", "achievements", "finished"]:
		d.erase(k)
	t = new_sim(B.Mode.CALM)
	t.from_dict(JSON.parse_string(JSON.stringify(d)))
	ok(t.jobs.crews.size() == 4 and t.jobs.names()[0] != "", "ekipy ze starego zapisu dostają imiona")


func test_workload() -> void:
	var s := new_sim(B.Mode.CALM)
	var j = s.jobs
	while j.count("aerial") < 1:
		j.hire("aerial")
	var n: int = j.count("aerial")
	ok(j.workload("aerial").waiting == 0 and not j.workload("aerial").busy, "bez zleceń nikt nie jest przeciążony")
	for i in n + 2:
		j.add_job("aerial", "edge", 900 + i, Vector2(500 + i * 40, 500), 30.0)
	ok(j.workload("aerial").waiting == 2 and not j.workload("aerial").busy, "dwa czekające zlecenia to jeszcze nie przeciążenie")
	for i in n * 3:
		j.add_job("aerial", "edge", 950 + i, Vector2(500 + i * 40, 500), 30.0)
	var w: Dictionary = j.workload("aerial")
	ok(w.busy and w.wait_s > 30.0, "długa kolejka oznacza przeciążenie")
	ok(not j.workload("ground").busy, "druga ekipa ma wolne")
	j.hire("aerial")
	j.hire("aerial")
	ok(j.workload("aerial").wait_s < w.wait_s, "nowi pracownicy skracają kolejkę")


func test_own_poles() -> void:
	var s := new_sim(B.Mode.CALM)
	s.money = 100000.0
	var c: Vector2 = map.regions[0].center
	var spot := Vector2.INF
	var why := {}
	for i in 900:
		var p := c + Vector2.from_angle(i * 2.4) * (4.0 + i * 0.35)
		var w: String = s.pole_problem(p)
		why[w] = p
		if w == "" and spot == Vector2.INF and s.pole_parcels(p).is_empty() and map.nearest_pole(p, 16.0).is_empty():
			spot = p
	ok(spot != Vector2.INF, "jest miejsce na słup")
	ok(why.has("Za blisko budynku.") and why.has("Za blisko innego słupa."), "słup nie stanie w domu ani przy innym słupie")
	var home: Vector2 = map.clients[map.nearest_client(c, 400.0)].pos
	ok(s.pole_problem(home) != "" and s.place_pole(home) == 0, "słup nie stanie na domu")
	var cash := s.money
	var id := s.place_pole(spot)
	ok(id != 0 and is_equal_approx(s.money, cash - B.OWN_POLE_COST), "słup kosztuje %d zł" % B.OWN_POLE_COST)
	ok(map.nearest_pole(spot, 2.0).is_empty(), "słup w budowie jeszcze nie działa")
	ok(s.place_pole(spot + Vector2(3, 0)) == 0, "drugi słup tuż obok nie stanie")
	var before := reload(s)
	ok(before.poles.size() == 1 and not before.jobs.find("pole", id).is_empty(), "budowa słupa przetrwa zapis")
	before.tick(90.0)
	ok(before.poles[id].ready, "słup po wczytaniu zostaje dokończony")
	s.tick(90.0)
	ok(s.poles[id].ready and map.nearest_pole(spot, 2.0).get("own", false), "słup stoi i jest na mapie")
	var m := s.place_node(B.Kind.SPLIT8, spot, map.region_at(spot))
	ok(m != 0 and s.pole_load(id) != "" and not s.remove_pole(id), "na słupie wisi mufa, więc nie można go zdjąć")
	s.remove_device(m)
	# Kabel obok slupa: jeden dostawiany slup mniej i bez dzierzawy za wlasny.
	var a := spot + Vector2(-60, 0)
	var b := spot + Vector2(60, 0)
	var mine: Dictionary = planner.direct(a, b, B.Medium.AERIAL, false)
	map.own_poles = PackedVector2Array()
	var none: Dictionary = planner.direct(a, b, B.Medium.AERIAL, false)
	s._sync_poles()
	ok(mine.own_poles == none.own_poles - 1 and mine.poles == none.poles, "kabel korzysta z własnego słupa (%d zamiast %d)" % [mine.own_poles, none.own_poles])
	cash = s.money
	ok(s.pole_load(id) == "" and s.remove_pole(id) and s.money > cash, "pusty słup można zdjąć")
	ok(map.nearest_pole(spot, 2.0).is_empty(), "zdjęty słup znika z mapy")
	# Prywatna dzialka wymaga zgody.
	for w_ in 900:
		var p := c + Vector2.from_angle(w_ * 2.4) * (4.0 + w_ * 0.35)
		var own: Array = s.pole_parcels(p)
		if s.pole_problem(p) == "" and not own.is_empty():
			ok(s.place_pole(p) == 0, "bez zgody słup na cudzej działce nie stanie")
			s.consents.grant(own[0], B.Medium.AERIAL)
			ok(s.place_pole(p) != 0, "ze zgodą można")
			break
	new_sim(B.Mode.CALM)
	ok(map.own_poles.is_empty(), "nowa gra zaczyna bez słupów gracza")


func test_dig_time() -> void:
	for l in [10.0, 200.0, 3000.0]:
		var air := Simulation.build_time({"length": l, "medium": B.Medium.AERIAL})
		ok(is_equal_approx(Simulation.build_time({"length": l, "medium": B.Medium.BURIED}), air * 3.0), "kopanie %d m trwa 3 razy dłużej niż wieszanie" % l)


func test_rival() -> void:
	var calm := new_sim(B.Mode.CALM)
	calm.time_s = B.RIVAL_START_S + 5.0
	calm.client_units = 50
	for i in 20:
		calm.rival.tick(1.0, calm)
	ok(not calm.rival.active and calm.rival.homes.is_empty(), "w trybie spokojnym konkurencji nie ma")
	var s := new_sim(B.Mode.HARD)
	var r = s.rival
	r.rng.seed = 4
	s.rng.seed = 4
	s.money = 200000.0
	var hub: int = s.place_node(B.Kind.HUB, planner.nearest_road(map.regions[0].center, 200, 3).point, 0)
	r.tick(1.0, s)
	ok(not r.active, "na początku gry konkurencji nie ma")
	s.time_s = B.RIVAL_START_S + 1.0
	s.client_units = 20
	r.tick(1.0, s)
	ok(r.active, "konkurencja wchodzi, gdy masz już klientów")
	# Rosnie, ale tylko do limitu.
	for i in 400:
		s.time_s += B.RIVAL_EVERY_S * 1.3
		s.requests.clear()
		r.tick(1.0, s)
	ok(r.homes.size() > 20 and r.homes.size() <= r.cap(s), "zajmuje domy do limitu (%d z %d)" % [r.homes.size(), r.cap(s)])
	var bad: Array = r.homes.keys().filter(func(id: int) -> bool: return map.clients[id].kind != 0 or not map.clients[id].region in s.unlocked or s.subscribers.has(id))
	ok(bad.is_empty(), "tylko wolne domy w odblokowanych obszarach")
	for i in 60:
		s.requests.clear()
		s.spawn_request()
		for id in s.requests:
			ok(not r.homes.has(id), "dom konkurencji nie zgłasza się do gracza") if r.homes.has(id) else null
	# Klient czeka za dlugo.
	s.requests.clear()
	var c: int = map.clients_near(map.regions[0].center, 500.0).filter(func(id: int) -> bool: return map.clients[id].kind == 0 and not r.homes.has(id))[0]
	s.add_request(c, 0, false)
	for i in 3:
		r._take_waiting(s)
	ok(s.requests.has(c), "świeże zgłoszenie jest bezpieczne")
	s.requests[c].expires = s.time_s + B.REQUEST_LIFETIME_S - B.RIVAL_WAIT_S - 5.0
	for i in 20:
		r._take_waiting(s)
	ok(not s.requests.has(c) and r.homes.has(c) and r.taken == 1, "kto czeka za długo, idzie do konkurencji")
	# Oferta.
	ok(not r.can_offer(s, c), "bez mufy w pobliżu nie ma oferty")
	var pole: Dictionary = map.nearest_pole(map.clients[c].pos, 90.0)
	var m: int = s.graph.add_node(B.Kind.SPLIT8, pole.pos, {"name": "M-T"})
	wire(s.graph, hub, m)
	s.satisfaction = 90.0
	ok(r.can_offer(s, c), "z mufą obok można złożyć ofertę")
	var happy: float = r.chance(s, c)
	s.satisfaction = 55.0
	ok(r.chance(s, c) < happy, "zadowoleni klienci pomagają przekonać innych")
	s.satisfaction = 90.0
	var cash: float = s.money
	var tries := 0
	while r.homes.has(c) and tries < 30:
		tries += 1
		s.time_s = maxf(s.time_s, r.homes[c].try_at)
		r.offer(s, c)
	ok(s.requests.has(c) and is_equal_approx(cash - s.money, B.RIVAL_OFFER_COST * tries), "klient odzyskany i czeka na podłączenie")
	# Promocja i odpowiedz reklama.
	r.promo_until = s.time_s + 50.0
	s.campaign_until = 0.0
	ok(r.demand_factor(s) < 1.0, "promocja zabiera chętnych")
	s.campaign_until = s.time_s + 50.0
	ok(r.demand_factor(s) == 1.0, "własna reklama znosi promocję")
	var t := reload(s)
	ok(t.rival.active and t.rival.homes.size() == r.homes.size() and t.rival.taken == r.taken, "konkurencja przetrwa zapis")
	var old := s.to_dict()
	old.erase("rival")
	t = new_sim(B.Mode.HARD)
	t.from_dict(JSON.parse_string(JSON.stringify(old)))
	ok(not t.rival.active, "stary zapis wczytuje się bez konkurencji")


func test_services() -> void:
	var s := new_sim(B.Mode.CALM)
	s.level = 5
	s.money = 100000.0
	var h: int = s.graph.add_node(B.Kind.HUB, Vector2.ZERO)
	var ids: Array = map.clients.keys().filter(func(i: int) -> bool: return map.clients[i].kind == 0).slice(0, 40)
	ids.append(map.clients.keys().filter(func(i: int) -> bool: return map.clients[i].kind == 2)[0])
	for i in ids.size():
		var c: int = s.graph.add_node(B.Kind.CLIENT, Vector2(50, i), {"ref": ids[i]})
		wire(s.graph, h, c)
		s.subscribers[ids[i]] = {"node": c, "plan": 0, "units": 1, "sat": 90.0, "kind": map.clients[ids[i]].kind, "free_until": 0.0}
		s.sync_demand(s.subscribers[ids[i]])
	s.refresh_economy()
	var before: float = s.income_month - s.upkeep_month
	for i in 400:
		s.services.tick(5.0, s)
	ok(s.services.totals("tv", s.subscribers).income == 0.0, "bez stacji nikt nie kupi telewizji")
	ok(s.services.buy("tv", s) and s.services.buy("tel", s) and not s.services.buy("tv", s), "usługi uruchomione raz")
	for i in 4000:
		s.services.tick(5.0, s)
	s.refresh_economy()
	var tv: Dictionary = s.services.totals("tv", s.subscribers)
	var n: int = tv.units[0] + tv.units[1] + tv.units[2]
	ok(n > 15 and n < 36, "telewizję bierze część klientów (%d z 41)" % n)
	ok(s.income_month - s.upkeep_month > before + 300.0, "usługi dają zysk")
	ok(s.subscribers.values().all(func(x: Dictionary) -> bool: return Services.count(x, "tv") <= 1 and Services.count(x, "tel") <= 1), "najwyżej jedna usługa na dom")
	var one: Dictionary = s.subscribers[ids[0]]
	one.tv = [0, 1, 0]
	one.tel = [0, 1, 0]
	near(s.price_of(one), 49 + 69 + 20, "internet, telewizja i telefon", 0.01)
	s.sync_demand(one)
	near(s.graph.demand[one.node], 9.0 + 6.0, "telewizja obciąża sieć", 0.01)
	var shop: Dictionary = s.subscribers[ids[40]]
	shop.tv = [1, 0, 0]
	shop.tel = [0, 0, 0]
	near(s.price_of(shop), (49 + 35) * 1.23, "firma płaci z VAT", 0.01)
	var t := reload(s)
	ok(t.services.owned.tv and is_equal_approx(t.income_month, s.income_month) or absf(t.income_month - s.income_month) < 60.0, "usługi przeżywają zapis")
	near(t.price_of(t.subscribers[ids[0]]), 138, "pakiety klienta po wczytaniu", 0.01)
	for x in s.subscribers.values():
		x.sat = 30.0
	for i in 4000:
		s.services.tick(5.0, s)
	ok(s.services.totals("tv", s.subscribers).income < 100.0, "niezadowoleni rezygnują z telewizji")
	var b := {"units": 2, "tv": [2, 1, 0], "tel": [0, 0, 1]}
	Services.trim(b)
	ok(b.tv == [1, 1, 0] and b.tel == [0, 0, 1], "po odejściu mieszkania znika też jego usługa")


func test_block_prices() -> void:
	ok(B.FLAT_PRICE.size() == B.PLANS.size(), "cena w bloku dla każdego pakietu")
	for flats in [12, 28, 45, 100]:
		var cost: float = flats * (B.FLAT_COST - B.ACTIVATION_FEE)
		var cab := 0
		while cab == 0 or B.CABINET_PORTS[cab - 1] < flats:
			cost += B.CABINET_COST[cab]
			cab += 1
		var months: float = cost / (flats * B.FLAT_PRICE[1] - cab * B.CABINET_UPKEEP)
		ok(months > 12.0 and months < 26.0, "blok %d mieszkań: %d zł, zwrot po %.1f mies." % [flats, cost, months])


## Szybkie doliczanie jednego domu musi dac to samo co pelne przeliczenie sieci.
func test_quick_graph() -> void:
	const Autopilot := preload("res://core/autopilot.gd")
	var s := new_sim(B.Mode.HARD)
	s.jobs.path_finder = planner.crew_path
	s.money = 400000.0
	var p := Autopilot.new(s, planner)
	p.rng.seed = 8
	var worst := 0.0
	var wrong := 0
	for i in 5000:
		s.tick(0.5)
		p.tick(0.5)
		if i % 250 == 249:
			var before := {}
			for n in s.graph.nodes.values():
				before[n.id] = [n.online, n.loss, n.margin, n.feed, n.load, n.rerouted, n.clients]
			var lit := {}
			for e in s.graph.edges.values():
				lit[e.id] = [e.signal, e.flow]
			s.graph.recompute()
			for n in s.graph.nodes.values():
				var b: Array = before[n.id]
				worst = maxf(worst, absf(b[1] - n.loss) + absf(b[2] - n.margin) + absf(b[4] - n.load))
				wrong += int(b[0] != n.online or b[3] != n.feed or b[5] != n.rerouted or b[6] != n.clients)
			for e in s.graph.edges.values():
				wrong += int(lit[e.id][0] != e.signal or lit[e.id][1] != e.flow)
	var split: Dictionary = s.graph.nodes.values().filter(func(n: Dictionary) -> bool: return n.kind == B.Kind.SPLIT8 and n.online)[-1]
	s.level = 9
	s.money = 400000.0
	s.place_node(B.Kind.POP, split.pos + Vector2(20, 0), split.region)
	ok(is_equal_approx(split.margin, s.graph.budget_db() - B.CONNECTOR_DB), "POP od razu wzmacnia mufę obok")
	ok(wrong == 0 and worst < 0.001, "szybkie doliczanie = pełne przeliczenie (klienci %d, różnic %d, %.6f)" % [s.client_units, wrong, worst])


func test_growing_costs() -> void:
	var s := new_sim(B.Mode.CALM)
	s.client_units = 0
	ok(s.serve_share() == 0.0, "na początku obsługa nic nie kosztuje")
	var last := 0.0
	for n in [30, 250, 700, 3000]:
		s.client_units = n
		ok(s.serve_share() > last and s.serve_share() < B.SERVE_SHARE, "obsługa przy %d klientach: %.1f%%" % [n, s.serve_share() * 100.0])
		last = s.serve_share()
		# Nawet najtanszy klient musi sie oplacac.
		var income: float = n * 150.0
		var after: float = (income + B.FLAT_PRICE[0]) * (1.0 - B.SERVE_SHARE * (n + 1) / (n + 1 + B.SERVE_HALF))
		ok(after > income * (1.0 - s.serve_share()), "kolejne mieszkanie daje zysk")
	s.client_units = 3000
	s.level = 15
	var one: int = s.max_requests()
	s.unlocked = range(9)
	ok(s.max_requests() > one * 2, "więcej obszarów, więcej zgłoszeń: %d, było %d" % [s.max_requests(), one])


func test_local_ads() -> void:
	var s := new_sim(B.Mode.CALM)
	s.world = map
	s.unlocked = [0, 2]
	s.level = 10
	s.money = 1e6
	# Stary obszar ma wiele muf, nowy tylko jedna.
	for i in 12:
		var a := s.graph.add_node(B.Kind.HUB, map.clients.values().filter(func(c: Dictionary) -> bool: return c.region == 0)[i * 40].pos, {"region": 0})
		s.graph.nodes[a].online = true
	ok(not s.start_campaign(2), "bez sieci nie ma reklamy w obszarze")
	var b := s.graph.add_node(B.Kind.HUB, map.clients.values().filter(func(c: Dictionary) -> bool: return c.region == 2)[100].pos, {"region": 2})
	s.graph.recompute()
	var share := func() -> float:
		var there := 0
		var all := 0
		for i in 150:
			var id := s.spawn_request()
			if id != 0:
				all += 1
				there += int(map.clients[id].region == 2)
				s.requests.erase(id)
		return there / float(maxi(all, 1))
	s.region_units = {0: 300, 2: 5}
	var behind: float = share.call()
	s.region_units = {0: 300, 2: 300}
	var even: float = share.call()
	ok(behind > 0.3 and behind > even + 0.15, "zgłoszenia tam, gdzie brakuje klientów: %.2f, było %.2f" % [behind, even])
	var before: float = s.money
	var most := s.max_requests()
	ok(s.start_campaign(2) and is_equal_approx(before - s.money, B.CAMPAIGN_COST * 10.0 * B.LOCAL_COST) and s.max_requests() == most + B.LOCAL_EXTRA, "reklama w obszarze ma swoją cenę")
	ok(share.call() > 0.55, "zgłoszenia przychodzą z reklamowanego obszaru")
	var t := reload(s)
	ok(t.campaign_region == 2 and t.local_campaign(), "reklama w obszarze przetrwa zapis")


## Godot w GLES3 zajmuje miejsca od 16-7 w gore, a nasze tekstury ida od 1. Dziewiata bylaby biala na slabszych telefonach.
func test_shaders() -> void:
	for f in DirAccess.get_files_at("res://view"):
		if f.ends_with(".gdshader"):
			var n := FileAccess.get_file_as_string("res://view/" + f).count("\nuniform sampler2D")
			ok(n <= 8, "%s: tekstur %d" % [f, n])
	var art := preload("res://view/sprites.gd")
	art.load_table()
	ok(art.pages.size() <= 2, "shader mapy zna dwie strony domów")


func test_release() -> void:
	var s := new_sim(B.Mode.CALM)
	const Autopilot := preload("res://core/autopilot.gd")
	var a := Autopilot.new(s, null)
	s.tick(0.5)
	var refs := [weakref(s), weakref(a), weakref(s.graph), weakref(s.jobs)]
	Release.all([a, s])
	s = null
	a = null
	ok(refs.all(func(r: WeakRef) -> bool: return r.get_ref() == null), "skończona gra znika z pamięci")


func test_learner() -> void:
	const Learner := preload("res://core/learner.gd")
	var file := "user://test_nauka.json"
	DirAccess.remove_absolute(file)
	var l := Learner.new(file)
	l.rng.seed = 3
	# Udawana gra: im dalej platnosci od 30 mies. i im wiecej reklamy, tym gorzej, do tego 15% szczescia.
	var play := func(q: Dictionary) -> float:
		return 1000.0 - absf(q.payback_node - 34.0) * 18.0 - absf(q.ads_share - 0.05) * 900.0 + l.rng.randfn(0.0, 90.0)
	for i in 400:
		var e: Dictionary = l.next(0)
		for k in Learner.PARAMS:
			if e.params[k] < Learner.PARAMS[k][1] or e.params[k] > Learner.PARAMS[k][2]:
				ok(false, "ustawienie poza zakresem: " + k)
		l.record(0, e.id, play.call(e.params))
	ok(l.best(0).scores.size() >= Learner.PROVEN and l.gain(0) >= 12, "nauka poprawia wynik o %d%%" % l.gain(0))
	ok(l.mode_data(0).entries.size() <= Learner.KEEP + 2 and l.first(0).scores.size() >= 3, "lista zestawów ma koniec, startowy zostaje")
	ok(l.best(0).params.skills.size() == Learner.SKILLS.size(), "żadne ulepszenie nie zginęło")
	l.save()
	var m := Learner.new(file)
	m.load_file()
	ok(m.best(0).id == l.best(0).id and m.gain(0) == l.gain(0) and m.mode_data(0).games == 400, "nauka przeżywa zapis")
	m.record(1, 77, 500.0, 0, {"params": {"ready": 9999.0}, "change": "próba"})
	ok(m.ranked(1)[0].id == 77 and m.ranked(1)[0].params.ready == Learner.PARAMS.ready[2], "gra wznowiona innego dnia też się liczy")
	ok(m.best(1).id == 0, "jedna udana gra to za mało")
	DirAccess.remove_absolute(file)


func test_autopilot() -> void:
	const Autopilot := preload("res://core/autopilot.gd")
	for mode in [B.Mode.CALM, B.Mode.HARD]:
		var s := new_sim(mode)
		s.jobs.path_finder = planner.crew_path
		var p := Autopilot.new(s, planner)
		p.rng.seed = 4
		for i in 4200:
			s.tick(0.5)
			p.tick(0.5)
		ok(s.count_nodes([B.Kind.HUB]) == 1 and s.subscribers.size() >= 8 and s.money >= 0.0, "autopilot po %d miesiącach: klienci %d, kasa %d" % [s.month(), s.client_units, s.money])
		ok(p.log.all(func(e: Dictionary) -> bool: return e.text != "" and e.why != ""), "każda decyzja ma powód")
		p.on = false
		var n: int = p.log.size()
		p.tick(10.0)
		ok(p.log.size() == n, "wyłączony autopilot nic nie robi")
		var q := Autopilot.new(s, planner)
		q.from_dict(JSON.parse_string(JSON.stringify(p.to_dict())))
		ok(q.log.size() == mini(40, n) and q.log[0].text == p.log[0].text, "dziennik autopilota przeżywa zapis")
		ok(q.months.size() == s.month() - 1 and q.results_text().count("\n") > q.months.size(), "wyniki miesięcy: %d" % q.months.size())


func test_headquarters() -> void:
	var town := {"n": 0, "flats": 0}
	for c in map.clients.values():
		if c.region >= 5 and c.kind == 1:
			town.n += 1
			town.flats += c.units
			if c.units > B.CABINET_PORTS.back():
				ok(false, "blok większy niż największa szafa: %d" % c.units)
	ok(town.n > 250 and town.flats > 6000, "bloki w Jaśle: %d, mieszkań %d" % [town.n, town.flats])
	for i in map.regions.size():
		var sum := 0
		for c in map.clients.values():
			sum += c.units if c.region == i else 0
		ok(sum == map.regions[i].units, "liczba lokali w obszarze %d" % i)
	ok(map.hub_sites.size() > 1000, "działki pod HUB: %d" % map.hub_sites.size())
	for r in map.regions.size():
		ok(map.hub_sites.any(func(q: Dictionary) -> bool: return q.region == r), "działka pod HUB w obszarze %d" % r)
	var clash := map.hub_sites.filter(func(q: Dictionary) -> bool: return map.clients_near(q.pos, 14.0).size() > 0)
	ok(clash.is_empty(), "na działkach pod HUB nie stoją domy (%d)" % clash.size())
	var s := new_sim(B.Mode.CALM)
	var site: Dictionary = map.hub_site_near(map.regions[0].center, 900.0, [0])
	ok(not site.is_empty() and s.node_cost(B.Kind.HUB) + site.price < s.money * 0.6, "na start stać na działkę: %d zł z %d" % [s.node_cost(B.Kind.HUB) + site.get("price", 0), s.money])
	var before := s.money
	var hub: int = s.place_node(B.Kind.HUB, site.pos, 0, site)
	ok(hub != 0 and is_equal_approx(before - s.money, 8000.0 + site.price), "HUB kosztuje sprzęt i działkę")
	ok(s.consents.has_consent(site.parcels[0], B.Medium.BURIED), "własna działka nie wymaga zgody")
	ok(map.hub_site_near(site.pos, 5.0, [0], [site.pos]).is_empty(), "zajęta działka znika z listy")
	s.money = 1e6
	ok(s.upgrade_node(hub) and s.graph.nodes[hub].level == 1 and not s.upgrade_node(hub), "rozbudowa trwa i nie da się zlecić drugiej")
	var t := reload(s)
	ok(t.growing.has(hub), "rozbudowa przeżywa zapis")
	for i in int(B.HUB_BUILD_S[1]) + 2:
		t.tick(1.0)
	ok(t.graph.nodes[hub].level == 2 and t.growing.is_empty() and t.graph.ports_total(t.graph.nodes[hub]) == B.HUB_PORTS[1], "siedziba urosła")


func test_skills() -> void:
	var s := new_sim(B.Mode.CALM)
	var k: RefCounted = s.skills
	ok(k.points(2) == 0 and k.points(3) == 1 and k.points(6) == 4, "punkt za każdy poziom od trzeciego")
	ok(not k.take("hang", s), "bez punktów nic nie kupisz")
	s.level = 6
	ok(not k.take("cable", s) and k.take("hang", s) and k.take("cable", s), "ulepszenia po kolei")
	ok(is_equal_approx(s.jobs.pace_mult.aerial, 1.2) and is_equal_approx(s.cable_factor, 0.88), "premie działają")
	var budget: float = s.graph.budget_db()
	ok(k.take("power", s) and k.take("signal", s) and is_equal_approx(s.graph.budget_db(), budget + 1.5), "mocniejszy sygnał")
	ok(k.points(s.level) == 0 and not k.can_take("dig", s.level), "punkty się skończyły")
	var t := reload(s)
	ok(t.skills.owned.size() == 4 and is_equal_approx(t.graph.extra_db, 1.5), "drzewko przeżywa zapis")
	t.money = 50000.0
	ok(t.skills.reset(t) and t.money == 50000.0 - 4 * k.RESET_COST and t.skills.points(6) == 4 and t.graph.extra_db == 0.0 and t.cable_factor == 1.0, "zmiana wyborów jest płatna")
	var fresh := new_sim(B.Mode.CALM)
	ok(fresh.cable_factor == 1.0, "nowa gra bez premii")


## Prosta siec: HUB, mufy co 100 m i po kilku klientow.
func storm_sim(mode: int, muffs: int) -> Simulation:
	var s := new_sim(mode)
	s.money = 200000.0
	var at: Vector2 = map.regions[0].center
	var h: int = s.graph.add_node(B.Kind.HUB, at)
	var ids: Array = map.clients_near(at, 600.0)
	for i in muffs:
		var p := at + Vector2(60 + i * 25, 0).rotated(i * 0.7)
		var m: int = s.graph.add_node(B.Kind.SPLIT8, p)
		s.graph.edges[s.graph.add_edge(h, m, 0, PackedVector2Array([at, p]))].state = 1
		for j in 4:
			var id: int = ids[i * 4 + j]
			var c: int = s.graph.add_node(B.Kind.CLIENT, p + Vector2(20 + j, 5), {"ref": id})
			s.graph.edges[s.graph.add_edge(m, c, 0, PackedVector2Array([p, p + Vector2(20 + j, 5)]))].state = 1
			s.pending[id] = {"plan": 0, "free": false}
			s._activate_client(s.graph.nodes[c])
	s.graph.recompute()
	return s


func test_disaster() -> void:
	for mode in [B.Mode.CALM, B.Mode.HARD]:
		var s := storm_sim(mode, 10)
		var d: RefCounted = s.disaster
		s.tick(1.0)
		ok(d.next_at == 0.0, "poniżej stu klientów spokój")
		d.rng.seed = 3
		ok(d.warn(s) and d.current.phase == "warn" and s.incidents.active.is_empty(), "najpierw ostrzeżenie")
		d.current.kind = "wind"
		d.current.pos = map.regions[0].center
		ok(d.gather(s) == s.jobs.count("service"), "serwis jedzie na miejsce")
		var t := reload(s)
		ok(t.disaster.current.pos.distance_to(d.current.pos) < 0.2 and t.disaster.current.kind == d.current.kind, "ostrzeżenie przeżywa zapis")
		d.strike(s)
		var n: int = d.current.ids.size()
		ok(n >= B.DISASTER_LINES[mode][0] and n <= B.DISASTER_LINES[mode][1] and d.current.clients > 0, "zerwane linie: %d, klienci bez sieci: %d" % [n, d.current.clients])
		var w: Array = d.who_waits(s.incidents.active[d.current.ids[0]], s)
		ok(w[1] > 0 and w[2] >= w[1], "wiadomo, kto czeka: %s" % w[0])
		for id in d.current.ids:
			s.incidents.dispatch(id)
		var last: int = s.jobs.queue.back().ref
		ok(s.jobs.hurry("incident", last) and s.jobs.queue[0].ref == last, "zmiana kolejności napraw")
		var got := {}
		d.ended.connect(func(r: Dictionary) -> void: got.merge(r))
		d.current.until = s.time_s + 9999.0
		for i in 1500:
			s.tick(1.0)
			if not got.is_empty():
				break
		ok(got.get("fast", false) and got.bonus > 0 and (got.help > 0) == (mode == B.Mode.CALM), "koniec: premia %d, pomoc gminy %d" % [got.get("bonus", 0), got.get("help", 0)])
		ok(d.current.is_empty() and d.next_at > s.time_s + 1000.0, "następna dopiero za rok")
	var small := storm_sim(B.Mode.CALM, 2)
	small.disaster.next_at = 1.0
	small.client_units = 200
	ok(not small.disaster.warn(small), "mała sieć jest bezpieczna")
	var wet := 0
	for i in 100:
		wet += int(map.water_near(map.regions[0].center + Vector2(i % 10 - 5, i / 10 - 5) * 120.0, B.FLOOD_REACH_M))
	ok(wet > 3 and wet < 80, "woda blisko %d ze 100 miejsc" % wet)


func test_reviews() -> void:
	var s := storm_sim(B.Mode.CALM, 3)
	var r: RefCounted = s.reviews
	r.list = []
	var id: int = s.subscribers.keys()[0]
	s.subscribers[id].sat = 95.0
	ok(r.reason(id, s) == "good", "zadowolony klient chwali")
	var cut: Dictionary = s.incidents.start_cut(s.graph.nodes[s.subscribers[id].node].feed, "line_break")
	ok(r.reason(id, s) == "down", "bez sieci narzeka")
	s.incidents.on_repaired(cut.id)
	ok(r.reason(id, s) == "fixed", "po naprawie pisze o naprawie")
	r.add(id, "down", s)
	r.add(id, "good", s)
	ok(is_equal_approx(r.average(), 3.0) and r.list[0].stars == 5 and r.list[0].who == r.list[1].who, "średnia i stały autor: %s" % r.list[0].who)
	for i in 80:
		r.add(id, "fine", s)
	ok(r.list.size() == r.KEEP and reload(s).reviews.list.size() == r.KEEP, "lista ma koniec i przeżywa zapis")


func test_coverage() -> void:
	const Coverage := preload("res://core/coverage.gd")
	var s := storm_sim(B.Mode.CALM, 3)
	var t0 := Time.get_ticks_msec()
	var c: Dictionary = Coverage.compute(s)
	ok(c.own == 12 and c.count[2] > 5 and c.count[0] > 100, "zasięg: %s, %d ms" % [str(c.count), Time.get_ticks_msec() - t0])
	for m in s.graph.nodes.values():
		if m.kind == B.Kind.SPLIT8:
			for i in 4:
				s.graph.add_edge(m.id, s.graph.add_node(B.Kind.CLIENT, m.pos + Vector2(3, i), {"ref": 0}), 0, PackedVector2Array([m.pos, m.pos + Vector2(3, i)]))
	s.graph.recompute()
	c = Coverage.compute(s)
	ok(c.count[2] == 0 and c.count[1] > 5, "bez wolnych portów nic nie jest zielone")


func test_history() -> void:
	var s := new_sim(B.Mode.CALM)
	var h: int = s.graph.add_node(B.Kind.HUB, Vector2.ZERO)
	var by := {}
	for id in map.clients:
		var place: String = s.history.place_of(map.clients[id].parcel)
		if map.clients[id].kind == 0 and not by.has(place):
			by[place] = id
	ok(by.has("Skołyszyn") and by.has("Pusta Wola") and by.has("Jasło") and by.size() >= 19, "miejscowości z numerów działek (%d)" % by.size())
	for p in ["Skołyszyn", "Przysieki"]:
		var c: int = s.graph.add_node(B.Kind.CLIENT, Vector2(50, 0), {"ref": by[p]})
		wire(s.graph, h, c)
		s.pending[by[p]] = {"plan": 0, "free": false}
		s._activate_client(s.graph.nodes[c])
	var ids: Array = s.history.dates.map(func(d: Array) -> String: return d[1])
	ok(ids == ["first", "pSkołyszyn", "pPrzysieki"], "daty: pierwszy klient w firmie i w miejscowościach (%s)" % str(ids))
	for i in int(B.MONTH_S * 3.2):
		s.tick(1.0)
	ok(s.history.months.size() == 3 and s.history.months[0][0] == 1 and s.history.months[2][1] == s.client_units, "trzy miesiące w kronice")
	ok(s.history.months[2][2] > 0 and s.history.months[2][3] > 0, "przychód i koszty miesiąca")
	var t := reload(s)
	ok(t.history.months == s.history.months and t.history.dates == s.history.dates, "kronika przeżywa zapis")
	t.history.note("first", "drugi raz", t)
	ok(t.history.dates.size() == s.history.dates.size(), "data zapisuje się raz")
	var d := s.to_dict()
	d.erase("history")
	d.achievements = {"done": {"first": 1}, "calm": 0.0}
	t = new_sim(B.Mode.CALM)
	t.from_dict(JSON.parse_string(JSON.stringify(d)))
	ok(t.history.dates[0].slice(0, 2) == [1, "first"] and t.history.dates[1][1] == "start", "stary zapis bierze datę z osiągnięć")
	var n: int = t.history.dates.size()
	t.history.client(by["Przysieki"], t)
	ok(t.history.dates.size() == n, "znana miejscowość nie dostaje fałszywej daty")
	for i in 9:
		s.time_s = (i + 0.5) * B.MONTH_S
		ok(not s.holidays(), "miesiąc %d bez świąt" % (i + 1))
	s.time_s = 9.5 * B.MONTH_S
	ok(s.holidays() and s.season() == 3, "święta na początku zimy")
	s.time_s = 10.5 * B.MONTH_S
	ok(not s.holidays(), "w styczniu ozdoby znikają")


func test_maintenance() -> void:
	var s := new_sim(B.Mode.HARD)
	s.money = 90000.0
	var h: int = s.graph.add_node(B.Kind.HUB, Vector2.ZERO)
	var a: int = s.graph.add_node(B.Kind.SPLIT8, Vector2(300, 0))
	var b: int = s.graph.add_node(B.Kind.SPLIT8, Vector2(600, 0))
	var c: int = s.graph.add_node(B.Kind.CLIENT, Vector2(300, 30))
	s.graph.recompute()
	var e1 := link(s.graph, h, a, 300)
	var e2 := link(s.graph, a, b, 300)
	var e3 := link(s.graph, a, c, 30)
	s.graph.edges[e2].medium = B.Medium.BURIED
	var m = s.maintenance
	var seen: Array = []
	s.message.connect(func(t: String, _k: String) -> void: seen.append(t))
	for i in int(B.WEAR_HALF_MONTHS[B.Mode.HARD] * B.MONTH_S / 2.0):
		m.tick(2.0, s)
	near(m.condition(s.graph.edges[e1]), 0.5, "linia na słupach po 32 miesiącach", 0.02)
	near(m.condition(s.graph.edges[e2]), 0.75, "linia w ziemi starzeje się dwa razy wolniej", 0.02)
	ok(s.graph.edges[e3].wear == 0.0, "przyłącze domu się nie starzeje")
	ok(m.told and seen.size() == 1, "jedno powiadomienie o starych liniach")
	near(m.risk(s.graph.edges[e1]), 1.0, "do 50% bez dodatkowego ryzyka", 0.05)
	s.graph.edges[e1].wear = 1.0
	near(m.risk(s.graph.edges[e1]), 4.0, "zużyta linia psuje się 4 razy częściej")
	ok(m.summary(s.graph).weak == 1 and m.summary(s.graph).factor > 2.0, "podsumowanie sieci")
	var t := reload(s)
	near(t.graph.edges[e2].wear, s.graph.edges[e2].wear, "zużycie przeżywa zapis", 0.001)
	ok(t.maintenance.told and not t.maintenance.auto, "ustawienia konserwacji w zapisie")
	ok(m.weakest(s, 5).size() == 1, "jeden przegląd wystarczy na jedną słabą linię")
	var cash: float = s.money
	ok(m.order(a, s) and not m.order(a, s) and s.money < cash and s.money > cash - 900.0, "przegląd zlecony raz i tańszy od naprawy")
	ok(m.weakest(s, 5).is_empty(), "linie w trakcie przeglądu nie są proponowane drugi raz")
	for i in 300:
		s.jobs.tick(0.5)
	ok(s.graph.edges[e1].wear == 0.0 and s.graph.edges[e2].wear == 0.0, "przegląd odświeża wszystkie linie przy mufie")
	s.graph.edges[e1].wear = 0.7
	m.auto = true
	m.tick(2.0, s)
	ok(m.reviews(s.jobs).size() == 1, "stała konserwacja sama wysyła serwisanta")
	s.jobs.add_job("service", "review", b, Vector2.ZERO, 5.0)
	s.jobs.add_job("service", "incident", 77, Vector2.ZERO, 5.0)
	ok(s.jobs.queue[0].kind == "incident", "awaria przed przeglądem")
	ok(is_equal_approx(s.build_time({"length": 730.0, "medium": B.Medium.BURIED}), 300.0), "kopanie 3 razy dłuższe niż wieszanie")


func test_new_homes() -> void:
	ok(map.lots.size() > 200, "dużo działek pod nowe domy (%d)" % map.lots.size())
	for r in map.regions.size():
		ok(map.lots.values().filter(func(l: Dictionary) -> bool: return l.region == r).size() >= 20, "działki pod budowę w obszarze %d" % r)
	var s := new_sim(B.Mode.CALM)
	var base := map.clients.size()
	for i in 1200:
		s.tick(1.0)
	ok(s.homes.sites.is_empty(), "bez sieci nikt nie buduje")
	s.level = 3
	s.money = 500000.0
	var id: int = s.homes.pick_kind("home", s)
	ok(id != 0 and map.lots[id].region == 0, "działka z odblokowanego obszaru")
	var hub: int = s.graph.add_node(B.Kind.HUB, map.lots[id].pos + Vector2(200, 0))
	var m: int = s.graph.add_node(B.Kind.SPLIT8, map.lots[id].pos + Vector2(60, 0))
	wire(s.graph, hub, m)
	ok(s.homes.begin(id, s) and not s.homes.begin(id, s), "budowa rusza raz")
	ok(map.sites[id] == 0 and not map.clients.has(id), "na budowie nie ma jeszcze klienta")
	ok(map.obstacle_at(map.lots[id].pos, 1.0) == "building", "na budowie nie stanie słup")
	for i in int(B.HOME_BUILD_S * 0.5):
		s.tick(1.0)
	ok(map.sites[id] == 1, "stoją mury")
	s = reload(s)
	ok(s.homes.sites.has(id) and map.sites[id] == 1, "budowa jest w zapisie")
	for i in int(B.HOME_BUILD_S * 0.6):
		s.tick(1.0)
	ok(map.sites[id] == 2 and map.clients.has(id) and s.requests.has(id), "gotowy dom zgłasza się po internet")
	ok(map.buried_only(map.clients[id].pos), "nowy dom chce kabla w ziemi")
	var cash: float = s.money
	ok(s.connect_client(id, m, flat_route(s.graph.nodes[m].pos, map.clients[id].pos, B.Medium.AERIAL, true)) == 0 and s.money == cash and s.requests.has(id), "kabel ze słupa odrzucony")
	ok(s.connect_client(id, m, flat_route(s.graph.nodes[m].pos, map.clients[id].pos, B.Medium.BURIED, true)) != 0, "przyłącze w ziemi przyjęte")
	for i in 400:
		s.tick(1.0)
	ok(s.subscribers.has(id), "nowy dom podłączony")
	s = reload(s)
	ok(s.subscribers.has(id) and map.clients.has(id) and s.map_refund == 0.0, "nowy dom i klient zostają po wczytaniu")
	# Osiedle i blok.
	var est: int = s.homes.pick_kind("estate", s)
	var blk: int = s.homes.pick_kind("block", s)
	ok(est != 0 and map.estates[est].size() >= 4 and blk != 0, "jest miejsce na osiedle i blok")
	ok(s.homes.begin(est, s) and s.homes.begin(blk, s), "rusza osiedle i blok")
	ok(map.estates[est].all(func(k: int) -> bool: return map.sites.get(k, -1) == 0), "budują się wszystkie domy osiedla")
	var ready := [0]
	var start: float = s.time_s
	var times: Array = []
	while s.time_s - start < B.BLOCK_BUILD_S + 200.0:
		s.time_s += 1.0
		s.homes.tick(1.0, s)
		var n: int = map.estates[est].filter(func(k: int) -> bool: return map.clients.has(k)).size()
		if n > ready[0]:
			ready[0] = n
			times.append(s.time_s - start)
	ok(times.size() == map.estates[est].size() and times[0] >= B.ESTATE_BUILD_S - 1.0, "domy osiedla kończą się po kolei %s" % str(times))
	ok(s.requests.size() - s.open_requests() >= 4, "osiedle nie blokuje zwykłych zgłoszeń")
	ok(map.clients[blk].kind == 1 and map.clients[blk].units == 12, "blok ma 12 mieszkań")
	s.requests[blk] = {"plan": 0, "expires": s.time_s + 500.0, "free": false}
	var hb: int = s.graph.nodes.keys()[0]
	ok(s.connect_client(blk, hb, flat_route(s.graph.nodes[hb].pos, map.clients[blk].pos, B.Medium.AERIAL, true)) == 0, "blok: kabel ze słupa odrzucony")
	# Rzadkosc: przez 20 miesiecy rusza kilka budow, a nie kilkadziesiat.
	for i in 5:
		s.subscribers[-i - 1] = s.subscribers[id]
	var before := 3
	for i in int(B.MONTH_S * 20):
		s.homes.tick(1.0, s)
		s.time_s += 1.0
	var begun := {}
	for l in s.homes.sites:
		begun[map.lots[l].group if map.lots[l].group != 0 else l] = s.homes.sites[l]
	var made: int = begun.size() - before
	ok(made >= 5 and made <= 8, "nowe domy są rzadkie: %d na 20 miesięcy" % made)
	var starts: Array = begun.values()
	starts.sort()
	for i in range(4, starts.size()):
		var gap: float = starts[i] - starts[i - 1]
		ok(gap / B.TIME_SCALE >= 478.0 and gap / B.TIME_SCALE <= 602.0, "przerwa między budowami 8-10 minut: %d s" % int(gap / B.TIME_SCALE))
	for l in s.homes.sites:
		ok(map.lots[l].region in s.unlocked, "budowa tylko w odblokowanym obszarze")
	new_sim(B.Mode.CALM)
	ok(map.clients.size() == base and map.sites.is_empty(), "nowa gra zaczyna bez budów")


func test_traffic() -> void:
	seed(7)
	var t := Traffic.new()
	t.setup(planner)
	ok(t.rail_len > 15000.0 and t.stations.size() == 4 and t._cross.size() > 10, "tory, stacje i przejazdy")
	# Widok na przejazd kolejowy w Przysiekach.
	var at := Iso.at(t.rail_at(7600.0)[0])
	var view := Rect2(at - Vector2(280, 160), Vector2(560, 320))
	var off := 0
	var jumps := 0
	var hits := 0
	var most := 0
	var seen := 0
	for i in 9000:
		if i % 1500 == 0:
			t.start_train(i % 3000 == 0, true)
			t.train.s = 7200.0
			t.train.seen = [0, 1, 2, 3]
		var was := {}
		for c in t.cars:
			was[c] = c.p
		t.update(1.0 / 30.0, view, 3.0)
		most = maxi(most, t.cars.size())
		for c in t.cars:
			seen += 1
			if was.has(c) and c.p.distance_to(was[c]) > 1.1:
				jumps += 1
			if i % 15 == 0:
				if planner.nearest_road(c.p, 30.0).get("dist", 99.0) > 5.0:
					off += 1
				if not t.train.is_empty():
					for k in range(0, int(t.train.len), 6):
						var s: float = t._train_pos(k)
						if s > 0.0 and s < t.rail_len and t.rail_at(s)[0].distance_to(c.p) < 3.0:
							hits += 1
							break
	ok(most >= 8, "auta jeżdżą (%d naraz)" % most)
	ok(jumps == 0, "auta nie przeskakują (%d z %d)" % [jumps, seen])
	ok(off < seen / 15 * 0.02, "auta trzymają się dróg (%d z %d)" % [off, seen / 15])
	ok(hits == 0, "nikt nie wjeżdża pod pociąg (%d)" % hits)
	t.start_train(false, false)
	var stops := 0
	var held := false
	var time := 0.0
	while not t.train.is_empty() and time < 3000.0:
		t._tick_train(0.1)
		time += 0.1
		if not t.train.is_empty():
			if t.train.hold > 0.0 and not held:
				stops += 1
			held = t.train.hold > 0.0
	ok(stops == 4 and time < 1500.0, "osobowy staje na 4 stacjach i kończy bieg (%d, %d s)" % [stops, int(time)])
	t.free()


func test_goals() -> void:
	var s := new_sim(B.Mode.CALM)
	var h: int = s.graph.add_node(B.Kind.HUB, Vector2.ZERO)
	for a in Achievements.LIST:
		s.achievements.value(a, s)
		s.achievements.progress_text(a, s)
	var hits: Array = []
	s.achievements.unlocked.connect(func(a: Dictionary) -> void: hits.append(a.id))
	var ends := [0]
	s.finished.connect(func() -> void: ends[0] += 1)
	for r in map.regions.size():
		var ids: Array = map.clients.keys().filter(func(i: int) -> bool: return map.clients[i].region == r and map.clients[i].kind == 0).slice(0, s.region_goal(r))
		ok(ids.size() == s.region_goal(r) and ids.size() >= 50, "obszar %d ma dość domów" % r)
		if r == 8:
			s._dirty = true
			s.tick(1.0)
			ok(s.covered_regions() == 8 and ends[0] == 0, "8 obszarów to jeszcze nie koniec")
		for i in ids:
			var c: int = s.graph.add_node(B.Kind.CLIENT, Vector2(50, i % 100), {"ref": i})
			wire(s.graph, h, c)
			s.subscribers[i] = {"node": c, "plan": 0, "units": 1, "sat": 90.0, "kind": 0, "free_until": 0.0}
	s._dirty = true
	s.tick(20.0)
	ok(ends[0] == 1 and s.finished_month == 1, "cel gry osiągnięty raz")
	ok("first" in hits and "map" in hits and hits.size() == s.achievements.done.size(), "osiągnięcia zdobyte %s" % str(hits))
	var t := reload(s)
	t.finished.connect(func() -> void: ends[0] += 1)
	t.tick(10.0)
	ok(ends[0] == 1 and t.achievements.done.has("map") and t.finished_month == 1, "po wczytaniu finał się nie powtarza")
	ok(not t.over, "można grać dalej")


func test_requests() -> void:
	var s := new_sim(B.Mode.CALM)
	var want := {1: 2, 3: 3, 6: 4, 9: 5}
	for l in want:
		s.level = l
		s.client_units = 100
		ok(s.max_requests() == want[l], "poziom %d: najwyżej %d zgłoszeń" % [l, want[l]])
	s.campaign_until = s.time_s + 10.0
	ok(s.max_requests() == 5 + B.CAMPAIGN_EXTRA, "reklama: więcej chętnych naraz")
	s.campaign_until = 0.0
	var spot := map.nearest_pole(map.regions[0].center, 300.0)
	var hub: int = s.graph.add_node(B.Kind.HUB, spot.pos + Vector2(0, 300))
	var m: int = s.graph.add_node(B.Kind.SPLIT8, spot.pos)
	wire(s.graph, hub, m)
	var close := 0
	var all := 0
	for i in 60:
		var id: int = s.spawn_request()
		if id != 0:
			all += 1
			close += int(map.clients[id].pos.distance_to(spot.pos) <= B.REQUEST_NEAR_M)
			s.requests.erase(id)
	ok(all > 40 and close > all * 0.6, "większość zgłoszeń przychodzi blisko muf (%d z %d)" % [close, all])


func test_modes() -> void:
	var s := new_sim(B.Mode.HARD)
	near(s.money, 35000, "kwota startowa w trudnym")
	s.money = -30000
	for i in int(B.MONTH_S * 3.2):
		s.tick(1.0)
	ok(s.over, "bankructwo po 3 miesiącach długu")
	var c := new_sim(B.Mode.CALM)
	c.money = -30000
	for i in 400:
		c.tick(1.0)
	ok(not c.over, "tryb spokojny nie kończy gry")
	c.place_node(B.Kind.HUB, planner.nearest_road(map.regions[0].center, 200, 3).point, 0)
	c.money = 9000.0
	c.place_node(B.Kind.HUB, planner.nearest_road(map.regions[0].center, 200, 3).point, 0)
	c.money = -300.0
	for i in 10:
		c.tick(1.0)
	ok(c.money > 8000.0, "gmina ratuje tryb spokojny")


func test_save() -> void:
	var s := new_sim(B.Mode.CALM)
	s.place_node(B.Kind.HUB, planner.nearest_road(map.regions[0].center, 200, 3).point, 0)
	autoplay(s, 900)
	var save := SaveSystem.new()
	save.path = "user://test_save.json"
	save.erase()
	ok(save.save(s, 1000.0), "zapis")
	var r := new_sim(B.Mode.HARD)
	ok(save.load_into(r), "wczytanie")
	near(r.time_s, s.time_s, "czas gry stoi, gdy gra jest wyłączona", 0.01)
	ok(r.subscribers.size() == s.subscribers.size() and r.graph.edges.size() == s.graph.edges.size(), "stan wczytany")
	near(r.money, s.money, "pieniądze bez zmian po przerwie", 0.01)
	near(r.income_month, s.income_month, "przychód po wczytaniu", 1.0)
	ok(r.graph.online_clients() == s.graph.online_clients(), "ta sama liczba klientów online")
	var code := save.export_code()
	ok(code.length() > 100 and code.length() < 300000, "kod zapisu ma %d znaków" % code.length())
	var other := SaveSystem.new()
	other.path = "user://test_import.json"
	ok(other.import_code("  " + code + "\n"), "import zapisu")
	var moved := new_sim(B.Mode.HARD)
	other.load_into(moved)
	ok(moved.subscribers.size() == s.subscribers.size() and moved.company == s.company, "przeniesiona gra jest taka sama")
	for bad in ["", "abc", "FIBERGRID1:%%%", "FIBERGRID1:AAAA", code.left(200)]:
		ok(not other.import_code(bad), "odrzuca zły kod")
	ok(not other.read().is_empty(), "zły kod nie psuje zapisu")
	other.erase()
	var f := FileAccess.open(save.path, FileAccess.WRITE)
	f.store_string("{uszkodzony")
	f.close()
	save.save(s, 2000.0)
	save.save(s, 2001.0)
	f = FileAccess.open(save.path, FileAccess.WRITE)
	f.store_string("{uszkodzony")
	f.close()
	ok(not save.read().is_empty(), "uszkodzony zapis wraca z kopii")
	save.erase()
