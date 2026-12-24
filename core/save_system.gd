extends RefCounted
## Zapis stanu gry do pliku i rozliczenie czasu, gdy gra byla wylaczona.

const B := preload("res://core/balance.gd")
const VERSION := 1

var path := "user://save.json"
var _task := -1


func exists() -> bool:
	return FileAccess.file_exists(path) or FileAccess.file_exists(path + ".bak")


func save(sim: RefCounted, now_unix: float) -> bool:
	finish()
	return _write(JSON.stringify({"version": VERSION, "saved_at": now_unix, "sim": sim.to_dict()}))


func _write(data: String) -> bool:
	var tmp := path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(data)
	f.close()
	if _read(tmp).is_empty():
		return false
	if FileAccess.file_exists(path):
		DirAccess.rename_absolute(path, path + ".bak")
	return DirAccess.rename_absolute(tmp, path) == OK


## Zapis automatyczny: plik powstaje w watku roboczym, zeby gra nie przycinala.
func save_async(sim: RefCounted, now_unix: float) -> void:
	finish()
	var data := JSON.stringify({"version": VERSION, "saved_at": now_unix, "sim": sim.to_dict()})
	_task = WorkerThreadPool.add_task(_write.bind(data), false, "zapis")


func finish() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


func read() -> Dictionary:
	finish()
	var d := _read(path)
	return d if not d.is_empty() else _read(path + ".bak")


func _read(p: String) -> Dictionary:
	if not FileAccess.file_exists(p):
		return {}
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(p)) != OK or typeof(json.data) != TYPE_DICTIONARY:
		return {}
	var d: Dictionary = json.data
	return d if d.has("sim") and int(d.get("version", 0)) <= VERSION else {}


const CODE_PREFIX := "FIBERGRID1:"


## Zapis jako tekst do schowka, zeby przeniesc gre na inny telefon lub do innej wersji aplikacji.
func export_code() -> String:
	var d := read()
	if d.is_empty():
		return ""
	return CODE_PREFIX + Marshalls.raw_to_base64(JSON.stringify(d).to_utf8_buffer().compress(FileAccess.COMPRESSION_GZIP))


func decode(code: String) -> Dictionary:
	code = code.strip_edges()
	if not code.begins_with(CODE_PREFIX) or code.length() > 4000000:
		return {}
	var raw := Marshalls.base64_to_raw(code.substr(CODE_PREFIX.length()))
	if raw.is_empty():
		return {}
	var json := JSON.new()
	if json.parse(raw.decompress_dynamic(30000000, FileAccess.COMPRESSION_GZIP).get_string_from_utf8()) != OK:
		return {}
	var d = json.data
	if not d is Dictionary or not d.get("sim") is Dictionary or int(d.get("version", 0)) > VERSION:
		return {}
	return d if d.sim.has_all(["company", "money", "graph", "subs", "jobs", "incidents"]) else {}


func import_code(code: String) -> bool:
	var d := decode(code)
	if d.is_empty():
		return false
	finish()
	return _write(JSON.stringify(d))


func erase() -> void:
	finish()
	for p in [path, path + ".bak", path + ".tmp"]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)


## Wczytuje gre i dolicza czas offline. Zwraca raport (pusty, gdy nie ma zapisu).
func load_into(sim: RefCounted, now_unix: float) -> Dictionary:
	var d := read()
	if d.is_empty():
		return {}
	sim.from_dict(d.sim)
	return apply_offline(sim, now_unix - float(d.saved_at))


## Przychod do 2 godzin, z nizsza wydajnoscia. W tym czasie moze wydarzyc sie jedna awaria.
func apply_offline(sim: RefCounted, elapsed: float) -> Dictionary:
	var report := {"seconds": maxf(elapsed, 0.0), "counted": clampf(elapsed, 0.0, B.OFFLINE_CAP_S),
		"earned": 0.0, "incident": {}, "lost": 0.0}
	if report.counted < 30.0 or sim.over:
		return report
	var t := 0.0
	while t < minf(report.counted, 900.0) and _has_builds(sim):
		sim.jobs.tick(1.0)
		t += 1.0
	sim.refresh_economy()
	var net: float = maxf(0.0, sim.income_month - sim.upkeep_month)
	var hours: float = report.counted / 3600.0
	var hit := 1.0
	var after := net
	if sim.subscribers.size() >= 6 and sim.incidents.active.is_empty() \
			and sim.rng.randf() < 1.0 - exp(-B.OFFLINE_INCIDENT_CHANCE_PER_H * hours * 1.5):
		hit = sim.rng.randf_range(0.2, 0.95)
		report.incident = sim.incidents.spawn_random({"storm": sim.weather == "storm",
			"blizzard": sim.weather == "blizzard", "frost": sim.season() == 3})
		sim.refresh_economy()
		after = maxf(0.0, sim.income_month - sim.upkeep_month)
	var months: float = report.counted / B.MONTH_S * B.OFFLINE_EFFICIENCY
	var full := net * months
	report.earned = net * months * hit + after * months * (1.0 - hit)
	report.lost = full - report.earned
	sim.requests.clear()
	if report.earned > 0.0:
		sim.earn(report.earned, "Przychód offline")
	return report


func _has_builds(sim: RefCounted) -> bool:
	for c in sim.jobs.crews:
		if not c.job.is_empty():
			return true
	return not sim.jobs.queue.is_empty()
