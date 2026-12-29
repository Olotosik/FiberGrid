extends Control
## Karty z prawej strony i okna na srodku ekranu. Wywoluja metody gry, same nie licza ekonomii.

const S := preload("res://ui/style.gd")
const Disaster := preload("res://core/disaster.gd")
const Rival := preload("res://core/rival.gd")
const Homes := preload("res://core/homes.gd")
const B := preload("res://core/balance.gd")
const RepairTool := preload("res://ui/repair_tool.gd")
const LocalEvents := preload("res://core/local_events.gd")
const Orders := preload("res://core/orders.gd")
const Simulation := preload("res://core/simulation.gd")
const Incidents := preload("res://core/incident_manager.gd")
const Staff := preload("res://core/staff.gd")
const Services := preload("res://core/services.gd")
const Achievements := preload("res://core/achievements.gd")
const Confetti := preload("res://ui/confetti.gd")
const Chart := preload("res://ui/chart.gd")
const Missions := preload("res://core/missions.gd")
const Consent := preload("res://core/consent_service.gd")

signal closed

const GuideArt := preload("res://ui/guide_art.gd")
const GUIDE := [
	{"art": "flow", "title": "Jak działa sieć", "text": "Światło biegnie z centrali HUB kablem do mufy na słupie, a stamtąd do domów. Kolejność jest zawsze ta sama: HUB, kabel, mufa, dom."},
	{"art": "hub", "title": "HUB, czyli centrala", "text": "Siedziba firmy i początek całej sieci. Staje na pustej działce, wolne świecą na zielono. Każdy kabel zajmuje jeden port. Gdy porty się skończą, dotknij HUB i go rozbuduj, zamiast stawiać drugi."},
	{"art": "cable", "title": "Kabel", "text": "Łączy dwa urządzenia: wybierz Kabel i dotknij jednego, a potem drugiego. Na słupach jest tani, ale boi się wichur i śniegu. W ziemi kosztuje więcej i grożą mu koparki. Przez prywatną działkę potrzebna jest zgoda właściciela. Gotowy kabel dotknij na mapie, żeby go przebudować albo usunąć."},
	{"art": "splitters", "title": "Mufa i splitter", "text": "Mufę wieszasz na słupie z mapy albo na własnym (narzędzie Słup) i wybierasz, jaki splitter ma w środku. 1:8 obsłuży 8 domów, a 1:16 aż 16, ale słabszym sygnałem. Mufy możesz łączyć jedną za drugą, zwykle 4 lub 5 z rzędu. Potem światła robi się za mało."},
	{"art": "block", "title": "Blok i firmy", "text": "Do bloku prowadzisz jeden kabel, a w piwnicy staje szafa serwerowa. Mieszkania podłączasz potem po kolei, bez kabla z ulicy. Szafę można rozbudować. Firmy płacą zwykły cennik plus 23% VAT. Szkoły, urzędy i markety czasem proponują większą umowę: szukaj fioletowej teczki na mapie."},
	{"art": "pop", "title": "Stacja POP", "text": "Wzmacnia sygnał we wszystkich mufach w swoim kole, sama i bez kabla. Postaw ją tam, gdzie domy świecą na pomarańczowo. Gdy doprowadzisz do niej kabel, dostaniesz też 8 nowych portów. Odblokujesz ją na poziomie 4."},
	{"art": "signal", "title": "Kolory i awarie", "text": "Przy awarii wyślij ekipę serwisową. Jeśli wcześniej połączysz kablem dwie działające mufy (jedna musi mieć wolny port), powstanie linia zapasowa i ruch puścisz objazdem."},
	{"art": "rest", "title": "Pozostałe przyciski", "text": "Ekipy: zatrudniasz monterów, którzy z czasem pracują szybciej. Usługi: telewizja i telefon dla Twoich klientów. Reklama: więcej zgłoszeń przez chwilę. Zgody: pokazuje na mapie, kto się zgodził, a kto odmówił. Obszary: kolejne miejscowości. Ten poradnik jest zawsze pod znakiem zapytania."},
]

var game: Node
var sim: RefCounted
var kind := ""
var _panel: PanelContainer
var _body: VBoxContainer
var _live := Callable()
var _acc := 0.0
var _right := 14.0
## Glowny przycisk otwartego okna, wskazuje go samouczek.
var _main: Button
var _ask: Button


func setup(g: Node, right_inset: float) -> void:
	game = g
	sim = g.sim
	_right = right_inset + 14.0
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func close() -> void:
	_live = Callable()
	kind = ""
	if _panel != null:
		_panel.queue_free()
		_panel = null
		closed.emit()


func ask_button() -> Button:
	return _ask if _panel != null and is_instance_valid(_ask) and not _ask.is_queued_for_deletion() else null


func main_button() -> Button:
	return _main if _panel != null and is_instance_valid(_main) and not _main.is_queued_for_deletion() else null


func is_open() -> bool:
	return _panel != null


func _process(delta: float) -> void:
	# Okno przebudowane miedzy dotknieciem a puszczeniem palca zgubiloby przycisk.
	if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		return
	_acc += delta
	if _acc > 0.3 and _live.is_valid():
		_acc = 0.0
		_live.call()


## Buduje pusta karte. center = okno na srodku, inaczej karta po prawej.
func _open(id: String, title: String, icon: String, center := false, width := 500.0, closable := true) -> VBoxContainer:
	var fresh := _panel == null or kind != id
	var keep := 0
	if _panel != null and kind == id:
		keep = _panel.get_meta("scroll").scroll_vertical
	if _panel != null:
		_panel.queue_free()
		_panel = null
	_live = Callable()
	_main = null
	_ask = null
	kind = id
	_panel = PanelContainer.new()
	add_child(_panel)
	var outer := VBoxContainer.new()
	_panel.add_child(outer)
	var head := S.row([S.icon(icon, 30, S.CYAN), S.label(title, 25, S.TEXT, S.F_BOLD), S.spacer()], 10)
	if closable:
		var x := S.button("", close, 50)
		x.custom_minimum_size.x = 54
		var xi := S.icon("close", 24)
		xi.position = Vector2(15, 13)
		xi.size = Vector2(24, 24)
		x.add_child(xi)
		head.add_child(x)
	outer.add_child(head)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.scroll_deadzone = 14
	scroll.mouse_filter = Control.MOUSE_FILTER_STOP
	scroll.get_v_scroll_bar().custom_minimum_size.x = 8
	outer.add_child(scroll)
	_panel.set_meta("scroll", scroll)
	_panel.set_meta("outer", outer)
	_body = VBoxContainer.new()
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", 9)
	scroll.add_child(_body)
	_body.child_entered_tree.connect(_let_scroll)
	if fresh:
		_panel.modulate.a = 0.0
		_panel.create_tween().tween_property(_panel, "modulate:a", 1.0, 0.18)
	_body.minimum_size_changed.connect(_fit.bind(_panel, scroll, _body, center, width))
	_fit.call_deferred(_panel, scroll, _body, center, width)
	if keep > 0:
		(func() -> void:
			if is_instance_valid(scroll):
				scroll.scroll_vertical = keep).call_deferred()
	return _body


## Przyciski w przewijanej tresci przepuszczaja przeciagniecie palcem do listy.
func _let_scroll(n: Node) -> void:
	if n is LineEdit:
		return
	if n is Button:
		n.mouse_filter = Control.MOUSE_FILTER_PASS
	for c in n.get_children():
		_let_scroll(c)


func _fit(p: PanelContainer, scroll: ScrollContainer, body: VBoxContainer, center: bool, width: float) -> void:
	if not is_instance_valid(p) or p.is_queued_for_deletion():
		return
	var view := size
	var room := view.y - (90.0 if center else 88.0 + 128.0)
	var foot := 0.0
	var outer: VBoxContainer = p.get_meta("outer")
	for c in outer.get_children():
		if c != scroll:
			foot += c.get_combined_minimum_size().y + 8.0
	var want := minf(body.get_combined_minimum_size().y + 2.0, room - foot - 28.0)
	scroll.custom_minimum_size = Vector2(width - 32.0, maxf(want, 40.0))
	p.size = Vector2(width, 0)
	p.reset_size()
	var h := foot + maxf(want, 40.0) + 28.0
	p.position = Vector2((view.x - width) * 0.5, (view.y - h) * 0.5) if center else Vector2(view.x - width - _right, 88.0)


## Przyciski pod przewijana trescia, zawsze widoczne.
func _footer(items: Array) -> void:
	var r := S.row(items, 10)
	for i in items:
		i.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_panel.get_meta("outer").add_child(r)


func _line(label: String, value: String, color := S.TEXT) -> Label:
	var v := S.label(value, 22, color, S.F_SEMI)
	_body.add_child(S.row([S.label(label, 21, S.MUTED), S.spacer(), v]))
	return v


func _primary(text: String, cb: Callable, enabled := true) -> Button:
	var b := S.button(text, cb, 68)
	if enabled:
		S.tint_button(b, Color("e7a21f"), Color("1b1404"))
	b.disabled = not enabled
	_main = b
	return b


# --- umieszczanie urzadzen ---

func names_of(ids: Array) -> String:
	return ", ".join(ids.slice(0, 5).map(func(id: int) -> String: return sim.graph.nodes[id].name)) + (" i inne" if ids.size() > 5 else "")


func placement(node_kind: int, ok: bool, reason: String, site := {}) -> void:
	_open("place", B.KIND_NAME[node_kind], ["hub", "pop", "mufa", "mufa"][node_kind])
	var info: String = {
		B.Kind.HUB: "Siedziba firmy i serce sieci. Stąd wychodzą kable do muf i stacji POP. Zaczyna jako kontener, a działka ma miejsce na rozbudowę do dużej centrali.",
		B.Kind.POP: "Sama wzmacnia wszystkie mufy w kole (%d m). Nie potrzebuje do tego kabla." % int(B.POP_RANGE_M),
		B.Kind.SPLIT8: "Mufa wisi na słupie: istniejącym albo Twoim. W środku montujesz splitter, który dzieli kabel na domy.",
		B.Kind.SPLIT16: "Mufa wisi na słupie: istniejącym albo Twoim. W środku montujesz splitter, który dzieli kabel na domy.",
	}[node_kind]
	_body.add_child(S.wrap(info))
	if B.SPLIT_PORTS.has(node_kind):
		_splitter_choice(node_kind)
	if node_kind == B.Kind.POP:
		var at: Vector2 = game.net.ghost.pos
		var hit: Array = sim.graph.nodes.values().filter(func(n: Dictionary) -> bool:
			return B.SPLIT_PORTS.has(int(n.kind)) and n.pos.distance_to(at) <= B.POP_RANGE_M).map(func(n: Dictionary) -> int: return n.id)
		_line("Wzmocni", names_of(hit) if not hit.is_empty() else "żadnej mufy", S.GREEN if not hit.is_empty() else S.AMBER)
	var cost: int = sim.node_cost(node_kind) + int(site.get("price", 0))
	if not site.is_empty():
		var nr: Array = site.parcels.map(func(p: String) -> String: return p.get_slice(".", 2))
		_line("Działka nr " + ", ".join(nr), B.money_text(site.price))
		_line("Sprzedaje", Consent.owner_name(site.parcels[0]))
		_line("Kontener ze sprzętem", B.money_text(sim.node_cost(node_kind)))
	_line("Koszt" if site.is_empty() else "Razem", B.money_text(cost))
	_body.add_child(S.wrap(reason if not ok else ("Słup: %s. Dotknij innego, żeby zmienić." % reason if B.SPLIT_PORTS.has(node_kind) else "Dotknij innej zielonej działki, żeby zmienić miejsce." if node_kind == B.Kind.HUB else "Dotknij mapy, żeby zmienić miejsce."), 20, S.RED if not ok else S.MUTED))
	_footer([S.button("Anuluj", game.cancel_tool), _primary("Postaw", game.confirm_placement, ok and sim.money >= cost)])


## Nowy slup. job: {pole: miejsce, parcels}. reason: dlaczego nie mozna, pusty tekst gdy mozna.
func pole_place(job: Dictionary, reason: String) -> void:
	_open("place", "Nowy słup", "pole")
	_body.add_child(S.wrap("Powiesisz na nim mufę, a kable na słupach same z niego skorzystają. Za własny słup nie płacisz miesięcznej dzierżawy."))
	var missing: Array = sim.consents.missing(job.parcels, B.Medium.AERIAL)
	_line("Koszt", B.money_text(sim.pole_cost()))
	_line("Stawia", B.CREW_NAME.ground)
	if reason == "" and not job.parcels.is_empty():
		_consents(job, {"parcels": job.parcels, "medium": B.Medium.AERIAL}, missing)
	_body.add_child(S.wrap(reason if reason != "" else "Dotknij mapy, żeby zmienić miejsce.", 20, S.RED if reason != "" else S.MUTED))
	var ok: bool = reason == "" and missing.is_empty() and sim.money >= sim.pole_cost()
	_footer([S.button("Koniec", game.cancel_tool), _primary("Postaw" if missing.is_empty() or reason != "" else "Brakuje zgody", game.confirm_pole, ok)])


## Karta postawionego slupa.
func pole(id: int) -> void:
	_open("pole", "Twój słup", "pole")
	var p: Dictionary = sim.poles[id]
	var ready: bool = p.ready
	var used: String = sim.pole_load(id)
	if not p.ready:
		_line("Stan", "w budowie" if sim.jobs.find("pole", id).get("active", false) else "czeka na ekipę ziemną", S.AMBER)
	else:
		_line("Wisi na nim", used if used != "" else "nic", S.CYAN if used != "" else S.MUTED)
	if used != "":
		_body.add_child(S.wrap("Żeby zdjąć słup, najpierw usuń albo przenieś to, co na nim wisi."))
	_live = func() -> void:
		if not sim.poles.has(id):
			close()
		elif sim.poles[id].ready != ready:
			pole(id)
	_footer([S.button("Zamknij", close, 64), _primary("Zdejmij, zwrot %s" % B.money_text(sim.pole_refund(id)), func() -> void:
		if sim.remove_pole(id):
			game.play("coin")
		close(), used == "")])


