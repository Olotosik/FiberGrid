extends CanvasLayer
## Drzemka: bez dotykania gra najpierw rysuje oszczedniej, a potem staje i pozwala wygasic ekran.

const S := preload("res://ui/style.gd")
const SLOW_S := 180.0
const NAP_S := 600.0
const SLOW_FPS := 30
const NAP_FPS := 10

signal fell_asleep
signal woke

var enabled := true
var fps := 60
var idle := 0.0
var asleep := false
var _slow := false
var _swallow := false
var _swallow_until := 0


func _init() -> void:
	layer = 100
	visible = false
	var shade := ColorRect.new()
	shade.color = Color(0.02, 0.04, 0.08, 0.82)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	center.add_child(box)
	for l in [S.label("Drzemka", 44, S.CYAN, S.F_BOLD), S.label("Czas w grze stoi. Dotknij ekranu, żeby grać dalej.", 24, S.TEXT)]:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		box.add_child(l)


## Limit klatek obowiazujacy w tej chwili.
func limit() -> int:
	return NAP_FPS if asleep else (mini(fps, SLOW_FPS) if _slow else fps)


func configure(on: bool, wanted_fps: int) -> void:
	enabled = on
	fps = wanted_fps
	if not on:
		wake()
	Engine.max_fps = limit()


func _process(delta: float) -> void:
	if not enabled or asleep:
		return
	idle += minf(delta, 1.0)
	if idle >= NAP_S:
		asleep = true
		visible = true
		DisplayServer.screen_set_keep_on(false)
		Engine.max_fps = limit()
		fell_asleep.emit()
	elif idle >= SLOW_S and not _slow:
		_slow = true
		Engine.max_fps = limit()


func wake() -> void:
	idle = 0.0
	if not asleep and not _slow:
		return
	var was := asleep
	asleep = false
	_slow = false
	visible = false
	Engine.max_fps = limit()
	if was:
		DisplayServer.screen_set_keep_on(true)
		woke.emit()


## Dotkniecie, ktore budzi gre, niczego nie wciska pod spodem.
func _input(event: InputEvent) -> void:
	if not (event is InputEventMouse or event is InputEventScreenTouch or event is InputEventScreenDrag or event is InputEventKey):
		return
	if asleep:
		if (event is InputEventScreenTouch or event is InputEventMouseButton or event is InputEventKey) and event.pressed:
			_swallow = true
			wake()
		get_viewport().set_input_as_handled()
		return
	wake()
	if _swallow or Time.get_ticks_msec() < _swallow_until:
		get_viewport().set_input_as_handled()
		if _swallow and not event is InputEventMouseMotion and not event is InputEventScreenDrag and not event.pressed:
			_swallow = false
			_swallow_until = Time.get_ticks_msec() + 80
