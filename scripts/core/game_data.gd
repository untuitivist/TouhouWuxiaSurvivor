class_name GameData
extends RefCounted

## Single-source read-only JSON catalog for all gameplay definitions.
## All IDs match data/codex/entries.json 1:1 so combat, upgrades, and Codex
## share one canonical namespace with zero translation tables.

const CHARACTERS_PATH := "res://data/characters.json"
const TECHNIQUES_PATH := "res://data/abilities/techniques.json"
const INNER_ARTS_PATH := "res://data/abilities/inner_arts.json"
const ULTIMATES_PATH := "res://data/abilities/ultimates.json"
const SKILL_TREES_PATH := "res://data/abilities/skill_trees.json"
const ENEMIES_PATH := "res://data/enemies/enemies.json"
const WAVES_DIR := "res://data/waves/"

static var _loaded: bool = false
static var _characters: Dictionary = {}
static var _character_order: Array[String] = []
static var _techniques: Dictionary = {}
static var _inner_arts: Dictionary = {}
static var _ultimates: Dictionary = {}
static var _skill_trees: Dictionary = {}
static var _default_upgrade_mode: String = "tree"
static var _enemies: Dictionary = {}
static var _stages: Dictionary = {}


static func reload() -> void:
	_loaded = false
	_characters.clear()
	_character_order.clear()
	_techniques.clear()
	_inner_arts.clear()
	_ultimates.clear()
	_skill_trees.clear()
	_default_upgrade_mode = "tree"
	_enemies.clear()
	_stages.clear()
	ensure_loaded()


static func ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	_load_indexed_list(CHARACTERS_PATH, "characters", _characters, _character_order)
	_load_indexed_list(TECHNIQUES_PATH, "techniques", _techniques)
	_load_indexed_list(INNER_ARTS_PATH, "inner_arts", _inner_arts)
	_load_indexed_list(ULTIMATES_PATH, "ultimates", _ultimates)
	var st_raw := _read_json_dict(SKILL_TREES_PATH)
	_default_upgrade_mode = str(st_raw.get("default_upgrade_mode", "tree"))
	var trees_raw: Variant = st_raw.get("trees", {})
	if trees_raw is Dictionary:
		_skill_trees = (trees_raw as Dictionary).duplicate(true)
	_load_indexed_list(ENEMIES_PATH, "enemies", _enemies)
	_load_stage("stage_01_bamboo")


static func get_character(hero_id: String) -> Dictionary:
	ensure_loaded()
	if _characters.has(hero_id):
		return (_characters[hero_id] as Dictionary).duplicate(true)
	var prefixed := "hero_" + hero_id
	if _characters.has(prefixed):
		return (_characters[prefixed] as Dictionary).duplicate(true)
	return {}


static func get_all_character_ids() -> Array[String]:
	ensure_loaded()
	return _character_order.duplicate()


static func get_technique(tech_id: String) -> Dictionary:
	ensure_loaded()
	return (_techniques.get(tech_id, {}) as Dictionary).duplicate(true)


static func get_all_techniques() -> Array[Dictionary]:
	ensure_loaded()
	var out: Array[Dictionary] = []
	for v in _techniques.values():
		out.append((v as Dictionary).duplicate(true))
	return out


static func get_inner_art(art_id: String) -> Dictionary:
	ensure_loaded()
	return (_inner_arts.get(art_id, {}) as Dictionary).duplicate(true)


static func get_all_inner_arts() -> Array[Dictionary]:
	ensure_loaded()
	var out: Array[Dictionary] = []
	for v in _inner_arts.values():
		out.append((v as Dictionary).duplicate(true))
	return out


static func get_ultimate(ult_id: String) -> Dictionary:
	ensure_loaded()
	return (_ultimates.get(ult_id, {}) as Dictionary).duplicate(true)


static func get_all_ultimates() -> Array[Dictionary]:
	ensure_loaded()
	var out: Array[Dictionary] = []
	for v in _ultimates.values():
		out.append((v as Dictionary).duplicate(true))
	return out


static func get_enemy(enemy_id: String) -> Dictionary:
	ensure_loaded()
	return (_enemies.get(enemy_id, {}) as Dictionary).duplicate(true)


static func get_skill_tree(hero_id: String) -> Dictionary:
	ensure_loaded()
	if _skill_trees.has(hero_id):
		return (_skill_trees[hero_id] as Dictionary).duplicate(true)
	var prefixed := "hero_" + hero_id
	if _skill_trees.has(prefixed):
		return (_skill_trees[prefixed] as Dictionary).duplicate(true)
	return {}


static func get_default_upgrade_mode() -> String:
	ensure_loaded()
	return _default_upgrade_mode


static func get_stage(stage_id: String) -> Dictionary:
	ensure_loaded()
	if not _stages.has(stage_id):
		_load_stage(stage_id)
	return (_stages.get(stage_id, {}) as Dictionary).duplicate(true)


static func _load_stage(stage_id: String) -> void:
	var path := WAVES_DIR + stage_id + ".json"
	var raw := _read_json_dict(path)
	if not raw.is_empty():
		_stages[stage_id] = raw


static func _load_indexed_list(path: String, key: String, target: Dictionary, order: Array[String] = []) -> void:
	var raw := _read_json_dict(path)
	var arr: Variant = raw.get(key, [])
	if not (arr is Array):
		return
	for item in arr:
		if not (item is Dictionary):
			continue
		var d := item as Dictionary
		var id := str(d.get("id", "")).strip_edges()
		if id == "":
			continue
		target[id] = d
		order.append(id)


static func _read_json_dict(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		push_error("GameData: missing JSON file %s" % path)
		return {}
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		push_error("GameData: failed opening %s" % path)
		return {}
	var txt := f.get_as_text()
	f.close()
	var json := JSON.new()
	var err := json.parse(txt)
	if err != OK or not (json.data is Dictionary):
		push_error("GameData: invalid JSON in %s (%s)" % [path, json.get_error_message()])
		return {}
	return json.data as Dictionary