## Dwa przyciski z wyborem splittera montowanego w mufie.
func _splitter_choice(now: int) -> void:
	var row: Array = []
	for k in [B.Kind.SPLIT8, B.Kind.SPLIT16]:
		var kind_id: int = k
		var locked: bool = sim.level < B.NODE_LEVEL[k]
		var b := S.button("", func() -> void:
			game.play("tap")
			game.choose_splitter(kind_id), 104)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.disabled = locked
		if k == now:
			S.tint_button(b, Color("1b5f74"))
		var v := VBoxContainer.new()
		v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		v.alignment = BoxContainer.ALIGNMENT_CENTER
		v.add_theme_constant_override("separation", -3)
		v.mouse_filter = Control.MOUSE_FILTER_IGNORE
		for l in [S.label("Splitter 1:%d" % B.SPLIT_PORTS[k], 22, S.TEXT, S.F_BOLD),
				S.label("od poziomu %d" % B.NODE_LEVEL[k] if locked else "%d domów" % B.SPLIT_PORTS[k], 18, S.MUTED),
				S.label("mocny sygnał" if k == B.Kind.SPLIT8 else "słabszy sygnał", 18, S.GREEN if k == B.Kind.SPLIT8 else S.AMBER)]:
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			v.add_child(l)
		b.add_child(v)
		row.append(b)
	_body.add_child(S.row(row))


# --- trasa kabla i zgody ---

## job: {title, icon, variants, index, confirm: Callable, note, extra: Array[Button]}
func route(job: Dictionary) -> void:
	var r: Dictionary = job.variants[job.index]
	_open("route", job.title, job.icon)
	if job.get("note", "") != "":
		_body.add_child(S.wrap(job.note, 20, S.TEXT))
	if job.get("hint", "") != "":
		_body.add_child(S.wrap(job.hint, 19, S.AMBER))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	for i in job.variants.size():
		var v: Dictionary = job.variants[i]
		var idx: int = i
		var b := S.button("", func() -> void:
			job.index = idx
			game.play("tap")
			game.show_route(job), 92)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size.x = 226
		if i == job.index:
			S.tint_button(b, Color("1b5f74"))
		var need: int = sim.consents.missing(v.parcels, v.medium).size()
		var top: String = v.label
		var sub := "%d m · %s" % [int(v.length), B.money_text(Simulation.route_cost(v))]
		var third := S.time_text(Simulation.build_time(v)) + (" · zgody: %d" % need if need > 0 else " · bez zgód")
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", -2)
		box.alignment = BoxContainer.ALIGNMENT_CENTER
		box.add_theme_constant_override("separation", -5)
		box.add_child(S.label(top, 20, S.TEXT, S.F_SEMI))
		box.add_child(S.label(sub, 18, S.TEXT))
		box.add_child(S.label(third, 17, S.AMBER if need > 0 else S.GREEN))
		var row := S.row([S.icon("pole" if v.medium == B.Medium.AERIAL else "shovel", 28, S.CYAN), box], 9)
		row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		row.offset_left = 11
		for n in [row, box]:
			n.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(row)
		grid.add_child(b)
	_body.add_child(grid)
	_line("Wybrano", "%s, %s" % [r.label.to_lower(), B.MEDIUM_NAME[r.medium]])
	var dead := false
	if job.has("margin"):
		var m: float = job.margin.call(r.length)
		dead = m < 0.0
		_line("Sygnał u klienta", _signal_word(m), _signal_color(m))
		if m < B.WEAK_MARGIN_DB:
			_body.add_child(S.wrap("%s Wybierz źródło bliżej HUB-a albo postaw obok stację POP." % ("Klienci nie dostaną tu sygnału." if dead else "Sygnał będzie słaby."), 20, S.RED if dead else S.AMBER))
	if r.own_poles > 0:
		_line("Nowe słupy", str(r.own_poles))
	var missing: Array = sim.consents.missing(r.parcels, r.medium)
	if not r.parcels.is_empty():
		_consents(job, r, missing)
	var cost: int = maxi(0, Simulation.route_cost(r) - int(job.get("credit", 0)))
	if job.get("credit", 0) > 0:
		_line("Zwrot za stary kabel", B.money_text(job.credit), S.GREEN)
	var ok: bool = missing.is_empty() and sim.money >= cost
	var buttons: Array = job.get("extra", []).map(func(e: Array) -> Button: return S.button(e[0], e[1], 68))
	buttons.append(_primary(("Buduj mimo to, %s" if dead else "Buduj za %s") % B.money_text(cost) if missing.is_empty() else "Brakuje zgód: %d" % missing.size(),
		func() -> void: job.confirm.call(r), ok))
	_footer(buttons)


func _consents(job: Dictionary, r: Dictionary, missing: Array) -> void:
	var askable := missing.filter(func(p: String) -> bool: return sim.consents.can_ask(p, r.medium, sim.time_s))
	_body.add_child(S.label("Zgody właścicieli działek", 21, S.CYAN, S.F_BOLD))
	if missing.is_empty():
		_body.add_child(S.wrap("Wszyscy właściciele się zgodzili.", 20, S.GREEN))
		return
	if askable.size() > 1:
		_ask = S.button("Zapytaj wszystkich (%d)" % askable.size(), func() -> void:
			for p in askable:
				sim.ask_consent(p, r.medium)
			game.play("tap")
			game.show_route(job), 58)
		_body.add_child(_ask)
	var refused := 0
	for p in missing.slice(0, 12):
		var parcel: String = p
		var no: bool = sim.consents.is_refused(p, r.medium)
		refused += int(no)
		var who := VBoxContainer.new()
		who.add_theme_constant_override("separation", -3)
		who.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		who.add_child(S.label("Działka %s" % p.get_slice(".", 2), 20, S.TEXT, S.F_SEMI))
		who.add_child(S.label(Consent.owner_name(p) + (" odmawia" if no else ""), 18, Color("ff9d97") if no else S.MUTED))
		if sim.consents.can_ask(p, r.medium, sim.time_s):
			var ask := S.button("Zapytaj ponownie" if no else "Zapytaj", func() -> void:
				var ok: bool = sim.ask_consent(parcel, r.medium)
				game.play("coin" if ok else "error")
				game.show_route(job), 54)
			if _ask == null and not no:
				_ask = ask
			_body.add_child(S.row([who, ask]))
		else:
			var left: float = sim.consents.records[p].until - sim.time_s
			_body.add_child(S.row([who, S.label("znów za " + S.time_text(left), 18, S.MUTED)]))
		if no:
			var pay := S.button("Odszkodowanie %s" % B.money_text(Consent.compensation(p, r.medium)), func() -> void:
				if sim.pay_compensation(parcel, r.medium):
					game.play("coin")
				game.show_route(job), 54)
			pay.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var opts: Array = [pay]
			if sim.world.client_on_parcel(p) != 0:
				var free := S.button("Darmowy internet", func() -> void:
					if sim.offer_free_internet(parcel, r.medium):
						game.play("coin")
					game.show_route(job), 54)
				free.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				opts.append(free)
			_body.add_child(S.row(opts))
	if missing.size() > 12:
		_body.add_child(S.wrap("…i jeszcze %d działek." % (missing.size() - 12)))
	if refused > 0 and not job.has("pole"):
		_body.add_child(S.button("Znajdź obejście", func() -> void: game.find_detour(job), 58))


## Karta dzialki w filtrze zgod: mozna zapytac wlasciciela z wyprzedzeniem.
func parcel(id: String) -> void:
	_open("parcel", "Działka " + id.get_slice(".", 2), "consent")
	_line("Właściciel", Consent.owner_name(id))
	for m in [B.Medium.AERIAL, B.Medium.BURIED]:
		var medium: int = m
		var title := "Kabel na słupach" if m == B.Medium.AERIAL else "Przekop"
		var yes: bool = sim.consents.has_consent(id, m)
		var no: bool = sim.consents.is_refused(id, m)
		_line(title, "zgoda" if yes else ("odmowa" if no else "nie pytano"), S.GREEN if yes else (S.RED if no else S.MUTED))
		if yes:
			continue
		var opts: Array = []
		if sim.consents.can_ask(id, m, sim.time_s):
			opts.append(S.button("Zapytaj ponownie" if no else "Zapytaj", func() -> void:
				game.play("coin" if sim.ask_consent(id, medium) else "error")
				parcel(id), 58))
		if no:
			opts.append(S.button("Zapłać %s" % B.money_text(Consent.compensation(id, m)), func() -> void:
				if sim.pay_compensation(id, medium):
					game.play("coin")
				parcel(id), 58))
			if sim.world.client_on_parcel(id) != 0:
				opts.append(S.button("Darmowy internet", func() -> void:
					if sim.offer_free_internet(id, medium):
						game.play("coin")
					parcel(id), 58))
		for o in opts:
			o.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if not opts.is_empty():
			_body.add_child(S.row(opts))
		else:
			_body.add_child(S.wrap("Ponownie zapytasz za %s." % S.time_text(sim.consents.records[id].until - sim.time_s), 19))
	_body.add_child(S.wrap("Zgoda na przekop obejmuje też słupy.", 18))


# --- wezel i klient ---

func node(id: int) -> void:
	var n: Dictionary = sim.graph.nodes[id]
	_open("node", n.name + "  " + B.KIND_NAME[int(n.kind)], ["hub", "pop", "mufa", "mufa"][n.kind])
	var boosts: Array = sim.graph.boosted_by(id) if n.kind == B.Kind.POP else []
	var sig := _line("Sygnał dla domów" if B.SPLIT_PORTS.has(int(n.kind)) else "Sygnał", "")
	var ports := _line("Porty", "")
	var cl := _line("Klienci", "")
	var load: Label = null
	var bar: ProgressBar = null
	if n.kind in [B.Kind.HUB, B.Kind.POP]:
		load = _line("Obciążenie", "")
		bar = S.bar(0.0, S.CYAN, 12)
		_body.add_child(bar)
	_live = func() -> void:
		if not sim.graph.nodes.has(id):
			close()
			return
		var c: Dictionary = sim.graph.nodes[id]
		if c.kind == B.Kind.HUB:
			sig.text = "źródło"
		elif c.kind == B.Kind.POP:
			sig.text = "działa" if c.online else ("wzmacnia mufy" if not boosts.is_empty() else "brak kabla")
		else:
			sig.text = _signal_word(sim.graph.house_margin(id)) if c.online else "brak"
		sig.add_theme_color_override("font_color", _signal_color(sim.graph.house_margin(id)) if B.SPLIT_PORTS.has(int(c.kind)) and c.online \
			else (S.GREEN if c.online or not boosts.is_empty() else S.RED))
		ports.text = "%d z %d" % [sim.graph.ports_used(id), sim.graph.ports_total(c)]
		cl.text = str(c.clients)
		if load != null:
			var cap: float = sim.graph.capacity_gbps(c)
			load.text = "%s z %s" % [B.bandwidth_text(c.load), B.bandwidth_text(cap)]
			bar.value = c.load / cap
	_live.call()
	if n.kind == B.Kind.POP:
		if boosts.is_empty():
			_body.add_child(S.wrap("W zasięgu %d m nie ma mufy. POP wzmacnia tylko mufy w swoim kole." % int(B.POP_RANGE_M), 20, S.AMBER))
		else:
			_line("Wzmacnia", names_of(boosts), S.GREEN)
			if not n.online:
				_body.add_child(S.wrap("Do wzmacniania kabel nie jest potrzebny. Podłącz go tylko wtedy, gdy chcesz użyć portów POP.", 19))
	elif B.SPLIT_PORTS.has(int(n.kind)):
		_signal_help(id)
	var foot: Array = [S.button("Poprowadź kabel", func() -> void: game.start_cable_from(id), 68)]
	if n.kind == B.Kind.HUB:
		_line("Siedziba", B.HUB_STAGE[n.level - 1], S.CYAN)
	var cost: int = sim.upgrade_cost(id)
	if sim.growing.has(id):
		_body.add_child(S.wrap("Trwa rozbudowa: %s. Sieć działa bez przerwy." % B.HUB_STAGE[n.level].to_lower(), 21, S.AMBER))
		var done := S.bar(0.0, S.AMBER, 12)
		var left := _line("Gotowe za", "")
		_body.add_child(done)
		var was := _live
		_live = func() -> void:
			if not sim.growing.has(id):
				node(id)
				return
			was.call()
			var g: Array = sim.growing[id]
			left.text = S.time_text(g[0] - sim.time_s)
			done.value = 1.0 - (g[0] - sim.time_s) / g[1]
		_live.call()
	elif cost > 0:
		var hub: bool = n.kind == B.Kind.HUB
		var p: Array = B.HUB_PORTS if hub else B.POP_PORTS
		var c: Array = B.HUB_CAPACITY_GBPS if hub else B.POP_CAPACITY_GBPS
		_body.add_child(S.wrap(("%s: %d portów, %s. Budowa potrwa %s." % [B.HUB_STAGE[n.level], p[n.level], B.bandwidth_text(c[n.level] * sim.graph.cap_mult), S.time_text(B.HUB_BUILD_S[n.level])] if hub else "Rozbudowa do poziomu %d: %d portów, %s." % [n.level + 1, p[n.level], B.bandwidth_text(c[n.level] * sim.graph.cap_mult)])))
		foot.append(_primary("Rozbuduj %s" % B.money_text(cost), func() -> void:
			if sim.upgrade_node(id):
				game.play("level")
			node(id), sim.money >= cost))
	elif n.kind in [B.Kind.HUB, B.Kind.POP]:
		_body.add_child(S.wrap("Najwyższy poziom rozbudowy.", 20, S.GREEN))
	if n.kind == B.Kind.SPLIT8:
		_body.add_child(S.wrap("Możesz wymienić splitter na 1:16. Kable zostają, ale sygnał będzie trochę słabszy.", 20))
		foot.append(_primary("Splitter 1:16 %s" % B.money_text(B.SWAP_SPLITTER_COST), func() -> void:
			if sim.swap_splitter(id):
				game.play("build")
			node(id), sim.money >= B.SWAP_SPLITTER_COST and sim.level >= B.NODE_LEVEL[B.Kind.SPLIT16]))
	elif n.kind == B.Kind.SPLIT16 and sim.graph.ports_used(id) <= 8:
		foot.append(S.button("Zmień na 1:8", func() -> void:
			if sim.swap_splitter(id):
				game.play("build")
			node(id), 68))
	if not sim.maintenance.lines_at(id, sim.graph).is_empty():
		_review(id)
	if sim.can_remove_node(id):
		_body.add_child(S.button("Usuń urządzenie (+%s)" % B.money_text(B.NODE_COST[int(n.kind)] / 2), func() -> void:
			sim.remove_device(id)
			game.play("tap")
			game.cancel_tool(), 58))
	elif n.kind != B.Kind.HUB:
		_body.add_child(S.wrap("Żeby usunąć urządzenie, najpierw zdejmij kable, które z niego wychodzą. Dotknij kabla na mapie.", 19))
	_footer(foot)


