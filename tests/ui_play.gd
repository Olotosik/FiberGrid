extends SceneTree
## Test calej gry przez dotyk, ze zrzutami ekranu.
## xvfb-run godot --fixed-fps 20 --path . --rendering-driver opengl3 --resolution 1560x720 -s tests/ui_play.gd -- /katalog/na/zrzuty

const B := preload("res://core/balance.gd")
var g: Node
var out := "/tmp"
var fails := 0


func shot(n: String) -> void:
	# Obraz powstaje tylko do zrzutu, reszta testu biegnie bez rysowania (kilka razy szybciej).
	await kafle()
	RenderingServer.render_loop_enabled = true
	await wait(4)
	root.get_texture().get_image().save_png("%s/%s.png" % [out, n])
	RenderingServer.render_loop_enabled = false


## Czeka na kafle mapy, bo watki potrzebuja prawdziwego czasu.
func kafle() -> void:
	for i in 400:
		if g == null or not "view" in g or g.view == null or g.view.pending == 0 and g.view._tasks.is_empty() and g.view._art_tasks.is_empty():
			break
		OS.delay_msec(8)
		await process_frame


func wait(frames: int) -> void:
	for i in frames:
		if not RenderingServer.render_loop_enabled:
			OS.delay_msec(2)
		await process_frame


func ok(c: bool, what: String) -> void:
	print("  ok   " if c else "  BŁĄD ", what)
	fails += int(not c)
	if fails > 5:
		print("Przerywam po 5 błędach")
		quit(1)


func tap(p: Vector2) -> void:
	await kafle()
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = down
		e.position = p
		e.global_position = p
		Input.parse_input_event(e)
		await wait(2)
	await wait(4)


func drag(a: Vector2, b: Vector2) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = true
	e.position = a
	e.global_position = a
	Input.parse_input_event(e)
	await wait(2)
	for i in 12:
		var m := InputEventMouseMotion.new()
		m.button_mask = MOUSE_BUTTON_MASK_LEFT
		m.position = a.lerp(b, (i + 1) / 12.0)
		m.global_position = m.position
		m.relative = (b - a) / 12.0
		Input.parse_input_event(m)
		await wait(1)
	var u: InputEventMouseButton = e.duplicate()
	u.pressed = false
	u.position = b
	u.global_position = b
	Input.parse_input_event(u)
	await wait(4)


func find_button(text: String, n: Node = null) -> Button:
	n = root if n == null else n
	if n is Button and n.is_visible_in_tree() and not n.is_queued_for_deletion():
		if text in n.text:
			return n
		for l in n.find_children("*", "Label", true, false):
			if text in l.text:
				return n
	for c in n.get_children():
		var r := find_button(text, c)
		if r != null:
			return r
	return null


func press(text: String) -> bool:
	var b := find_button(text)
	if b == null:
		ok(false, "brak przycisku: " + text)
		return false
	ok(not b.disabled, "przycisk aktywny: " + text)
	await tap(b.get_global_rect().get_center())
	return true


func settle() -> void:
	for i in 400:
		await process_frame
		if i > 20 and g.view.pending == 0 and g.view._tasks.is_empty() and g._fly.is_empty():
			return


func sim_run(seconds: float) -> void:
	for i in int(seconds * 2):
		g.sim.tick(0.5)
	await wait(2)


