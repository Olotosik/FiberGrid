extends Node2D
## Scena gry: laczy symulacje z mapa i interfejsem, obsluguje dotyk, narzedzia i zapis.

const B := preload("res://core/balance.gd")
const Simulation := preload("res://core/simulation.gd")
const Diary := preload("res://game/diary.gd")
const SaveSystem := preload("res://core/save_system.gd")
const MapData := preload("res://world/map_data.gd")
const Planner := preload("res://world/route_planner.gd")
const MapView := preload("res://view/map_view.gd")
const LocalEvents := preload("res://core/local_events.gd")
const Orders := preload("res://core/orders.gd")
const Staff := preload("res://core/staff.gd")
const NetworkView := preload("res://view/network_view.gd")
const Iso := preload("res://view/iso.gd")
const S := preload("res://ui/style.gd")
const Hud := preload("res://ui/hud.gd")
const Dialogs := preload("res://ui/dialogs.gd")
const Markers := preload("res://ui/markers.gd")

const MIN_ZOOM := 0.42
const MAX_ZOOM := 8.0
const Coverage := preload("res://core/coverage.gd")
const Disaster := preload("res://core/disaster.gd")
const Autopilot := preload("res://core/autopilot.gd")
const Learner := preload("res://core/learner.gd")
const Trainer := preload("res://game/trainer.gd")
const PilotPanel := preload("res://ui/pilot_panel.gd")
const PILOT_SAVE := "user://autopilot.json"
const PILOT_LOG := "user://autopilot_dziennik.json"
const CONFIG_PATH := "user://settings.cfg"
const KIND_OF_TOOL := {"hub": 0, "pop": 1, "mufa": 2}
## Polowa szerokosci jezdni wedlug klasy drogi (jak w chunk_builder.ROAD_W).
const ROAD_HALF := [4.5, 4.0, 3.5, 2.8, 1.8, 1.3, 1.6]
const PLACE_OFFSET := {0: 15.0, 1: 11.0, 2: 4.2, 3: 4.2}

var _cover: Dictionary = {}
var _cover_old := true

var config := {"fps": 60, "sound_vol": 0.8, "music_vol": 0.5, "vibration": true, "guide": false, "news": 0, "night": true, "life": true, "nap": true, "pilot_try": true, "tutor": true, "train_many": 0}
var sim := Simulation.new()
var save := SaveSystem.new()
var diary := Diary.new()
var nap := preload("res://game/nap.gd").new()
var map: MapData
var planner: Planner
var view: MapView
var net: NetworkView
var hud: Hud
var dialogs: Dialogs
var markers: Markers
var camera := Camera2D.new()
var playing := false
var speed := 1.0
## Autopilot gra w osobnym zapisie. Tylko na komputerze.
var pilot: RefCounted
var follow := true
var _follow_t := 0.0
var learner: RefCounted
var trainer: Node
var tool := ""
var _place := {}
var tutor := preload("res://ui/tutor.gd").new()
## Splitter wybrany do nastepnej mufy.
var _splitter := 2
var _cable_from := 0
var _touches: Dictionary = {}
var _drag_dist := 0.0
var _pinched := false
var _velocity := Vector2.ZERO
var _fly := {}
var _save_t := 0.0
var _coin_t := 0.0
var _emergency := false
## Numer awarii albo, z minusem, numer zlecenia pomocy.
var _repair_id := 0
var _repair_path := PackedVector2Array()
var _repair_cut := 0.5
var _repair_tool: Control
var _night := -1.0
var _start := Callable()
var _weather_rect := ColorRect.new()
const BUSES := {"Dzwieki": "sound_vol", "Muzyka": "music_vol"}
var _sounds: Dictionary = {}
var music := preload("res://game/music.gd").new()
var _rain := AudioStreamPlayer.new()


func _ready() -> void:
	add_child(nap)
	nap.fell_asleep.connect(func() -> void:
		save_now()
		music.set_paused(true)
		_rain.stream_paused = true
		diary.add("drzemka"))
	nap.woke.connect(func() -> void:
		music.set_paused(false)
		_apply_volume()
		diary.resume())
	_load_config()
	diary.start(version_text())
	map = MapData.new()
	planner = Planner.new(map)
	if not map.load_all() or not planner.load_all():
		push_error("Brak danych mapy")
		return
	sim.world = map
	sim.jobs.path_finder = planner.crew_path
	sim.jobs.rng.randomize()
	sim.services.rng.randomize()
	sim.homes.rng.randomize()
	RenderingServer.set_default_clear_color(Color("9cc26f"))
	view = MapView.new()
	add_child(view)
	view.setup(map)
	view.traffic.setup(planner)
	view.traffic.enabled = config.life
	add_child(camera)
	camera.make_current()
	camera.position = Iso.at(map.regions[0].center)
	camera.zoom = Vector2.ONE * 2.2
	_build_audio()
	_build_overlay()
	# Bez tego drzewa za ekranem startowym nie maja obrazka i widac biale kwadraty.
	view.set_season(0, 0.01)
	hud.visible = false
	markers.visible = false
	_show_news_or_start()
	get_tree().set_auto_accept_quit(false)
	# Potwierdza, ze nowa paczka aktualizacji dziala (patrz boot.gd).
	get_tree().create_timer(1.0).timeout.connect(_confirm_update)


## Po aktualizacji najpierw "Co nowego?", potem ekran startowy. Nowy gracz widzi od razu start.
func _show_news_or_start() -> void:
	_start = func() -> void:
		if not playing and not dialogs.is_open():
			dialogs.start(save.exists(), "%s · %s" % [version_text(), map.attribution])
	var all := changelog()
	var seen := int(config.news)
	var fresh := all.filter(func(e: Dictionary) -> bool: return int(e.id) > seen)
	if not all.is_empty() and not fresh.is_empty():
		set_option("news", int(all[0].id))
		if save.exists():
			dialogs.news(fresh.slice(0, 3))
			return
	_start.call()


## Lista zmian, od najnowszej.
func changelog() -> Array:
	var d = JSON.parse_string(FileAccess.get_file_as_string("res://data/changelog.json"))
	return d if d is Array else []


func _build_overlay() -> void:
	var weather_layer := CanvasLayer.new()
	weather_layer.layer = 1
	add_child(weather_layer)
	_weather_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_weather_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var m := ShaderMaterial.new()
	m.shader = preload("res://view/weather.gdshader")
	_weather_rect.material = m
	_weather_rect.visible = false
	weather_layer.add_child(_weather_rect)
	var ui := CanvasLayer.new()
	ui.layer = 5
	add_child(ui)
	var root := Control.new()
	root.theme = S.theme()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(root)
	markers = Markers.new()
	hud = Hud.new()
	dialogs = Dialogs.new()
	for n in [markers, hud, dialogs, tutor]:
		root.add_child(n)
	var safe := _safe_insets()
	hud.setup(sim, safe)
	dialogs.setup(self, safe.z)
	tutor.setup(self)
	hud.mission_picked.connect(func() -> void:
		if pilot == null:
			play("tap")
			cancel_tool()
			dialogs.mission())
	hud.tool_picked.connect(_on_tool)
	hud.menu_picked.connect(_on_menu)
	hud.speed_picked.connect(set_speed)
	dialogs.closed.connect(func() -> void:
		if not playing and dialogs.kind == "" and _start.is_valid():
			_start.call_deferred()
		if not dialogs.is_open() and tool == "":
			view.set_route([], 0)
			markers.preview = PackedVector2Array())
	hud.order_picked.connect(func() -> void: open_order(true))
	hud.event_picked.connect(func() -> void:
		if not sim.events.current.is_empty():
			cancel_tool()
			fly_to(Vector2(sim.events.current.x, sim.events.current.y), maxf(camera.zoom.x, 2.8))
			dialogs.event())
	hud.incident_picked.connect(func(id: int) -> void: open_incident(id, true))
	markers.map = map


func _safe_insets() -> Vector4:
	var win := Vector2(DisplayServer.window_get_size())
	var r := Rect2(DisplayServer.get_display_safe_area())
	if not OS.has_feature("mobile") or win.x <= 0.0 or r.size.x <= 0.0:
		return Vector4.ZERO
	var k := get_viewport().get_visible_rect().size.x / win.x
	return Vector4(maxf(0.0, r.position.x), 0.0, maxf(0.0, win.x - r.end.x), 0.0) * k


# --- start, zapis, wznowienie ---

static func on_computer() -> bool:
	return OS.has_feature("pc")


## Nowa (mode >= 0) albo dalsza gra Autopilota. Zapis gracza zostaje nietkniety.
func begin_pilot(mode: int) -> void:
	save.path = PILOT_SAVE
	pilot = Autopilot.new(sim, planner)
	pilot.smooth = true
	if mode < 0 and FileAccess.file_exists(PILOT_LOG):
		var d = JSON.parse_string(FileAccess.get_file_as_string(PILOT_LOG))
		if d is Dictionary:
			pilot.from_dict(d)
	elif mode >= 0:
		load_learner()
		var e: Dictionary = learner.next(mode) if config.pilot_try else learner.best(mode)
		pilot.tune = Learner.clean(e.params)
		pilot.entry = {"id": e.id, "change": e.change, "game": int(learner.mode_data(mode).games) + 1, "again": e.scores.size()}
		learner.save()
	load_learner()
	begin(mode, "Autopilot")
	pilot.scored.connect(func(points: float) -> void:
		learner.record(sim.mode, int(pilot.entry.id), points, 0, {"params": pilot.tune, "change": pilot.entry.change})
		learner.save()
		hud.toast("Wynik gry po %d miesiącach: %s. Zapamiętuję." % [Learner.JUDGE_MONTH, B.money_text(points)], "good"))
	sim.finished.connect(func() -> void:
		if pilot.clean_run:
			learner.record(sim.mode, 0, -1.0, sim.finished_month)
			learner.save())
	pilot.acted.connect(func(e: Dictionary) -> void:
		if follow and e.pos != Vector2.INF and _follow_t <= 0.0:
			_follow_t = 2.2
			fly_to(e.pos, 2.6))
	var panel := PilotPanel.new()
	hud.get_parent().add_child(panel)
	hud.get_parent().move_child(panel, dialogs.get_index())
	panel.setup(self)