## Stan linii przy urzadzeniu i zlecenie przegladu.
func _review(id: int) -> void:
	var m: RefCounted = sim.maintenance
	var worst: float = m.node_condition(id, sim.graph)
	_line("Stan linii (najsłabsza)", "%d%%" % roundi(worst * 100.0), _wear_color(worst))
	if not sim.jobs.find("review", id).is_empty():
		_body.add_child(S.wrap("Serwisant jest w drodze albo właśnie robi przegląd.", 19, S.CYAN))
	elif worst < 0.9:
		var cost: int = m.cost(id, sim.graph)
		var b := S.button("Przegląd linii: %s" % B.money_text(cost), func() -> void:
			if m.order(id, sim):
				game.play("tap")
			node(id), 58)
		b.disabled = sim.money < cost
		_body.add_child(b)


static func _wear_color(c: float) -> Color:
	return S.GREEN if c >= B.WEAR_NOTICE else (S.AMBER if c >= 0.35 else S.RED)


## Panel bloku: szafa serwerowa w piwnicy i mieszkania czekajace na podlaczenie.
func block(id: int) -> void:
	var c: Dictionary = sim.world.clients[id]
	var s: Dictionary = sim.subscribers[id]
	_open("block", "Blok, działka " + str(c.parcel).get_slice(".", 2), "block")
	_line("Mieszkania", "%d z %d" % [s.units, s.total])
	_line("Porty szafy", "%d z %d" % [s.units, sim.cabinet_ports(s)])
	if sim.flats_going(s) > 0:
		_line("Montaż w toku", "%d %s" % [sim.flats_going(s), S.plural(sim.flats_going(s), "mieszkanie", "mieszkania", "mieszkań")], S.CYAN)
	_service_lines(s)
	_line("Płacą razem", B.money_text(sim.price_of(s)) + " / mies.", S.GREEN)
	var sat := _line("Zadowolenie", "")
	var sig := _line("Sygnał w piwnicy", "")
	var print_of := func(x: Dictionary) -> String: return str([x.units, x.wait.size(), x.cab, sim.flats_going(x), sim.jobs.find("szafa", id).is_empty()])
	var seen: String = print_of.call(s)
	_live = func() -> void:
		var now: Dictionary = sim.subscribers[id]
		if print_of.call(now) != seen:
			block(id)
			return
		var n: Dictionary = sim.graph.nodes[now.node]
		sat.text = "%d%%" % int(now.sat)
		sig.text = "awaria szafy" if n.down else (_signal_word(n.margin) if n.online else "brak")
		sig.add_theme_color_override("font_color", S.GREEN if n.online else S.RED)
	_live.call()
	_body.add_child(S.label("Czekają na podłączenie", 21, S.CYAN, S.F_BOLD))
	if s.units >= s.total:
		_body.add_child(S.wrap("Wszystkie mieszkania mają już internet.", 20, S.GREEN))
	elif s.wait.is_empty():
		_body.add_child(S.wrap("Na razie nikt. Kolejni mieszkańcy zgłoszą się wkrótce.", 20))
	var free: int = sim.cabinet_ports(s) - s.units - sim.flats_going(s)
	if not s.wait.is_empty():
		_body.add_child(S.wrap(", ".join(s.wait.map(func(p: int) -> String: return "%s za %d zł" % [B.PLANS[p].name, B.FLAT_PRICE[p]])), 20))
	var foot: Array = []
	var cost: int = sim.cabinet_upgrade_cost(s)
	if not sim.jobs.find("szafa", id).is_empty():
		_body.add_child(S.wrap("Ekipa serwisowa ma zlecenie na większą szafę: %d portów." % B.CABINET_PORTS[mini(s.cab, B.CABINET_PORTS.size() - 1)], 20, S.CYAN))
	elif cost > 0:
		_body.add_child(S.wrap("Brakuje portów, rozbuduj szafę do %d." % B.CABINET_PORTS[s.cab] if free <= 0 else "Większa szafa: %d portów." % B.CABINET_PORTS[s.cab], 20, S.AMBER if free <= 0 else S.MUTED))
		var up := func() -> void:
			if sim.upgrade_cabinet(id):
				game.play("level")
			block(id)
		foot.append(_primary("Szafa %s" % B.money_text(cost), up, sim.money >= cost) if free <= 0 else S.button("Szafa %s" % B.money_text(cost), up, 68))
		foot[0].disabled = sim.money < cost
	if not s.wait.is_empty() and free > 0:
		var n: int = mini(mini(s.wait.size(), free), int(maxf(sim.money, 0.0) / B.FLAT_COST))
		foot.append(_primary("Podłącz %d: %s" % [maxi(n, 1), B.money_text(maxi(n, 1) * B.FLAT_COST)], func() -> void:
			for k in n:
				sim.connect_flat(id)
			game.play("connect")
			block(id), n > 0))
	_body.add_child(S.button("Druga linia", func() -> void: game.start_cable_from(s.node), 58))
	if foot.is_empty():
		foot.append(S.button("Zamknij", close, 64))
	_footer(foot)


func client(id: int) -> void:
	var c: Dictionary = sim.world.clients[id]
	var s: Dictionary = sim.subscribers[id]
	if s.has("flats"):
		block(id)
		return
	if s.has("big"):
		big_client(id)
		return
	var names := ["Dom", "Blok", "Firma", "Zakład", "Instytucja", "Parafia"]
	_open("client", names[c.kind] + ", działka " + str(c.parcel).get_slice(".", 2), "wifi")
	_line("Internet", "%s, %d zł" % [B.PLANS[s.plan].name, B.PLANS[s.plan].price])
	_service_lines(s)
	if s.units > 1:
		_line("Lokale", str(s.units))
	_line("Płaci", ("internet za darmo" if sim.services_price(s) == 0.0 else B.money_text(sim.services_price(s)) + ", internet gratis") if sim.time_s < s.free_until else B.money_text(sim.price_of(s)) + " / mies." + (" z VAT" if s.kind in B.VAT_KINDS else ""))
	var sat := _line("Zadowolenie", "")
	var sig := _line("Sygnał", "")
	_live = func() -> void:
		if not sim.subscribers.has(id):
			close()
			return
		var n: Dictionary = sim.graph.nodes[sim.subscribers[id].node]
		sat.text = "%d%%" % int(sim.subscribers[id].sat)
		sig.text = _signal_word(n.margin) if n.online else "brak"
		sig.add_theme_color_override("font_color", _signal_color(n.margin) if n.online else S.RED)
	_live.call()
	var up: int = _feeder(s.node)
	if up != 0:
		_line("Podłączony do", sim.graph.nodes[up].name)
		if sim.graph.nodes[s.node].margin < B.WEAK_MARGIN_DB:
			_signal_help(up)


## Mufa, z ktorej budynek ma (albo mial przed awaria) kabel.
func _feeder(node_id: int) -> int:
	for eid in sim.graph.adjacency[node_id]:
		var e: Dictionary = sim.graph.edges[eid]
		if e.b == node_id and not e.standby and B.SPLIT_PORTS.has(int(sim.graph.nodes[e.a].kind)):
			return e.a
	return 0


func _signal_word(m: float) -> String:
	return "bardzo dobry" if m >= 9.0 else ("dobry" if m >= 5.0 else ("wystarczy" if m >= B.WEAK_MARGIN_DB else ("słaby" if m >= 0.0 else "brak")))


func _signal_color(m: float) -> Color:
	return S.GREEN if m >= 5.0 else (Color("b7dc7a") if m >= B.WEAK_MARGIN_DB else (S.AMBER if m >= 0.0 else S.RED))


## Droga sygnalu do mufy, a gdy jest slabo, gotowe rozwiazania do nacisniecia.
func _signal_help(id: int) -> void:
	var g: RefCounted = sim.graph
	var n: Dictionary = g.nodes[id]
	var pops: Array = g.pops_for(id)
	if not pops.is_empty():
		_line("Wzmacnia ją", names_of(pops), S.GREEN)
	var names: Array = g.path_from_hub(id).map(func(x: int) -> String: return g.nodes[x].name)
	if names.size() > 5:
		names = names.slice(0, 1) + ["…"] + names.slice(names.size() - 3)
	if names.size() > 1:
		_body.add_child(S.wrap("Droga: " + " → ".join(names), 18))
	if g.house_margin(id) >= B.WEAK_MARGIN_DB:
		return
	_body.add_child(S.label("Jak wzmocnić sygnał", 21, S.CYAN, S.F_BOLD))
	_body.add_child(S.wrap("Każda mufa po drodze zabiera trochę światła. Tu zostało go za mało.", 19))
	var open: bool = sim.level >= B.NODE_LEVEL[B.Kind.POP]
	_body.add_child(_primary("Postaw obok POP za %s" % B.money_text(sim.node_cost(B.Kind.POP)) if open else "Stacja POP: od poziomu %d" % B.NODE_LEVEL[B.Kind.POP],
		func() -> void: game.place_pop_near(id), open))
	if n.kind == B.Kind.SPLIT16 and g.ports_used(id) <= 8:
		_body.add_child(S.button("Zmień splitter na 1:8 (za darmo)", func() -> void:
			if sim.swap_splitter(id):
				game.play("build")
			node(id), 60))


# --- kabel ---

## Karta kabla: stan, przebudowa i usuniecie. ask = drugie pytanie przed usunieciem.
## Kilka kabli na tych samych slupach: lista z celem kazdego. Dotkniecie wiersza podswietla kabel.
func bundle(ids: Array) -> void:
	_open("bundle", "%d %s na wspólnych słupach" % [ids.size(), S.plural(ids.size(), "kabel", "kable", "kabli")], "cable")
	_body.add_child(S.wrap("Wybierz kabel, żeby go podświetlić i zobaczyć szczegóły.", 20))
	for id in ids:
		var e: Dictionary = sim.graph.edges[id]
		var b: Dictionary = sim.graph.nodes[e.b]
		var st: Array = {"ok": ["działa", S.GREEN], "weak": ["słaby sygnał", S.AMBER], "reroute": ["przejął ruch", S.AMBER], "cut": ["przecięty", S.RED],
			"building": ["w budowie", S.AMBER], "standby": ["zapas", S.CYAN]}.get(e.signal, ["bez sygnału", S.RED])
		var row := S.button("", func() -> void: game.open_cable_card(id), 62)
		var info := S.label("%d m · %s" % [int(e.length), B.bandwidth_text(e.load)], 18, S.MUTED)
		var r := S.row([S.label("%s → %s" % [sim.graph.nodes[e.a].name, b.name if b.kind != B.Kind.CLIENT else "klient"], 21, S.TEXT, S.F_SEMI), S.spacer(), info, S.label(st[0], 19, st[1], S.F_SEMI)], 12)
		r.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		r.offset_left = 14
		r.offset_right = -14
		row.add_child(r)
		_ignore_mouse(r)
		_body.add_child(row)


func cable(id: int, ask := false) -> void:
	if not sim.graph.edges.has(id):
		close()
		return
	var e: Dictionary = sim.graph.edges[id]
	var a: Dictionary = sim.graph.nodes[e.a]
	var b: Dictionary = sim.graph.nodes[e.b]
	var drop: bool = b.kind == B.Kind.CLIENT
	var target: String = b.name if not drop else ("blok" if b.block else ("duży klient" if b.big else "dom"))
	_open("cable", "Kabel %s → %s" % [a.name, target], "cable")
	if ask:
		_ask_removal(id, e, b)
		return
	_line("Trasa", "%d m, %s" % [int(e.length), B.MEDIUM_NAME[int(e.medium)]])
	var state := _line("Stan", "")
	var load := _line("Ruch", "")
	_line("Rola", "zapasowy" if e.standby else "podstawowy")
	if sim.maintenance.ages(e, sim.graph):
		var health: float = sim.maintenance.condition(e)
		_line("Zużycie", "stan %d%%" % roundi(health * 100.0), _wear_color(health))
		if health < B.WEAR_NOTICE:
			_body.add_child(S.wrap("Stara linia psuje się częściej. Dotknij mufy na jej końcu i zleć przegląd." if B.SPLIT_PORTS.has(int(a.kind)) or B.SPLIT_PORTS.has(int(b.kind)) else "Stara linia psuje się częściej. Dotknij urządzenia na jej końcu i zleć przegląd.", 19))
	_live = func() -> void:
		if not sim.graph.edges.has(id):
			close()
			return
		var c: Dictionary = sim.graph.edges[id]
		var t: Array = {"ok": ["działa", S.GREEN], "weak": ["słaby sygnał", S.AMBER], "reroute": ["przejął ruch", S.AMBER], "cut": ["przecięty", S.RED],
			"building": ["w budowie", S.AMBER], "standby": ["czeka w zapasie", S.CYAN]}.get(c.signal, ["bez sygnału", S.RED])
		state.text = t[0]
		state.add_theme_color_override("font_color", t[1])
		load.text = B.bandwidth_text(c.load)
	_live.call()
	if e.replaces != 0:
		_body.add_child(S.wrap("Ten kabel zastąpi stary, gdy ekipa skończy.", 20, S.AMBER))
	elif e.state != 0 and not sim.can_rebuild(id):
		_body.add_child(S.wrap("Trwa przebudowa. Stary kabel działa, dopóki nowy nie jest gotowy.", 20, S.AMBER))
	var foot: Array = [S.tint_button(S.button("Usuń (+%s)" % B.money_text(sim.salvage_of(id)), func() -> void: cable(id, true), 68), Color("6b2a2e"))]
	if sim.can_rebuild(id):
		_body.add_child(S.wrap("Przebudowa zmienia trasę albo sposób prowadzenia. Stary kabel działa do końca prac.", 20))
		foot.append(_primary("Przebuduj", func() -> void: game.start_rebuild(id)))
	_footer(foot)


