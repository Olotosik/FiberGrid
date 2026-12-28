extends PanelContainer
## Panel Autopilota po prawej: co robi, dlaczego, tempo, kamera i przejecie gry. Tylko na komputerze.

const S := preload("res://ui/style.gd")
const B := preload("res://core/balance.gd")
const SPEEDS := [1.0, 5.0, 20.0, 30.0]
const SHOWN := 40

var game: Node
var pilot: RefCounted
var _state: Label
var _goal: Label
var _numbers: Label
var _learn: Label
var _take: Button
var _cam: Button
var _speed: Array = []
var _list := VBoxContainer.new()
var _acc := 0.0


func setup(g: Node) -> void:
	game = g
	pilot = g.pilot
	add_theme_stylebox_override("panel", S.box(Color(S.NAVY, 0.96), 14, S.LINE, 12))
	set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	offset_left = -424
	offset_right = -12
	offset_top = 88
	offset_bottom = -128
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	add_child(v)
	_state = S.label("", 18, S.MUTED, S.F_SEMI)
	v.add_child(S.row([S.icon("tree", 28, S.CYAN), S.label("Autopilot", 25, S.TEXT, S.F_BOLD), S.spacer(), _state], 9))
	_goal = S.wrap("", 19, S.AMBER)
	v.add_child(_goal)
	_numbers = S.label("", 17, S.MUTED)
	v.add_child(_numbers)
	_learn = S.wrap("", 17, S.CYAN)
	v.add_child(_learn)
	var speeds: Array = []
	for k in SPEEDS:
		var b := S.button("×%d" % int(k), func() -> void: game.set_speed(k), 46)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_speed.append(b)
		speeds.append(b)
	v.add_child(S.row(speeds, 6))
	_cam = S.button("", func() -> void:
		game.follow = not game.follow
		refresh(), 46)
	_take = S.button("", func() -> void:
		pilot.on = not pilot.on
		if not pilot.on:
			pilot.clean_run = false
		game.play("tap")
		if pilot.on:
			game.dialogs.close()
			game.cancel_tool()
		refresh(), 46)
	for b in [_cam, _take]:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(S.row([_cam, _take], 6))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 6)
	scroll.add_child(_list)
	var foot := [S.button("Kopiuj wyniki", game.copy_results, 44), S.button("Wyjdź do menu", game.leave_pilot, 44)]
	for b in foot:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(S.row(foot, 6))
	for i in range(mini(pilot.log.size(), SHOWN) - 1, -1, -1):
		add_entry(pilot.log[i])
	pilot.acted.connect(add_entry)
	refresh()


func add_entry(e: Dictionary) -> void:
	var b := PanelContainer.new()
	b.add_theme_stylebox_override("panel", S.box(Color("16202c"), 9, Color.TRANSPARENT, 9))
	b.mouse_filter = Control.MOUSE_FILTER_PASS
	b.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT and e.pos != Vector2.INF:
			game.follow = false
			game.fly_to(e.pos, 3.0)
			refresh())
	var title := S.wrap(e.text, 18, S.TEXT)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	for n in [S.row([S.icon(e.icon, 21, S.CYAN), title], 8), S.wrap(e.why, 17), S.label(e.time, 15, Color(S.MUTED, 0.7))]:
		n.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(n)
	b.add_child(v)
	_list.add_child(b)
	_list.move_child(b, 0)
	if _list.get_child_count() > SHOWN:
		var old := _list.get_child(SHOWN)
		_list.remove_child(old)
		old.queue_free()


func refresh() -> void:
	_state.text = "gra komputer" if pilot.on else "grasz Ty"
	_state.add_theme_color_override("font_color", S.GREEN if pilot.on else S.AMBER)
	_goal.text = pilot.goal if pilot.on else "Autopilot czeka. Możesz budować sam i oddać mu grę, kiedy chcesz."
	_numbers.text = "Podłączeń: %d · muf: %d · napraw: %d" % [int(pilot.counts.get("client", 0)), int(pilot.counts.get("node", 0)), int(pilot.counts.get("repair", 0))]
	_learn.text = _learn_text()
	_cam.text = "Kamera: śledzi" if game.follow else "Kamera: wolna"
	_take.text = "Przejmij grę" if pilot.on else "Oddaj grę"
	for i in SPEEDS.size():
		if game.speed == SPEEDS[i]:
			S.tint_button(_speed[i], Color("1f7f97"))
		else:
			for st in ["normal", "hover", "pressed"]:
				_speed[i].remove_theme_stylebox_override(st)


func _learn_text() -> String:
	var e: Dictionary = pilot.entry
	if not pilot.clean_run:
		return "Przejąłeś grę, więc jej wynik nie liczy się do nauki."
	if e.is_empty():
		return ""
	var t := "Gra %d. " % int(e.game)
	if int(e.id) == 0:
		return t + "Gram ustawieniami startowymi."
	return t + ("Sprawdzam jeszcze raz: %s." if int(e.again) > 0 else "Próbuję: %s.") % e.change


func _process(delta: float) -> void:
	game.hud.show_toolbar(not pilot.on)
	offset_bottom = -12 if pilot.on else -128
	visible = not game.dialogs.is_open() and game.hud.visible
	_acc += delta
	if _acc > 0.4:
		_acc = 0.0
		refresh()