func _initialize() -> void:
	RenderingServer.render_loop_enabled = false
	var a := OS.get_cmdline_user_args()
	if a.size() > 0:
		out = a[0]
	DirAccess.remove_absolute("user://save.json")
	DirAccess.remove_absolute("user://save.json.bak")
	DirAccess.remove_absolute("user://settings.cfg")
	DirAccess.remove_absolute("user://autopilot_nauka.json")
	# Pobrana wczesniej aktualizacja przeslonilaby testowany kod.
	DirAccess.remove_absolute("user://update/installed.json")
	DirAccess.remove_absolute("user://update/pending")
	change_scene_to_file("res://boot/boot.tscn")
	for i in 200:
		await process_frame
		if current_scene != null and current_scene.name == "Game":
			break
	g = current_scene
	await settle()
	if a.size() > 1 and a[1] == "autopilot":
		await pilot_things()
		print("UI: %d błędów" % fails)
		quit(1 if fails > 0 else 0)
		return
	await shot("01_start")
	await press("Tryb spokojny")
	ok(g.playing, "gra ruszyła")
	if a.size() > 1 and a[1] == "samouczek":
		await lesson()
		print("UI: %d błędów" % fails)
		quit(1 if fails > 0 else 0)
		return
	await wait(10)
	ok(g.tutor.step() == 1, "samouczek przy pierwszym starcie")
	await press("Pomiń samouczek")
	ok(g.tutor.step() == 0, "samouczek można pominąć")
	# Podpowiedzi maja wlasny test, tu zaslanialyby mape.
	g.sim.lesson = {}
	g.dialogs.guide()
	for i in 7:
		await wait(8)
		await shot("g%d" % i)
		await press("Dalej")
	await wait(8)
	await shot("g7")
	await press("Do gry")
	if a.size() > 1 and a[1] == "zlecenia":
		# Krotszy test samych zlecen: mala siec w Skolyszynie.
		g.sim.money = 400000.0
		g.sim.level = 5
		var c: Vector2 = g.map.pois.filter(func(p: Dictionary) -> bool: return p.name == "Stadion" and g.map.region_at(p.pos) == 0)[0].pos
		var spot: Dictionary = g._road_spot(0, c + Vector2(90, 60))
		var hub: int = g.sim.place_node(0, spot.pos, 0)
		var m: int = g.sim.place_node(2, g.map.nearest_pole(spot.pos + Vector2(110, 60), 200.0).pos, 0)
		var path: PackedVector2Array = g.planner.along_roads(spot.pos, g.sim.graph.nodes[m].pos, 0, false).path
		g.sim.graph.edges[g.sim.graph.add_edge(hub, m, 0, path)].state = 1
		g.sim.graph.recompute()
		await special_orders()
		print("UI: %d błędów" % fails)
		quit(1 if fails > 0 else 0)
		return
	if a.size() > 1 and a[1] == "blok":
		await block_things()
		print("UI: %d błędów" % fails)
		quit(1 if fails > 0 else 0)
		return
	if a.size() > 1 and a[1] == "nowe":
		await new_things()
		print("UI: %d błędów" % fails)
		quit(1 if fails > 0 else 0)
		return
	ok(not g.dialogs.is_open(), "samouczek zamknięty")
	await tap(Vector2(1440, 37))
	ok(g.dialogs.kind == "guide", "poradnik pod znakiem zapytania")
	g.dialogs.close()
	g.sim.rng.seed = 5
	g.sim.incidents.rng.seed = 6
	g.sim.consents.rng.seed = 9
	await settle()
	await shot("02_mapa")
	await press("HUB")
	ok(g.tool == "hub" and g.net.plots.size() > 50, "narzędzie HUB, zielone działki: %d" % g.net.plots.size())
	await settle()
	await shot("02b_dzialki")
	await tap(g.markers.to_screen(g.map.hub_site_near(g.Iso.to_world(g.camera.position), 1e9, [0]).pos))
	await shot("03_hub")
	await press("Postaw")
	ok(g.sim.count_nodes([0]) == 1, "HUB stoi")
	await sim_run(100)
	ok(g.sim.requests.size() <= g.sim.max_requests(), "zgłoszeń nie za dużo")
	ok(g.sim.requests.size() > 0, "są zgłoszenia: %d" % g.sim.requests.size())
	await shot("04_zgloszenia")
	var id: int = g.sim.requests.keys()[0]
	g.fly_to(g.map.clients[id].pos, 3.4)
	await settle()
	await tap(g.markers.to_screen(g.map.clients[id].pos, 12.0) - Vector2(0, 14))
	ok(g.dialogs.kind == "request", "okno zgłoszenia bez splittera")
	await shot("05_zgloszenie")
	await press("Zawieś mufę")
	await wait(6)
	await shot("05b_mufa")
	await press("Postaw")
	ok(g.dialogs.kind == "route", "wybór trasy")
	await shot("06_trasa")
	await consents_and_build(true)
	ok(g.sim.graph.edges.size() == 1, "kabel zlecony")
	await sim_run(18)
	await settle()
	await shot("07_budowa")
	await sim_run(120)
	g.sim.money = 90000.0
	for k in 14:
		for z in 4:
			g.sim.spawn_request()
		for r in g.sim.requests.keys():
			g.open_request(r)
			if g.dialogs.kind == "route":
				await consents_and_build()
			else:
				g.dialogs.close()
				if g.sim.money > 12000 and g.sim.graph.ports_free(1) > 0:
					g.place_near(g.map.clients[r].pos)
					g.confirm_placement()
					if g.dialogs.kind == "route":
						await consents_and_build()
		for t in 6:
			await sim_run(5)
			for x in g.sim.incidents.active.keys():
				g.sim.incidents.dispatch(x)
	ok(g.sim.subscribers.size() >= 8, "klienci: %d" % g.sim.subscribers.size())
	ok(g.sim.graph.edges.values().any(func(e: Dictionary) -> bool: return e.signal == "ok"), "światłowody działają")
	g.cancel_tool()
	g.fly_to(g.sim.graph.nodes[1].pos, 2.0)
	await settle()
	await shot("08_siec")
	g.sim.requests.clear()
	await tap(g.markers.to_screen(g.sim.graph.nodes[1].pos, 6.0))
	ok(g.dialogs.kind == "node", "panel węzła")
	await shot("09_wezel")
	var blok := 0
	for q in g.map.clients:
		if g.map.clients[q].kind == 1 and g.map.clients[q].region == 0:
			blok = q
	g.sim.money = 90000.0
	g.sim.add_request(blok, 0, false)
	if not g.free_source_exists():
		g.dialogs.no_splitter(blok)
		await wait(6)
		await press("Otwórz HUB")
		await wait(6)
		await press("Rozbuduj")
		await sim_run(45)
		ok(g.free_source_exists(), "po rozbudowie HUB ma wolne porty")
	g.place_near(g.map.clients[blok].pos)
	ok(g.net.ghost.ok, "gra proponuje wolny słup")
	g.confirm_placement()
	if g.dialogs.kind == "route":
		await consents_and_build(true)
	for t in 40:
		await sim_run(5)
		for x in g.sim.incidents.active.keys():
			g.sim.incidents.dispatch(x)
	g.open_request(blok)
	await wait(6)
	await shot("20_blok_kabel")
	if g.dialogs.kind == "route":
		await consents_and_build(true)
	for t in 160:
		if g.sim.subscribers.has(blok):
			break
		await sim_run(5)
		for x in g.sim.incidents.active.keys():
			g.sim.incidents.dispatch(x)
	ok(g.sim.subscribers.has(blok), "blok ma szafę")
	if g.sim.subscribers.has(blok):
		g.fly_to(g.map.clients[blok].pos, 5.0)
		await settle()
		g.dialogs.client(blok)
		await wait(8)
		while g.sim.subscribers[blok].wait.size() < 2:
			g.sim.subscribers[blok].wait.append(0)
		g.sim.flats_changed.emit(blok)
		await wait(8)
		await press("Podłącz ")
		for t in 60:
			if g.sim.subscribers[blok].units >= 2:
				break
			await sim_run(5)
		ok(g.sim.subscribers[blok].units >= 2, "mieszkania podłączone")
		await wait(20)
		await shot("21_blok")
	g.dialogs.close()
	g.fly_to(g.map.regions[0].center, 2.4)
	await settle()
	await press("Zgody")
	ok(g.view.show_consents, "filtr zgód")
	var plot: Dictionary = g.map.parcel_at(g.map.clients[g.sim.subscribers.keys()[0]].pos)
	for t in 40:
		for q in g.map.known.keys():
			if q.begins_with("180509_2.0012") and not g.map.known[q].public and g.map.known[q].rect.get_center().distance_to(g.sim.graph.nodes[1].pos) < 230.0:
				g.sim.ask_consent(q, t % 2)
		break
	# Przypadkowa awaria otworzylaby swoje okno.
	for k in g.sim.incidents.active.keys():
		g.sim.incidents.resolve(k)
	g.dialogs.close()
	await wait(4)
	await tap(g.markers.to_screen(plot.rect.get_center()))
	ok(g.dialogs.kind == "parcel", "karta działki")
	await wait(10)
	await shot("17_zgody")
	await press("Zgody")
	ok(not g.view.show_consents, "filtr wyłączony")
	for m in [["Ekipy", "crews"], ["Usługi", "services"], ["Reklama", "ads"], ["Obszary", "regions"], ["Statystyki", "stats"]]:
		await press(m[0])
		ok(g.dialogs.kind == m[1], "menu " + m[0])
		await shot("10_" + m[1])
		if m[1] == "regions":
			await drag(Vector2(1240, 470), Vector2(1240, 200))
			var sc: ScrollContainer = g.dialogs._panel.get_meta("scroll")
			ok(sc.scroll_vertical > 80, "lista przewija się palcem: %d" % sc.scroll_vertical)
			sc.scroll_vertical = 0
			await wait(3)
			await drag(Vector2(1455, 490), Vector2(1455, 300))
			ok(sc.scroll_vertical > 100, "przewija się też z przycisku: %d" % sc.scroll_vertical)
			ok(g.sim.unlocked.size() == 1 and g._fly.is_empty(), "przeciągnięcie nie klika przycisku")
	g.dialogs.close()
	var splits: Array = g.sim.graph.nodes.values().filter(func(n: Dictionary) -> bool: return n.kind == 2 and n.online)
	var pair := []
	g.sim.money = 90000.0
	g.sim.upgrade_node(1)
	g.sim.hire("aerial")
	g.sim.hire("aerial")
	for off in [Vector2(60, 40), Vector2(-60, 40), Vector2(90, -70), Vector2(-90, -60), Vector2(0, 110)]:
		g._aim(2, splits[0].pos + off)
		if g.net.ghost.ok:
			break
	g.confirm_placement()
	if g.dialogs.kind == "route":
		await consents_and_build(true)
	var fresh: int = g.sim.graph.nodes.keys().max()
	ok(not g.sim.graph.adjacency[fresh].is_empty(), "nowy splitter ma kabel (okno: %s)" % g.dialogs.kind)
	for t in 60:
		await sim_run(5)
		for x in g.sim.incidents.active.keys():
			g.sim.incidents.dispatch(x)
	for x in g.sim.incidents.active.keys():
		g.sim.incidents.resolve(x)
	splits = g.sim.graph.nodes.values().filter(func(n: Dictionary) -> bool: return n.kind == 2 and n.online)
	for p in splits:
		for q in splits:
			var lp: Dictionary = g.sim.graph.link_plan(p.id, q.id)
			if pair.is_empty() and p.clients > 0 and lp.ok and lp.standby:
				pair = [p, q]
	ok(not pair.is_empty(), "są splittery do pętli")
	if pair.is_empty():
		for p in splits:
			print(p.name, " porty ", g.sim.graph.ports_free(p.id), " wej ", g.sim.graph.inputs_used(p.id), " kl ", p.clients)
		for j in g.sim.jobs.queue:
			print(j.crew, " ", j.kind, " ", j.work)
		for n in g.sim.graph.nodes.values():
			if n.kind == 2 and not n.online: print("off ", n.name, " krawędzie ", g.sim.graph.adjacency[n.id].map(func(e: int) -> String: return g.sim.graph.edges[e].signal))
	if not pair.is_empty():
		splits = pair
		g._open_cable(pair[0].id, pair[1].id)
		await consents_and_build(true)
		await sim_run(400)
		ok(g.sim.graph.edges.values().any(func(e: Dictionary) -> bool: return e.standby and e.state == 1), "pętla zapasowa")
	for k in g.sim.incidents.active.keys():
		g.sim.incidents.resolve(k)
	var target := 0
	for e in g.sim.graph.edges.values():
		if e.state == 1 and g.sim.graph.nodes[e.a].kind == 0 and g.sim.graph.nodes[e.b].clients > 0 and e.b == splits[0].id:
			target = e.id
	if target == 0:
		for e in g.sim.graph.edges.values():
			if e.state == 1 and not e.standby and splits[0].id in [e.a, e.b] and g.sim.graph.nodes[e.b].kind != 4:
				target = e.id
	g.dialogs.close()
	var inc: Dictionary = g.sim.incidents.start_cut(target, "excavator")
	ok(g.dialogs.kind == "incident", "okno awarii otwarte samo")
	g.open_incident(inc.id, true)
	await settle()
	await wait(50)
	await shot("11_awaria")
	if find_button("Przekieruj ruch") != null:
		await press("Przekieruj ruch")
		await wait(5)
		await shot("12_przekierowanie")
		ok(g.sim.graph.edges.values().any(func(e: Dictionary) -> bool: return e.signal == "reroute"), "bursztynowa trasa")
	await press("Wyślij ekipę")
	await sim_run(9)
	await wait(45)
	await shot("13_ekipa")
	await sim_run(90)
	ok(not g.sim.incidents.active.has(inc.id), "naprawione")
	for k in g.sim.incidents.active.keys():
		g.sim.incidents.resolve(k)
	g.dialogs.close()
	var self_cut: Dictionary = g.sim.incidents.start_cut(target, "excavator")
	g.open_incident(self_cut.id, true)
	await wait(20)
	await press("Napraw sam")
	await wait(30)
	var rt: Control = g._repair_tool
	var stopped: float = g.sim.time_s
	var drag := func(p: Vector2, d: Vector2) -> void:
		var o: Vector2 = rt.get_global_rect().position
		for k in 9:
			var ev: InputEvent
			if k in [0, 8]:
				ev = InputEventMouseButton.new()
				ev.button_index = MOUSE_BUTTON_LEFT
				ev.pressed = k == 0
			else:
				ev = InputEventMouseMotion.new()
				ev.relative = d / 7.0
				ev.button_mask = MOUSE_BUTTON_MASK_LEFT
			ev.position = o + p + d * minf(k / 7.0, 1.0)
			ev.global_position = ev.position
			root.push_input(ev)
			await process_frame
	var tx := func(m: float) -> float: return 40.0 + m / rt.length * (rt.size.x - 62.0)
	await drag.call(Vector2(tx.call(rt.cursor), 120), Vector2(8, 0))
	await press("Jedź na miejsce")
	await wait(200)
	ok(rt.step == "measure" and rt.note.begins_with("Tu kabel"), "zły pomiar odsyła do miernika")
	await drag.call(Vector2(tx.call(rt.cursor), 120), Vector2(tx.call(rt.cut_at) - tx.call(rt.cursor), 0))
	ok(rt.on_target(), "kursor na przerwie")
	await shot("25_pomiar")
	await press("Jedź na miejsce")
	for k in 60:
		await wait(5)
		if rt.step == "strip":
			break
	await drag.call(Vector2(90, 130), Vector2(rt.size.x * 0.3, 0))
	await wait(30)
	await shot("26_oslona")
	await drag.call(Vector2(90, 130), Vector2(rt.size.x * 0.45, 0))
	ok(rt.step == "cut", "osłona zdjęta")
	for k in 400:
		await process_frame
		if absf(rt._angle) < 4.0:
			break
	await shot("27_ciecie")
	await press("Utnij")
	await drag.call(Vector2(400, 130), -rt._off / 0.7 + Vector2(-4, 0))
	ok(rt._touching, "włókna się stykają")
	await press("Dalej")
	rt.hold(true)
	for k in 900:
		await process_frame
		if rt._heat > 0.7:
			break
	await shot("28_luk")
	rt.hold(false)
	await wait(20)
	await shot("29_wynik")
	ok(rt.step == "done" and not g.sim.incidents.active.has(self_cut.id), "naprawione własnymi rękami")
	ok(absf(g.sim.time_s - stopped) < 0.01, "czas stał podczas naprawy")
	await press("Gotowe")
	ok(not g.dialogs.is_open(), "okno naprawy zamknięte")
	g.sim.time_s = B.MONTH_S * 9 + 5
	g.sim.weather = "blizzard"
	g.sim.weather_until = g.sim.time_s + 60
	g._apply_weather("blizzard")
	g._apply_season(0.01)
	var drop: Dictionary = g.sim.graph.edges.values().filter(func(e: Dictionary) -> bool: return e.state == 1 and g.sim.graph.nodes[e.b].kind == 4)[0]
	var marten: Dictionary = g.sim.incidents.start_cut(drop.id, "marten")
	g.fly_to(marten.pos, 6.0)
	await settle()
	await wait(40)
	await shot("14_kuna_zima")
	g.dialogs.close()
	await tap(Vector2(1520, 37))
	ok(g.dialogs.kind == "settings", "ustawienia")
	await press("30 kl./s")
	ok(Engine.max_fps == 30, "30 kl./s działa")
	await shot("15_ustawienia")
	ok(g.music.playing and g.music.current != "", "muzyka gra: " + g.music.current)
	var bar: HSlider = g.dialogs.find_child("music_vol", true, false)
	await tap(bar.get_global_rect().position + bar.size * Vector2(0.75, 0.5))
	ok(absf(g.config.music_vol - 0.75) < 0.08, "suwak muzyki dotykiem: %.2f" % g.config.music_vol)
	bar.value = 0.0
	await wait(3)
	ok(not g.music.playing and AudioServer.is_bus_mute(AudioServer.get_bus_index("Muzyka")), "zero wyłącza muzykę")
	bar.value = 0.5
	# Drzemka.
	g.dialogs.close()
	g.set_option("fps", 60)
	g.nap.configure(true, 60)
	g.nap.idle = g.nap.SLOW_S
	await wait(3)
	ok(Engine.max_fps == 30 and not g.nap.asleep, "po 3 minutach 30 kl./s")
	g.nap.idle = g.nap.NAP_S
	await wait(3)
	var stood: float = g.sim.time_s
	await wait(30)
	ok(g.nap.asleep and g.sim.time_s == stood, "drzemka zatrzymuje czas")
	await shot("15_drzemka")
	await tap(Vector2(1520, 37))
	ok(not g.nap.asleep and Engine.max_fps == 60 and g.dialogs.kind == "", "dotknięcie tylko budzi")
	await wait(30)
	ok(g.sim.time_s > stood, "po drzemce czas płynie")
	g.set_option("nap", false)
	g.nap.idle = g.nap.NAP_S
	await wait(5)
	ok(not g.nap.asleep, "drzemka wyłączona w ustawieniach")
	g.set_option("nap", true)
	OS.delay_msec(100)
	g.dialogs.settings()
	await wait(6)
	await press("60 kl./s")
	g.dialogs.close()
	g.dialogs.settings()
	await wait(20)
	await press("Co nowego?")
	ok(g.dialogs.kind == "news", "co nowego w ustawieniach (%s, drzemka %s)" % [g.dialogs.kind, g.nap._swallow])
	g.dialogs.close()
	g.save_now()
	ok(g.save.exists(), "zapis istnieje")
	g.fly_to(g.map.regions[1].center, 0.6)
	await settle()
	# Przebudowa i usuwanie kabla dotykiem na mapie.
	for k in g.sim.incidents.active.keys():
		g.sim.incidents.resolve(k)
	g.sim.time_s = B.MONTH_S * 12 + 40
	g.sim.money = 90000.0
	var main_id := 0
	for e in g.sim.graph.edges.values():
		if e.state == 1 and not e.standby and e.length > 60.0 and g.sim.graph.nodes[e.b].kind != 4 and (main_id == 0 or e.length > g.sim.graph.edges[main_id].length):
			main_id = e.id
	var mid: Vector2 = g.sim.jobs.point_at(g.sim.graph.edges[main_id].path, 0.5)
	g.cancel_tool()
	g.fly_to(mid, 5.0)
	await settle()
	for k in [0.5, 0.45, 0.55, 0.4, 0.6]:
		await tap(g.markers.to_screen(g.sim.jobs.point_at(g.sim.graph.edges[main_id].path, k), 6.5))
		await wait(10)
		if g.dialogs.kind == "bundle":
			await shot("29_wiazka")
			await press("→")
			await wait(10)
		if g.dialogs.kind == "cable":
			break
	ok(g.dialogs.kind == "cable", "dotknięcie kabla otwiera jego kartę")
	await wait(20)
	await shot("30_kabel")
	# Dwa kable po tych samych slupach: osobne pasy i lista.
	var e0: Dictionary = g.sim.graph.edges[main_id]
	var twin: int = g.sim.graph.add_edge(e0.a, e0.b, e0.medium, e0.path, {"standby": true})
	g.sim.graph.edges[twin].state = 1
	g.sim.graph.recompute()
	g.net.refresh()
	ok(g.net.bundles.any(func(x: Dictionary) -> bool: return main_id in x.ids and twin in x.ids), "kable na wspólnych słupach tworzą wiązkę")
	g.dialogs.close()
	g.markers.picked_cable = 0
	await wait(5)
	await tap(g.markers.to_screen(g.sim.jobs.point_at(e0.path, 0.5), 6.5))
	await wait(20)
	ok(g.dialogs.kind == "bundle", "dotknięcie wiązki otwiera listę")
	await shot("29_wiazka")
	g.sim.graph.remove_edge(twin)
	g.sim.edge_removed.emit(twin)
	g.sim.graph.recompute()
	g.net.refresh()
	ok(not g.net.bundles.any(func(x: Dictionary) -> bool: return twin in x.ids), "usunięty kabel znika z wiązki")
	g.open_cable_card(main_id)
	await wait(10)
	var line_id: int = g.markers.picked_cable
	await press("Przebuduj")
	await wait(30)
	await shot("31_przebudowa")
	await consents_and_build(true)
	await wait(10)
	var swap: Array = g.sim.graph.edges.values().filter(func(e: Dictionary) -> bool: return e.replaces == line_id)
	ok(swap.size() == 1, "przebudowa ruszyła")
	for t in 160:
		await sim_run(4)
		for k in g.sim.incidents.active.keys():
			g.sim.incidents.resolve(k)
		if not g.sim.graph.edges.has(line_id):
			break
	ok(not g.sim.graph.edges.has(line_id), "stary kabel zdjęty po przebudowie")
	g.open_cable_card(swap[0].id)
	await wait(10)
	await press("Usuń (+")
	await wait(20)
	await shot("32_usuwanie")
	await press("Zostaw")
	await wait(10)
	ok(g.sim.graph.edges.has(swap[0].id), "kabel został po rezygnacji")
	# Duzy klient.
	var big_id := 0
	for k in g.map.big_places:
		if g.map.clients[k].region == 0 and not g.sim.subscribers.has(k) and (big_id == 0 or g.map.clients[k].pos.distance_to(mid) < g.map.clients[big_id].pos.distance_to(mid)):
			big_id = k
	g.sim.contracts.offers = {}
	g.dialogs.close()
	g.sim.contracts.offer(big_id, g.sim)
	g.fly_to(g.map.clients[big_id].pos, 2.6)
	await settle()
	await wait(30)
	await shot("33_oferta_mapa")
	await tap(g.markers.offer_point(big_id))
	await wait(20)
	ok(g.dialogs.kind == "offer", "teczka otwiera ofertę")
	await shot("34_oferta")
	await press("Podpisz umowę")
	await wait(40)
	await shot("35_lacze")
	await consents_and_build(true)
	await wait(10)
	ok(g.sim.pending.has(big_id) or g.sim.subscribers.has(big_id), "łącze do dużego klienta w budowie")
	for t in 160:
		await sim_run(4)
		for k in g.sim.incidents.active.keys():
			g.sim.incidents.resolve(k)
		if g.sim.subscribers.has(big_id):
			break
	ok(g.sim.subscribers.has(big_id), "duży klient podłączony")
	if g.sim.subscribers.has(big_id):
		g.dialogs.client(big_id)
		await wait(40)
		await shot("36_duzy_klient")
	g.dialogs.close()
	g.cancel_tool()
	# Monterzy.
	g.sim.money = 200000.0
	g.sim.level = maxi(g.sim.level, 5)
	await press("Ekipy")
	await press("Zatrudnij")
	ok(g.dialogs.kind == "recruits", "lista kandydatów")
	await wait(20)
	await shot("40_kandydaci")
	var staff_now: int = g.sim.jobs.crews.size()
	if g.sim.jobs.count("aerial") < B.CREW_MAX:
		await tap(g.dialogs._body.get_child(1).get_child(1).get_global_rect().get_center())
		ok(g.sim.jobs.crews.size() == staff_now + 1, "monter zatrudniony dotykiem")
	g.dialogs.worker(g.sim.jobs.crews[0].id)
	await wait(20)
	await shot("41_monter")
	# Wlasny slup.
	g.dialogs.close()
	await press("Słup")
	ok(g.tool == "pole", "narzędzie słup włączone")
	await settle()
	var free_at := Vector2.INF
	var middle: Vector2 = g.screen_to_world(Vector2(520, 380))
	for i in 600:
		var q := middle + Vector2.from_angle(i * 2.4) * (i * 0.2)
		if g.sim.pole_problem(q) == "" and g.sim.pole_parcels(q).is_empty() and g.map.nearest_pole(q, 14.0).is_empty() and g.planner.nearest_road(q, 6.2).is_empty():
			free_at = q
			break
	if free_at == Vector2.INF:
		ok(false, "brak miejsca na słup w kadrze")
	else:
		await tap(g.markers.to_screen(free_at))
		await wait(20)
		ok(g.dialogs.kind == "place", "karta nowego słupa")
		await shot("60_slup")
		var had: int = g.sim.poles.size()
		await press("Postaw")
		ok(g.sim.poles.size() == had + 1 and g.tool == "pole", "słup zamówiony, narzędzie dalej działa")
		await wait(10)
		await shot("61_slup_budowa")
		await press("Słup")
		var pid: int = g.sim.poles.keys().back()
		for i in 60:
			g.sim.tick(2.0)
		ok(g.sim.poles[pid].ready, "słup postawiony")
		await wait(20)
		g.dialogs.pole(pid)
		await wait(20)
		await shot("62_slup_karta")
		await press("Zdejmij")
		ok(not g.sim.poles.has(pid), "słup zdjęty dotykiem")
	# Przeciazona ekipa: alert po lewej, licznik na przycisku i opis w oknie.
	g.dialogs.close()
	g.sim.jobs.queue.clear()
	var here: Vector2 = g.sim.graph.nodes.values()[0].pos
	for i in g.sim.jobs.count("aerial") * 3 + 3:
		g.sim.jobs.add_job("aerial", "test", 90000 + i, here, 40.0)
	await wait(30)
	ok(g.sim.jobs.workload("aerial").busy, "ekipa słupowa przeciążona")
	await shot("42_przeciazona")
	await press("Ekipy")
	await wait(20)
	await shot("43_kolejka")
	g.dialogs.close()
	g.sim.jobs.queue.clear()
	for i in 200:
		g.sim.jobs.cancel("test", 90000 + i)
	# Uslugi.
	await press("Usługi")
	await press("Stacja telewizyjna")
	ok(g.sim.services.owned.tv, "telewizja uruchomiona")
	g.sim.services.buy("tel", g.sim)
	for t in 500:
		g.sim.services.tick(5.0, g.sim)
	g.sim.refresh_economy()
	g.dialogs.services()
	await wait(20)
	await shot("42_uslugi")
	for sid in g.sim.subscribers:
		if g.sim.subscribers[sid].has("tv") and not g.sim.subscribers[sid].has("flats"):
			g.dialogs.client(sid)
			await wait(20)
			await shot("43_klient_tv")
			break
	# Osiagniecia i final.
	await press("Statystyki")
	await wait(20)
	await shot("44_statystyki")
	await press("Historia firmy")
	await wait(20)
	ok(g.dialogs.kind == "history", "historia firmy otwarta")
	await shot("44_historia_pusta")
	for m in 26:
		g.sim.history.months.append([m + 1, int(6 + m * m * 1.3), 400 + m * 260, 900 + m * 90, 20000 + m * 900])
	g.dialogs.history()
	await wait(20)
	await shot("44_historia")
	await press("Wróć")
	# Starzenie sieci.
	var old_mufa := 0
	for e in g.sim.graph.edges.values():
		if g.sim.maintenance.ages(e, g.sim.graph):
			e.wear = 0.62
			if B.SPLIT_PORTS.has(int(g.sim.graph.nodes[e.b].kind)):
				old_mufa = e.b
	g.sim.maintenance.told = true
	g.dialogs.crews()
	await wait(20)
	await shot("44_stan_sieci")
	if old_mufa != 0:
		g.dialogs.node(old_mufa)
		await wait(20)
		await shot("44_mufa_przeglad")
		await press("Przegląd linii")
		ok(old_mufa in g.sim.maintenance.reviews(g.sim.jobs), "przegląd zlecony z karty mufy")
	await press("Statystyki")
	await wait(20)
	await press("Osiągnięcia:")
	await wait(20)
	ok(g.dialogs.kind == "achievements", "lista osiągnięć")
	await shot("45_osiagniecia")
	g.sim.finished_month = 14
	g.sim.finished.emit()
	await wait(70)
	ok(g.dialogs.kind == "summary", "podsumowanie firmy")
	await shot("46_final")
	await press("Graj dalej")
	ok(not g.dialogs.is_open(), "po finale gra toczy się dalej")
	await rival_and_models()
	await new_home()
	await special_orders()
	# Trasa do klienta, inna mufa, wyroznienie kabli i POP bez kabla.
	g.sim.money = 200000.0
	var asked := 0
	for t in 200:
		if g.sim.requests.is_empty():
			g.sim.spawn_request()
		for k in g.sim.requests:
			var o: Dictionary = g._mufa_options(k)
			if o.list.size() > 1:
				asked = k
		if asked != 0:
			break
		g.sim.requests.clear()
	ok(asked != 0, "jest zgłoszenie z wyborem mufy")
	if asked != 0:
		g.fly_to(g.map.clients[asked].pos, 3.0)
		await settle()
		g.open_request(asked)
		await settle()
		var first: int = g.markers.picked
		ok(g.net.focus.has("edges") and g.net.focus.edges.is_empty(), "sieć przygasa przy wyborze trasy")
		await shot("50_trasa")
		await press("Inna mufa")
		await settle()
		ok(g.markers.picked != first, "przycisk zmienia mufę")
		await shot("51_inna_mufa")
	g.cancel_tool()
	await wait(3)
	ok(g.net.focus.is_empty(), "po zamknięciu sieć znów świeci")
	var weak := 0
	for n in g.sim.graph.nodes.values():
		if n.kind == 2 and n.online and n.clients > 3:
			weak = n.id
	g.sim.graph.edges[g.sim.graph.nodes[weak].feed].splice_db += g.sim.graph.house_margin(weak) - 1.0
	g.sim.graph.recompute()
	g.fly_to(g.sim.graph.nodes[weak].pos, 2.6)
	await settle()
	g.markers.picked = weak
	g.dialogs.node(weak)
	await wait(30)
	ok(not g.net.focus.edges.is_empty(), "kable wybranej mufy świecą")
	await shot("52_slaby_sygnal")
	await press("Postaw obok POP")
	await settle()
	ok(not g.net.ghost.is_empty() and g.net.ghost.ok, "gra sama znalazła miejsce na POP")
	await shot("53_pop_podglad")
	await press("Postaw")
	await wait(40)
	ok(g.sim.graph.house_margin(weak) > 9.0, "POP wzmocnił mufę bez kabla: %.1f dB" % g.sim.graph.house_margin(weak))
	ok(g.dialogs.kind == "node", "karta POP po postawieniu")
	await shot("54_pop_dziala")
	g.dialogs.close()
	g.cancel_tool()
	await shot("16_oddalenie")
	for k in g.sim.incidents.active.keys():
		g.sim.incidents.resolve(k)
	g.sim.weather = "clear"
	g._apply_weather("clear")
	g.sim.weather_until = g.sim.time_s + 9999
	g.sim.events.current = {}
	for x in [["22_noc", 4, 0.86, 3.4, 0], ["23_mecz", 4, 0.70, 5.0, 1], ["24_zmierzch", 7, 0.735, 2.6, 0]]:
		g.sim.time_s = B.MONTH_S * (x[1] + x[2])
		g._apply_season(0.01)
		g.dialogs.close()
		var at: Vector2 = g.sim.graph.nodes[1].pos
		if x[4] == 1:
			var pl: Dictionary = g.map.pois.filter(func(p: Dictionary) -> bool: return p.name == "Stadion" and g.map.region_at(p.pos) == 0)[0]
			g.sim.events.open("match", pl, g.sim.events._audience(g.sim, pl.pos), g.sim.time_s - 29.0)
			at = pl.pos
			await wait(60)
			ok(g.sim.events.current.phase == "on", "wydarzenie trwa")
		g.fly_to(at, x[3])
		await settle()
		if x[4] == 1:
			g.dialogs.event()
		await wait(40)
		await shot(x[0])
	g.dialogs.close()
	g.set_option("news", 0)
	var old: int = g.get_instance_id()
	change_scene_to_file("res://game/game.tscn")
	for i in 200:
		await process_frame
		if current_scene != null and current_scene.get_instance_id() != old:
			break
	g = current_scene
	await settle()
	ok(g.dialogs.kind == "news", "co nowego po aktualizacji")
	await shot("18_nowosci")
	await press("Super")
	g.copy_save()
	ok(g.dialogs.kind == "transfer", "zapis skopiowany")
	await wait(6)
	await shot("19_przenoszenie")
	g.dialogs.close()
	await wait(6)
	ok(g.dialogs.kind == "start" and find_button("Kontynuuj") != null, "potem ekran startowy")
	await press("Kontynuuj")
	ok(g.playing and g.sim.subscribers.size() > 0, "gra wczytana")
	print("UI: %d błędów" % fails)
	quit(1 if fails > 0 else 0)