## Budowa nowego domu.
func site(id: int) -> void:
	var lot: Dictionary = sim.world.lots[id]
	var block: bool = lot.kind == 1
	_open("site", "Budowa bloku" if block else ("Budowa osiedla" if lot.group != 0 else "Budowa domu"), "shovel")
	_line("Działka", str(lot.parcel).get_slice(".", 2))
	var state := _line("Etap", "")
	var left := _line("Gotowy za", "")
	_live = func() -> void:
		if sim.world.clients.has(id):
			close()
			return
		state.text = "Mury" if block and sim.homes.stage(id, sim.time_s) == 1 else Homes.STAGE_NAME[sim.homes.stage(id, sim.time_s)]
		left.text = S.time_text(sim.homes.left_s(id, sim.time_s))
	_live.call()
	if lot.group != 0:
		_line("Domów w osiedlu", str(sim.world.estates[lot.group].size()))
	elif block:
		_line("Mieszkań", "12")
	_body.add_child(S.wrap("Do gotowego bloku doprowadzisz jeden kabel w ziemi, a mieszkania podłączysz po kolei." if block else
		"Domy będą gotowe po kolei i każdy właściciel zgłosi się osobno. Kabel tylko w ziemi, więc przygotuj w pobliżu mufę z wolnymi portami." if lot.group != 0 else
		"Gdy dom będzie gotowy, właściciel zgłosi się po internet. Do nowych domów kabel można poprowadzić tylko w ziemi, więc przyda się mufa w pobliżu.", 20))
	if sim.world.region_at(lot.pos) in sim.unlocked:
		_footer([S.button("Zamknij", close, 68), _primary("Zawieś mufę w pobliżu", func() -> void: game.place_near(lot.pos))])


## Dom obslugiwany przez konkurencje.
func rival_home(id: int) -> void:
	var r: RefCounted = sim.rival
	var c: Dictionary = sim.world.clients[id]
	_open("rival", "Klient firmy %s" % Rival.NAME, "mole")
	_body.add_child(S.wrap("Ten dom ma internet od konkurencji, więc sam się do Ciebie nie zgłosi. Możesz złożyć mu ofertę.", 20))
	_line("Działka", str(c.parcel).get_slice(".", 2))
	var left := _line("Koniec umowy za", "")
	var odds := _line("Szansa, że się zgodzi", "")
	var why := S.wrap("", 20, S.AMBER)
	_body.add_child(why)
	var b := _primary("Złóż ofertę, %s" % B.money_text(B.RIVAL_OFFER_COST), func() -> void:
		var ok: bool = r.offer(sim, id)
		game.play("coin" if ok else "error")
		if ok:
			game.open_request(id)
		elif r.homes.has(id):
			rival_home(id))
	_live = func() -> void:
		if not r.homes.has(id):
			if kind == "rival":
				close()
			return
		var m := maxf(0.0, (r.homes[id].until - sim.time_s) / B.MONTH_S)
		left.text = "%d mies." % ceili(m)
		odds.text = "%d%%" % roundi(r.chance(sim, id) * 100.0)
		if not r.in_reach(sim, id):
			why.text = "Najpierw postaw mufę w pobliżu, żeby było z czego go podłączyć."
		elif sim.time_s < r.homes[id].try_at:
			why.text = "Niedawno odmówił. Spróbuj znowu za %s." % S.time_text(r.homes[id].try_at - sim.time_s)
		else:
			why.text = "Szansa rośnie, gdy Twoi klienci są zadowoleni i gdy kończy mu się umowa."
		b.disabled = not r.can_offer(sim, id)
	_live.call()
	_footer([S.button("Zamknij", close, 68), b])


func _ask_removal(id: int, e: Dictionary, b: Dictionary) -> void:
	var lost: int = sim.removal_impact(id)
	var text := "Kabel zniknie z mapy, a Ty dostaniesz zwrot części kosztów."
	var color := S.TEXT
	if sim.is_only_line(id):
		if b.ref < 0:
			text = "To łącze zlecenia. Bez niego zleceniodawca zostanie bez internetu."
			color = S.RED
		elif sim.pending.has(b.ref):
			text = "Budowa zostanie przerwana. Zgłoszenie wróci na mapę."
		elif b.block:
			text = "Cały blok straci internet, a wszystkie mieszkania zrezygnują (%d)." % b.weight
			color = S.RED
		else:
			text = "Ten klient straci internet i umowa się skończy."
			color = S.RED
	elif lost > 0:
		text = "Internet straci %d klientów, dopóki nie połączysz ich inaczej." % lost
		color = S.RED
	elif not e.standby and e.state == 1 and e.load > 0.0:
		text = "Linia zapasowa przejmie ruch, więc nikt nie straci internetu."
		color = S.GREEN
	_body.add_child(S.wrap(text, 22, color))
	_line("Zwrot", B.money_text(sim.salvage_of(id)), S.GREEN)
	_footer([S.button("Zostaw", func() -> void: cable(id), 68), S.tint_button(S.button("Usuń kabel", func() -> void: game.remove_cable(id), 68), Color("a5302f"))])


# --- duzi klienci ---

func offer(id: int) -> void:
	if not sim.contracts.offers.has(id):
		close()
		return
	var o: Dictionary = sim.contracts.offers[id]
	_open("offer", o.name + ": umowa", "contract")
	var new: bool = o.state == "new"
	_body.add_child(S.wrap("Chce własnego, szybkiego łącza od Twojej firmy." if new else "Umowa podpisana. Poprowadź kabel, zanim minie termin.", 21, S.TEXT))
	_line("Płaci", B.money_text(o.pay) + " / mies.", S.GREEN)
	_line("Premia na start", B.money_text(o.pay * B.BIG_SIGN_BONUS), S.GREEN)
	_line("Ruch w sieci", B.bandwidth_text(o.mbps / 1000.0))
	var left := _line("Zostało", "")
	_live = func() -> void:
		if not sim.contracts.offers.has(id):
			close()
			return
		left.text = S.time_text(sim.contracts.offers[id].until - sim.time_s)
	_live.call()
	if sim.mode == B.Mode.HARD:
		_body.add_child(S.wrap("Kara %s za miesiąc, w którym łącze nie działa dłużej niż %d s." % [B.money_text(o.pay * B.BIG_FINE), int(B.BIG_DOWN_S)], 20, S.AMBER))
	if sim.pending.has(id):
		_body.add_child(S.wrap("Ekipa już prowadzi kabel.", 20, S.AMBER))
	elif new:
		if sim.subscribers.has(id):
			_body.add_child(S.wrap("Ten budynek ma już Twój internet, więc umowa ruszy od razu.", 20, S.GREEN))
		_footer([S.button("Odrzuć", func() -> void:
			sim.contracts.decline(id)
			close(), 68), _primary("Podpisz umowę", func() -> void: game.accept_offer(id))])
	else:
		_footer([_primary("Poprowadź kabel", func() -> void: game.connect_big(id))])


func big_client(id: int) -> void:
	var s: Dictionary = sim.subscribers[id]
	_open("big", s.big.name, "contract")
	var pay := _line("Płaci", "")
	_line("Ruch w sieci", B.bandwidth_text(s.big.mbps / 1000.0))
	var backup := _line("Linia zapasowa", "")
	var sat := _line("Zadowolenie", "")
	var sig := _line("Sygnał", "")
	var down := _line("Awarie w tym miesiącu", "")
	var ends := _line("Umowa jeszcze", "")
	_live = func() -> void:
		if not sim.subscribers.has(id) or not sim.subscribers[id].has("big"):
			close()
			return
		var c: Dictionary = sim.subscribers[id]
		var n: Dictionary = sim.graph.nodes[c.node]
		var has: bool = sim.contracts.has_backup(c, sim.graph)
		pay.text = B.money_text(sim.price_of(c)) + " / mies."
		pay.add_theme_color_override("font_color", S.GREEN)
		backup.text = "jest" if has else "brak"
		backup.add_theme_color_override("font_color", S.GREEN if has else S.MUTED)
		sat.text = "%d%%" % int(c.sat)
		sig.text = ("na linii zapasowej" if int(c.big.auto) != 0 else _signal_word(n.margin)) if n.online else "brak"
		sig.add_theme_color_override("font_color", (S.AMBER if int(c.big.auto) != 0 else S.GREEN) if n.online else S.RED)
		down.text = "%d s" % int(c.big.down)
		ends.text = "%d mies." % ceili((c.big.ends - sim.time_s) / B.MONTH_S)
	_live.call()
	if not sim.contracts.has_backup(s, sim.graph):
		_body.add_child(S.wrap("Drugi kabel nie jest potrzebny, ale uchroni przed awarią. Poprowadź go najlepiej z innej mufy albo prosto z HUB-a, żeby jedna awaria nie przerwała obu.", 20))
		_footer([_primary("Dodaj linię zapasową", func() -> void: game.start_cable_from(s.node))])


func no_splitter(id: int, skipped := []) -> void:
	var c: Dictionary = sim.world.clients[id]
	_open("request", "Nowe zgłoszenie", "wifi")
	_line("Działka", str(c.parcel).get_slice(".", 2))
	if c.kind == 1:
		_line("Mieszkań w bloku", str(c.units))
	else:
		_line("Pakiet", B.PLANS[sim.requests[id].plan].name)
	_body.add_child(S.wrap("W zasięgu %d m nie ma mufy z wolnym portem i sygnałem. Zawieś ją na słupie obok." % int(B.MAX_DROP_M)))
	if c.has("lot"):
		_body.add_child(S.wrap("To nowy budynek: przyłącze będzie tylko w ziemi.", 20, S.AMBER))
	for s in skipped.slice(0, 3):
		_line(s.node.name + ", %d m" % int(s.d), s.why, S.AMBER)
	if not game.free_source_exists():
		_body.add_child(S.wrap("Najpierw zrób miejsce na nowy kabel: HUB nie ma wolnych portów.", 20, S.AMBER))
		for n in sim.graph.nodes.values():
			if n.kind == B.Kind.HUB:
				var hub_id: int = n.id
				_footer([_primary("Otwórz HUB", func() -> void: node(hub_id))])
				return
	_footer([_primary("Zawieś mufę na słupie", func() -> void: game.place_near(c.pos))])


# --- awaria ---

func incident(id: int) -> void:
	if not sim.incidents.active.has(id):
		return
	var i: Dictionary = sim.incidents.active[id]
	_open("incident", Incidents.TITLE[i.type], "alert")
	_panel.add_theme_stylebox_override("panel", S.box(Color("1d1a26"), 14, S.RED, 14))
	_body.add_child(S.wrap({
		"excavator": "Koparka na budowie przecięła kabel w ziemi.", "line_break": "Wiatr zerwał kabel wiszący na słupach.",
		"snowstorm": "Mokry śnieg oblepił linię i zerwał kabel na słupach.",
		"marten": "Kuna urządziła sobie legowisko w szafce i przegryzła światłowód.",
		"cabinet": "Szafa serwerowa w piwnicy przestała działać. Cały blok nie ma internetu.",
		"flood": "Wezbrana woda podmyła kabel.",
		"overload": "Węzeł obsługuje więcej ruchu, niż potrafi. Klienci narzekają na wolny internet.",
	}[i.type], 21, S.TEXT))
	if i.type == "overload":
		var n: Dictionary = sim.graph.nodes[i.node]
		_line("Obciążenie", "%s z %s" % [B.bandwidth_text(n.load * i.surge), B.bandwidth_text(sim.graph.capacity_gbps(n))], S.RED)
	elif i.type != "cabinet":
		_line("Strata sygnału", "-%.1f dB" % i.loss_db, S.RED)
	var off := _line("Klienci bez sygnału" if i.type != "overload" else "Dotknięci klienci", str(i.clients), S.RED)
	var status := S.wrap("", 21, S.AMBER)
	_body.add_child(status)
	_live = func() -> void:
		if not sim.incidents.active.has(id):
			close()
			return
		var c: Dictionary = sim.incidents.active[id]
		if c.dispatched:
			var j: Dictionary = sim.jobs.find("incident", id)
			status.text = "Ekipa serwisowa: koniec za %s." % S.time_text(j.eta) if j.get("active", false) else "Wszystkie ekipy zajęte. Naprawa czeka w kolejce."
		if not c.type in ["overload", "cabinet"]:
			var down := 0
			for s in sim.subscribers.values():
				down += int(not sim.graph.nodes[s.node].online)
			off.text = str(down)
	_live.call()
	if not i.dispatched:
		var cost: int = sim.incidents.repair_cost(i)
		if sim.can_self_repair(id):
			_body.add_child(S.button("Napraw sam  %s" % B.money_text(B.SELF_REPAIR_COST), func() -> void: game.start_repair(id), 64))
		_body.add_child(_primary("Wyślij ekipę  %s" % B.money_text(cost), func() -> void:
			if sim.incidents.dispatch(id):
				game.play("tap")
			incident(id), sim.money >= cost))
	var opt: Dictionary = sim.incidents.reroute_option(id)
	if opt.edge != 0:
		var gain := "%d klientów wraca" % opt.gain if i.type != "overload" else "ulga " + B.bandwidth_text(opt.gain)
		var b := S.button("Przekieruj ruch  %s, %s" % [B.money_text(B.REROUTE_COST), gain], func() -> void:
			if sim.incidents.reroute(id):
				game.play("connect")
			incident(id), 64)
		_body.add_child(b)
	elif not i.rerouted.is_empty():
		_body.add_child(S.wrap("Ruch idzie trasą zapasową.", 20, S.AMBER))
	elif i.type == "overload":
		_body.add_child(S.wrap("Pomoże też rozbudowa węzła albo linia zapasowa do innej stacji.", 20))
	elif i.type != "cabinet":
		_body.add_child(S.wrap("Brak trasy zapasowej. Połącz kablem dwie działające mufy (jedna musi mieć wolny port), a powstanie pętla.", 20))


# --- co nowego ---

func news(entries: Array) -> void:
	_open("news", "Co nowego?", "task", true, 700)
	for e in entries:
		_body.add_child(S.row([S.label(e.title, 23, S.CYAN, S.F_BOLD), S.spacer(), S.label(e.date, 18, S.MUTED)]))
		for t in e.items:
			var dot := S.icon("check", 22, S.GREEN)
			dot.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
			_body.add_child(S.row([dot, S.wrap(t, 21, S.TEXT)]))
	_footer([_primary("Super", close)])