func load_learner() -> void:
	if learner == null:
		learner = Learner.new()
		learner.load_file()


func start_training(mode: int) -> bool:
	load_learner()
	if trainer == null:
		trainer = Trainer.new()
		add_child(trainer)
	return trainer.start(learner, mode, train_many())


## Program sprzed wersji z nauka ma stary boot.gd, ktory nie umie uruchomic treningu (patrz boot.gd).
func can_train() -> bool:
	return get_tree().root.has_meta("trening")


func train_many() -> int:
	return clampi(config.train_many, 1, Trainer.most()) if config.train_many > 0 else Trainer.cores()


func training() -> bool:
	return trainer != null and trainer.running


func pilot_on() -> bool:
	return pilot != null and pilot.on


func copy_results() -> void:
	play("tap")
	DisplayServer.clipboard_set((pilot.results_text() if pilot != null else "") + learner.text())
	hud.toast("Wyniki skopiowane. Wklej je w rozmowie z Claude.", "good")


func leave_pilot() -> void:
	save_now()
	playing = false
	get_tree().change_scene_to_file("res://game/game.tscn")


func begin(mode: int, company: String) -> void:
	play("connect")
	if mode < 0:
		if not save.load_into(sim):
			mode = B.Mode.CALM
			hud.toast("Zapis był uszkodzony. Zaczynamy od nowa.", "bad")
	if mode >= 0:
		save.erase()
		sim.start_new(mode, company)
	net = NetworkView.new()
	add_child(net)
	net.map_material = view.material_map
	net.models = view.models
	net.setup(sim, map)
	view.models_changed.connect(net.mark_glow)
	sim.client_connected.connect(func(_id: int) -> void: net.mark_glow())
	markers.sim = sim
	markers.net = net
	for i in map.regions.size():
		if not i in sim.unlocked:
			view.add_fog(i)
	_connect_sim()
	view.set_consents(sim.consents)
	playing = true
	hud.visible = true
	markers.visible = true
	hud.refresh()
	set_speed(1.0)
	dialogs.close()
	view.forget_season()
	_apply_season(0.01)
	_apply_weather(sim.weather)
	var hub: Array = sim.graph.nodes.values().filter(func(n: Dictionary) -> bool: return n.kind == B.Kind.HUB)
	fly_to(hub[0].pos if not hub.is_empty() else map.regions[0].center, 3.0)
	if hub.is_empty() and pilot == null and not config.tutor:
		hud.hint("Wybierz HUB na dole i dotknij zielonej działki")
	if sim.map_refund > 0.0:
		hud.toast("Poprawiliśmy mapę: część budynków to stodoły. Zwrot %s." % B.money_text(sim.map_refund), "good")
		sim.map_refund = 0.0
	if sim.over:
		dialogs.bankrupt()
	elif mode >= 0 and pilot == null and config.tutor:
		tutor.begin()


func _clear_trees() -> void:
	var list: Array = sim.graph.nodes.values().filter(func(n: Dictionary) -> bool: return n.kind in [B.Kind.HUB, B.Kind.POP]).map(func(n: Dictionary) -> Vector2: return n.pos)
	for n in sim.graph.nodes.values():
		if n.kind == B.Kind.HUB:
			for d in [Vector2(-8, -8), Vector2(8, -8), Vector2(-8, 8), Vector2(8, 8)]:
				list.append(n.pos + d)
	list.append_array(sim.orders.spots.filter(func(id: int) -> bool: return sim.graph.nodes.has(id)).map(func(id: int) -> Vector2: return sim.graph.nodes[id].pos))
	var o: Dictionary = sim.orders.current
	if o.get("kind", "") in ["fete", "wifi"] and o.state != "offer":
		list.append(Vector2(o.x, o.y))
		if o.kind == "fete":
			list.append(Vector2(o.x + 16.0, o.y + 16.0))
	for c in map.set_cleared(list):
		view.refresh(c)


func _connect_sim() -> void:
	sim.message.connect(func(t: String, tone: String) -> void:
		if pilot_on() and speed > 2.0 and tone != "good":
			return
		hud.toast(t, tone)
		if tone == "bad":
			play("error"))
	sim.client_connected.connect(func(id: int) -> void:
		play("connect")
		if sim.price_of(sim.subscribers[id]) > 0.0:
			markers.float_text(map.clients[id].pos, "+%s / mies." % B.money_text(sim.price_of(sim.subscribers[id])), Color("8dff9f")))
	sim.flats_changed.connect(func(_id: int) -> void: hud.refresh())
	sim.level_up.connect(func(l: int) -> void:
		play("level")
		hud.toast(_level_text(l), "good")
		if sim.skills.total(l) == 1 and not pilot_on():
			hud.toast("Masz pierwszy punkt rozwoju. Dotknij karty „Rozwój firmy” po lewej.", "good"))
	sim.mission_done.connect(func(m: Dictionary) -> void:
		play("level")
		hud.toast("Zadanie wykonane: +%s" % B.money_text(m.reward), "good"))
	sim.graph.topology_changed.connect(_clear_trees)
	sim.graph.topology_changed.connect(func() -> void: _cover_old = true)
	sim.client_connected.connect(func(_id: int) -> void: _cover_old = true)
	sim.hub_grown.connect(func(_id: int) -> void:
		play("level")
		net.refresh())
	sim.disaster.warned.connect(func() -> void:
		play("alarm")
		hud.toast("Synoptycy ostrzegają: %s w okolicy, %s." % [Disaster.TITLE[sim.disaster.current.kind].to_lower(), sim.history.place_near(sim.disaster.current.pos, map)], "warn"))
	sim.disaster.struck.connect(func() -> void:
		play("alarm")
		if config.vibration:
			Input.vibrate_handheld(700)
		if tool == "" and _touches.is_empty() and not dialogs.kind in ["repair", "summary", "confirm"]:
			fly_to(sim.disaster.current.pos, minf(camera.zoom.x, 1.6))
			if not pilot_on():
				dialogs.disaster())
	sim.disaster.ended.connect(func(r: Dictionary) -> void:
		play("level")
		if dialogs.kind == "disaster":
			dialogs.close()
		hud.toast("Wszystkie linie naprawione." + (" Premia +%s." % B.money_text(r.bonus) if r.bonus > 0.0 else " Tym razem bez premii za czas.") + (" Gmina zwraca %s." % B.money_text(r.help) if r.help > 0.0 else ""), "good"))
	sim.orders.changed.connect(_clear_trees)
	_clear_trees()
	sim.homes.changed.connect(func(id: int) -> void: view.refresh(Vector2i(map.lots[id].pos / map.chunk_m)))
	for id in map.sites:
		view.refresh(Vector2i(map.lots[id].pos / map.chunk_m))
	sim.region_unlocked.connect(func(i: int) -> void:
		view.clear_fog(i)
		hud.toast("Nowy obszar: " + map.regions[i].name, "good"))
	sim.game_over.connect(func() -> void: dialogs.bankrupt())
	sim.season_changed.connect(func(_i: int) -> void: _apply_season(4.0))
	sim.weather_changed.connect(_apply_weather)
	sim.incidents.incident_started.connect(func(i: Dictionary) -> void:
		if sim.incidents.quiet:
			return
		play("alarm")
		if config.vibration:
			Input.vibrate_handheld(350)
		if not dialogs.is_open() and tool == "" and _touches.is_empty() and not pilot_on():
			open_incident(i.id, false))
	sim.jobs.promoted.connect(func(c: Dictionary) -> void:
		play("level")
		hud.toast("%s awansuje: %s. Pracuje szybciej." % [Staff.full_name(c.who), Staff.title(c.who).to_lower()], "good"))
	sim.services.sold.connect(func(id: int, kind: String, package: int) -> void:
		var s: Dictionary = B.SERVICES[kind]
		markers.float_text(map.clients[id].pos, "%s +%d zł" % [s.name, s.packages[package].price], Color("d9b8ff")))
	sim.achievements.unlocked.connect(func(a: Dictionary) -> void:
		play("level")
		hud.toast("Osiągnięcie: %s, +%s" % [a.name, B.money_text(a.reward)], "good"))
	sim.finished.connect(func() -> void:
		cancel_tool()
		play("level")
		dialogs.summary(true))
	sim.contracts.offered.connect(func(id: int) -> void:
		play("connect")
		hud.toast("%s proponuje umowę za %s miesięcznie. Szukaj fioletowej teczki." % [sim.contracts.offers[id].name, B.money_text(sim.contracts.offers[id].pay)], "good"))
	sim.events.announced.connect(func(e: Dictionary) -> void:
		play("connect")
		hud.toast("Za chwilę: %s. Sieć będzie obciążona." % LocalEvents.TYPES[e.type].title.to_lower(), "warn"))
	sim.events.finished.connect(func(e: Dictionary) -> void:
		var t: String = LocalEvents.TYPES[e.type].title
		if e.success:
			play("level")
			hud.toast("%s: internet nie zawiódł, premia %s" % [t, B.money_text(e.reward)], "good")
		else:
			play("error")
			hud.toast("%s: jakość %d%%, tym razem bez premii." % [t, int(e.quality * 100.0)], "bad"))
	sim.orders.offered.connect(func(o: Dictionary) -> void:
		play("connect")
		hud.toast("Nowe zlecenie: %s, %s." % [Orders.TYPES[o.kind].title.to_lower(), B.money_text(Orders.gross(o))], "good"))
	sim.orders.finished.connect(func(o: Dictionary, paid: float) -> void:
		play("level" if paid > 0.0 else "error")
		if paid > 0.0:
			hud.toast("Zlecenie wykonane: %s, +%s" % [Orders.TYPES[o.kind].title.to_lower(), B.money_text(paid)], "good"))
	sim.incidents.incident_resolved.connect(func(i: Dictionary) -> void:
		play("fixed")
		markers.float_text(i.pos, "Naprawione", Color("8dff9f")))