func consents_and_build(pay := false) -> void:
	for i in 25:
		await wait(5)
		var b := find_button("Buduj za")
		if b != null:
			await tap(b.get_global_rect().get_center())
			return
		var q := find_button("Zapytaj wszystkich")
		if q == null:
			q = find_button("Zapytaj")
		if q == null:
			q = find_button("Odszkodowanie" if pay else "Darmowy internet")
		if q == null:
			break
		q.pressed.emit()
		await wait(3)
	g.cancel_tool()


func rival_and_models() -> void:
	# Konkurencja (tylko tryb trudny).
	g.sim.mode = B.Mode.HARD
	g.sim.money = 200000.0
	g.sim.rival.active = true
	g.sim.rival.next_at = 1e9
	g.sim.rival.next_promo = 1e9
	for i in 25:
		g.sim.rival._grow(g.sim)
	var foe := 0
	for k in g.sim.rival.homes:
		if g.sim.rival.in_reach(g.sim, k):
			foe = k
	if foe == 0:
		for n in g.sim.graph.nodes.values():
			if B.SPLIT_PORTS.has(int(n.kind)) and n.online:
				for k in g.sim.rival._free(g.sim, n.pos, 80.0):
					foe = k
		if foe != 0:
			g.sim.rival._add(foe, g.sim)
	ok(foe != 0, "konkurencja ma dom w zasięgu mufy")
	if foe != 0:
		g.fly_to(g.map.clients[foe].pos, 3.2)
		await settle()
		await tap(g.markers.to_screen(g.map.clients[foe].pos, 2.0))
		await wait(10)
		ok(g.dialogs.kind == "rival", "dotknięcie domu konkurencji otwiera kartę")
		await shot("70_konkurencja")
		g.sim.rival.rng.seed = 3
		for t in 20:
			if not g.sim.rival.homes.has(foe):
				break
			g.sim.rival.homes[foe].try_at = 0.0
			await wait(4)
			await press("Złóż ofertę")
		ok(g.sim.requests.has(foe), "klient odzyskany ofertą")
		await wait(10)
		await shot("71_odzyskany")
	g.dialogs.close()
	await press("Statystyki")
	await wait(10)
	await shot("72_udzial")
	g.dialogs.close()
	g.sim.mode = B.Mode.CALM
	g.sim.rival.active = false
	g.sim.rival.homes = {}
	# Koparka i kuna z obrazkow.
	for k in g.sim.incidents.active.keys():
		g.sim.incidents.resolve(k)
	for what in ["excavator", "marten"]:
		for e in g.sim.graph.edges.values():
			if e.state == 1 and e.length > 60.0 and g.sim.graph.nodes[e.b].kind != 4:
				var inc: Dictionary = g.sim.incidents.start_cut(e.id, what)
				g.fly_to(inc.pos, 6.0)
				await settle()
				await wait(20)
				await shot("73_" + what)
				g.sim.incidents.resolve(inc.id)
				break
	g.sim.graph.recompute()