# --- samouczek ---

func guide(page := 0) -> void:
	var g: Dictionary = GUIDE[page]
	_open("guide", g.title, "help", true, 780)
	var art := GuideArt.new()
	art.page = g.art
	art.custom_minimum_size = Vector2(0, 270)
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_body.add_child(art)
	var text := S.wrap(g.text, 22, S.TEXT)
	text.custom_minimum_size.y = 116
	_body.add_child(text)
	var last: bool = page == GUIDE.size() - 1
	var back := S.button("Wstecz" if page > 0 else "Pomiń", func() -> void:
		game.play("tap")
		if page > 0:
			guide(page - 1)
		else:
			close(), 66)
	var count := S.label("%d z %d" % [page + 1, GUIDE.size()], 20, S.MUTED)
	count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if page == 0 and game.playing and game.pilot == null:
		_body.add_child(S.button("Samouczek krok po kroku", func() -> void:
			close()
			game.cancel_tool()
			game.tutor.begin(), 58))
	_footer([back, count, _primary("Do gry" if last else "Dalej", func() -> void:
		game.play("tap")
		if last:
			close()
		else:
			guide(page + 1))])


# --- zadanie ---

func mission() -> void:
	var m: Dictionary = sim.mission()
	if m.is_empty():
		return
	_open("mission", "Zadanie", "task")
	var how: Dictionary = Missions.HOW[m.kind]
	_body.add_child(S.wrap(m.text, 23, S.TEXT))
	_line("Postęp", "%d z %d" % [m.now, m.goal])
	_line("Nagroda", B.money_text(m.reward), S.GREEN)
	_body.add_child(S.label("Jak to zrobić", 21, S.CYAN, S.F_BOLD))
	for i in how.steps.size():
		var nr := S.label("%d." % (i + 1), 21, S.AMBER, S.F_BOLD)
		nr.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		_body.add_child(S.row([nr, S.wrap(how.steps[i], 21, S.TEXT)], 8))
	_body.add_child(S.label("Po co", 21, S.CYAN, S.F_BOLD))
	_body.add_child(S.wrap(how.why, 21))
	_footer([_primary("Pokaż", func() -> void: game.tutor.show_me(m.kind))])


# --- menu ---

func crews() -> void:
	_open("crews", "Ekipy techniczne", "crew")
	if sim.maintenance.told:
		_network_state()
	var text := {"aerial": "wiesza kable po słupach", "ground": "kopie i układa kable w ziemi", "service": "usuwa awarie i robi przeglądy"}
	var status: Array = []
	var loads: Array = []
	for t in ["aerial", "ground", "service"]:
		var type: String = t
		var v := VBoxContainer.new()
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		v.add_theme_constant_override("separation", -2)
		v.add_child(S.label(B.CREW_NAME[t], 22, S.CYAN, S.F_BOLD))
		v.add_child(S.label(text[t], 18, S.MUTED))
		var queue := S.label("", 19, S.MUTED, S.F_SEMI)
		v.add_child(queue)
		loads.append([type, queue])
		var full: bool = sim.jobs.count(t) >= B.CREW_MAX
		_body.add_child(S.row([v, _primary("Maks. %d" % B.CREW_MAX if full else "Zatrudnij", func() -> void: recruits(type), not full)]))
		for c in sim.jobs.crews:
			if c.type == t:
				var id: int = c.id
				var b := S.button("", func() -> void: worker(id), 62)
				var who := VBoxContainer.new()
				who.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				who.add_theme_constant_override("separation", -4)
				who.add_child(S.label(Staff.full_name(c.who), 20, S.TEXT, S.F_SEMI))
				who.add_child(S.label("%s, poziom %d" % [Staff.title(c.who), Staff.level_of(c.who)], 17, S.MUTED))
				var now := S.label("", 18)
				status.append([c, now])
				var r := S.row([S.icon("crew", 28, S.AMBER), who, now], 10)
				r.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
				r.offset_left = 12
				r.offset_right = -14
				_ignore_mouse(r)
				b.add_child(r)
				_body.add_child(b)
	_live = func() -> void:
		for x in status:
			var s := _status(x[0])
			x[1].text = s[0]
			x[1].add_theme_color_override("font_color", s[1])
		for x in loads:
			var w: Dictionary = sim.jobs.workload(x[0])
			var col := S.RED if w.busy else (S.AMBER if w.waiting > 0 else S.GREEN)
			x[1].text = "Brak kolejki" if w.waiting == 0 else "%s%s, zajmą ok. %s" % ["Przeciążona: " if w.busy else "", _waiting_text(w.waiting), S.time_text(w.wait_s)]
			x[1].add_theme_color_override("font_color", col)
	_live.call()
	_body.add_child(S.label("Dyspozytor", 22, S.CYAN, S.F_BOLD))
	if sim.dispatcher:
		_body.add_child(S.wrap("Pracuje. Sam wysyła ekipy serwisowe do awarii.", 20, S.GREEN))
	else:
		_body.add_child(S.wrap("Automatycznie wysyła ekipy serwisowe do awarii."))
		var open: bool = sim.level >= B.DISPATCHER_LEVEL
		_body.add_child(_primary("Zatrudnij %s" % B.money_text(B.DISPATCHER_COST) if open else "Od poziomu %d" % B.DISPATCHER_LEVEL,
			func() -> void:
				if sim.buy_dispatcher():
					game.play("level")
				crews(), open and sim.money >= B.DISPATCHER_COST))


## Stan calej sieci: pojawia sie dopiero, gdy pierwsze linie sie zestarzeja.
func _network_state() -> void:
	var m: RefCounted = sim.maintenance
	var t: Dictionary = m.summary(sim.graph)
	var going: int = m.reviews(sim.jobs).size()
	_body.add_child(S.label("Stan sieci", 22, S.CYAN, S.F_BOLD))
	_line("Średni stan linii", "%d%%" % roundi(t.average * 100.0), _wear_color(t.average))
	_line("Linie do przeglądu", str(t.weak), S.AMBER if t.weak > 0 else S.GREEN)
	if going > 0:
		_line("Zlecone przeglądy", str(going), S.CYAN)
	if t.weak > 0:
		var list: Array = m.weakest(sim, B.REVIEW_AT_ONCE)
		if not list.is_empty():
			var sum := 0
			for id in list:
				sum += m.cost(id, sim.graph)
			_body.add_child(_primary("Przegląd najsłabszych: %s" % B.money_text(sum), func() -> void:
				for id in list:
					m.order(id, sim)
				game.play("tap")
				crews(), sim.money >= sum))
	var b := S.button("Stała konserwacja: %s" % ("włączona" if m.auto else "wyłączona"), func() -> void:
		m.auto = not m.auto
		game.play("tap")
		crews(), 58)
	_body.add_child(S.tint_button(b, Color("1f7f97")) if m.auto else b)
	_body.add_child(S.wrap("Wolny serwisant sam jeździ na przeglądy. Awarie mają pierwszeństwo.", 18))


static func _waiting_text(n: int) -> String:
	return "%d %s" % [n, S.plural(n, "zlecenie czeka", "zlecenia czekają", "zleceń czeka")]


func _ignore_mouse(n: Control) -> void:
	n.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for c in n.get_children():
		_ignore_mouse(c)


func _status(c: Dictionary) -> Array:
	return {"travel": ["jedzie", S.AMBER], "work": ["pracuje", S.CYAN], "return": ["wraca", S.MUTED]}.get(c.state, ["wolny" if not Staff.is_woman(c.who) else "wolna", S.GREEN])


## Karta montera.
func worker(id: int) -> void:
	var found: Array = sim.jobs.crews.filter(func(x: Dictionary) -> bool: return x.id == id)
	if found.is_empty():
		crews()
		return
	var c: Dictionary = found[0]
	var w: Dictionary = c.who
	_open("worker", Staff.full_name(w), "crew")
	_line("Stanowisko", "%s, poziom %d" % [Staff.title(w), Staff.level_of(w)])
	_line("Specjalizacja", B.CREW_NAME[c.type].to_lower())
	if w.trait != "":
		_line(Staff.TRAITS[w.trait][0], Staff.TRAITS[w.trait][1], S.CYAN)
	_line("Tempo pracy", "+%d%%" % roundi((Staff.pace(w) - 1.0) * 100.0), S.GREEN)
	_line("Płaca", B.money_text(Staff.wage(w)) + " / mies.")
	_line("Wykonane zlecenia", str(w.jobs))
	var state := _line("Teraz", "")
	var top: bool = Staff.level_of(w) >= B.STAFF_EXP.size()
	_body.add_child(S.label("Najwyższy poziom" if top else "Doświadczenie do następnego poziomu", 18, S.MUTED))
	_body.add_child(S.bar(Staff.progress(w), Color("9d7bff"), 12))
	_live = func() -> void:
		var s := _status(c)
		state.text = s[0]
		state.add_theme_color_override("font_color", s[1])
	_live.call()
	var foot: Array = [S.button("Wróć", crews, 64), S.button("Pokaż na mapie", func() -> void: game.fly_to(c.pos, 3.0), 64)]
	if sim.jobs.count(c.type) > 1:
		foot.append(S.tint_button(S.button("Zwolnij", func() -> void:
			if sim.dismiss(id):
				game.play("tap")
				crews()
			else:
				game.hud.toast("Najpierw musi skończyć pracę.", "warn"), 64), Color("6b2a2e")))
	_footer(foot)


## Kandydaci do pracy.
func recruits(type: String) -> void:
	_open("recruits", "Kandydaci: " + B.CREW_NAME[type].to_lower(), "crew")
	_body.add_child(S.wrap("Lepszy monter pracuje szybciej, ale więcej kosztuje. Każdy zdobywa doświadczenie w pracy. Nowi kandydaci zgłoszą się w przyszłym miesiącu.", 19))
	for w in sim.candidates(type):
		var who: Dictionary = w
		var cost: int = sim.candidate_cost(type, w)
		var v := VBoxContainer.new()
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		v.add_theme_constant_override("separation", -3)
		v.add_child(S.label(Staff.full_name(w), 21, S.TEXT, S.F_SEMI))
		v.add_child(S.label("%s, %s / mies." % [Staff.title(w), B.money_text(Staff.wage(w))], 18, S.MUTED))
		if w.trait != "":
			v.add_child(S.label(Staff.TRAITS[w.trait][1], 18, S.CYAN))
		_body.add_child(S.row([v, _primary(B.money_text(cost), func() -> void:
			if sim.hire(type, who):
				game.play("coin")
				crews()
			else:
				recruits(type), sim.money >= cost)]))
	_footer([S.button("Wróć", crews, 64)])


# --- telewizja i telefon ---

func services() -> void:
	_open("services", "Usługi", "tv")
	_body.add_child(S.wrap("Dodatkowe usługi na tej samej sieci. Zadowoleni klienci domawiają je sami, a niezadowoleni z nich rezygnują.", 20))
	var watch: Array = []
	for k in ["tv", "tel"]:
		var kind_id: String = k
		var d: Dictionary = B.SERVICES[k]
		var own: bool = sim.services.owned[k]
		_body.add_child(S.row([S.icon("tv" if k == "tv" else "phone", 28, S.CYAN), S.label(d.name, 23, S.CYAN, S.F_BOLD)]))
		for i in 3:
			var p: Dictionary = d.packages[i]
			var l := _line("%s, %s" % [p.name, p.info], "%d zł" % p.price)
			if own:
				watch.append([k, i, l, p.price])
		if own:
			watch.append([k, -1, _line("Zysk z usługi", "", S.GREEN), 0])
		else:
			_body.add_child(S.wrap("Utrzymanie %s miesięcznie, a %d%% ceny idzie do %s." % [B.money_text(d.upkeep), int(d.fee * 100), "nadawców" if k == "tv" else "innych operatorów"], 18))
			var open: bool = sim.level >= d.level
			_body.add_child(_primary("%s: %s" % [d.title, B.money_text(d.cost)] if open else "%s: od poziomu %d" % [d.title, d.level], func() -> void:
				if sim.services.buy(kind_id, sim):
					game.play("level")
				services(), open and sim.money >= d.cost))
	_live = func() -> void:
		for x in watch:
			var t: Dictionary = sim.services.totals(x[0], sim.subscribers)
			if x[1] < 0:
				var net: float = t.income - t.fees - B.SERVICES[x[0]].upkeep
				x[2].text = B.money_text(net) + " / mies."
				x[2].add_theme_color_override("font_color", S.GREEN if net >= 0.0 else S.RED)
			else:
				x[2].text = "%d zł  ×  %d" % [x[3], t.units[x[1]]]
	_live.call()


## Uslugi jednego klienta albo calego bloku.
func _service_lines(s: Dictionary) -> void:
	for k in ["tv", "tel"]:
		var n: int = Services.count(s, k)
		if s.has("flats"):
			if sim.services.owned[k]:
				_line(B.SERVICES[k].name, "%d z %d mieszkań" % [n, s.units])
		elif n > 0:
			var p: Dictionary = B.SERVICES[k].packages[(s[k] as Array).find(1)]
			_line(B.SERVICES[k].name, "%s, %d zł" % [p.name, p.price])


# --- osiagniecia i final ---

func achievements() -> void:
	var a: RefCounted = sim.achievements
	_open("achievements", "Osiągnięcia: %d z %d" % [a.done.size(), Achievements.LIST.size()], "trophy", true, 760)
	var list: Array = Achievements.LIST.filter(func(x: Dictionary) -> bool: return not a.done.has(x.id))
	list.append_array(Achievements.LIST.filter(func(x: Dictionary) -> bool: return a.done.has(x.id)))
	for x in list:
		var got: bool = a.done.has(x.id)
		var v := VBoxContainer.new()
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		v.add_theme_constant_override("separation", -2)
		v.add_child(S.label(x.name, 21, S.TEXT, S.F_SEMI))
		v.add_child(S.wrap(x.text, 18))
		if not got:
			v.add_child(S.bar(clampf(float(a.value(x, sim)) / x.goal, 0.0, 1.0), S.CYAN, 8))
		var side := VBoxContainer.new()
		side.custom_minimum_size.x = 170
		side.add_theme_constant_override("separation", -2)
		for l in [S.label("miesiąc %d" % a.done[x.id] if got else a.progress_text(x, sim), 18, S.GREEN if got else S.TEXT, S.F_SEMI), S.label("+" + B.money_text(x.reward), 18, S.MUTED)]:
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			side.add_child(l)
		_body.add_child(S.row([S.icon("trophy" if got else "lock", 32, S.AMBER if got else Color(S.MUTED, 0.7)), v, side], 14))
	_footer([S.button("Wróć", stats, 64)])


