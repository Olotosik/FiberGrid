extends Control
## Staly interfejs: gorny pasek, zadanie, lista awarii, pasek narzedzi i komunikaty.

const S := preload("res://ui/style.gd")
const B := preload("res://core/balance.gd")
const Incidents := preload("res://core/incident_manager.gd")
const LocalEvents := preload("res://core/local_events.gd")
const Disaster := preload("res://core/disaster.gd")
const Orders := preload("res://core/orders.gd")

signal tool_picked(tool: String)
signal menu_picked(menu: String)
signal speed_picked(speed: float)
signal incident_picked(id: int)
signal event_picked
signal order_picked
signal mission_picked

const TOOLS := [
	["hub", "hub", "HUB"], ["cable", "cable", "Kabel"], ["mufa", "mufa", "Mufa"], ["pole", "pole", "Słup"], ["pop", "pop", "POP"],
]
const MENUS := [["crews", "crew", "Ekipy"], ["services", "tv", "Usługi"], ["ads", "ads", "Reklama"], ["consents", "consent", "Zgody"], ["regions", "map", "Obszary"], ["stats", "stats", "Statystyki"]]
const WEATHER := {"clear": "Pogodnie", "rain": "Deszcz", "storm": "Wichura", "snow": "Śnieg", "blizzard": "Śnieżyca"}

var sim: RefCounted
var speed := 1.0
var _w: Dictionary = {}
var _tools: Dictionary = {}
var _menus: Dictionary = {}
var _storm: Button
var _points: Button
var _alerts := VBoxContainer.new()
var _toasts := VBoxContainer.new()
var _hint: PanelContainer
var _acc := 1.0
var _alert_key := ""
var _event: Button
var _order: Button
var _money := 0.0


func setup(simulation: RefCounted, safe: Vector4) -> void:
	sim = simulation
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_top(safe)
	_build_left(safe)
	_build_bottom()
	_build_toasts()
	refresh()


func _stat(key: String, icon_name: String, color: Color, sub: String) -> Control:
	var value := S.label("", 23, S.TEXT, S.F_BOLD)
	var small := S.label(sub, 16, S.MUTED)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", -4)
	v.add_child(value)
	v.add_child(small)
	_w[key] = value
	_w[key + "_sub"] = small
	return S.row([S.icon(icon_name, 34, color), v], 8)


func _build_top(safe: Vector4) -> void:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", S.box(Color(S.NAVY, 0.96), 0, Color.TRANSPARENT, 8))
	p.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	p.offset_bottom = 74
	add_child(p)
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", int(safe.x) + 10)
	m.add_theme_constant_override("margin_right", int(safe.z) + 6)
	p.add_child(m)
	var name_box := VBoxContainer.new()
	name_box.add_theme_constant_override("separation", 0)
	_w.company = S.label("", 23, S.TEXT, S.F_BOLD)
	_w.company.clip_text = true
	_w.company.custom_minimum_size = Vector2(170, 0)
	_w.level = S.label("", 17, S.MUTED)
	_w.xp = S.bar(0.0, Color("9d7bff"), 8)
	_w.xp.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_w.xp.custom_minimum_size.x = 96
	name_box.add_child(_w.company)
	name_box.add_child(S.row([_w.level, _w.xp], 8))
	var h := S.row([
		name_box, _stat("money", "money", S.GREEN, ""), _stat("clients", "people", S.CYAN, "klienci"),
		_stat("load", "speed", S.CYAN, "obciążenie"), _stat("sat", "smile", S.AMBER, "zadowolenie"), S.spacer(),
		_stat("date", "sun", S.AMBER, ""),
	], 14)
	m.add_child(h)
	var speeds := S.row([], 6)
	for s in [["pause", 0.0], ["play", 1.0], ["fast", 2.0]]:
		var b := _icon_button(s[0], func() -> void: speed_picked.emit(s[1]))
		_w["speed%d" % int(s[1])] = b
		speeds.add_child(b)
	h.add_child(speeds)
	h.add_child(_icon_button("help", func() -> void: menu_picked.emit("guide")))
	h.add_child(_icon_button("gear", func() -> void: menu_picked.emit("settings")))


func _icon_button(icon_name: String, cb: Callable) -> Button:
	var b := S.button("", cb, 58)
	b.custom_minimum_size.x = 60
	var i := S.icon(icon_name, 30)
	i.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for s in ["left", "top"]:
		i.set("offset_" + s, 13)
	for s in ["right", "bottom"]:
		i.set("offset_" + s, -13)
	b.add_child(i)
	return b


