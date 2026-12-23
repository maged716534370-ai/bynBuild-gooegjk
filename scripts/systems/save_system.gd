extends Node
## 3 save slots, checksum-protected, atomic write with backup.

const SLOTS := 3
const VERSION := 1
const SALT := "YB3D-essam-rashad"

func _path(slot: int) -> String:
	return "user://save_%d.json" % slot

func _checksum(payload: String) -> String:
	return (payload + SALT).sha256_text()

func has_save(slot: int) -> bool:
	return FileAccess.file_exists(_path(slot))

func any_save() -> int:
	var best := -1
	var best_t := -1
	for s in SLOTS:
		var info := slot_info(s)
		if not info.is_empty() and int(info.get("time", 0)) > best_t:
			best_t = int(info.get("time", 0))
			best = s
	return best

func save_game(slot: int, data: Dictionary) -> bool:
	data["version"] = VERSION
	data["time"] = int(Time.get_unix_time_from_system())
	var payload := JSON.stringify(data)
	var wrapper := JSON.stringify({"payload": payload, "sum": _checksum(payload)})
	var tmp := _path(slot) + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(wrapper)
	f.close()
	if FileAccess.file_exists(_path(slot)):
		DirAccess.copy_absolute(_path(slot), _path(slot) + ".bak")
	return DirAccess.rename_absolute(tmp, _path(slot)) == OK

func _read(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var w = JSON.parse_string(f.get_as_text())
	if typeof(w) != TYPE_DICTIONARY or not w.has("payload") or not w.has("sum"):
		return {}
	if _checksum(str(w["payload"])) != str(w["sum"]):
		return {}
	var d = JSON.parse_string(str(w["payload"]))
	if typeof(d) != TYPE_DICTIONARY:
		return {}
	return d

func load_game(slot: int) -> Dictionary:
	var d := _read(_path(slot))
	if d.is_empty():
		d = _read(_path(slot) + ".bak")
	if d.is_empty() or not validate(d):
		return {}
	return d

func slot_info(slot: int) -> Dictionary:
	var d := _read(_path(slot))
	if d.is_empty():
		d = _read(_path(slot) + ".bak")
	return d

func validate(d: Dictionary) -> bool:
	for k in ["pos", "health", "weapons", "ammo", "mission"]:
		if not d.has(k):
			return false
	if typeof(d["pos"]) != TYPE_ARRAY or d["pos"].size() != 3:
		return false
	if typeof(d["weapons"]) != TYPE_ARRAY or typeof(d["ammo"]) != TYPE_DICTIONARY:
		return false
	var h := float(d["health"])
	return h > 0.0 and h <= 1000.0

func delete_slot(slot: int) -> void:
	for p in [_path(slot), _path(slot) + ".bak"]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)