## Podsumowanie firmy po osiagnieciu celu gry.
func summary(party := false) -> void:
	_open("summary", sim.company, "trophy", true, 860)
	var got: int = sim.achievements.done.size()
	var rank: String = "Legenda światłowodów" if got >= 18 else ("Lider regionu" if got >= 12 else "Solidny operator")
	_body.add_child(S.label(rank, 32, S.AMBER, S.F_BOLD))
	_body.add_child(S.wrap("Od pierwszego kabla w Skołyszynie do sieci w całej okolicy. Cel osiągnięty w %d. miesiącu." % sim.finished_month, 21, S.TEXT))
	var flats := 0
	var big := 0
	for s in sim.subscribers.values():
		flats += s.units if s.has("flats") else 0
		big += int(s.has("big"))
	var best := {}
	for c in sim.jobs.crews:
		if best.is_empty() or c.who.jobs > best.jobs:
			best = c.who
	var tv: Dictionary = sim.services.totals("tv", sim.subscribers)
	var tel: Dictionary = sim.services.totals("tel", sim.subscribers)
	var cols := [[
		["Klienci", str(sim.client_units)], ["W tym mieszkania w blokach", str(flats)], ["Duzi klienci", str(big)],
		["Telewizja", str(tv.units[0] + tv.units[1] + tv.units[2])], ["Telefon", str(tel.units[0] + tel.units[1] + tel.units[2])], ["Zadowolenie", "%d%%" % int(sim.satisfaction)],
	], [
		["Kable", "%.1f km" % Achievements.cable_km(sim)], ["Zarobiono łącznie", B.money_text(sim.stats.earned)], ["Usunięte awarie", str(sim.stats.repairs)],
		["Naprawione własną ręką", str(sim.stats.self_repairs)], ["Osiągnięcia", "%d z %d" % [got, Achievements.LIST.size()]], ["Monter roku", Staff.full_name(best) if not best.is_empty() else "brak"],
	]]
	var row := S.row([], 40)
	for col in cols:
		var v := VBoxContainer.new()
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		for x in col:
			v.add_child(S.row([S.label(x[0], 20, S.MUTED), S.spacer(), S.label(x[1], 20, S.TEXT, S.F_SEMI)]))
		row.add_child(v)
	_body.add_child(row)
	_footer([S.button("Osiągnięcia", achievements, 68), _primary("Graj dalej", close)])
	if party:
		add_child(Confetti.new())


func ads() -> void:
	_open("ads", "Reklama", "ads")
	var cost: int = sim.campaign_cost()
	_body.add_child(S.wrap("Ulotki i banery w okolicy. Przez %d sekund zgłoszenia przychodzą 3 razy szybciej i naraz może czekać o %d chętnych więcej." % [int(B.CAMPAIGN_S), B.CAMPAIGN_EXTRA]))
	if sim.rival.promo(sim) and sim.time_s >= sim.campaign_until:
		_body.add_child(S.wrap("%s ma teraz promocję i zgłasza się do Ciebie mniej chętnych. Twoja kampania to odwróci." % Rival.NAME, 20, S.AMBER))
	if sim.time_s < sim.campaign_until:
		var l := S.wrap("", 22, S.GREEN)
		_body.add_child(l)
		_live = func() -> void:
			l.text = "Kampania%s trwa jeszcze %s." % [" (%s)" % sim.world.regions[sim.campaign_region].name if sim.campaign_region >= 0 else "", S.time_text(sim.campaign_until - sim.time_s)]
			if sim.time_s >= sim.campaign_until:
				ads()
		_live.call()
	else:
		if sim.unlocked.size() > 1:
			_body.add_child(S.label("Tylko w jednym obszarze", 21, S.CYAN, S.F_SEMI))
			_body.add_child(S.wrap("Większość nowych zgłoszeń przyjdzie stamtąd, a czekać może o %d chętnych więcej. Cena: %s." % [B.LOCAL_EXTRA, B.money_text(sim.campaign_cost(0))], 20, S.MUTED))
			for i in sim.unlocked:
				var r: int = i
				var have := int(sim.region_units.get(r, 0))
				var v := VBoxContainer.new()
				v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				v.add_theme_constant_override("separation", -2)
				v.add_child(S.label(sim.world.regions[r].name, 20, S.TEXT, S.F_SEMI))
				v.add_child(S.label("klienci: %d" % have if have >= sim.region_goal(r) else "do celu gry: %d z %d" % [have, sim.region_goal(r)], 18, S.MUTED if have >= sim.region_goal(r) else S.AMBER))
				var go := S.button("Reklamuj", func() -> void:
					if sim.start_campaign(r):
						game.play("coin")
					ads(), 56)
				go.disabled = sim.money < sim.campaign_cost(r) or not sim.has_network(r)
				_body.add_child(S.row([v, go]))
		_footer([_primary(("Cała sieć za %s" if sim.unlocked.size() > 1 else "Uruchom za %s") % B.money_text(cost), func() -> void:
			if sim.start_campaign():
				game.play("coin")
			ads(), sim.money >= cost)])


func regions() -> void:
	_open("regions", "Obszary", "map")
	for i in sim.world.regions.size():
		var r: Dictionary = sim.world.regions[i]
		var index: int = i
		var own: bool = i in sim.unlocked
		var v := VBoxContainer.new()
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		v.add_theme_constant_override("separation", -2)
		v.add_child(S.label(r.name, 21, S.TEXT, S.F_SEMI))
		v.add_child(S.label("klienci: %d z %d" % [sim.region_units.get(i, 0), r.units] if own else "%d lokali" % r.units, 18, S.MUTED))
		var go := S.button("Pokaż", func() -> void: game.fly_to(r.center, 1.1), 56)
		if own:
			_body.add_child(S.row([S.icon("check", 26, S.GREEN), v, go]))
		else:
			_body.add_child(S.row([S.icon("lock", 26, S.AMBER), v, go, _primary(B.money_text(r.cost), func() -> void:
				if sim.unlock_region(index):
					game.play("level")
					game.fly_to(r.center, 1.4)
				regions(), sim.money >= r.cost)]))


func stats() -> void:
	_open("stats", "Statystyki", "stats")
	var stars: float = sim.reviews.average()
	var free: int = sim.skills.points(sim.level)
	var tabs := [S.button("Zasięg", coverage, 60), S.button("Opinie" + (" %s" % ("%.1f" % stars).replace(".", ",") if stars > 0.0 else ""), reviews, 60), S.button("Rozwój" + (" (%d)" % free if free > 0 else ""), skills, 60)]
	for b in tabs:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_child(S.row(tabs, 8))
	var g: RefCounted = sim.graph
	var km := [0.0, 0.0]
	for e in g.edges.values():
		km[e.medium] += e.length / 1000.0
	var plans := [0, 0, 0, 0]
	var big := [0, 0.0]
	for s in sim.subscribers.values():
		if s.has("big"):
			big[0] += 1
			big[1] += sim.price_of(s)
		else:
			plans[s.plan] += s.units
	_line("Przychód", B.money_text(sim.income_month) + " / mies.", S.GREEN)
	_line("Koszty", B.money_text(sim.upkeep_month) + " / mies.")
	if sim.serve_month >= 1.0:
		_line("   w tym obsługa i łącze (%d%%)" % roundi(sim.serve_share() * 100.0), B.money_text(sim.serve_month) + " / mies.", S.MUTED)
	if sim.rival.active:
		var all := 0
		for r in sim.unlocked:
			all += sim.region_buildings(r)
		_line("Twój udział w budynkach", "%d%%" % roundi(100.0 * sim.subscribers.size() / maxf(1.0, all)), S.CYAN)
		_line("Udział firmy %s" % Rival.NAME, "%d%%" % roundi(100.0 * sim.rival.homes.size() / maxf(1.0, all)), Color("e08bd0"))
		_line("Podebrani / odzyskani", "%d / %d" % [sim.rival.taken, sim.rival.won])
	_line("Zarobiono łącznie", B.money_text(sim.stats.earned))
	_line("Linie na słupach", "%.2f km" % km[0])
	_line("Linie w ziemi", "%.2f km" % km[1])
	_line("Mufy / POP", "%d / %d" % [sim.count_nodes([2, 3]), sim.count_nodes([1])])
	if big[0] > 0:
		_line("Duzi klienci: %d" % big[0], B.money_text(big[1]) + " / mies.", S.GREEN)
	for i in 4:
		if plans[i] > 0:
			_line("Pakiet " + B.PLANS[i].name, str(plans[i]))
	_line("Awarie / naprawy", "%d / %d" % [sim.stats.outages, sim.stats.repairs])
	_line("Utraceni klienci", str(sim.stats.lost))
	for k in ["tv", "tel"]:
		if sim.services.owned[k]:
			var t: Dictionary = sim.services.totals(k, sim.subscribers)
			_line(B.SERVICES[k].name, "%d, %s / mies." % [t.units[0] + t.units[1] + t.units[2], B.money_text(t.income)])
	_line("Cel gry: zaliczone obszary", "%d z %d" % [sim.covered_regions(), sim.world.regions.size()], S.CYAN)
	for r in sim.unlocked:
		var have := int(sim.region_units.get(r, 0))
		if have < sim.region_goal(r):
			_line("   " + sim.world.regions[r].name, "%d z %d klientów" % [have, sim.region_goal(r)], S.MUTED)
	var foot: Array = [_primary("Osiągnięcia: %d z %d" % [sim.achievements.done.size(), Achievements.LIST.size()], achievements)]
	foot.push_front(S.button("Historia firmy", history, 68))
	_footer(foot)


# --- mapa zasiegu ---

func coverage() -> void:
	_open("coverage", "Mapa zasięgu", "radar", false, 440)
	var c: Dictionary = game.coverage()
	for x in [["Da się podłączyć", 2, Color("35c75a")], ["Słaby sygnał albo brak portu", 1, Color("f5b82e")], ["Poza zasięgiem", 0, Color("e0423c")]]:
		_line(x[0], str(c.count[x[1]]), x[2])
	_line("Twoje budynki", str(c.own), S.CYAN)
	if c.regions.size() > 1:
		_body.add_child(S.label("Do podłączenia w obszarach", 21, S.CYAN, S.F_BOLD))
		for r in c.regions:
			_line(sim.world.regions[r].name, "%d z %d" % [c.regions[r][2], c.regions[r][0] + c.regions[r][1] + c.regions[r][2]])
	_body.add_child(S.wrap("Dom jest w zasięgu, gdy najdalej ok. %d m od niego wisi mufa z wolnym portem i mocnym sygnałem. Mapę możesz przesuwać." % roundi(B.MAX_DROP_M / 1.25), 19))
	_footer([S.button("Wróć", stats, 64)])


# --- opinie ---

func _stars(n: int, px := 22) -> HBoxContainer:
	return S.row(range(5).map(func(i: int) -> Control: return S.icon("star", px, S.AMBER if i < n else Color(S.MUTED, 0.3))), 2)


## Duzy przycisk z kilkoma liniami tresci.
func _tile(height: int, items: Array, cb: Callable) -> Button:
	var b := S.button("", cb, height)
	var v := VBoxContainer.new()
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	v.offset_left = 12
	v.offset_right = -11
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 0)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for x in items:
		x.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(x)
	b.add_child(v)
	return b


func reviews() -> void:
	_open("reviews", "Opinie klientów", "smile", false, 540)
	var list: Array = sim.reviews.list
	if list.is_empty():
		_body.add_child(S.wrap("Pierwsze opinie pojawią się, gdy klienci chwilę poużywają internetu."))
	else:
		var avg: float = sim.reviews.average()
		_body.add_child(S.row([S.label(("%.1f" % avg).replace(".", ","), 40, S.AMBER, S.F_BOLD), _stars(roundi(avg), 30), S.spacer(), S.label("%d ostatnich" % mini(list.size(), 30), 19, S.MUTED)], 12))
	for r in list:
		_body.add_child(_tile(118, [
			S.row([S.label(r.who, 20, S.TEXT, S.F_SEMI), S.spacer(), _stars(r.stars, 19)], 8), S.wrap(r.text, 19, Color(S.TEXT, 0.85)),
			S.label("%s, miesiąc %d" % [r.place, r.m] if r.place != "" else "Miesiąc %d" % r.m, 17, S.MUTED)], func() -> void:
				if sim.world.clients.has(r.id):
					game.play("tap")
					game.fly_to(sim.world.clients[r.id].pos, 3.0)))
	_footer([S.button("Wróć", stats, 64)])


# --- drzewko rozwoju ---

func skills() -> void:
	_open("skills", "Rozwój firmy", "tree", true, 1180)
	var k: RefCounted = sim.skills
	var free: int = k.points(sim.level)
	_body.add_child(S.row([S.label("Punkty do wydania: %d" % free, 24, S.AMBER if free > 0 else S.MUTED, S.F_BOLD), S.spacer(),
		S.label("Punkt za każdy poziom od 3. Masz poziom %d." % sim.level, 19, S.MUTED)]))
	var cols := S.row([], 12)
	for id in k.TREE:
		var br: Dictionary = k.TREE[id]
		var v := VBoxContainer.new()
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		v.add_theme_constant_override("separation", 6)
		v.add_child(S.row([S.icon(br.icon, 28, S.CYAN), S.label(br.name, 23, S.TEXT, S.F_BOLD)], 9))
		for i in br.items:
			var own: bool = k.has(i[0])
			var can: bool = k.can_take(i[0], sim.level)
			var dim: bool = not own and k.next_in(id) != i[0]
			var b := _tile(88, [
				S.row([S.label(i[1], 20, Color(S.TEXT, 0.55) if dim else S.TEXT, S.F_SEMI), S.spacer(), S.icon("check" if own else "lock" if dim else "tree", 20, Color("8ff0b5") if own else S.MUTED if dim else S.AMBER)]),
				S.wrap(i[2], 18, Color(S.MUTED, 0.7) if dim else Color(S.TEXT, 0.82))], func() -> void:
					if k.take(i[0], sim):
						game.play("level")
						skills())
			b.custom_minimum_size.x = 268
			b.set_meta("skill", i[0])
			S.tint_button(b, Color("6b5312"))
			b.disabled = not can
			b.add_theme_stylebox_override("disabled", S.box(Color("1d5c3c") if own else Color("16202c"), 10, Color("3fa871") if own else S.LINE, 12))
			v.add_child(b)
		cols.add_child(v)
	_body.add_child(cols)
	var foot: Array = [S.button("Zamknij", close, 56)]
	if not k.owned.is_empty():
		var again := S.button("Zmień wybory  %s" % B.money_text(k.reset_cost()), func() -> void:
			if k.reset(sim):
				game.play("tap")
				skills(), 56)
		again.disabled = sim.money < k.reset_cost()
		foot.append(again)
	_footer(foot)