## Budowa nowego domu: trzy etapy na mapie, karta budowy i przylacze tylko w ziemi.
## Zlecenia specjalne dotykiem: impreza od propozycji do konca, przekop, pomoc sasiadowi, Wi-Fi.
## Siedziba, mapa zasiegu, opinie, drzewko i wielka awaria na malej gotowej sieci.
func new_things() -> void:
	await press("HUB")
	await settle()
	await shot("n1_dzialki")
	var site: Dictionary = g.map.hub_site_near(g.Iso.to_world(g.camera.position), 1e9, [0])
	await tap(g.markers.to_screen(site.pos))
	await shot("n2_zakup")
	await press("Postaw")
	ok(g.sim.count_nodes([0]) == 1, "HUB na działce")
	var hub: int = g.sim.graph.nodes.keys()[0]
	g.sim.money = 2000000.0
	g.sim.level = 9
	g.sim.disaster.next_at = 1e9
	g.dialogs.close()
	g.fly_to(site.pos, 6.0)
	await settle()
	for l in range(1, 6):
		await wait(20)
		await shot("n3_siedziba%d" % l)
		if l < 5:
			g.dialogs.node(hub)
			await wait(10)
			await press("Rozbuduj")
			ok(g.sim.growing.has(hub), "budowa poziomu %d" % (l + 1))
			await sim_run(5)
			await wait(10)
			await shot("n3_budowa%d" % (l + 1))
			await sim_run(B.HUB_BUILD_S[l])
			ok(g.sim.graph.nodes[hub].level == l + 1, "siedziba na poziomie %d" % (l + 1))
			g.dialogs.close()
	var now: float = g.sim.time_s
	g.sim.time_s = B.MONTH_S * 0.65
	await wait(60)
	await shot("n3_noc")
	g.sim.time_s = B.MONTH_S * 9.1
	g.sim.tick(0.5)
	await wait(120)
	await shot("n3_zima")
	g.sim.time_s = now
	g.sim.tick(0.5)
	await wait(120)
	for id in g.map.clients_near(site.pos, 420.0).slice(0, 260):
		var c: Dictionary = g.map.clients[id]
		var best := 0
		for n in g.sim.graph.nodes.values():
			if n.kind == B.Kind.SPLIT16 and n.pos.distance_to(c.pos) < 90.0 and g.sim.graph.ports_free(n.id) > 0:
				best = n.id
		if best == 0:
			var pole: Dictionary = g.map.nearest_pole(c.pos, 90.0)
			if pole.is_empty():
				continue
			best = g.sim.graph.add_node(B.Kind.SPLIT16, pole.pos)
			var path: PackedVector2Array = g.planner.along_roads(site.pos, pole.pos, 0, false).path
			g.sim.graph.edges[g.sim.graph.add_edge(hub, best, 0, path)].state = 1
		if g.sim.subscribers.size() > 130:
			break
		var k: int = g.sim.graph.add_node(B.Kind.CLIENT, c.pos, {"ref": id})
		g.sim.graph.edges[g.sim.graph.add_edge(best, k, 0, PackedVector2Array([g.sim.graph.nodes[best].pos, c.pos]))].state = 1
		g.sim.pending[id] = {"plan": 0, "free": false}
		g.sim._activate_client(g.sim.graph.nodes[k])
	g.sim.graph.recompute()
	g.sim.graph.topology_changed.emit()
	await press("Statystyki")
	await wait(20)
	await shot("n4_statystyki")
	await press("Zasięg")
	g.fly_to(site.pos, 1.1)
	await settle()
	await wait(20)
	ok(g.view._cover_state.size() > 100, "mapa zasięgu: %s" % str(g.coverage().count))
	await shot("n5_zasieg")
	await press("Wróć")
	await wait(5)
	ok(g.view._cover_state.is_empty(), "mapa zasięgu znika z oknem")
	await sim_run(400)
	await press("Opinie")
	await wait(20)
	ok(g.sim.reviews.list.size() > 5, "opinie: %d" % g.sim.reviews.list.size())
	await shot("n6_opinie")
	g.dialogs.close()
	await wait(20)
	await press_card(g.hud._points)
	await wait(20)
	ok(g.dialogs.kind == "skills", "drzewko z karty")
	for t in ["Zgrana brygada", "Dobra opinia", "Oszczędny prąd", "Mocniejszy laser"]:
		await press_skill(t)
	await shot("n7_drzewko")
	ok(g.sim.skills.owned.size() == 4, "kupione ulepszenia: %d" % g.sim.skills.owned.size())
	g.dialogs.close()
	g.sim.incidents.rate_mult = 0.0
	g.sim.disaster.rng.seed = 4
	ok(g.sim.disaster.warn(g.sim), "ostrzeżenie")
	g.sim.disaster.current.kind = "wind"
	g.sim.disaster.current.pos = site.pos
	g.fly_to(site.pos, 0.8)
	await settle()
	await wait(30)
	await press_card(g.hud._storm)
	await wait(20)
	await shot("n8_ostrzezenie")
	await press("Wyślij serwis")
	await sim_run(B.DISASTER_WARN_S + 1)
	await settle()
	await wait(30)
	ok(g.dialogs.kind == "disaster" and g.sim.disaster.current.phase == "hit", "wichura uderzyła, linii %d" % g.sim.disaster.current.total)
	await shot("n9_wichura")
	await press("Wyślij wszystkie")
	await wait(20)
	await press("Najpierw")
	await shot("n10_naprawy")
	for i in 200:
		if g.sim.disaster.current.is_empty():
			break
		await sim_run(5)
	ok(g.sim.disaster.current.is_empty() and not g.dialogs.is_open(), "po wichurze")
	await wait(10)
	await shot("n11_koniec")