func _level_text(l: int) -> String:
	var news: Array = []
	if l == B.BURIED_LEVEL:
		news.append("przekopy")
	for k in B.NODE_LEVEL:
		if B.NODE_LEVEL[k] == l:
			news.append(B.KIND_NAME[k])
	for p in B.PLANS:
		if p.level == l and l > 1:
			news.append("pakiet " + p.name)
	for k in B.SERVICES:
		if B.SERVICES[k].level == l:
			news.append(B.SERVICES[k].name.to_lower())
	if l == B.DISPATCHER_LEVEL:
		news.append("dyspozytor")
	return "Poziom %d. %s" % [l, "Nowe: " + ", ".join(news) if not news.is_empty() else "Zgłoszenia przychodzą szybciej."]


func new_game() -> void:
	playing = false
	save.erase()
	get_tree().change_scene_to_file("res://game/game.tscn")


func _exit_tree() -> void:
	diary.stop()


func copy_diary() -> void:
	DisplayServer.clipboard_set(diary.export_text())
	play("coin")
	hud.toast("Dziennik skopiowany. Wklej go na czacie.", "good")


## Co widac na mapie, do dziennika.
func _diary_info() -> String:
	var at := Iso.to_world(camera.position)
	var r := map.region_at(at)
	return "%s (%d, %d), przybliżenie %.1f, kafli %d, aut %d, klientów %d, noc %.1f, prędkość %d%s" % [map.regions[r].name if r >= 0 else "poza obszarem", int(at.x), int(at.y), camera.zoom.x,
		view.loaded_count(), view.traffic.cars.size(), sim.subscribers.size(), _night, int(speed), ", okno " + dialogs.kind if dialogs.kind != "" else ""]


func copy_save() -> void:
	save_now()
	var code := save.export_code()
	if code == "":
		dialogs.transfer("Nie ma jeszcze czego kopiować.")
		return
	DisplayServer.clipboard_set(code)
	play("coin")
	dialogs.transfer("Skopiowano. Otwórz teraz drugą aplikację i wklej zapis.")


func paste_save() -> void:
	var code := DisplayServer.clipboard_get()
	var d := save.decode(code)
	if d.is_empty():
		play("error")
		dialogs.transfer("W schowku nie ma zapisu FiberGrid. Skopiuj go jeszcze raz.")
	elif save.exists() or playing:
		dialogs.confirm_paste(str(d.sim.company), code)
	else:
		apply_save(code)


func apply_save(code: String) -> void:
	playing = false
	if save.import_code(code):
		get_tree().change_scene_to_file("res://game/game.tscn")


func _save_pilot() -> void:
	if pilot != null:
		var f := FileAccess.open(PILOT_LOG, FileAccess.WRITE)
		if f != null:
			f.store_string(JSON.stringify(pilot.to_dict()))
		var t := FileAccess.open("user://autopilot_wyniki.txt", FileAccess.WRITE)
		if t != null:
			t.store_string(pilot.results_text() + learner.text())


func save_now() -> void:
	if playing and not sim.over:
		save.save(sim, Time.get_unix_time_from_system())
		_save_pilot()


## Gra dotarla do ekranu startowego, wiec paczka jest dobra. Bez tego boot.gd cofa aktualizacje.
func _confirm_update() -> void:
	if FileAccess.file_exists("user://update/pending"):
		DirAccess.remove_absolute("user://update/pending")


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_WM_CLOSE_REQUEST:
			if view != null:
				_confirm_update()
			save_now()
			diary.add("koniec" if what == NOTIFICATION_WM_CLOSE_REQUEST else "w tle")
			diary.flush()
			if what == NOTIFICATION_WM_CLOSE_REQUEST:
				get_tree().quit()
		NOTIFICATION_APPLICATION_RESUMED:
			nap.idle = 0.0
			diary.resume()
		NOTIFICATION_WM_GO_BACK_REQUEST:
			if tool != "":
				cancel_tool()
			elif dialogs != null and dialogs.is_open() and not dialogs.kind in ["start", "over"]:
				dialogs.close()
			else:
				save_now()
				diary.add("koniec")
				diary.flush()
				get_tree().quit()


## Powrot z tla: dolicza czas od ostatniego zapisu, tak jak po zamknieciu gry.
func _load_config() -> void:
	var c := ConfigFile.new()
	if c.load(CONFIG_PATH) == OK:
		for k in config:
			config[k] = c.get_value("game", k, config[k])
		# Dawniej dzwiek mial tylko wlacznik.
		if not c.has_section_key("game", "sound_vol") and not c.get_value("game", "sound", true):
			config.sound_vol = 0.0
			config.music_vol = 0.0
	nap.configure(config.nap and not on_computer(), config.fps)


func set_option(key: String, value: Variant) -> void:
	config[key] = value
	if key == "life" and view != null:
		view.traffic.enabled = value
		view.set_smoke(1.0 if value and sim.season() == 3 else 0.0, 0.6)
	nap.configure(config.nap and not on_computer(), config.fps)
	_apply_volume()
	var c := ConfigFile.new()
	for k in config:
		c.set_value("game", k, config[k])
	c.save(CONFIG_PATH)


func version_text() -> String:
	var build := 0
	var f := FileAccess.get_file_as_string("res://data/version.json")
	var d = JSON.parse_string(f)
	if d != null:
		build = int(d.build)
	return "%s (%d)" % [ProjectSettings.get_setting("application/config/version"), build]


# --- dzwiek i nastroj ---

## Glosnosc 0..1 na szyne; zero wycisza calkiem.
func _apply_volume() -> void:
	for k in BUSES:
		var v := clampf(float(config[BUSES[k]]), 0.0, 1.0)
		var i := AudioServer.get_bus_index(k)
		if i >= 0:
			AudioServer.set_bus_mute(i, v < 0.01)
			AudioServer.set_bus_volume_db(i, linear_to_db(maxf(v * v, 0.0001)))
	_rain.stream_paused = config.sound_vol < 0.01
	music.set_enabled(config.music_vol >= 0.01)


func _build_audio() -> void:
	for k in BUSES:
		if AudioServer.get_bus_index(k) < 0:
			AudioServer.add_bus()
			AudioServer.set_bus_name(AudioServer.bus_count - 1, k)
	add_child(music)
	music.mood = func() -> String:
		if not playing:
			return "day"
		return "winter" if sim.season() == 3 else "day"
	music.dark = func() -> bool: return playing and (sim.hour() >= 19.0 or sim.hour() < 5.0)
	for n in ["tap", "build", "coin", "connect", "level", "alarm", "fixed", "error"]:
		var p := AudioStreamPlayer.new()
		p.stream = load("res://assets/sounds/%s.wav" % n)
		p.volume_db = -2.0
		p.bus = "Dzwieki"
		add_child(p)
		_sounds[n] = p
	var r: AudioStreamWAV = load("res://assets/sounds/rain.wav").duplicate()
	r.loop_mode = AudioStreamWAV.LOOP_FORWARD
	r.loop_end = int(r.get_length() * r.mix_rate)
	_rain.stream = r
	_rain.volume_db = -14.0
	_rain.bus = "Dzwieki"
	add_child(_rain)
	_apply_volume()


func play(n: String) -> void:
	if speed > 2.0 and n != "alarm" and n != "level":
		return
	if config.sound_vol >= 0.01:
		_sounds[n].play()


func _apply_season(time: float) -> void:
	view.set_season(sim.season(), time)
	view.set_smoke(1.0 if sim.season() == 3 and config.life else 0.0, time)


func _apply_weather(w: String) -> void:
	_weather_rect.visible = w != "clear"
	var m: ShaderMaterial = _weather_rect.material
	m.set_shader_parameter("amount", {"rain": 0.45, "storm": 0.9, "snow": 0.4, "blizzard": 0.95}.get(w, 0.0))
	m.set_shader_parameter("snow", 1.0 if w in ["snow", "blizzard"] else 0.0)
	m.set_shader_parameter("wind", {"storm": 0.7, "blizzard": 1.1}.get(w, 0.18))
	if w in ["rain", "storm"]:
		_rain.play()
	else:
		_rain.stop()


func set_speed(v: float) -> void:
	speed = v
	if net != null:
		net.speed = v
	hud.set_speed(v)


# --- petla ---