func _build_left(safe: Vector4) -> void:
	var v := VBoxContainer.new()
	v.position = Vector2(safe.x + 14, 88)
	v.custom_minimum_size.x = 300
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(v)
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", S.box(Color(S.NAVY, 0.92), 12, S.LINE, 11))
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	p.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT and not e.pressed:
			mission_picked.emit())
	var inner := VBoxContainer.new()
	inner.add_theme_constant_override("separation", 5)
	_w.mission = S.wrap("", 20, S.TEXT)
	_w.mission_bar = S.bar(0.0, S.CYAN, 9)
	_w.mission_sub = S.label("", 17, S.MUTED)
	inner.add_child(S.row([S.icon("task", 24, S.CYAN), S.label("Zadanie", 18, S.CYAN, S.F_BOLD), S.spacer(), _w.mission_sub], 7))
	inner.add_child(_w.mission)
	inner.add_child(_w.mission_bar)
	_w.mission_how = S.label("Dotknij: jak to zrobić?", 17, S.CYAN, S.F_SEMI)
	inner.add_child(_w.mission_how)
	for c in inner.find_children("*", "Control", true, false):
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(inner)
	_w.mission_panel = p
	v.add_child(p)
	_event = S.button("", func() -> void: event_picked.emit(), 66)
	S.tint_button(_event, Color("4d3475"))
	_event.custom_minimum_size.x = 300
	_event.visible = false
	var ev := VBoxContainer.new()
	ev.add_theme_constant_override("separation", -3)
	ev.alignment = BoxContainer.ALIGNMENT_CENTER
	ev.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_w.event = S.label("", 19, S.TEXT, S.F_SEMI)
	_w.event_sub = S.label("", 17, Color("dcc8ff"))
	ev.add_child(_w.event)
	ev.add_child(_w.event_sub)
	var er := S.row([S.icon("party", 28, Color("d9b8ff")), ev], 9)
	er.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	er.offset_left = 11
	er.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_event.add_child(er)
	v.add_child(_event)
	_order = S.button("", func() -> void: order_picked.emit(), 66)
	S.tint_button(_order, Color("1a5c4b"))
	_order.custom_minimum_size.x = 300
	_order.visible = false
	var ov := VBoxContainer.new()
	ov.add_theme_constant_override("separation", -3)
	ov.alignment = BoxContainer.ALIGNMENT_CENTER
	ov.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_w.order = S.label("", 19, S.TEXT, S.F_SEMI)
	_w.order_sub = S.label("", 17, Color("b9f5de"))
	ov.add_child(_w.order)
	ov.add_child(_w.order_sub)
	_w.order_icon = S.icon("task", 28, Color("8ff0cf"))
	var orow := S.row([_w.order_icon, ov], 9)
	orow.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	orow.offset_left = 11
	orow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_order.add_child(orow)
	v.add_child(_order)
	_storm = _card(Color("7a2f2a"), Color("ffd0c4"), "disaster")
	v.add_child(_storm)
	_points = _card(Color("6b5312"), Color("ffe9a8"), "skills")
	_points.get_meta("icon").icon = "tree"
	v.add_child(_points)
	_alerts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(_alerts)


## Karta po lewej: ikona, tytul i linijka pod nim. Dotkniecie otwiera okno.
func _card(bg: Color, soft: Color, menu: String) -> Button:
	var b := S.button("", func() -> void: menu_picked.emit(menu), 66)
	S.tint_button(b, bg)
	b.custom_minimum_size.x = 300
	b.visible = false
	var t := VBoxContainer.new()
	t.add_theme_constant_override("separation", -3)
	t.alignment = BoxContainer.ALIGNMENT_CENTER
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var title := S.label("", 19, S.TEXT, S.F_SEMI)
	var sub := S.label("", 17, soft)
	t.add_child(title)
	t.add_child(sub)
	var i := S.icon("wind", 28, soft)
	var r := S.row([i, t], 9)
	r.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	r.offset_left = 11
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(r)
	b.set_meta("title", title)
	b.set_meta("sub", sub)
	b.set_meta("icon", i)
	return b