func press_card(b: Button) -> void:
	ok(b.is_visible_in_tree(), "karta widoczna: " + b.get_meta("title").text)
	await tap(b.get_global_rect().get_center())


func press_skill(title: String) -> void:
	for b in g.dialogs.find_children("*", "Button", true, false):
		if b.has_meta("skill"):
			for l in b.find_children("*", "Label", true, false):
				if l.text == title:
					ok(not b.disabled, "ulepszenie dostępne: " + title)
					await tap(b.get_global_rect().get_center())
					await wait(20)
					return
	ok(false, "brak ulepszenia " + title)


func special_orders() -> void:
	g.cancel_tool()
	g.dialogs.close()
	g.set_speed(1.0)
	g.sim.money = 400000.0
	g.sim.level = maxi(g.sim.level, 5)
	g.sim.contracts.offers.clear()
	g.sim.contracts.next_at = 1e9
	g.sim.events.current = {}
	g.sim.events.next_at = 1e9
	for n in g.sim.graph.nodes.values():
		if n.kind == B.Kind.HUB:
			n.level = 4
	g.sim.graph.recompute()
	var o: RefCounted = g.sim.orders
	o.current = {}
	for want in ["fete", "wifi", "help", "bury"]:
		if want == "wifi":
			# Zlecenie wymaga wolnego portu do 260 m od miejsca, wiec przy urzedzie staje gotowa mufa.
			var hub := 0
			for n in g.sim.graph.nodes.values():
				if n.kind == B.Kind.HUB:
					hub = n.id
			var office: Dictionary = g.map.pois.filter(func(p: Dictionary) -> bool: return p.name == "Urząd" and g.map.region_at(p.pos) == 0)[0]
			var at: Vector2 = office.pos + Vector2(90, 0)
			var mufa: int = g.sim.graph.add_node(B.Kind.SPLIT8, at)
			var line: int = g.sim.graph.add_edge(hub, mufa, B.Medium.AERIAL, PackedVector2Array([g.sim.graph.nodes[hub].pos, at]))
			g.sim.graph.edges[line].state = 1
			g.sim.graph.recompute()
		var made: bool = o.offer(want, g.sim)
		ok(made, "propozycja: %s (klienci %d, obecne: %s)" % [want, g.sim.client_units, str(o.current).left(120)])
		if not made:
			continue
		await wait(20)
		await press("Nowe · ")
		await settle()
		await wait(30)
		ok(g.dialogs.kind == "order", "karta zlecenia " + want)
		await shot("90_%s_oferta" % want)
		await press("Biorę")
		await settle()
		await wait(10)
		if want == "help":
			await press("Napraw samodzielnie")
			await wait(30)
			ok(g.dialogs.kind == "repair", "tryb montera u sąsiada")
			await shot("90_help_naprawa")
			g._repair_done(0.02)
			await wait(20)
			ok(o.current.is_empty() and g.sim.stats.orders > 0, "sąsiad naprawiony samodzielnie")
			g.dialogs.close()
			continue
		await press("Zmień na ziemny" if want == "bury" else "Poprowadź kabel")
		await wait(20)
		ok(g.dialogs.kind == "route", "trasa zlecenia " + want)
		await shot("90_%s_trasa" % want)
		if want == "bury":
			for v in g._variants(g.sim.graph.nodes[g.sim.graph.edges[o.current.edge].a].pos, g.sim.graph.nodes[g.sim.graph.edges[o.current.edge].b].pos, false, [], []):
				if v.medium == B.Medium.BURIED:
					ok(g.sim.route_cost(v) < o.gross(o.current), "zapłata pokrywa przekop: %d z %d zł, zgody %d" % [g.sim.route_cost(v), o.gross(o.current), v.parcels.size()])
		await consents_and_build(true)
		await wait(10)
		for i in 80:
			if o.current.is_empty() or o.current.state == "on":
				break
			await sim_run(5)
			for x in g.sim.incidents.active.keys():
				g.sim.incidents.resolve(x)
		if want != "bury":
			ok(not o.current.is_empty() and o.current.state == "on", "łącze ruszyło: " + want)
			g.open_order(true)
			await settle()
			await wait(40)
			await shot("91_%s_trwa" % want)
			g.dialogs.close()
			await wait(30)
			await shot("91_%s_mapa" % want)
			g.fly_to(Vector2(o.current.x + 6, o.current.y + 6), 6.0)
			await settle()
			await wait(30)
			await shot("92_%s_blisko" % want)
		for i in 120:
			if o.current.is_empty():
				break
			await sim_run(5)
			for x in g.sim.incidents.active.keys():
				g.sim.incidents.resolve(x)
		ok(o.current.is_empty(), "koniec zlecenia " + want)
	ok(g.sim.stats.orders == 4, "cztery zlecenia wykonane: %d" % g.sim.stats.orders)