func _process(delta: float) -> void:
	if view == null:
		return
	diary.frame(delta, Engine.max_fps, _diary_info)
	_move_camera(delta)
	var size := get_viewport_rect().size / camera.zoom.x
	view.update_view(Rect2(camera.position - size * 0.5, size), camera.zoom.x)
	view.traffic.update(minf(delta, 0.1) * minf(speed, 2.0) if playing else minf(delta, 0.1), Rect2(camera.position - size * 0.5, size), camera.zoom.x)
	markers.cam_pos = camera.position
	markers.zoom = camera.zoom.x
	if not playing:
		return
	net.set_zoom(camera.zoom.x)
	var night: float = sim.darkness() if config.night else 0.0
	if absf(night - _night) > 0.004 or night != _night and night in [0.0, 1.0]:
		_night = night
		view.set_night(night)
		net.set_night(night)
	net.snow = view.snowy()
	_update_coverage()
	_update_focus()
	view.holidays.set_active(sim.holidays(), 3.0)
	if dialogs.kind not in ["settings", "confirm", "guide", "news", "transfer", "repair", "summary"] and not nap.asleep:
		var step: float = minf(delta, 0.25) * speed * B.TIME_SCALE
		sim.tick(step)
		if pilot != null:
			_follow_t -= delta
			pilot.tick(step)
	var alarm: bool = sim.incidents.active.values().any(func(i: Dictionary) -> bool: return not i.dispatched and i.type != "overload")
	if alarm != _emergency:
		_emergency = alarm
		view.set_mood("emergency", 1.0 if alarm else 0.0, 0.7)
	if not net.repair.is_empty() and dialogs.kind != "repair":
		net.repair = {}
		markers.hidden_incident = 0
	_coin_t += delta * speed
	if _coin_t > 2.5 and not sim.subscribers.is_empty() and camera.zoom.x > 1.4:
		_coin_t = 0.0
		var ids: Array = sim.subscribers.keys()
		var id: int = ids[randi() % ids.size()]
		if sim.graph.nodes[sim.subscribers[id].node].online:
			markers.float_text(map.clients[id].pos, "+%s" % B.money_text(sim.price_of(sim.subscribers[id])), Color("c8ffd0"))
	_save_t += delta
	if _save_t > 20.0:
		_save_t = 0.0
		if not sim.over:
			save.save_async(sim, Time.get_unix_time_from_system())
			_save_pilot()


# --- kamera i dotyk ---

func fly_to(world: Vector2, zoom := 0.0) -> void:
	_velocity = Vector2.ZERO
	_fly = {"pos": Iso.at(world), "zoom": zoom if zoom > 0.0 else camera.zoom.x}


func _move_camera(delta: float) -> void:
	if not _fly.is_empty():
		var k := 1.0 - exp(-delta * 5.0)
		camera.position = camera.position.lerp(_fly.pos, k)
		camera.zoom = Vector2.ONE * lerpf(camera.zoom.x, _fly.zoom, k)
		if camera.position.distance_to(_fly.pos) < 0.5 and absf(camera.zoom.x - _fly.zoom) < 0.02:
			_fly = {}
	elif _touches.is_empty() and _velocity.length() > 4.0:
		camera.position += _velocity * delta
		_velocity *= exp(-delta * 5.0)
	_clamp_camera()


func _clamp_camera() -> void:
	var w := Iso.to_world(camera.position).clamp(Vector2.ZERO, map.size)
	camera.position = Iso.at(w)


func _zoom_at(screen: Vector2, factor: float) -> void:
	var half := get_viewport_rect().size * 0.5
	var before := camera.position + (screen - half) / camera.zoom.x
	var z := clampf(camera.zoom.x * factor, MIN_ZOOM, MAX_ZOOM)
	camera.zoom = Vector2.ONE * z
	camera.position = before - (screen - half) / z
	_fly = {}


func screen_to_world(p: Vector2) -> Vector2:
	return Iso.to_world(camera.position + (p - get_viewport_rect().size * 0.5) / camera.zoom.x)


## Skroty na komputerze: F11 pelny ekran, spacja pauza, Esc zamyka okno, prawy przycisk myszy odklada narzedzie.
func _shortcut(event: InputEvent) -> bool:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
		cancel_tool()
		return true
	if not event is InputEventKey or not event.pressed or event.echo:
		return false
	match event.keycode:
		KEY_F11:
			var full := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_MAXIMIZED if full else DisplayServer.WINDOW_MODE_FULLSCREEN)
		KEY_SPACE:
			if playing:
				set_speed(1.0 if speed == 0.0 else 0.0)
		KEY_ESCAPE:
			if tool != "":
				cancel_tool()
			elif dialogs.is_open() and not dialogs.kind in ["start", "over"]:
				dialogs.close()
		_:
			return false
	return true


func _unhandled_input(event: InputEvent) -> void:
	if on_computer() and _shortcut(event):
		return
	if not playing:
		return
	if event is InputEventScreenTouch:
		if event.pressed:
			if _touches.is_empty():
				_drag_dist = 0.0
				_pinched = false
			_touches[event.index] = event.position
			_velocity = Vector2.ZERO
			_fly = {}
			if _touches.size() > 1:
				_pinched = true
		elif _touches.has(event.index):
			_touches.erase(event.index)
			if _touches.is_empty() and not _pinched and _drag_dist < 18.0:
				_velocity = Vector2.ZERO
				_tap(event.position)
	elif event is InputEventScreenDrag and _touches.has(event.index):
		if _touches.size() == 2:
			var ids := _touches.keys()
			var other: Vector2 = _touches[ids[0] if ids[1] == event.index else ids[1]]
			var old: Vector2 = _touches[event.index]
			var d0 := maxf(old.distance_to(other), 10.0)
			var d1 := maxf(event.position.distance_to(other), 10.0)
			camera.position -= (event.position - old) * 0.5 / camera.zoom.x
			_zoom_at((event.position + other) * 0.5, d1 / d0)
		else:
			_drag_dist += event.relative.length()
			if _drag_dist > 40.0:
				follow = false
			camera.position -= event.relative / camera.zoom.x
			_velocity = -event.velocity / camera.zoom.x * 0.6
		_touches[event.index] = event.position
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_zoom_at(event.position, 1.15)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_zoom_at(event.position, 1.0 / 1.15)


func _pick_node(p: Vector2, radius := 46.0) -> int:
	var best := 0
	var bd := radius
	for n in sim.graph.nodes.values():
		if n.kind == B.Kind.CLIENT and not ((n.block or n.big) and tool == "cable"):
			continue
		for h in [0.0, 7.0, 14.0]:
			var d := markers.to_screen(n.pos, h).distance_to(p)
			if d < bd:
				bd = d
				best = n.id
	return best


func _tap(p: Vector2) -> void:
	var world := screen_to_world(p)
	if KIND_OF_TOOL.has(tool):
		_aim(_splitter if tool == "mufa" else KIND_OF_TOOL[tool], world)
		return
	if tool == "pole":
		_aim_pole(world)
		return
	if tool == "cable":
		_cable_tap(p)
		return
	for i in sim.incidents.active.values():
		if markers.to_screen(i.pos).distance_to(p) < 50.0 or (markers.to_screen(i.pos, 18.0) - Vector2(0, 26)).distance_to(p) < 44.0:
			open_incident(i.id, false)
			return
	for id in sim.contracts.offers:
		if markers.offer_point(id).distance_to(p) < 46.0:
			play("tap")
			cancel_tool()
			dialogs.offer(id)
			return
	if not sim.orders.current.is_empty() and markers.order_point().distance_to(p) < 46.0:
		open_order(false)
		return
	var req := 0
	var bd := 46.0
	for id in sim.requests:
		var d := (markers.to_screen(map.clients[id].pos, 12.0) - Vector2(0, 14)).distance_to(p)
		d = minf(d, markers.to_screen(map.clients[id].pos, 3.0).distance_to(p) * 1.3)
		if d < bd:
			bd = d
			req = id
	var node := _pick_node(p)
	if req != 0:
		open_request(req)
	elif node != 0:
		play("tap")
		markers.picked = node
		dialogs.node(node)
	else:
		var mast := _pick_pole(p) if not view.show_consents else 0
		if mast != 0:
			play("tap")
			dialogs.pole(mast)
			return
		var site := map.site_at(world, 14.0) if not view.show_consents else 0
		if site != 0 and not map.clients.has(site):
			play("tap")
			dialogs.site(site)
			return
		var c := map.nearest_client(world, 14.0)
		if c != 0 and sim.rival.homes.has(c) and not view.show_consents:
			play("tap")
			dialogs.rival_home(c)
			return
		var line := _pick_cable(p) if not view.show_consents else 0
		var own: bool = c != 0 and sim.subscribers.has(c)
		if line != 0 and (not own or _cable_distance(line, p) < markers.to_screen(map.clients[c].pos, 3.0).distance_to(p) * 0.6):
			var many: Array = net.bundle_of(line, world) if markers.picked_cable == 0 else []
			if many.size() > 1:
				play("tap")
				dialogs.bundle(many)
				return
			open_cable_card(line)
			return
		var plot := map.parcel_at(world) if view.show_consents else {}
		if not plot.is_empty() and not plot.public and map.region_at(world) in sim.unlocked:
			play("tap")
			view.set_route([plot.id], B.Medium.AERIAL)
			dialogs.parcel(plot.id)
		elif c != 0 and sim.subscribers.has(c):
			play("tap")
			dialogs.client(c)
		else:
			var r := map.region_at(world)
			if r >= 0 and not r in sim.unlocked:
				dialogs.regions()
			else:
				dialogs.close()
				markers.picked = 0
				markers.picked_cable = 0


# --- narzedzia ---

func _on_menu(m: String) -> void:
	play("tap")
	cancel_tool()
	if m == "consents":
		view.show_consents = not view.show_consents
		hud.set_filter(view.show_consents)
		_filter_hint()
		return
	dialogs.call(m)


func _filter_hint() -> void:
	hud.hint("Dotknij działki, żeby zapytać właściciela" if view.show_consents else "")