# --- wielka awaria ---

func disaster() -> void:
	var d: Dictionary = sim.disaster.current
	if d.is_empty():
		return
	_open("disaster", Disaster.TITLE[d.kind], d.kind, false, 560)
	var time := _line("Uderzy za" if d.phase == "warn" else "Czas na premię", "", S.AMBER)
	var phase: String = d.phase
	var left: int = d.ids.size()
	_live = func() -> void:
		var c: Dictionary = sim.disaster.current
		if c.is_empty():
			close()
			return
		if c.phase != phase or c.ids.size() != left:
			disaster()
			return
		time.text = S.time_text(c.until - sim.time_s) if c.until > sim.time_s else "minął"
	_live.call()
	if phase == "warn":
		_line("Okolica", sim.history.place_near(d.pos, sim.world))
		_body.add_child(S.wrap("Wiatr zerwie część kabli na słupach w zaznaczonym kole. Kable w ziemi przetrwają." if d.kind == "wind" else "Woda podmyje część linii w zaznaczonym kole, także tych w ziemi.", 21, S.TEXT))
		_body.add_child(S.wrap("Wolne ekipy serwisowe mogą pojechać tam już teraz i zacząć od razu po uderzeniu.", 20))
		var idle: int = sim.jobs.idle_count("service")
		_footer([S.button("Pokaż", func() -> void: game.fly_to(d.pos, 1.3), 68), _primary("Wyślij serwis (%d)" % idle if idle > 0 else "Brak wolnych ekip", func() -> void:
			sim.disaster.gather(sim)
			game.play("tap")
			disaster(), idle > 0)])
		return
	_body.add_child(S.wrap("Ty decydujesz, co ekipy naprawią najpierw. " + ("Gmina odda połowę kosztów napraw." if sim.mode == B.Mode.CALM else "Za naprawę przed czasem jest premia."), 20))
	var rows: Array = []
	for id in d.ids:
		if sim.incidents.active.has(id) and sim.graph.edges.has(sim.incidents.active[id].edge):
			rows.append([id, sim.disaster.who_waits(sim.incidents.active[id], sim)])
	rows.sort_custom(func(a: Array, b: Array) -> bool: return a[1][2] > b[1][2])
	var all := 0
	for r in rows:
		var id: int = r[0]
		var i: Dictionary = sim.incidents.active[id]
		var end: Dictionary = sim.graph.nodes[sim.graph.edges[i.edge].b]
		var who := S.label(r[1][0], 19, S.TEXT, S.F_SEMI)
		who.clip_text = true
		var info := _tile(66, [who, S.label("%s · %s" % [end.name if end.kind != B.Kind.CLIENT else "przyłącze", B.money_text(sim.incidents.repair_cost(i))], 17, S.MUTED)],
			func() -> void: game.fly_to(i.pos, 2.4))
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var act: Button
		if not i.dispatched:
			all += sim.incidents.repair_cost(i)
			act = S.button("Wyślij", func() -> void:
				if sim.incidents.dispatch(id):
					game.play("tap")
				disaster(), 66)
			S.tint_button(act, Color("e7a21f"), Color("1b1404"))
		elif sim.jobs.find("incident", id).get("active", false):
			act = S.button("W trakcie", func() -> void: pass, 66)
			act.disabled = true
		else:
			act = S.button("Najpierw", func() -> void:
				sim.jobs.hurry("incident", id)
				game.play("tap")
				disaster(), 66)
		act.custom_minimum_size.x = 132
		_body.add_child(S.row([info, act], 8))
	if all > 0:
		_footer([_primary("Wyślij wszystkie po kolei  %s" % B.money_text(all), func() -> void:
			for r in rows:
				if not sim.incidents.active.get(r[0], {}).get("dispatched", true) and not sim.incidents.dispatch(r[0]):
					break
			game.play("tap")
			disaster(), sim.money > 0)])


## Kronika: klienci i zarobek miesiac po miesiacu oraz wazne daty.
func history() -> void:
	var h: RefCounted = sim.history
	_open("history", "Historia firmy", "stats", true, 960)
	if h.months.size() < 2:
		_body.add_child(S.wrap("Wykresy pojawią się tutaj po dwóch pełnych miesiącach. Ważne daty zapisują się od razu.", 20))
	else:
		var row := S.row([], 24)
		for x in [["Klienci na koniec miesiąca", false, S.CYAN, func(m: Array) -> float: return m[1]], ["Zarobek w miesiącu, po kosztach", true, S.GREEN, func(m: Array) -> float: return m[2] - m[3]]]:
			var v := VBoxContainer.new()
			v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			v.add_child(S.label(x[0], 20, S.TEXT, S.F_SEMI))
			var c: Control = Chart.new()
			c.bars = x[1]
			c.color = x[2]
			c.points = h.months.map(func(m: Array) -> Array: return [m[0], x[3].call(m)])
			if x[1]:
				c.format = func(value: float) -> String: return B.money_text(value)
			v.add_child(c)
			row.add_child(v)
		_body.add_child(row)
		var b: Array = h.best()
		_line("Najlepszy miesiąc: %d" % b[0], B.money_text(b[2] - b[3]), S.GREEN)
	_body.add_child(S.label("Ważne daty", 23, S.CYAN, S.F_BOLD))
	if h.dates.is_empty():
		_body.add_child(S.wrap("Pierwsza data pojawi się, gdy podłączysz pierwszego klienta.", 20))
	for i in range(h.dates.size() - 1, -1, -1):
		var d: Array = h.dates[i]
		_body.add_child(S.row([S.label(d[2], 21, S.TEXT), S.spacer(), S.label("miesiąc %d" % d[0], 20, S.MUTED)]))
	var foot: Array = [S.button("Wróć", stats, 64)]
	if sim.finished_month > 0:
		foot.append(_primary("Podsumowanie", summary))
	_footer(foot)


const REPAIR_TEXT := {
	"measure": ["Gdzie jest przerwa?", "Miernik wysłał błysk światła w kabel. Przesuń kursor tam, gdzie sygnał spada do zera.", "Jedź na miejsce"],
	"drive": ["Jedziesz do awarii", "Czas w grze stoi, dopóki nie skończysz.", ""],
	"strip": ["Zdejmij osłonę", "Przeciągnij szczypce w prawo i odsłoń szklane włókno.", ""],
	"cut": ["Utnij prosto", "Stuknij, gdy ostrze stoi pionowo.", "Utnij"],
	"align": ["Zetknij włókna", "Przeciągnij prawe włókno do lewego.", "Dalej"],
	"arc": ["Spawaj łukiem", "Przytrzymaj przycisk. Puść, gdy wskaźnik jest w zielonym polu.", "Przytrzymaj łuk"],
	"done": ["Internet wrócił", "", "Gotowe"],
}


## Tryb montera. Narzedzie rysuje kroki, tu sa tytuly, przycisk i wynik.
func repair(length: float, cut_m: float, source: String) -> Control:
	_open("repair", "Naprawa kabla", "crew", false, 600)
	var title: Label = _panel.get_meta("outer").get_child(0).get_child(1)
	var text := S.wrap("", 20)
	text.custom_minimum_size.y = 54
	var tool := RepairTool.new()
	tool.setup(length, cut_m)
	tool.vibrate = game.config.vibration
	var b := _primary("", func() -> void: pass)
	for c in b.pressed.get_connections():
		b.pressed.disconnect(c.callable)
	for n in [text, tool, b]:
		_body.add_child(n)
	b.mouse_filter = Control.MOUSE_FILTER_STOP
	b.pressed.connect(func() -> void:
		if tool.step == "measure":
			game.repair_drive()
		elif tool.step == "done":
			close()
		else:
			tool.act())
	b.button_down.connect(func() -> void: tool.hold(true))
	b.button_up.connect(func() -> void: tool.hold(false))
	var show := func() -> void:
		var t: Array = REPAIR_TEXT[tool.step]
		title.text = t[0]
		text.text = tool.note if tool.note != "" else t[1]
		if tool.step == "measure" and tool.note == "":
			text.text += " Odległość liczymy od: %s." % source
		b.text = t[2]
		b.modulate.a = 1.0 if t[2] != "" else 0.0
		b.disabled = t[2] == ""
	tool.step_changed.connect(show)
	show.call()
	return tool


# --- zlecenia specjalne ---

func _order_text(o: Dictionary) -> String:
	match o.kind:
		"fete":
			var what: String = {"Stadion": "Na stadionie", "Park": "W parku", "Kościół": "Przy kościele", "Straż pożarna": "Przy remizie", "Dom kultury": "Przy domu kultury"}.get(o.place, "W okolicy")
			return "%s szykuje się koncert z transmisją. Potrzebne jest łącze na czas imprezy. Potem kabel zniknie, a część kosztów wróci." % what
		"bury":
			return "Gmina remontuje drogę i słupy muszą zniknąć. Przenieś linię %s do ziemi. Zapłata pokrywa koszt kopania." % o.place
		"help":
			return "%s ma zerwany kabel i nie ma wolnej ekipy. Wyślij serwis albo zespawaj go samodzielnie." % o.place
		"wifi":
			return "Gmina chce darmowego Wi-Fi dla mieszkańców. Poprowadź kabel i utrzymaj punkt przez %d miesiące. Okoliczni klienci będą zadowoleni." % int(B.ORDER_WIFI_MONTHS)
	return "%s chce drugiego kabla z innego miejsca, żeby jedna awaria nie odcięła internetu." % o.place


func order() -> void:
	var o: Dictionary = sim.orders.current
	if o.is_empty():
		return
	var id: int = o.id
	var shown: String = _order_step(o)
	_open("order", Orders.TYPES[o.kind].title, Orders.TYPES[o.kind].icon)
	_body.add_child(S.wrap(_order_text(o), 21, S.TEXT))
	var pay := _line("Zapłata z VAT", "", S.GREEN)
	if o.get("est", 0.0) > 0.0 and o.state != "on":
		_line("Szacowany koszt", "ok. " + B.money_text(o.est), S.AMBER)
	var left := _line("Zostało", "")
	if o.state == "offer":
		_line("Czas na wykonanie", S.time_text(o.total))
		_body.add_child(S.wrap("Po terminie dostaniesz połowę zapłaty." if sim.mode == B.Mode.CALM else "Po terminie nie ma zapłaty, a klienci będą mniej zadowoleni.", 20, S.MUTED if sim.mode == B.Mode.CALM else S.AMBER))
		_footer([S.button("Nie teraz", func() -> void:
			sim.orders.decline(sim)
			close(), 68), _primary("Biorę", func() -> void: game.take_order())])
	elif o.state == "on":
		var q := _line("Łącze działa", "")
		_body.add_child(S.wrap("Cała zapłata czeka, gdy łącze działa przez co najmniej %d%% czasu." % int(B.ORDER_GOAL * 100.0), 20))
		q.name = "quality"
	else:
		var give := S.button("Rezygnuję", func() -> void:
			sim.orders.resign(sim)
			close(), 68)
		match shown:
			"wait":
				_body.add_child(S.wrap("Ekipa już nad tym pracuje." if o.kind != "bury" else "Ekipa kopie. Stary kabel działa, dopóki nowy nie jest gotowy.", 20, S.AMBER))
				_footer([give])
			"help":
				_body.add_child(give)
				_footer([S.button("Napraw samodzielnie", func() -> void: game.repair_order(), 68), _primary("Wyślij ekipę", func() -> void: game.send_order_crew())])
			_:
				_footer([give, _primary("Zmień na ziemny" if o.kind == "bury" else "Poprowadź kabel", func() -> void: game.do_order())])
	_live = func() -> void:
		var c: Dictionary = sim.orders.current
		if c.is_empty() or c.id != id:
			close()
			return
		if _order_step(c) != shown:
			order()
			return
		pay.text = B.money_text(Orders.gross(c))
		left.text = S.time_text(c.until - sim.time_s)
		left.add_theme_color_override("font_color", S.RED if c.late else S.TEXT)
		var ql := _body.find_child("quality", true, false) as Label
		if ql != null:
			ql.text = "%d%%" % int(sim.orders.quality() * 100.0)
			ql.add_theme_color_override("font_color", S.GREEN if sim.orders.quality() >= B.ORDER_GOAL else S.RED)
	_live.call()


## Na jakim etapie jest zlecenie: od tego zalezy, jakie przyciski pokazac.
func _order_step(o: Dictionary) -> String:
	if o.state != "work":
		return o.state
	match o.kind:
		"help":
			return "wait" if o.sent else "help"
		"bury":
			return "wait" if sim.graph.edges.values().any(func(e: Dictionary) -> bool: return e.replaces == o.edge) else "do"
		"backup":
			return "wait" if sim.subscribers.has(o.client) and sim.graph.inputs_used(sim.subscribers[o.client].node) > 1 else "do"
	return "wait" if o.node != 0 else "do"