func new_home() -> void:
	g.dialogs.close()
	g.sim.level = maxi(g.sim.level, 4)
	g.sim.money = 900000.0
	var id := 0
	var best := INF
	for k in g.map.lots:
		if g.map.lots[k].group != 0 or g.map.lots[k].kind != 0 or not g.map.lots[k].region in g.sim.unlocked or g.sim.homes.in_use(k, g.sim) or g.sim.homes.sites.has(k):
			continue
		for n in g.sim.graph.nodes.values():
			if B.SPLIT_PORTS.has(int(n.kind)) and n.online and n.pos.distance_to(g.map.lots[k].pos) < best:
				best = n.pos.distance_to(g.map.lots[k].pos)
				id = k
	ok(id != 0, "jest działka pod nowy dom")
	g.sim.homes.begin(id, g.sim)
	var at: Vector2 = g.map.lots[id].pos
	g.fly_to(at, 5.0)
	await settle()
	await wait(40)
	await shot("80_budowa_fundamenty")
	await tap(g.markers.to_screen(at, 1.0))
	await wait(10)
	ok(g.dialogs.kind == "site", "dotknięcie budowy otwiera kartę")
	await shot("81_budowa_karta")
	g.dialogs.close()
	g.sim.homes.sites[id] = g.sim.time_s - B.HOME_BUILD_S * 0.6
	await sim_run(1.0)
	await wait(60)
	await shot("82_budowa_mury")
	g.sim.homes.sites[id] = g.sim.time_s - B.HOME_BUILD_S
	await sim_run(1.0)
	await wait(60)
	ok(g.sim.requests.has(id), "nowy dom zgłosił się po internet")
	await shot("83_nowy_dom")
	var near := 0
	for n in g.sim.graph.nodes.values():
		if n.kind == B.Kind.HUB:
			near = n.id
	var m: int = g.sim.graph.add_node(B.Kind.SPLIT8, at + Vector2(45, 30))
	g.sim.graph.add_edge(near, m, B.Medium.AERIAL, PackedVector2Array([g.sim.graph.nodes[near].pos, at + Vector2(45, 30)]), {"state": 1})
	g.sim.graph.recompute()
	g.open_request(id)
	await wait(20)
	ok(g.dialogs.kind == "route", "karta przyłącza nowego domu (%s)" % g.dialogs.kind)
	await shot("84_tylko_ziemia")
	var vs: Array = g._variants(g.sim.graph.nodes[m].pos, at, true, [], [])
	ok(not vs.is_empty() and vs.all(func(v: Dictionary) -> bool: return v.medium == B.Medium.BURIED), "tylko warianty w ziemi")
	g.cancel_tool()
	g.dialogs.close()
	# Osiedle i blok obok siebie w czasie.
	for want in ["estate", "block"]:
		var k: int = g.sim.homes.pick_kind(want, g.sim)
		ok(k != 0 and g.sim.homes.begin(k, g.sim), "rusza " + want)
		var spot: Vector2 = g.map.lots[k].pos
		if want == "estate":
			var all: Array = g.map.estates[k]
			spot = (g.map.lots[all[0]].pos + g.map.lots[all[all.size() - 1]].pos) * 0.5
			for i in all.size():
				g.sim.homes.sites[all[i]] = g.sim.time_s - g.sim.homes.build_s(all[i]) * (1.0 if i < 2 else 0.6 if i < 4 else 0.1)
		else:
			g.sim.homes.sites[k] = g.sim.time_s - g.sim.homes.build_s(k)
		await sim_run(1.0)
		g.fly_to(spot, 4.2)
		await settle()
		await wait(50)
		await shot("85_osiedle" if want == "estate" else "86_blok")
		ok(g.sim.requests.has(k), "zgłoszenie z nowej budowy: " + want)
	g.open_request(g.map.sites.keys().filter(func(i: int) -> bool: return g.map.lots[i].kind == 1 and g.sim.requests.has(i))[0])
	await wait(12)
	ok(g.dialogs.is_open(), "karta nowego bloku")
	await shot("87_blok_karta")
	g.cancel_tool()
	g.dialogs.close()
	g.view.traffic.start_train(false, true)
	g.view.traffic.train.s = 3500.0
	g.fly_to(g.view.traffic.rail_at(3600.0)[0], 3.5)
	await settle()
	await shot("88_pociag")
	g.set_option("life", false)
	await wait(40)
	ok(not g.view.traffic.visible, "wyłącznik ruchu działa")
	g.set_option("life", true)
	g.dialogs.settings()
	await wait(10)
	await shot("89_ustawienia")
	push_error("próbny błąd do dziennika")
	await press("Kopiuj dziennik")
	var log: String = g.diary.export_text()
	ok(log.contains("start, wersja") and log.contains("kl/s") and log.contains("próbny błąd"), "dziennik zawiera płynność i błędy (%d znaków)" % log.length())
	print(log.left(1500))
	g.dialogs.close()