func _build_bottom() -> void:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", S.box(Color(S.NAVY, 0.95), 16, S.LINE, 9))
	p.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	p.grow_horizontal = Control.GROW_DIRECTION_BOTH
	p.grow_vertical = Control.GROW_DIRECTION_BEGIN
	p.offset_bottom = -10
	add_child(p)
	_w.toolbar = p
	var h := S.row([], 7)
	p.add_child(h)
	for t in TOOLS:
		var b := _tool_button(t[1], t[2], func() -> void: tool_picked.emit(t[0]))
		_tools[t[0]] = b
		h.add_child(b)
	var sep := VSeparator.new()
	h.add_child(sep)
	for t in MENUS:
		var b := _tool_button(t[1], t[2], func() -> void: menu_picked.emit(t[0]))
		_menus[t[0]] = b
		h.add_child(b)


func _tool_button(icon_name: String, title: String, cb: Callable) -> Button:
	var b := S.button("", cb, 88)
	b.custom_minimum_size.x = 112
	var v := VBoxContainer.new()
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 1)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var i := S.icon(icon_name, 32, S.CYAN)
	i.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var l := S.label(title, 17, S.TEXT, S.F_SEMI)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var c := S.label("", 16, Color("8fe3a3"), S.F_SEMI)
	c.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	for n in [i, l, c]:
		v.add_child(n)
	b.add_child(v)
	b.set_meta("cost", c)
	b.set_meta("icon", i)
	return b


func _build_toasts() -> void:
	# Miedzy karta zadania a karta po prawej, zeby nic sie nie zaslanialo.
	_toasts.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_toasts.offset_left = 330
	_toasts.offset_right = -530
	_toasts.offset_top = 88
	_toasts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_toasts)
	_hint = PanelContainer.new()
	_hint.add_theme_stylebox_override("panel", S.box(Color(S.NAVY, 0.94), 12, S.CYAN, 10))
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_w.hint = S.label("", 21, S.TEXT, S.F_SEMI)
	_hint.add_child(_w.hint)
	_hint.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_hint.visible = false
	_toasts.add_child(_hint)


func hint(text: String) -> void:
	_w.hint.text = text
	_hint.visible = text != ""


func toast(text: String, tone := "info") -> void:
	for c in _toasts.get_children():
		if c != _hint and c.get_meta("text", "") == text and not c.is_queued_for_deletion():
			return
	if _toasts.get_child_count() > 3:
		_toasts.get_child(1).free()
	var p := PanelContainer.new()
	p.set_meta("text", text)
	var col: Color = {"good": S.GREEN, "bad": S.RED, "warn": S.AMBER}.get(tone, S.LINE)
	p.add_theme_stylebox_override("panel", S.box(Color(S.NAVY, 0.94), 10, col, 9))
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := S.label(text, 20, S.TEXT, S.F_SEMI)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	p.add_child(l)
	p.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_toasts.add_child(p)
	p.modulate.a = 0.0
	var t := p.create_tween()
	t.tween_property(p, "modulate:a", 1.0, 0.2)
	t.tween_interval(3.2)
	t.tween_property(p, "modulate:a", 0.0, 0.5)
	t.tween_callback(p.queue_free)


func set_tool(tool: String) -> void:
	for k in _tools:
		if k == tool:
			S.tint_button(_tools[k], Color("1f7f97"))
		else:
			for st in ["normal", "hover", "pressed"]:
				_tools[k].remove_theme_stylebox_override(st)


func set_filter(on: bool) -> void:
	if on:
		S.tint_button(_menus.consents, Color("1f7f97"))
	else:
		for st in ["normal", "hover", "pressed"]:
			_menus.consents.remove_theme_stylebox_override(st)


## Podczas gry Autopilota dolny pasek jest zbedny.
func show_toolbar(on: bool) -> void:
	_w.toolbar.visible = on
	_w.mission_how.visible = on


## Miejsca, ktore wskazuje samouczek.
func tool_button(key: String) -> Control:
	return _tools[key]


func speed_button() -> Control:
	return _w.speed2


func money_box() -> Control:
	return _w.money.get_parent().get_parent()


func mission_card() -> Control:
	return _w.mission_panel


func toolbar_top() -> float:
	return _w.toolbar.get_global_rect().position.y


func set_speed(v: float) -> void:
	speed = v
	for k in [0, 1, 2]:
		var b: Button = _w["speed%d" % k]
		if k == int(v):
			S.tint_button(b, Color("1f7f97"))
		else:
			for st in ["normal", "hover", "pressed"]:
				b.remove_theme_stylebox_override(st)


