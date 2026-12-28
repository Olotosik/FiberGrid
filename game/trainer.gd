extends Node
## Trening w tle: osobne procesy tej samej gry bez okna, kazdy rozgrywa po kolei zadane partie.
## Rozmowa przez pliki w user://trening/. Gdy gra zostanie zamknieta, procesy koncza sie same.

const Learner := preload("res://core/learner.gd")
const DIR := "user://trening/"
const ALIVE := DIR + "zyje"
const FLAG := "--trening"

signal changed

var learner: RefCounted
var mode := 0
var months: int = Learner.JUDGE_MONTH
var running := false
var started_ms := 0
var done := 0
## Miejsce -> {pid, entry, serial, progress, change}
var workers: Dictionary = {}
var _acc := 0.0
var _serial := 0


static func most() -> int:
	return clampi(OS.get_processor_count(), 1, 32)


## Dwa watki zostaja dla systemu i okna gry.
static func cores() -> int:
	return maxi(1, most() - 2)


func start(learner_: RefCounted, mode_: int, many: int) -> bool:
	stop()
	learner = learner_
	mode = mode_
	DirAccess.make_dir_recursive_absolute(DIR)
	for f in DirAccess.get_files_at(DIR):
		DirAccess.remove_absolute(DIR + f)
	_beat()
	done = 0
	started_ms = Time.get_ticks_msec()
	_serial = int(Time.get_unix_time_from_system()) % 1000000 * 1000
	for w in many:
		workers[w] = {"pid": 0, "entry": -1, "serial": 0, "progress": 0.0, "change": "", "seen": Time.get_ticks_msec()}
		_give(w)
		workers[w].pid = OS.create_process(OS.get_executable_path(), _args(w))
	running = workers.values().any(func(x: Dictionary) -> bool: return x.pid > 0)
	set_process(running)
	changed.emit()
	return running


func _args(w: int) -> PackedStringArray:
	var a := PackedStringArray(["--headless"])
	if OS.has_feature("editor"):
		a.append_array(["--path", ProjectSettings.globalize_path("res://")])
	a.append_array(["--", FLAG, str(w)])
	return a


func _give(w: int) -> void:
	var busy: Array = workers.values().map(func(x: Dictionary) -> int: return x.entry)
	var e: Dictionary = learner.next(mode, busy)
	_serial += 1
	workers[w].merge({"entry": e.id, "serial": _serial, "progress": 0.0, "change": e.change}, true)
	put(DIR + "zadanie_%d.json" % w, {"serial": _serial, "mode": mode, "params": e.params, "months": months})


static func put(file: String, d: Dictionary) -> void:
	var f := FileAccess.open(file + ".tmp", FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify(d))
	f.close()
	DirAccess.rename_absolute(file + ".tmp", file)


static func take(file: String) -> Dictionary:
	if not FileAccess.file_exists(file):
		return {}
	var d = JSON.parse_string(FileAccess.get_file_as_string(file))
	return d if d is Dictionary else {}


func _beat() -> void:
	put(ALIVE, {"t": Time.get_unix_time_from_system()})


func _process(delta: float) -> void:
	if not running:
		return
	_acc += delta
	if _acc < 1.0:
		return
	_acc = 0.0
	_beat()
	for w in workers:
		var x: Dictionary = workers[w]
		var r := take(DIR + "wynik_%d.json" % w)
		if int(r.get("serial", 0)) == x.serial:
			learner.record(mode, x.entry, float(r.score), int(r.get("finish", 0)))
			learner.save()
			done += 1
			x.seen = Time.get_ticks_msec()
			_give(w)
			continue
		var p := take(DIR + "postep_%d.json" % w)
		if int(p.get("serial", 0)) == x.serial and float(p.done) != x.progress:
			x.progress = float(p.done)
			x.seen = Time.get_ticks_msec()
		# Proces padl albo utknal: nowy na jego miejsce.
		if not OS.is_process_running(x.pid) or Time.get_ticks_msec() - x.seen > 180000:
			OS.kill(x.pid)
			x.seen = Time.get_ticks_msec()
			_give(w)
			x.pid = OS.create_process(OS.get_executable_path(), _args(w))
	changed.emit()


func stop() -> void:
	if running:
		learner.save()
	for x in workers.values():
		if x.pid > 0 and OS.is_process_running(x.pid):
			OS.kill(x.pid)
	workers = {}
	running = false
	if FileAccess.file_exists(ALIVE):
		DirAccess.remove_absolute(ALIVE)
	set_process(false)
	changed.emit()


func _exit_tree() -> void:
	stop()