## Autopilot na ekranie: start z menu, panel, tempo, przejecie gry.
func pilot_things() -> void:
	await shot("p0_start")
	await press("Autopilot: patrz")
	await wait(10)
	await press("Trening w tle")
	await wait(10)
	await shot("t1_trening")
	await press("Trenuj spokojny")
	g.trainer.months = 6
	for w in g.trainer.workers.keys():
		g.trainer._give(w)
	for i in 600:
		OS.delay_msec(50)
		await process_frame
		if g.trainer.done > 3:
			break
	ok(g.trainer.done > 3 and g.learner.mode_data(0).games > 3, "trening rozegrał gier: %d" % g.trainer.done)
	await shot("t2_trwa")
	await press("Zatrzymaj")
	ok(not g.training(), "trening zatrzymany")
	await press("Wróć")
	await wait(10)
	await shot("p1_wybor")
	await press("Tryb spokojny")
	await wait(30)
	ok(g.pilot != null and g.pilot.on and g.save.path == g.PILOT_SAVE, "autopilot gra w osobnym zapisie")
	await press("×30")
	ok(g.speed == 30.0, "tempo x30")
	for i in 40:
		await wait(20)
		if g.sim.subscribers.size() > 2:
			break
	await shot("p2_gra")
	ok(g.sim.count_nodes([0]) == 1 and g.pilot.log.size() > 5, "autopilot buduje: %s" % str(g.pilot.counts))
	for i in 4000:
		g.sim.tick(0.5)
		g.pilot.tick(0.5)
	await press("×5")
	await settle()
	await wait(60)
	await shot("p3_dalej")
	await press("Kopiuj wyniki")
	ok(g.pilot.months.size() > 5 and g.pilot.results_text().length() > 800, "wyniki miesięcy: %d" % g.pilot.months.size())
	await shot("p5_wyniki")
	await press("Przejmij grę")
	var n: int = g.pilot.log.size()
	for i in 60:
		g.pilot.tick(0.5)
	ok(not g.pilot.on and g.pilot.log.size() == n, "po przejęciu autopilot nic nie robi")
	await press("Statystyki")
	await wait(5)
	await shot("p4_przejete")
	g.dialogs.close()
	await wait(5)
	await press("Oddaj grę")
	ok(g.pilot.on, "gra oddana")