func _on_tool(t: String) -> void:
	play("tap")
	if tool == t:
		cancel_tool()
		return
	cancel_tool()
	if KIND_OF_TOOL.has(t) and sim.level < B.NODE_LEVEL[KIND_OF_TOOL[t]]:
		hud.toast("%s odblokujesz na poziomie %d." % [B.KIND_NAME[KIND_OF_TOOL[t]], B.NODE_LEVEL[KIND_OF_TOOL[t]]], "warn")
		return
	if t != "hub" and sim.count_nodes([B.Kind.HUB]) == 0:
		hud.toast("Najpierw postaw centralę HUB.", "warn")
		return
	tool = t
	hud.set_tool(t)
	hud.hint("Dotknij pierwszy węzeł albo gotowy kabel" if t == "cable" else "Dotknij słupa, na którym zawiśnie mufa" if t == "mufa" else "Dotknij miejsca, w którym ma stanąć słup" if t == "pole" else "Dotknij zielonej działki, na której stanie siedziba" if t == "hub" else "Wskaż miejsce przy drodze")
	if t == "hub":
		_show_plots()
	if t in ["mufa", "pole"]:
		if camera.zoom.x < 2.6:
			fly_to(Iso.to_world(camera.position), 2.6)
		_mark_poles(Iso.to_world(camera.position))


func cancel_tool() -> void:
	tool = ""
	_place = {}
	_cable_from = 0
	markers.picked = 0
	markers.picked_cable = 0
	markers.preview = PackedVector2Array()
	view.set_route([], 0)
	if net != null:
		net.ghost = {}
		net.pole_marks = []
		net.plots = []
		net.refresh()
	markers.plots = []
	hud.set_tool("")
	_filter_hint()
	dialogs.close()


func place_near(pos: Vector2) -> void:
	cancel_tool()
	tool = "mufa"
	hud.set_tool(tool)
	_mark_poles(pos)
	var taken: Array = []
	for n in sim.graph.nodes.values():
		if n.kind != B.Kind.CLIENT:
			taken.append(n.pos)
	var pole := map.nearest_pole(pos, 140.0, taken)
	_aim(_splitter, pole.pos if not pole.is_empty() else pos)


func choose_splitter(kind: int) -> void:
	_splitter = kind
	if not _place.is_empty():
		_aim(kind, _place.pos)


## Podswietla istniejace slupy w okolicy, bo tylko na nich mozna powiesic mufe.
func _mark_poles(center: Vector2) -> void:
	var half := 260.0
	net.pole_marks = map.poles_in_rect(Rect2(center - Vector2(half, half), Vector2(half, half) * 2.0))
	net.refresh()


## Slup staje tam, gdzie wskazuje palec. Z jezdni odsuwa sie na pobocze.
func _aim_pole(world: Vector2) -> void:
	var road := planner.nearest_road(world, 8.0)
	if not road.is_empty():
		var clear: float = ROAD_HALF[planner.edges[road.edge].cls] + 1.4
		if road.dist < clear:
			var side: Vector2 = world - road.point
			if side.length() < 0.2:
				var e: PackedVector2Array = planner.edges[road.edge].path
				side = (e[e.size() - 1] - e[0]).orthogonal()
			world = road.point + side.normalized() * clear
	_show_pole({"pole": world, "parcels": sim.pole_parcels(world)})
	play("tap")


func _show_pole(job: Dictionary) -> void:
	var why := sim.pole_problem(job.pole)
	_place = job
	net.ghost = {"kind": -1, "pos": job.pole, "ok": why == ""}
	view.set_route(job.parcels, B.Medium.AERIAL)
	_mark_poles(job.pole)
	dialogs.pole_place(job, why)


func confirm_pole() -> void:
	if not _place.has("pole") or sim.place_pole(_place.pole) == 0:
		return
	play("build")
	# Narzedzie zostaje wlaczone, bo zwykle stawia sie kilka slupow z rzedu.
	_place = {}
	net.ghost = {}
	view.set_route([], 0)
	net.refresh()
	dialogs.close()
	hud.hint("Ekipa ziemna już wie. Dotknij następnego miejsca albo zakończ przyciskiem Słup")


func _pick_pole(p: Vector2) -> int:
	var best := 0
	var bd := 30.0
	for id in sim.poles:
		for h in [0.0, 4.0, 8.0]:
			var d := markers.to_screen(sim.poles[id].pos, h).distance_to(p)
			if d < bd:
				bd = d
				best = id
	return best


func _aim_mufa(kind: int, world: Vector2) -> void:
	var pole := map.nearest_pole(world, 140.0)
	if pole.is_empty():
		hud.toast("W pobliżu nie ma słupa. Postaw własny narzędziem Słup.", "warn")
		return
	var ok := true
	var reason := "Twój własny" if pole.own else "położenie z pomiaru" if pole.exact else "położenie przybliżone"
	for n in sim.graph.nodes.values():
		if n.kind != B.Kind.CLIENT and n.pos.distance_to(pole.pos) < 2.0:
			ok = false
			reason = "Na tym słupie wisi już mufa. Wybierz inny."
	var region := map.region_at(pole.pos)
	if not region in sim.unlocked:
		ok = false
		reason = "Ten obszar jest jeszcze zablokowany."
	_place = {"kind": kind, "pos": pole.pos, "region": region}
	net.ghost = {"kind": kind, "pos": pole.pos, "ok": ok}
	net.refresh()
	play("tap")
	dialogs.placement(kind, ok, reason)


## Szuka miejsca przy najblizszej drodze, po stronie wskazanej palcem.
func _aim(kind: int, world: Vector2) -> void:
	if B.SPLIT_PORTS.has(kind):
		_aim_mufa(kind, world)
		return
	if kind == B.Kind.HUB:
		_aim_hub(world)
		return
	var spot := _road_spot(kind, world)
	if spot.is_empty():
		hud.toast("Tu nie ma drogi. Wskaż miejsce bliżej drogi.", "warn")
		return
	_place = {"kind": kind, "pos": spot.pos, "region": spot.region}
	net.ghost = {"kind": kind, "pos": spot.pos, "ok": spot.ok}
	net.refresh()
	play("tap")
	dialogs.placement(kind, spot.ok, spot.reason)


func _hub_places() -> Array:
	return sim.graph.nodes.values().filter(func(n: Dictionary) -> bool: return n.kind == B.Kind.HUB).map(func(n: Dictionary) -> Vector2: return n.pos)


## Zielone kwadraty na wolnych dzialkach. Gdy zadnej nie ma w poblizu, kamera leci do najblizszej.
func _show_plots() -> void:
	var used := _hub_places()
	net.plots = map.hub_sites.filter(func(s: Dictionary) -> bool:
		return s.region in sim.unlocked and not used.any(func(p: Vector2) -> bool: return p.distance_to(s.pos) < 30.0))
	markers.plots = net.plots
	net.refresh()
	var here := Iso.to_world(camera.position)
	var near := map.hub_site_near(here, 1e9, sim.unlocked, used)
	if not near.is_empty() and near.pos.distance_to(here) > 130.0:
		fly_to(near.pos, minf(camera.zoom.x, 2.0))


func _aim_hub(world: Vector2) -> void:
	var site := map.hub_site_near(world, 60.0, sim.unlocked, _hub_places())
	if site.is_empty():
		hud.toast("Siedziba potrzebuje pustej działki. Dotknij jednej z zielonych.", "warn")
		return
	_place = {"kind": B.Kind.HUB, "pos": site.pos, "region": site.region, "site": site}
	net.ghost = {"kind": B.Kind.HUB, "pos": site.pos, "ok": true}
	net.refresh()
	play("tap")
	dialogs.placement(B.Kind.HUB, true, "", site)


func _road_spot(kind: int, world: Vector2) -> Dictionary:
	var road := planner.nearest_road(world, 140.0, 4)
	if road.is_empty():
		return {}
	var side: Vector2 = world - road.point
	if side.length() < 0.5:
		side = Vector2(1, 0.4)
	side = side.normalized()
	var clear := 13.0 if kind == B.Kind.HUB else 9.0
	var pos := Vector2.ZERO
	var ok := false
	for extra in [0.0, 5.0, 10.0]:
		for dir in [side, -side]:
			pos = road.point + dir * (PLACE_OFFSET[kind] + extra)
			ok = map.clients_near(pos, clear).is_empty()
			for n in sim.graph.nodes.values():
				if n.kind != B.Kind.CLIENT and n.pos.distance_to(pos) < 6.0 + clear:
					ok = false
			if ok:
				break
		if ok:
			break
	var reason := "Za mało miejsca. Wskaż inny punkt."
	var region := map.region_at(road.point)
	if not region in sim.unlocked:
		ok = false
		reason = "Ten obszar jest jeszcze zablokowany."
	return {"pos": pos, "ok": ok, "reason": reason, "region": region}


## Ustawia podglad stacji POP w wolnym miejscu przy mufie, tak zeby na pewno ja wzmocnila.
func place_pop_near(mufa: int) -> void:
	var at: Vector2 = sim.graph.nodes[mufa].pos
	cancel_tool()
	tool = "pop"
	hud.set_tool(tool)
	hud.hint("POP wzmocni mufy w kole. Dotknij mapy, żeby zmienić miejsce")
	for r in [15.0, 30.0, 50.0, 70.0, 90.0]:
		for i in 8:
			var spot := _road_spot(B.Kind.POP, at + Vector2.from_angle(i * TAU / 8.0) * r)
			if not spot.is_empty() and spot.ok and spot.pos.distance_to(at) < B.POP_RANGE_M - 5.0:
				_place = {"kind": B.Kind.POP, "pos": spot.pos, "region": spot.region}
				net.ghost = {"kind": B.Kind.POP, "pos": spot.pos, "ok": true}
				net.refresh()
				fly_to(spot.pos, minf(camera.zoom.x, 2.4))
				dialogs.placement(B.Kind.POP, true, "")
				return
	_aim(B.Kind.POP, at)


