class_name CodexProgress
extends RefCounted

## Lightweight layered discovery & cognitive-crack archive persistence for "残卷录".
## Tracks 3 minimal ID sets:
##   - discovered_ids: encounter-locked entries unlocked during runs
##   - cracked_ids: entries whose hidden crimson "裂隙注记" & true name have been revealed
##   - seen_ids: entries the player has already inspected in Detail View
## Protects corrupt save files from silent overwrite.

const DEFAULT_PATH := "user://codex_progress.json"
const SCHEMA_VERSION := 1

var _path: String = DEFAULT_PATH
var _discovered: Dictionary = {}
var _cracked: Dictionary = {}
var _seen: Dictionary = {}
var _read_only_corrupt: bool = false
var load_warning: String = ""


func load_progress(path: String = DEFAULT_PATH) -> void:
	_path = path
	_discovered.clear()
	_cracked.clear()
	_seen.clear()
	_read_only_corrupt = false
	load_warning = ""

	if not FileAccess.file_exists(_path):
		return
	var f := FileAccess.open(_path, FileAccess.READ)
	if f == null:
		load_warning = "无法读取残卷存档。"
		return
	var txt := f.get_as_text()
	f.close()

	var json := JSON.new()
	if json.parse(txt) != OK or not (json.data is Dictionary):
		_read_only_corrupt = true
		load_warning = "残卷存档损坏，已进入只读保护模式。"
		return

	var data: Dictionary = json.data
	_load_set(_discovered, data.get("discovered_ids", []))
	_load_set(_cracked, data.get("cracked_ids", []))
	_load_set(_seen, data.get("seen_ids", []))


func save_progress() -> bool:
	if _read_only_corrupt:
		return false
	var payload := {
		"schema_version": SCHEMA_VERSION,
		"discovered_ids": _sorted_keys(_discovered),
		"cracked_ids": _sorted_keys(_cracked),
		"seen_ids": _sorted_keys(_seen),
	}
	var f := FileAccess.open(_path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(payload, "  ") + "\n")
	f.close()
	return true


func is_discovered(entry: Dictionary) -> bool:
	var eid := str(entry.get("id", ""))
	if eid == "":
		return false
	if str(entry.get("unlock_mode", "default")) == "default":
		return true
	return _discovered.has(eid)


func is_cracked(entry: Dictionary) -> bool:
	var eid := str(entry.get("id", ""))
	if eid == "" or not CodexCatalog.has_crack_content(entry):
		return false
	return _cracked.has(eid)


func is_seen(entry_id: String) -> bool:
	return _seen.has(entry_id)


func has_unread_mark(entry: Dictionary) -> bool:
	var eid := str(entry.get("id", ""))
	if eid == "":
		return false
	# Only show "新" dot on encounter-unlocked or newly cracked entries not yet inspected.
	if is_cracked(entry) and not _seen.has(eid + ":crack"):
		return true
	if str(entry.get("unlock_mode", "default")) == "encounter" and _discovered.has(eid) and not _seen.has(eid):
		return true
	return false


func mark_discovered(entry_id: String, auto_save: bool = true) -> bool:
	if entry_id == "" or _discovered.has(entry_id):
		return false
	_discovered[entry_id] = true
	if auto_save:
		save_progress()
	return true


func mark_cracked(entry_id: String, auto_save: bool = true) -> bool:
	if entry_id == "":
		return false
	var changed := false
	if not _discovered.has(entry_id):
		_discovered[entry_id] = true
		changed = true
	if not _cracked.has(entry_id):
		_cracked[entry_id] = true
		changed = true
	if changed and auto_save:
		save_progress()
	return changed


func mark_seen(entry: Dictionary, auto_save: bool = true) -> bool:
	var eid := str(entry.get("id", ""))
	if eid == "" or not is_discovered(entry):
		return false
	var changed := false
	if not _seen.has(eid):
		_seen[eid] = true
		changed = true
	if is_cracked(entry) and not _seen.has(eid + ":crack"):
		_seen[eid + ":crack"] = true
		changed = true
	if changed and auto_save:
		save_progress()
	return changed


func count_summary(entries: Array[Dictionary]) -> Dictionary:
	var discovered := 0
	var cracked := 0
	var crackable := 0
	for e in entries:
		if is_discovered(e):
			discovered += 1
		if CodexCatalog.has_crack_content(e):
			crackable += 1
			if is_cracked(e):
				cracked += 1
	return {
		"discovered": discovered,
		"total": entries.size(),
		"cracked": cracked,
		"crackable": crackable,
	}


func _load_set(target: Dictionary, raw: Variant) -> void:
	if not (raw is Array):
		return
	for v in raw:
		var s := str(v).strip_edges()
		if s != "":
			target[s] = true


func _sorted_keys(d: Dictionary) -> Array[String]:
	var arr: Array[String] = []
	for k in d.keys():
		arr.append(str(k))
	arr.sort()
	return arr
