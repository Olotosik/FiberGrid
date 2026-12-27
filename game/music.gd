extends AudioStreamPlayer
## Muzyka w tle: utwory dobrane do pory roku i dnia, z przerwami na cisze.

const DAY := ["dolina", "w_teren"]
const NIGHT := ["nocna_zmiana", "dolina"]
const WINTER := ["pierwszy_snieg", "dolina", "nocna_zmiana"]
const PAUSE_S := [12.0, 35.0]

var mood := func() -> String: return "day"
var dark := func() -> bool: return false
var current := ""
var _wait := 1.5
var _on := false


func _init() -> void:
	bus = "Muzyka"


func _ready() -> void:
	finished.connect(func() -> void: _wait = randf_range(PAUSE_S[0], PAUSE_S[1]))


func set_enabled(on: bool) -> void:
	if on == _on:
		return
	_on = on
	if not on:
		stop()
	_wait = 0.6


func set_paused(on: bool) -> void:
	stream_paused = on
	set_process(not on)


func pick() -> String:
	var list: Array = WINTER if mood.call() == "winter" else (NIGHT if dark.call() else DAY)
	list = list.filter(func(n: String) -> bool: return n != current)
	return list[0] if current == "" else list.pick_random()


func _process(delta: float) -> void:
	if not _on or playing:
		return
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = 5.0
	current = pick()
	stream = load("res://assets/music/%s.ogg" % current)
	if stream != null:
		play()