func confirm_placement() -> void:
	var p := _place
	if net.ghost.is_empty() or not net.ghost.ok:
		return
	var id := sim.place_node(p.kind, p.pos, p.region, p.get("site", {}))
	if id == 0:
		return
	play("build")
	cancel_tool()
	if p.kind == B.Kind.HUB:
		hud.toast("Centrala działa. Poczekaj na zgłoszenia i zawieś przy nich mufę na słupie.", "good")
		return
	var helped: Array = sim.graph.boosted_by(id) if p.kind == B.Kind.POP else []
	if not helped.is_empty():
		hud.toast("POP działa i wzmacnia: %s. Kabel nie jest potrzebny." % dialogs.names_of(helped), "good")
		markers.picked = id
		dialogs.node(id)
		return
	var src := _best_source(id)
	if src == 0:
		hud.toast("Teraz połącz %s kablem." % sim.graph.nodes[id].name if free_source_exists() else "HUB nie ma wolnych portów. Dotknij go i rozbuduj.", "warn")
		return
	_open_cable(src, id)


## Czy gdziekolwiek w sieci zostal wolny port do nowej linii.
func free_source_exists() -> bool:
	return sim.graph.nodes.values().any(func(n: Dictionary) -> bool:
		return n.kind != B.Kind.CLIENT and sim.graph.ports_free(n.id) > 0 and sim.graph.has_feed(n.id))


## Najblizszy zasilany wezel z wolnym portem i wystarczajacym zapasem mocy.
func _best_source(id: int) -> int:
	var pos: Vector2 = sim.graph.nodes[id].pos
	var best := 0
	var bd := INF
	for n in sim.graph.nodes.values():
		if n.id == id or n.kind == B.Kind.CLIENT or sim.graph.ports_free(n.id) < 1 or not sim.graph.has_feed(n.id):
			continue
		var d: float = n.pos.distance_to(pos)
		var after: float = sim.graph.margin_after(n.id, d * 1.3, id)
		if after < 1.0 and sim.graph.nodes[id].kind != B.Kind.POP or after < 0.0:
			continue
		if n.kind in [B.Kind.SPLIT8, B.Kind.SPLIT16]:
			d *= 1.6
		if d < bd:
			bd = d
			best = n.id
	return best


func start_cable_from(id: int) -> void:
	cancel_tool()
	tool = "cable"
	hud.set_tool(tool)
	_cable_from = id
	markers.picked = id
	hud.hint("Dotknij drugi węzeł")


func _cable_tap(p: Vector2) -> void:
	var id := _pick_node(p, 60.0)
	if id == 0 and _cable_from == 0 and _pick_cable(p) != 0:
		open_cable_card(_pick_cable(p))
		return
	if id == 0:
		hud.toast("Dotknij HUB, POP albo mufę.", "warn")
		return
	play("tap")
	if _cable_from == 0 or _cable_from == id:
		_cable_from = id
		markers.picked = id
		hud.hint("Dotknij drugi węzeł")
		return
	var check := sim.graph.link_plan(_cable_from, id)
	if not check.ok:
		hud.toast(check.reason, "bad")
		play("error")
		return
	_open_cable(_cable_from, id)


func _own_parcels(points: Array) -> Array:
	var out: Array = []
	for p in points:
		var d := map.parcel_at(p)
		if not d.is_empty():
			out.append(d.id)
	return out


func _open_cable(x: int, y: int) -> void:
	var plan := sim.graph.link_plan(x, y)
	if not plan.ok:
		hud.toast(plan.reason, "bad")
		return
	var a: Dictionary = sim.graph.nodes[plan.a]
	var b: Dictionary = sim.graph.nodes[plan.b]
	var own := _own_parcels([a.pos, b.pos])
	var job := {"title": "Kabel %s → %s" % [a.name, ("blok" if b.block else "duży klient" if b.name == "" else b.name) if b.kind == B.Kind.CLIENT else b.name], "icon": "cable", "index": 0, "a": a.pos, "b": b.pos, "own": own,
		"drop": false, "variants": _variants(a.pos, b.pos, false, own, []),
		"margin": func(l: float) -> float: return sim.graph.margin_after(plan.a, l, plan.b),
		"note": "To będzie linia zapasowa na wypadek awarii." if plan.standby else "",
		"extra": [["Inny węzeł", func() -> void: start_cable_from(y)]],
		"confirm": func(r: Dictionary) -> void:
			if sim.build_edge(plan.a, plan.b, r) != 0:
				play("build")
				cancel_tool()}
	if job.variants.is_empty():
		hud.toast("Nie da się tu poprowadzić trasy.", "bad")
		return
	show_route(job)


func _variants(a: Vector2, b: Vector2, drop: bool, own: Array, refused: Array) -> Array:
	var out: Array = []
	var buried := map.buried_only(a) or map.buried_only(b)
	var media := [] if buried else [B.Medium.AERIAL]
	if sim.level >= B.BURIED_LEVEL:
		media.append(B.Medium.BURIED)
	for m in media:
		var r := planner.along_roads(a, b, m, drop, own, refused)
		if not r.is_empty():
			out.append(r)
	if a.distance_to(b) < 900.0:
		for m in media:
			out.append(planner.direct(a, b, m, drop, own))
	return out


func show_route(job: Dictionary) -> void:
	if job.has("pole"):
		_show_pole(job)
		return
	var r: Dictionary = job.variants[job.index]
	if markers.preview != r.path:
		_frame_path(r.path)
	markers.preview = r.path
	view.set_route(r.parcels, r.medium)
	markers.preview_ok = sim.consents.missing(r.parcels, r.medium).is_empty()
	dialogs.route(job)


## Ustawia kamere tak, zeby cala trasa byla widoczna obok karty i paska narzedzi.
func _frame_path(path: PackedVector2Array) -> void:
	var box := Rect2(Iso.at(path[0]), Vector2.ZERO)
	for v in path:
		box = box.expand(Iso.at(v))
	var screen := get_viewport_rect().size
	var free := Rect2(330, 100, screen.x - 330 - 540, screen.y - 100 - 140)
	var z := clampf(minf(free.size.x / maxf(box.size.x + 30.0, 1.0), free.size.y / maxf(box.size.y + 30.0, 1.0)), 1.0, camera.zoom.x)
	_velocity = Vector2.ZERO
	_fly = {"pos": box.get_center() + (screen * 0.5 - free.get_center()) / z, "zoom": z}


func find_detour(job: Dictionary) -> void:
	var medium: int = job.variants[job.index].medium
	var refused: Array = []
	for v in job.variants:
		for p in v.parcels:
			if sim.consents.is_refused(p, medium) and not p in refused:
				refused.append(p)
	job.variants = _variants(job.a, job.b, job.drop, job.own, refused)
	var best := -1
	for i in job.variants.size():
		var v: Dictionary = job.variants[i]
		if v.medium == medium and not v.parcels.any(func(p: String) -> bool: return p in refused):
			if best < 0 or v.length < job.variants[best].length:
				best = i
	if best < 0:
		hud.toast("Nie ma objazdu. Zostaje odszkodowanie, internet albo ponowna prośba.", "warn")
		return
	job.index = best
	hud.toast("Znaleziono objazd: %d m." % int(job.variants[best].length), "good")
	show_route(job)


# --- zgloszenia i awarie ---

## Mufy, z ktorych da sie podlaczyc ten budynek, od najlepszej, oraz blizsze pominiete z powodem.
func _mufa_options(id: int) -> Dictionary:
	var c: Dictionary = map.clients[id]
	var near: Array = sim.graph.nodes.values().filter(func(n: Dictionary) -> bool:
		return (B.SPLIT_PORTS.has(int(n.kind)) or c.kind == 1 and n.kind != B.Kind.CLIENT) and n.pos.distance_to(c.pos) <= B.MAX_DROP_M)
	near.sort_custom(func(p: Dictionary, q: Dictionary) -> bool: return p.pos.distance_to(c.pos) < q.pos.distance_to(c.pos))
	var list: Array = []
	var skipped: Array = []
	for n in near:
		var d: float = n.pos.distance_to(c.pos)
		var why := ""
		if not n.online:
			why = "nie ma sygnału"
		elif sim.graph.ports_free(n.id) < 1:
			why = "ma zajęte wszystkie porty"
		elif sim.graph.predict_margin(n.id, d) < 0.0:
			why = "ma za słaby sygnał"
		if why != "":
			skipped.append({"node": n, "why": why, "d": d})
			continue
		var own := _own_parcels([n.pos])
		own.append(c.parcel)
		var vs := _variants(n.pos, c.pos, true, own, []).filter(func(v: Dictionary) -> bool:
			return v.length <= B.MAX_DROP_M and sim.graph.predict_margin(n.id, v.length) >= 0.0)
		if vs.is_empty():
			continue
		var score := INF
		for v in vs:
			score = minf(score, v.length + 15.0 * sim.consents.missing(v.parcels, v.medium).size())
		if sim.graph.predict_margin(n.id, d) < B.WEAK_MARGIN_DB:
			score += 60.0
		list.append({"node": n, "vs": vs, "own": own, "score": score, "d": d})
		if list.size() == 5:
			break
	list.sort_custom(func(p: Dictionary, q: Dictionary) -> bool: return p.score < q.score)
	if not list.is_empty():
		var chosen: float = list[0].d
		skipped = skipped.filter(func(s: Dictionary) -> bool: return s.d < chosen - 5.0)
	return {"list": list, "skipped": skipped}


