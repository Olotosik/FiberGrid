extends RefCounted
## Dziennik techniczny: bledy, plynnosc, pamiec i nagle zamkniecia. Zostaje w telefonie, gracz sam go kopiuje w ustawieniach.

const PATH := "user://dziennik.txt"
const OLD_PATH := "user://dziennik_poprzedni.txt"
const WINDOW_S := 10.0
const ROW_EVERY := 6
const MAX_LINES := 260
const CLOSED := ["koniec", "w tle"]


## Zbiera bledy silnika i skryptow. Moze byc wolany z watkow pobocznych.
class Catcher extends Logger:
	var mutex := Mutex.new()
	var fresh: Array = []
	var seen := {}

	func _log_error(function: String, file: String, line: int, code: String, rationale: String, _notify: bool, type: int, _trace: Array[ScriptBacktrace]) -> void:
		if type == ERROR_TYPE_WARNING:
			return
		var t := "%s (%s:%d %s)" % [rationale if rationale != "" else code, file.get_file(), line, function]
		mutex.lock()
		seen[t] = int(seen.get(t, 0)) + 1
		if seen[t] == 1 and seen.size() < 40:
			fresh.append("BŁĄD " + t)
		mutex.unlock()

	func take() -> Array:
		mutex.lock()
		var out := fresh
		fresh = []
		mutex.unlock()
		return out


var catcher := Catcher.new()
var lines: Array = []
var _t := 0.0
var _all := 0.0
var _frames := 0
var _worst := 0.0
var _slow := 0
var _rows := 0
var _skip := 3


func start(version: String) -> void:
	OS.add_logger(catcher)
	if FileAccess.file_exists(PATH):
		DirAccess.rename_absolute(PATH, OLD_PATH)
	var last := _last_line(FileAccess.get_file_as_string(OLD_PATH) if FileAccess.file_exists(OLD_PATH) else "")
	var size := DisplayServer.window_get_size()
	add("start, wersja %s, %s, Android/system %s, %s, ekran %dx%d %d Hz" % [version, OS.get_model_name(), OS.get_version(), RenderingServer.get_video_adapter_name(), size.x, size.y, int(DisplayServer.screen_get_refresh_rate())])
	if last != "" and not CLOSED.any(func(w: String) -> bool: return last.ends_with(w)):
		add("UWAGA poprzednio gra zamknęła się nagle, ostatni wpis: " + last)
	flush()


func stop() -> void:
	OS.remove_logger(catcher)


static func _last_line(t: String) -> String:
	var a := t.strip_edges().split("\n")
	return a[a.size() - 1]


func add(t: String) -> void:
	lines.append("%d:%02d %s" % [int(_all) / 60, int(_all) % 60, t])
	if lines.size() > MAX_LINES:
		# Naglowek zostaje, znikaja najstarsze wpisy.
		lines.remove_at(2)


## info: opis tego, co widac (Callable zwracajacy tekst), liczony tylko przy zapisie.
func frame(delta: float, target: int, info: Callable) -> void:
	_all += delta
	_t += delta
	_frames += 1
	_worst = maxf(_worst, delta)
	_slow += int(delta > 0.05)
	if _t < WINDOW_S:
		return
	var fps := _frames / _t
	var bad := fps < target * 0.75 or _worst > 0.15
	_rows += 1
	var fresh := catcher.take()
	for e in fresh:
		add(e)
	# Pierwsze chwile to wczytywanie, wiec nie licza sie jako zaciecie.
	if _skip > 0:
		_skip -= 1
		bad = false
	if bad or _rows % ROW_EVERY == 1:
		add("%s%.0f kl/s, najdłuższa klatka %d ms, wolnych %d, pamięć %d MB, grafika %d MB, %s" % ["WOLNO " if bad else "", fps, int(_worst * 1000.0), _slow,
			OS.get_static_memory_usage() / 1048576, int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0), info.call()])
	if bad or not fresh.is_empty() or _rows % ROW_EVERY == 1:
		flush()
	_t = 0.0
	_frames = 0
	_worst = 0.0
	_slow = 0


func resume() -> void:
	add("powrót do gry")
	_t = 0.0
	_frames = 0
	_worst = 0.0
	_slow = 0
	_skip = 1
	flush()


func flush() -> void:
	var f := FileAccess.open(PATH, FileAccess.WRITE)
	if f != null:
		f.store_string("\n".join(lines) + "\n")


## Tekst do wklejenia: obecna i poprzednia rozgrywka.
func export_text() -> String:
	for e in catcher.take():
		add(e)
	var out := "FiberGrid dziennik\n" + "\n".join(lines)
	var many := catcher.seen.keys().filter(func(k: String) -> bool: return catcher.seen[k] > 1)
	for k in many:
		out += "\nx%d %s" % [catcher.seen[k], k]
	if FileAccess.file_exists(OLD_PATH):
		var old := FileAccess.get_file_as_string(OLD_PATH).strip_edges().split("\n")
		out += "\n--- poprzednio ---\n" + "\n".join(old.slice(0, 2) + old.slice(maxi(2, old.size() - 90)))
	return out