## Montaz w bloku: ekipa dojezdza, pracuje i dopiero wtedy mieszkania maja internet.
func block_things() -> void:
	g.sim.money = 90000.0
	g.sim.level = 5
	var id: int = g.map.clients.keys().filter(func(i: int) -> bool: return g.map.clients[i].kind == 1 and g.map.clients[i].region == 0)[0]
	var c: Dictionary = g.map.clients[id]
	var hub: int = g.sim.place_node(0, g._road_spot(0, c.pos + Vector2(120, 80)).pos, 0)
	var n: int = g.sim.graph.add_node(B.Kind.CLIENT, c.pos, {"ref": id, "region": 0})
	g.sim.graph.edges[g.sim.graph.add_edge(hub, n, 0, PackedVector2Array([g.sim.graph.nodes[hub].pos, c.pos]))].state = 1
	g.sim.graph.recompute()
	g.sim.pending[id] = {"plan": 0, "free": false}
	g.sim._activate_client(g.sim.graph.nodes[n])
	g.sim.subscribers[id].wait = [0, 1, 2]
	g.fly_to(c.pos, 4.0)
	await settle()
	g.dialogs.client(id)
	await wait(8)
	await shot("blok1")
	await press("Podłącz ")
	await wait(8)
	var s: Dictionary = g.sim.subscribers[id]
	ok(s.units == 0 and g.sim.flats_going(s) == 3, "trzy mieszkania czekają na ekipę")
	await press("Szafa ")
	await wait(8)
	await shot("blok2")
	g.dialogs.close()
	var seen := false
	for t in 60:
		await sim_run(2)
		if not seen and g.sim.jobs.crews.any(func(x: Dictionary) -> bool: return x.state == "work" and x.job.kind == "flats"):
			seen = true
			await wait(4)
			await shot("blok3")
		if s.units == 3 and s.cab == 2:
			break
	ok(seen and s.units == 3 and s.cab == 2, "ekipa podłączyła 3 mieszkania i większą szafę")
	g.dialogs.client(id)
	await wait(8)
	await shot("blok4")
	# Reklama w jednym obszarze.
	g.sim.unlocked = [0, 1, 2]
	g.sim.money = 90000.0
	g.sim.place_node(0, g._road_spot(2, g.map.regions[2].center).pos, 2)
	g.dialogs.close()
	g.dialogs.ads()
	await wait(8)
	await shot("rek1")
	await press("Reklamuj")
	await wait(8)
	await shot("rek2")
	ok(g.sim.campaign_region == 0 and g.sim.local_campaign(), "reklama w obszarze ruszyła")


## Gracz, ktory robi tylko to, co pokazuje strzalka, ma dojsc do konca samouczka.
func lesson() -> void:
	var t0 := Time.get_ticks_msec()
	g.tutor._hub_spot()
	print("   szukanie działki: %d ms" % (Time.get_ticks_msec() - t0))
	var last := ""
	var idle := 0
	for i in 400:
		await wait(6)
		await settle()
		var n: int = g.tutor.step()
		if n == 0:
			break
		var now: String = str(n) + g.tutor._text.text
		if now != last:
			last = now
			idle = 0
			print("   ", g.tutor._title.text, " | ", g.tutor._text.text, " | ", g.dialogs.kind)
			await shot("sam%02d" % i)
		var t: Variant = g.tutor.target
		if n == 6:
			await press("Rozumiem")
		elif t is Vector2:
			await tap(g.markers.to_screen(t))
		elif t is Control:
			await tap(t.get_global_rect().get_center())
		else:
			await sim_run(2)
			idle += 1
			if idle > 60:
				break
	ok(g.tutor.step() == 0 and g.sim.client_units > 0, "samouczek doszedł do końca, klienci: %d" % g.sim.client_units)
	ok(not g.config.tutor, "drugi raz sam się nie włączy")
	g.dialogs.mission()
	await wait(8)
	await shot("samz1_zadanie")
	await press("Pokaż")
	await wait(4)
	await shot("samz2_pokaz")
	g.dialogs.close()
	g.tutor._quiet = 0.0
	g.sim.contracts.offers[g.map.clients.keys().filter(func(i: int) -> bool: return g.map.clients[i].kind > 1 and g.map.clients[i].region == 0)[0]] = {"name": "Szkoła", "pay": 900.0, "until": g.sim.time_s + 400.0, "mbps": 500.0, "state": "new"}
	await wait(20)
	ok(g.tutor.tip != "", "podpowiedź: " + g.tutor.tip)
	await shot("samz3_podpowiedz")
	await press("Rozumiem")
	for k in ["clients", "splitters", "repairs", "backups", "flats", "big", "tv", "regions", "pops", "income", "covered", "ports", "signal", "crew", "skill"]:
		g.tutor.show_me(k)
		await wait(2)
	ok(load("res://core/missions.gd").LIST.all(func(m: Dictionary) -> bool: return load("res://core/missions.gd").HOW.has(m.kind)), "każde zadanie ma opis")
	g.dialogs.guide()
	await wait(8)
	await shot("samz4_poradnik")
	await press("Samouczek krok po kroku")
	await wait(10)
	ok(g.tutor.step() == 2, "samouczek od nowa: krok %d" % g.tutor.step())