func _process(delta: float) -> void:
	if sim != null and visible:
		_money = sim.money if absf(sim.money - _money) < 1.0 else lerpf(_money, sim.money, 1.0 - exp(-delta * 7.0))
		var t := B.money_text(_money)
		if _w.money.text != t:
			_w.money.text = t
	_acc += delta
	if _acc > 0.25 and sim != null:
		_acc = 0.0
		refresh()


func refresh() -> void:
	_w.company.text = sim.company
	_w.level.text = "Poziom %d" % sim.level
	_w.xp.value = float(sim.xp) / B.xp_for_level(sim.level)
	_w.money.add_theme_color_override("font_color", S.RED if sim.money < 0 else S.TEXT)
	var net: float = sim.income_month - sim.upkeep_month
	_w.money_sub.text = ("+" if net >= 0 else "") + B.money_text(net) + " / mies."
	_w.money_sub.add_theme_color_override("font_color", Color("7fdc93") if net >= 0 else S.RED)
	_w.clients.text = str(sim.client_units)
	_w.clients_sub.text = "zgłoszenia: %d" % sim.requests.size()
	var used := 0.0
	var cap := 0.0
	for n in sim.graph.nodes.values():
		if n.kind == B.Kind.HUB:
			used += n.load
			cap += sim.graph.capacity_gbps(n)
	_w.load.text = _load_text(used, cap) if cap > 0.0 else "brak HUB"
	_w.sat.text = "%d%%" % int(sim.satisfaction)
	_w.date.text = "%s, mies. %d" % [B.SEASONS[sim.season()], sim.month()]
	var minutes := int(sim.hour() * 60.0) / 10 * 10
	_w.date_sub.text = "%d:%02d · %s" % [minutes / 60, minutes % 60, WEATHER[sim.weather]]
	var wi: Control = _w.date.get_parent().get_parent().get_child(0)
	wi.icon = ("moon" if sim.darkness() > 0.5 else "sun") if sim.weather == "clear" else sim.weather
	for t in TOOLS:
		var kind: int = {"hub": 0, "pop": 1, "mufa": 2}.get(t[0], -1)
		var b: Button = _tools[t[0]]
		var c: Label = b.get_meta("cost")
		if t[0] == "pole":
			c.text = B.money_text(sim.pole_cost())
			c.add_theme_color_override("font_color", Color("8fe3a3") if sim.money >= sim.pole_cost() else Color("ff9d97"))
			continue
		if kind < 0:
			c.text = "od %d zł/m" % int(B.CABLE_COST_M[0])
			continue
		var locked: bool = sim.level < B.NODE_LEVEL[kind]
		c.text = "poziom %d" % B.NODE_LEVEL[kind] if locked else B.money_text(sim.node_cost(kind))
		c.add_theme_color_override("font_color", S.MUTED if locked else (Color("8fe3a3") if sim.money >= sim.node_cost(kind) else Color("ff9d97")))
		b.get_meta("icon").color = Color(S.MUTED, 0.6) if locked else S.CYAN
	var m: Dictionary = sim.mission()
	_w.mission_panel.visible = not m.is_empty()
	if not m.is_empty():
		_w.mission.text = m.text
		_w.mission_bar.value = float(m.now) / m.goal
		_w.mission_sub.text = "%d / %d" % [m.now, m.goal]
	var e: Dictionary = sim.events.current
	_event.visible = not e.is_empty()
	if not e.is_empty():
		_w.event.text = LocalEvents.TYPES[e.type].title
		_w.event_sub.text = "Zacznie się za %s" % S.time_text(e.starts - sim.time_s) if e.phase == "soon" \
			else "Jakość %d%% · jeszcze %s" % [int(sim.events.quality() * 100.0), S.time_text(e.ends - sim.time_s)]
	var o: Dictionary = sim.orders.current
	_order.visible = not o.is_empty()
	if not o.is_empty():
		_w.order_icon.icon = Orders.TYPES[o.kind].icon
		_w.order.text = Orders.TYPES[o.kind].title
		_w.order_sub.text = "%s%s · %s" % ["Nowe · " if o.state == "offer" else "", S.time_text(o.until - sim.time_s), B.money_text(Orders.gross(o))] if o.state != "on" \
			else "Łącze %d%% · jeszcze %s" % [int(sim.orders.quality() * 100.0), S.time_text(o.until - sim.time_s)]
	_refresh_cards()
	_refresh_alerts()


