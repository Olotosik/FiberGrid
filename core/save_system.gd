extends RefCounted
## Zapis stanu gry do pliku.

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


## Wczytuje gre dokladnie w chwili zapisu. Czas poza gra nic nie zmienia.
func load_into(sim: RefCounted) -> bool:
	var d := read()
	if d.is_empty():
		return false
	sim.from_dict(d.sim)
	return true