## Najtanszy wariant, liczac kazda brakujaca zgode jak dodatkowy koszt.
func _cheapest(vs: Array) -> int:
	var best := 0
	var low := INF
	for i in vs.size():
		var cost: float = Simulation.route_cost(vs[i]) + 250.0 * sim.consents.missing(vs[i].parcels, vs[i].medium).size()
		if cost < low:
			low = cost
			best = i
	return best


func open_request(id: int, turn := 0) -> void:
	play("tap")
	cancel_tool()
	# Zgloszenie moglo wygasnac, gdy karta byla otwarta.
	if not sim.requests.has(id):
		dialogs.close()
		markers.picked = 0
		return
	var c: Dictionary = map.clients[id]
	var found := _mufa_options(id)
	if found.list.is_empty():
		dialogs.no_splitter(id, found.skipped)
		markers.picked = 0
		return
	var best: Dictionary = found.list[turn % found.list.size()]
	var node: Dictionary = best.node
	var plan: Dictionary = B.PLANS[sim.requests[id].plan]
	var fake := {"plan": sim.requests[id].plan, "units": 1, "kind": c.kind}
	markers.picked = node.id
	show_route({
		"title": "Podłącz do " + node.name, "icon": "wifi", "index": _cheapest(best.vs), "variants": best.vs, "own": best.own, "drop": true,
		"a": node.pos, "b": c.pos,
		"note": "Blok, %d mieszkań. W piwnicy stanie szafa serwerowa za %s, a mieszkania podłączysz potem po kolei.%s" % [
			c.units, B.money_text(B.CABINET_COST[0]), " Nowy blok: kabel tylko w ziemi." if c.has("lot") else ""] if c.kind == 1 else "Działka %s, pakiet %s, %s / mies.%s" % [str(c.parcel).get_slice(".", 2), plan.name,
			B.money_text(sim.price_of(fake)) + (" (cennik + 23% VAT)" if c.kind in B.VAT_KINDS else ""), (" Pierwsze %d mies. za darmo." % B.FREE_MONTHS if sim.requests[id].free else "") + (" Nowy dom: przyłącze tylko w ziemi." if c.has("lot") else "")],
		"hint": "Bliżej jest %s, ale %s." % [found.skipped[0].node.name, found.skipped[0].why] if turn == 0 and not found.skipped.is_empty() else "",
		"margin": func(l: float) -> float: return sim.graph.predict_margin(node.id, l),
		"extra": [["Inna mufa", func() -> void: open_request(id, turn + 1)]] if found.list.size() > 1 else [],
		"confirm": func(r: Dictionary) -> void:
			if sim.connect_client(id, node.id, r) != 0:
				play("build")
				cancel_tool(),
	})


## Mapa zasiegu jest widoczna tylko przy otwartym oknie Zasieg; po zmianie sieci liczy sie od nowa.
func _update_coverage() -> void:
	var on: bool = dialogs.kind == "coverage"
	if on and (_cover.is_empty() or _cover_old):
		_cover = Coverage.compute(sim)
		_cover_old = false
		view.set_coverage(_cover.state)
	elif not on and not _cover.is_empty():
		_cover = {}
		view.set_coverage({})


func coverage() -> Dictionary:
	if _cover.is_empty() or _cover_old:
		_cover = Coverage.compute(sim)
		_cover_old = false
		view.set_coverage(_cover.state)
	return _cover


func open_incident(id: int, fly: bool) -> void:
	if not sim.incidents.active.has(id):
		return
	cancel_tool()
	if fly:
		fly_to(sim.incidents.active[id].pos, maxf(camera.zoom.x, 2.4))
	dialogs.incident(id)


# --- tryb montera ---

## Otwiera naprawe wlasnymi rekami. Czas gry stoi, dopoki okno jest otwarte.
func start_repair(id: int) -> void:
	if not sim.can_self_repair(id):
		return
	cancel_tool()
	var inc: Dictionary = sim.incidents.active[id]
	var e: Dictionary = sim.graph.edges[inc.edge]
	_repair_id = id
	_repair_path = e.path
	_repair_cut = e.cut_at
	var from: Dictionary = sim.graph.nodes[e.a]
	_repair_tool = dialogs.repair(e.length, e.cut_at * e.length, from.name if from.name != "" else B.KIND_NAME[from.kind])
	net.repair = {"hide": id, "probe": null, "van": null, "dir": Vector2.RIGHT}
	markers.hidden_incident = id
	var probe := func(m: float) -> void:
		net.repair["probe"] = sim.jobs.point_at(e.path, m / e.length)
	_repair_tool.probe_moved.connect(probe)
	probe.call(_repair_tool.cursor)
	_repair_tool.finished.connect(_repair_done)
	_frame_path(e.path)


func repair_drive() -> void:
	var order: bool = _repair_id < 0
	if not (_can_repair_order() if order else sim.can_self_repair(_repair_id)):
		dialogs.close()
		return
	var tool := _repair_tool
	var path := _repair_path
	var length: float = sim.jobs.path_length(path)
	var goal: float = _repair_cut if tool.on_target() else tool.cursor / length
	tool.go("drive")
	play("tap")
	var tw := tool.create_tween()
	tw.tween_method(func(k: float) -> void:
		if net.repair.is_empty():
			return
		var p: Vector2 = sim.jobs.point_at(path, goal * k)
		var q: Vector2 = sim.jobs.point_at(path, minf(1.0, goal * k + 0.01))
		net.repair["van"] = p
		if q.distance_to(p) > 0.05:
			net.repair["dir"] = (q - p).normalized(), 0.0, 1.0, clampf(goal * length / 160.0, 0.7, 2.2)).set_trans(Tween.TRANS_SINE)
	tw.tween_callback(func() -> void:
		if tool.on_target():
			net.repair["probe"] = null
			markers.hidden_incident = 0
			net.repair["hide"] = 0
			net.repair["hide_order"] = false
			fly_to(sim.jobs.point_at(path, _repair_cut), maxf(camera.zoom.x, 3.6))
			tool.go("strip", "Jest przerwa! Przeciągnij szczypce w prawo i odsłoń szklane włókno.")
		else:
			play("error")
			net.repair["van"] = null
			tool.go("measure", "Tu kabel jest cały. Przerwa jest %s, spójrz na wykres jeszcze raz." % ("dalej" if tool.cut_at > tool.cursor else "bliżej")))


func _repair_done(loss: float) -> void:
	var bonus: float = sim.self_repair_bonus(loss)
	if _repair_id < 0:
		if not _can_repair_order():
			dialogs.close()
			return
		sim.stats.self_repairs += 1
		if loss < B.SELF_REPAIR_BONUS[0][0]:
			sim.stats.perfect += 1
		_repair_tool.note = "Mistrzowski spaw! Sąsiad dziękuje." if loss < 0.05 else "Spaw trzyma. Sąsiad dziękuje."
		_repair_tool.step_changed.emit()
		sim.orders.helped(-_repair_id, sim)
		return
	if not sim.self_repair(_repair_id, loss):
		dialogs.close()
		return
	var t := "Mistrzowski spaw!" if loss < 0.05 else ("Dobry spaw." if loss < 0.1 else "Spaw trzyma.")
	if bonus > 0.0:
		t += " Premia %s." % B.money_text(bonus)
	if sim.mode == B.Mode.CALM:
		t += " Sygnał jest taki sam jak przed awarią."
	elif loss > B.SPLICE_DB:
		t += " Kabel ma teraz trochę słabszy sygnał."
	_repair_tool.note = t
	_repair_tool.step_changed.emit()


# --- kable na mapie ---

## Odleglosc palca od kabla na ekranie, w pikselach.
func _cable_distance(id: int, p: Vector2) -> float:
	var e: Dictionary = sim.graph.edges[id]
	var h := 6.5 if e.medium == B.Medium.AERIAL else 0.0
	var best := INF
	var last := Vector2.INF
	for v in e.path:
		var q := markers.to_screen(v, h)
		if last != Vector2.INF:
			best = minf(best, Geometry2D.get_closest_point_to_segment(p, last, q).distance_to(p))
		last = q
	return best


func _pick_cable(p: Vector2, radius := 24.0) -> int:
	var best := 0
	var bd := radius
	for e in sim.graph.edges.values():
		# Przylacza domow sa cienkie, wiec linia glowna obok wygrywa.
		var d := _cable_distance(e.id, p) + (5.0 if sim.graph.nodes[e.b].kind == B.Kind.CLIENT else 0.0)
		if d < bd:
			bd = d
			best = e.id
	return best


func open_cable_card(id: int) -> void:
	play("tap")
	cancel_tool()
	markers.picked_cable = id
	dialogs.cable(id)


func remove_cable(id: int) -> void:
	if sim.remove_cable(id):
		play("build")
	cancel_tool()