func _refresh_cards() -> void:
	var free: int = sim.skills.points(sim.level)
	_points.visible = free > 0
	_points.get_meta("title").text = "Rozwój firmy"
	_points.get_meta("sub").text = "%d %s do wydania" % [free, S.plural(free, "punkt", "punkty", "punktów")]
	var d: Dictionary = sim.disaster.current
	_storm.visible = not d.is_empty()
	if d.is_empty():
		return
	_storm.get_meta("icon").icon = d.kind
	if d.phase == "warn":
		_storm.get_meta("title").text = "Ostrzeżenie: %s" % Disaster.TITLE[d.kind].to_lower()
		_storm.get_meta("sub").text = "Uderzy za %s" % S.time_text(maxf(0.0, d.until - sim.time_s))
	else:
		_storm.get_meta("title").text = "%s: zostało %d z %d" % [Disaster.TITLE[d.kind], d.ids.size(), d.total]
		var left: float = d.until - sim.time_s
		_storm.get_meta("sub").text = "Premia jeszcze %s" % S.time_text(left) if left > 0.0 else "Ustal kolejność napraw"


func _refresh_alerts() -> void:
	var key := ""
	var jobs: RefCounted = sim.jobs
	var busy: Array = []
	var waiting := 0
	for type in B.CREW_NAME:
		var w: Dictionary = jobs.workload(type)
		waiting += w.waiting
		if w.busy:
			busy.append([type, w.waiting])
			key += "%s%d;" % [type, w.waiting]
	var queued: Label = _menus.crews.get_meta("cost")
	queued.text = "kolejka: %d" % waiting if waiting > 0 else ""
	queued.add_theme_color_override("font_color", Color("ff9d97") if not busy.is_empty() else S.AMBER)
	_menus.crews.get_meta("icon").color = Color("ff9d97") if not busy.is_empty() else S.CYAN
	var listed: Array = sim.incidents.active.values().filter(func(i: Dictionary) -> bool: return not i.id in sim.disaster.current.get("ids", []))
	for i in listed:
		key += "%d%s%d;" % [i.id, i.dispatched, i.rerouted.size()]
	if key == _alert_key:
		return
	_alert_key = key
	for c in _alerts.get_children():
		c.queue_free()
	for x in busy:
		_alerts.add_child(_alert("crew", "%s przeciążona" % B.CREW_NAME[x[0]], "%d %s%s" % [x[1], S.plural(x[1], "zlecenie czeka", "zlecenia czekają", "zleceń czeka"), ", zatrudnij kogoś" if jobs.count(x[0]) < B.CREW_MAX else ""],
			Color("5b4a1f"), S.AMBER, func() -> void: menu_picked.emit("crews")))
	for i in listed:
		var id: int = i.id
		var sub := "%d bez sygnału" % i.clients if i.type != "overload" else "%d klientów zwalnia" % i.clients
		if i.dispatched:
			sub = "Ekipa w drodze"
		_alerts.add_child(_alert("alert", Incidents.TITLE[i.type], sub, Color("6d2329") if not i.dispatched else Color("5b4a1f"),
			Color("ffc9c5") if not i.dispatched else S.AMBER, func() -> void: incident_picked.emit(id)))


func _alert(icon_name: String, title: String, sub: String, bg: Color, sub_color: Color, cb: Callable) -> Button:
	var b := S.button("", cb, 66)
	S.tint_button(b, bg)
	b.custom_minimum_size.x = 300
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", -3)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(S.label(title, 19, S.TEXT, S.F_SEMI))
	v.add_child(S.label(sub, 17, sub_color))
	var r := S.row([S.icon(icon_name, 28, S.AMBER), v], 9)
	r.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	r.offset_left = 11
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(r)
	return b


func set_playing(on: bool) -> void:
	visible = on


## Krotko: "6.3 / 10 Gbps", zeby pasek miescil sie na telefonie.
func _load_text(used: float, cap: float) -> String:
	if used < 1.0:
		return "%s / %s" % [B.bandwidth_text(used).replace(" ", "\u00a0"), B.bandwidth_text(cap).replace(".0", "")]
	if cap >= 1000.0:
		return "%s / %s" % [B.bandwidth_text(used), B.bandwidth_text(cap)]
	return "%.1f / %s" % [used, B.bandwidth_text(cap).replace(".0", "")]