func event() -> void:
	var e: Dictionary = sim.events.current
	if e.is_empty():
		return
	var t: Dictionary = LocalEvents.TYPES[e.type]
	_open("event", t.title, "party")
	_body.add_child(S.wrap(t.text, 21, S.TEXT))
	_line("Klienci w okolicy", str(e.units))
	_line("Ruch w sieci", "+%d%%" % roundi((t.boost - 1.0) * 100.0), S.AMBER)
	_line("Premia", B.money_text(sim.events.reward_for(e.units)), S.GREEN)
	var when := _line("Start za", "")
	var quality := _line("Jakość", "", S.GREEN)
	_body.add_child(S.wrap("Premia czeka, jeśli jakość do końca wyniesie co najmniej %d%%. Psują ją awarie i przeciążony HUB." % int(B.EVENT_GOAL * 100), 20))
	var hubs := {}
	for id in e.nodes:
		var h: int = sim.graph.root_of(id)
		if h != 0:
			hubs[h] = float(hubs.get(h, 0.0)) + sim.graph.nodes[id].load
	for h in hubs:
		var n: Dictionary = sim.graph.nodes[h]
		var need: float = n.load + (hubs[h] * (t.boost - 1.0) if e.phase == "soon" else 0.0)
		var cap: float = sim.graph.capacity_gbps(n)
		_line("%s w szczycie" % n.name, "ok. %s z %s" % [B.bandwidth_text(need), B.bandwidth_text(cap)], S.GREEN if need <= cap else S.RED)
	_live = func() -> void:
		var c: Dictionary = sim.events.current
		if c.is_empty():
			close()
			return
		when.get_parent().get_child(0).text = "Start za" if c.phase == "soon" else "Koniec za"
		when.text = S.time_text((c.starts if c.phase == "soon" else c.ends) - sim.time_s)
		quality.text = "%d%%" % int(sim.events.quality() * 100.0)
		quality.add_theme_color_override("font_color", S.GREEN if sim.events.quality() >= B.EVENT_GOAL else S.RED)
	_live.call()


func settings() -> void:
	_open("settings", "Ustawienia", "gear", true, 640)
	var c: Dictionary = game.config
	_toggle("Płynność", ["120 kl./s", "60 kl./s", "30 kl./s"], maxi(0, [120, 60, 30].find(int(c.fps))), func(i: int) -> void: game.set_option("fps", [120, 60, 30][i]))
	_body.add_child(S.wrap("Najpłynniej jest przy 120, ale szybciej ubywa baterii. 30 oszczędza ją najbardziej.", 18))
	_volume("Muzyka", "music_vol")
	_volume("Dźwięki", "sound_vol")
	_toggle("Wibracja przy awarii", ["Włączona", "Wyłączona"], 0 if c.vibration else 1, func(i: int) -> void: game.set_option("vibration", i == 0))
	_toggle("Noc na mapie", ["Włączona", "Wyłączona"], 0 if c.night else 1, func(i: int) -> void: game.set_option("night", i == 0))
	_toggle("Auta, pociąg i dym", ["Włączone", "Wyłączone"], 0 if c.life else 1, func(i: int) -> void: game.set_option("life", i == 0))
	_toggle("Drzemka", ["Włączona", "Wyłączona"], 0 if c.nap else 1, func(i: int) -> void: game.set_option("nap", i == 0))
	_body.add_child(S.wrap("Po 3 minutach bez dotykania gra zwalnia do 30 kl./s, a po 10 sama się zatrzymuje i ekran może zgasnąć.", 18))
	_line("Wersja gry", game.version_text())
	var log_row := S.row([S.wrap("Dziennik techniczny: płynność, pamięć i błędy. Pomaga poprawiać grę, nic nie wysyła się samo.", 18), S.button("Kopiuj dziennik", game.copy_diary, 56)], 12)
	_body.add_child(log_row)
	_body.add_child(S.wrap("Mapa: %s. Dane uproszczone. Właściciele działek, decyzje i firmy w grze są zmyślone." % sim.world.attribution, 18))
	_footer([S.button("Nowa gra", confirm_new, 64), S.button("Przenieś zapis", transfer, 64), S.button("Co nowego?", func() -> void: news(game.changelog()), 64), _primary("Gotowe", close)])


func _volume(title: String, key: String) -> void:
	var s := HSlider.new()
	s.min_value = 0.0
	s.max_value = 1.0
	s.step = 0.05
	s.value = game.config[key]
	s.custom_minimum_size = Vector2(300, 56)
	s.name = key
	S.style_slider(s)
	var text := func(v: float) -> String: return "%d%%" % roundi(v * 100.0) if v >= 0.01 else "wył."
	var now := S.label(text.call(s.value), 21, S.TEXT, S.F_SEMI)
	now.custom_minimum_size.x = 62
	now.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	s.value_changed.connect(func(v: float) -> void:
		now.text = text.call(v)
		game.set_option(key, v)
		if key == "sound_vol":
			game.play("tap"))
	_body.add_child(S.row([S.label(title, 22), S.spacer(), s, now], 12))


func _toggle(title: String, names: Array, now: int, cb: Callable) -> void:
	var items: Array = [S.label(title, 22), S.spacer()]
	for i in names.size():
		var idx: int = i
		var b := S.button(names[i], func() -> void:
			cb.call(idx)
			settings(), 56)
		if i == now:
			S.tint_button(b, Color("1f7f97"))
		items.append(b)
	_body.add_child(S.row(items))


func transfer(note := "") -> void:
	_open("transfer", "Przenieś zapis", "reroute", true, 660)
	_body.add_child(S.wrap("W starej aplikacji dotknij „Kopiuj zapis”. Potem otwórz nową na tym samym telefonie i dotknij „Wklej zapis”.", 21, S.TEXT))
	if note != "":
		_body.add_child(S.wrap(note, 21, S.AMBER))
	var row: Array = []
	if game.save.exists() or game.playing:
		row.append(S.button("Kopiuj zapis", game.copy_save, 68))
	row.append(_primary("Wklej zapis", game.paste_save))
	_footer(row)


func confirm_paste(company: String, code: String) -> void:
	_open("transfer", "Zastąpić obecną grę?", "alert", true, 600)
	_body.add_child(S.wrap("Wczytam firmę %s. Obecny zapis w tej aplikacji zostanie usunięty i nie da się go odzyskać." % company, 22, S.TEXT))
	_footer([S.button("Wróć", close, 68), S.tint_button(S.button("Zastąp", func() -> void: game.apply_save(code), 68), Color("a5302f"))])


func confirm_new() -> void:
	_open("confirm", "Zacząć od nowa?", "alert", true, 560)
	_body.add_child(S.wrap("Obecna sieć i zapis zostaną usunięte. Tego nie da się cofnąć.", 22, S.TEXT))
	_footer([S.button("Wróć do gry", close, 68), S.tint_button(S.button("Usuń i zacznij od nowa", game.new_game, 68), Color("a5302f"))])


func bankrupt() -> void:
	_open("over", "Bankructwo", "alert", true, 560, false)
	_body.add_child(S.wrap("Bank zamknął firmę po trzech miesiącach długu. Twoja sieć obsługiwała %d klientów przez %d miesięcy." % [sim.client_units, sim.month()], 22, S.TEXT))
	_footer([_primary("Zacznij od nowa", game.new_game)])


## Wybor gry Autopilota. Ma osobny zapis.
func pilot() -> void:
	game.load_learner()
	_open("pilot", "Autopilot", "tree", true, 700, true)
	_body.add_child(S.wrap("Komputer zagra sam, na tych samych zasadach co Ty. Zobaczysz, co robi i dlaczego, i w każdej chwili przejmiesz grę. Ma osobny zapis, Twoja gra zostaje bez zmian.", 20, S.TEXT))
	if FileAccess.file_exists(game.PILOT_SAVE):
		_body.add_child(_primary("Kontynuuj grę Autopilota", func() -> void: game.begin_pilot(-1)))
		_body.add_child(S.label("Albo nowa (kasuje poprzednią grę Autopilota)", 19, S.MUTED))
	var modes: Array = []
	for m in [[B.Mode.CALM, "Tryb spokojny"], [B.Mode.HARD, "Tryb trudny"]]:
		var mode: int = m[0]
		var b := S.button(m[1], func() -> void: game.begin_pilot(mode), 66)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		modes.append(b)
	_body.add_child(S.row(modes))
	var tries: bool = game.config.pilot_try
	_body.add_child(S.button("W nowej grze: próbuje nowych ustawień" if tries else "W nowej grze: gra najlepiej, jak umie", func() -> void:
		game.set_option("pilot_try", not tries)
		pilot(), 56))
	_body.add_child(S.button("Trening w tle", training, 60))


## Trening: kilka gier naraz bez grafiki. Okno pokazuje postep kazdej z nich.
func training() -> void:
	game.load_learner()
	_open("training", "Trening Autopilota", "tree", true, 860, true)
	if not game.training():
		_body.add_child(S.wrap("Komputer rozegra wiele gier naraz, bez grafiki. W każdej zmienia kilka ustawień i zostawia te, z którymi firma jest po %d miesiącach warta najwięcej. Im dłużej trwa, tym lepszy wynik, możesz zostawić na noc." % game.Learner.JUDGE_MONTH, 20, S.TEXT))
		_body.add_child(S.wrap("Wartość firmy to gotówka, kupione obszary i roczny zysk. Pracuje procesor. Wyłącz usypianie komputera i nie zamykaj gry.", 19))
		var many: int = game.train_many()
		var less := S.button("−", func() -> void:
			game.set_option("train_many", maxi(1, many - 1))
			training(), 50)
		var more := S.button("+", func() -> void:
			game.set_option("train_many", mini(game.Trainer.most(), many + 1))
			training(), 50)
		for b in [less, more]:
			b.custom_minimum_size.x = 70
		_body.add_child(S.row([S.label("Gier naraz: %d (najwięcej %d)" % [many, game.Trainer.most()], 21, S.TEXT, S.F_SEMI), S.spacer(), less, more], 8))
	var modes: Array = [game.trainer.mode] if game.training() else [B.Mode.CALM, B.Mode.HARD]
	for m in modes:
		var d: Dictionary = game.learner.mode_data(m)
		_body.add_child(S.label("Tryb trudny" if m == B.Mode.HARD else "Tryb spokojny", 22, S.CYAN, S.F_BOLD))
		var games := _line("Rozegrane gry", str(int(d.games)))
		var worth := _line("Najlepszy zestaw, średnia wartość firmy", "")
		var gain := _line("Lepiej niż na początku nauki", "", S.GREEN)
		var change := S.wrap("", 19)
		_body.add_child(change)
		var show := func() -> void:
			var best: Dictionary = game.learner.best(m)
			games.text = str(int(game.learner.mode_data(m).games))
			worth.text = B.money_text(game.learner.mean(best)) if not best.scores.is_empty() else "jeszcze nie wiadomo"
			gain.text = "%+d%%" % game.learner.gain(m) if best.id != 0 and not best.scores.is_empty() else "na razie najlepsze są startowe"
			change.text = "Ostatnia zmiana w najlepszym: %s." % best.change if best.id != 0 else ""
		show.call()
		if game.training():
			_training_rows(show)
	if game.training():
		_footer([S.button("Kopiuj wyniki", game.copy_results, 60), S.button("Zatrzymaj trening", func() -> void:
			game.trainer.stop()
			training(), 60)])
	else:
		_footer([S.button("Wróć", pilot, 60), S.button("Kopiuj wyniki", game.copy_results, 60),
			S.button("Trenuj spokojny", func() -> void: _train(B.Mode.CALM), 60), S.button("Trenuj trudny", func() -> void: _train(B.Mode.HARD), 60)])


func _train(mode: int) -> void:
	if not game.can_train():
		game.hud.toast("Do treningu pobierz nowy plik FiberGrid.exe z GitHuba.", "warn")
		return
	if not game.start_training(mode):
		game.hud.toast("Nie udało się uruchomić treningu.", "bad")
	training()


func _training_rows(show: Callable) -> void:
	var time := _line("Czas treningu", "")
	var rows: Array = []
	for w in game.trainer.workers:
		var bar := S.bar(0.0, S.CYAN, 10)
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var pct := S.label("0%", 18, S.TEXT, S.F_SEMI)
		pct.custom_minimum_size.x = 52
		var what := S.label("", 17, S.MUTED)
		what.clip_text = true
		what.custom_minimum_size.x = 440
		_body.add_child(S.row([pct, bar, what], 10))
		rows.append([w, bar, pct, what])
	_live = func() -> void:
		if not game.training():
			return
		show.call()
		time.text = "%s, w tym treningu gier: %d" % [S.time_text((Time.get_ticks_msec() - game.trainer.started_ms) / 1000.0), game.trainer.done]
		for r in rows:
			var x: Dictionary = game.trainer.workers.get(r[0], {})
			if x.is_empty():
				continue
			r[1].value = x.progress
			r[2].text = "%d%%" % int(x.progress * 100.0)
			r[3].text = x.change
	_live.call()


func start(has_save: bool, note: String) -> void:
	_open("start", "FiberGrid", "cable", true, 700, false)
	_body.add_child(S.wrap("Zbuduj sieć światłowodową od Skołyszyna aż po Jasło.", 23, S.TEXT))
	if has_save:
		_body.add_child(_primary("Kontynuuj", func() -> void: game.begin(-1, "")))
		_body.add_child(S.label("Albo nowa gra (kasuje obecny zapis)", 19, S.MUTED))
	var name_edit := LineEdit.new()
	name_edit.placeholder_text = "Nazwa Twojej firmy"
	name_edit.max_length = 18
	name_edit.custom_minimum_size.y = 58
	_body.add_child(name_edit)
	var modes: Array = []
	for m in [[B.Mode.CALM, "Tryb spokojny", "60 000 zł na start, bez przegranej"], [B.Mode.HARD, "Tryb trudny", "35 000 zł na start, bankructwo i konkurencja"]]:
		var mode: int = m[0]
		var b := S.button("", func() -> void: game.begin(mode, name_edit.text), 92)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var v := VBoxContainer.new()
		v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		v.alignment = BoxContainer.ALIGNMENT_CENTER
		v.mouse_filter = Control.MOUSE_FILTER_IGNORE
		for l in [S.label(m[1], 24, S.TEXT, S.F_BOLD), S.label(m[2], 18, S.MUTED)]:
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			v.add_child(l)
		b.add_child(v)
		modes.append(b)
	_body.add_child(S.row(modes))
	if not has_save:
		_body.add_child(S.button("Mam zapis z innej wersji", transfer, 56))
	if game.on_computer():
		_body.add_child(S.button("Autopilot: patrz, jak gra komputer", pilot, 60))
	_body.add_child(S.wrap(note, 17))