## Wybor nowej trasy dla istniejacego kabla. Przylacze domu mozna tez przepiac do innej mufy.
func start_rebuild(id: int, turn := 0, only_buried := false) -> void:
	if not sim.can_rebuild(id):
		return
	var e: Dictionary = sim.graph.edges[id]
	var b: Dictionary = sim.graph.nodes[e.b]
	var drop: bool = b.kind == B.Kind.CLIENT and not b.big
	var reach := B.MAX_DROP_M if drop else B.BIG_MAX_LINE_M
	var sources: Array = [sim.graph.nodes[e.a]]
	if b.kind == B.Kind.CLIENT:
		var near: Array = sim.graph.nodes.values().filter(func(n: Dictionary) -> bool:
			return n.id != e.a and (B.SPLIT_PORTS.has(int(n.kind)) or (b.block or b.big) and n.kind != B.Kind.CLIENT) and n.online \
				and sim.graph.ports_free(n.id) > 0 and n.pos.distance_to(b.pos) <= reach)
		near.sort_custom(func(p: Dictionary, q: Dictionary) -> bool: return p.pos.distance_to(b.pos) < q.pos.distance_to(b.pos))
		sources.append_array(near.slice(0, 3))
	var a: Dictionary = sources[turn % sources.size()]
	var own := _own_parcels([a.pos, b.pos])
	var vs: Array = _variants(a.pos, b.pos, drop, own, []).filter(func(v: Dictionary) -> bool:
		return (not only_buried or v.medium == B.Medium.BURIED) and (a.id != e.a or v.medium != e.medium or absf(v.length - e.length) > 1.0))
	if vs.is_empty():
		if turn + 1 < sources.size():
			start_rebuild(id, turn + 1, only_buried)
		else:
			hud.toast("Nie ma innej trasy dla tego kabla.", "warn")
		return
	markers.picked_cable = id
	markers.picked = a.id
	show_route({
		"title": "Przebudowa kabla", "icon": "cable", "index": 0, "variants": vs, "own": own, "drop": drop, "a": a.pos, "b": b.pos,
		"credit": sim.salvage_of(id),
		"note": "Od: %s. Stary kabel działa, dopóki nowy nie jest gotowy." % a.name,
		"margin": func(l: float) -> float: return sim.graph.margin_after(a.id, l, b.id),
		"extra": [["Inna mufa", func() -> void: start_rebuild(id, turn + 1, only_buried)]] if sources.size() > 1 else [],
		"confirm": func(r: Dictionary) -> void:
			if sim.rebuild_cable(id, a.id, r) != 0:
				play("build")
				cancel_tool(),
	})


# --- duzi klienci ---

func accept_offer(id: int) -> void:
	if not sim.contracts.accept(id, sim):
		return
	play("level")
	if sim.contracts.offers.has(id):
		connect_big(id)
	else:
		dialogs.big_client(id)


## Dedykowany kabel: najblizszy dzialajacy HUB, POP albo mufa z wolnym portem.
func connect_big(id: int, turn := 0) -> void:
	cancel_tool()
	var c: Dictionary = map.clients[id]
	var near: Array = sim.graph.nodes.values().filter(func(n: Dictionary) -> bool:
		return n.kind != B.Kind.CLIENT and n.online and sim.graph.ports_free(n.id) > 0 and n.pos.distance_to(c.pos) <= B.BIG_MAX_LINE_M \
			and sim.graph.predict_margin(n.id, n.pos.distance_to(c.pos) * 1.3) > 0.0)
	near.sort_custom(func(p: Dictionary, q: Dictionary) -> bool: return p.pos.distance_to(c.pos) < q.pos.distance_to(c.pos))
	near = near.slice(0, 5)
	if near.is_empty():
		hud.toast("W zasięgu %d m nie ma wolnego portu z sygnałem. Rozbuduj HUB albo zawieś bliżej mufę." % int(B.BIG_MAX_LINE_M), "warn")
		dialogs.offer(id)
		return
	var n: Dictionary = near[turn % near.size()]
	var own := _own_parcels([n.pos])
	own.append(c.parcel)
	markers.picked = n.id
	show_route({
		"title": "Łącze: " + sim.contracts.offers[id].name, "icon": "contract", "index": 0, "variants": _variants(n.pos, c.pos, false, own, []), "own": own,
		"drop": false, "a": n.pos, "b": c.pos, "note": "Od: %s." % n.name,
		"margin": func(l: float) -> float: return sim.graph.predict_margin(n.id, l),
		"extra": [["Inny węzeł", func() -> void: connect_big(id, turn + 1)]] if near.size() > 1 else [],
		"confirm": func(r: Dictionary) -> void:
			if sim.connect_big(id, n.id, r) != 0:
				play("build")
				cancel_tool(),
	})


# --- zlecenia specjalne ---

func open_order(fly: bool) -> void:
	var o: Dictionary = sim.orders.current
	if o.is_empty():
		return
	play("tap")
	cancel_tool()
	if fly:
		fly_to(Vector2(o.x, o.y), maxf(camera.zoom.x, 2.6))
	dialogs.order()


func take_order() -> void:
	if not sim.orders.accept(sim):
		dialogs.close()
		return
	play("level")
	var o: Dictionary = sim.orders.current
	fly_to(Vector2(o.x, o.y), maxf(camera.zoom.x, 2.6))
	dialogs.order()


func send_order_crew() -> void:
	if sim.orders.send_crew(sim):
		play("build")
		dialogs.order()


func do_order(turn := 0) -> void:
	var o: Dictionary = sim.orders.current
	if o.is_empty() or o.state != "work":
		dialogs.close()
		return
	if o.kind == "bury":
		cancel_tool()
		start_rebuild(o.edge, 0, true)
		return
	cancel_tool()
	var backup: bool = o.kind == "backup"
	var node: int = sim.subscribers[o.client].node if backup and sim.subscribers.has(o.client) else 0
	var at: Vector2 = sim.graph.nodes[node].pos if node != 0 else Vector2(o.x, o.y)
	var near: Array = Orders.sources(at, sim, Orders.linked(node, sim) if backup else []).slice(0, 5)
	if near.is_empty():
		hud.toast("W zasięgu %d m nie ma wolnego portu z sygnałem. Rozbuduj HUB albo zawieś bliżej mufę." % int(B.ORDER_REACH_M), "warn")
		dialogs.order()
		return
	var n: Dictionary = near[turn % near.size()]
	var own := _own_parcels([n.pos, at])
	markers.picked = n.id
	show_route({
		"title": Orders.TYPES[o.kind].title, "icon": Orders.TYPES[o.kind].icon, "index": 0, "variants": _variants(n.pos, at, false, own, []), "own": own,
		"drop": false, "a": n.pos, "b": at, "note": "Od: %s.%s" % [n.name, "" if backup else " Połowa kosztu kabla wróci po imprezie." if o.kind == "fete" else ""],
		"margin": func(l: float) -> float: return sim.graph.predict_margin(n.id, l),
		"extra": [["Inny węzeł", func() -> void: do_order(turn + 1)]] if near.size() > 1 else [],
		"confirm": func(r: Dictionary) -> void:
			if (sim.build_edge(n.id, node, r) if backup else sim.orders.connect_place(n.id, r, sim)) != 0:
				play("build")
				cancel_tool(),
	})


func _can_repair_order() -> bool:
	var o: Dictionary = sim.orders.current
	return not o.is_empty() and o.kind == "help" and o.state == "work" and not o.sent and int(o.id) == -_repair_id


## Tryb montera na cudzej linii: droga do przerwy i kawalek za nia.
func repair_order() -> void:
	cancel_tool()
	var o: Dictionary = sim.orders.current
	_repair_id = -int(o.id)
	if not _can_repair_order():
		return
	var at := Vector2(o.x, o.y)
	var way: PackedVector2Array = planner.along_roads(sim.jobs.base_pos, at, B.Medium.AERIAL, false).get("path", PackedVector2Array([at - Vector2(120, 40), at]))
	var total: float = sim.jobs.path_length(way)
	var path := PackedVector2Array()
	for i in 12:
		path.append(sim.jobs.point_at(way, maxf(0.0, 1.0 - 150.0 / total * (1.0 - i / 12.0))))
	path.append(at)
	var dir := (at - path[10]).normalized()
	path.append(at + (dir if dir.length() > 0.1 else Vector2.RIGHT) * 60.0)
	_repair_path = path
	var length: float = sim.jobs.path_length(path)
	_repair_cut = 1.0 - at.distance_to(path[path.size() - 1]) / length
	_repair_tool = dialogs.repair(length, _repair_cut * length, "skrzynka sąsiada")
	net.repair = {"hide": 0, "hide_order": true, "probe": null, "van": null, "dir": Vector2.RIGHT}
	var probe := func(m: float) -> void:
		net.repair["probe"] = sim.jobs.point_at(path, m / length)
	_repair_tool.probe_moved.connect(probe)
	probe.call(_repair_tool.cursor)
	_repair_tool.finished.connect(_repair_done)
	_frame_path(path)


# --- wyroznianie kabli ---

var _focus_key := ""


## Przy wyborze trasy cala siec przygasa. Po dotknieciu mufy swieca tylko jej kable i droga do centrali.
func _update_focus() -> void:
	var key := ""
	if markers.preview.size() > 1:
		key = "trasa%d" % markers.picked
	elif markers.picked != 0 and dialogs.kind == "node" and sim.graph.nodes.has(markers.picked):
		key = "%d.%d" % [markers.picked, sim.graph.adjacency[markers.picked].size()]
	elif markers.picked_cable != 0 and dialogs.kind == "cable" and sim.graph.edges.has(markers.picked_cable):
		key = "kabel%d" % markers.picked_cable
	if key == _focus_key:
		return
	_focus_key = key
	markers.focus_nodes = {}
	markers.focus_on = key != ""
	if key == "":
		net.set_focus({})
		return
	var f := {"edges": {}, "pops": []}
	if key.begins_with("kabel"):
		var e: Dictionary = sim.graph.edges[markers.picked_cable]
		f.edges[e.id] = true
		f.solo = e.id
		markers.focus_nodes = {e.a: true, e.b: true}
	elif not key.begins_with("trasa"):
		var g: RefCounted = sim.graph
		var id := markers.picked
		for n in g.path_from_hub(id):
			markers.focus_nodes[n] = true
			if g.nodes[n].feed != 0:
				f.edges[g.nodes[n].feed] = true
		for eid in g.adjacency[id]:
			f.edges[eid] = true
			markers.focus_nodes[g.other_end(g.edges[eid], id)] = true
		if g.nodes[id].kind == B.Kind.POP:
			f.pops = [id]
			for m in g.boosted_by(id):
				markers.focus_nodes[m] = true
	net.set_focus(f)
