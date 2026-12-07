class_name CodexCatalog
extends RefCounted

## Single-source static catalog for "残卷录" (Unified Compendium x Souls-like Lore Archive).
## Projects gameplay definitions from data/codex/entries.json and merges live lore edits from
## data/lore/fragments.json so Feishu-synced lore stays authoritative without duplicating data.
## Never references live combat state; preview textures are cached by path as static images.

const ENTRIES_PATH := "res://data/codex/entries.json"
const LORE_PATH := "res://data/lore/fragments.json"

const CAT_ALL := "all"
const CAT_FACTION := "faction"
const CAT_HERO := "hero"
const CAT_MARTIAL := "martial"
const CAT_ENEMY := "enemy"
const CAT_STELE := "stele"

const SUB_ALL := "all"
const SUB_TECHNIQUE := "technique"
const SUB_INNER_ART := "inner_art"
const SUB_ULTIMATE := "ultimate"

const CATEGORIES: Array[Dictionary] = [
	{"id": CAT_ALL, "label": "全部"},
	{"id": CAT_FACTION, "label": "势力"},
	{"id": CAT_HERO, "label": "侠客"},
	{"id": CAT_MARTIAL, "label": "武学"},
	{"id": CAT_ENEMY, "label": "异妖"},
	{"id": CAT_STELE, "label": "残碑"},
]

const MARTIAL_SUBCATEGORIES: Array[Dictionary] = [
	{"id": SUB_ALL, "label": "全部武学"},
	{"id": SUB_TECHNIQUE, "label": "招式"},
	{"id": SUB_INNER_ART, "label": "心法"},
	{"id": SUB_ULTIMATE, "label": "绝学"},
]

static var _entries_cache: Array[Dictionary] = []
static var _by_id_cache: Dictionary = {}
static var _loaded: bool = false
static var _texture_cache: Dictionary = {}


static func reload() -> void:
	_loaded = false
	_entries_cache.clear()
	_by_id_cache.clear()
	ensure_loaded()


static func ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	_entries_cache.clear()
	_by_id_cache.clear()

	var lore_index := _load_lore_index()
	var consumed_lore_ids: Dictionary = {}

	var raw_entries := _load_json_dict(ENTRIES_PATH)
	var list: Variant = raw_entries.get("entries", [])
	if list is Array:
		for item in list:
			if not (item is Dictionary):
				continue
			var entry := (item as Dictionary).duplicate(true)
			var eid := str(entry.get("id", "")).strip_edges()
			if eid == "":
				continue
			var lore_id := str(entry.get("lore_id", "")).strip_edges()
			if lore_id != "" and lore_index.has(lore_id):
				_merge_lore_into_entry(entry, lore_index[lore_id])
				consumed_lore_ids[lore_id] = true
			_normalize_entry(entry)
			_entries_cache.append(entry)
			_by_id_cache[eid] = entry

	# Auto-project any additional steles or whispers synced from Feishu that aren't explicitly mapped yet.
	for lore_id in lore_index.keys():
		if consumed_lore_ids.has(lore_id):
			continue
		var litem: Dictionary = lore_index[lore_id]
		var kind := str(litem.get("_kind", ""))
		if kind == "stele":
			var projected := {
				"id": str(lore_id),
				"category": CAT_STELE,
				"name": str(litem.get("title", lore_id)),
				"subtitle": "战场古碑 · 残卷投影",
				"badge": "古碑铭文",
				"owner": "夜境江湖",
				"accent": "#D4B475",
				"unlock_mode": "default",
				"art_slot": str(litem.get("illustration", "res://assets/codex/%s.png" % str(lore_id))),
				"monogram": "碑",
				"mechanics": ["自 data/lore/fragments.json 自动投影收录。"],
				"surface_lore": str(litem.get("surface_text", "")),
				"rumor_hint": "夜境深处残存的旧石碑铭文。",
				"crack_true_name": "",
				"crack_note": str(litem.get("crack_hint", "")),
				"source_reference": "",
			}
			_normalize_entry(projected)
			_entries_cache.append(projected)
			_by_id_cache[projected["id"]] = projected


static func get_all_entries() -> Array[Dictionary]:
	ensure_loaded()
	return _entries_cache


static func get_entries_by_category(category_id: String, subcategory_id: String = "") -> Array[Dictionary]:
	ensure_loaded()
	var sub_clean := subcategory_id.strip_edges()
	if category_id == CAT_ALL or category_id == "":
		return _entries_cache.duplicate()
	var out: Array[Dictionary] = []
	for e in _entries_cache:
		if str(e.get("category", "")) != category_id:
			continue
		if sub_clean != "" and sub_clean != SUB_ALL:
			if str(e.get("subcategory", "")) != sub_clean:
				continue
		out.append(e)
	return out


static func get_subcategories_for(category_id: String) -> Array[Dictionary]:
	if category_id == CAT_MARTIAL:
		return MARTIAL_SUBCATEGORIES.duplicate()
	return []


static func get_subcategory_label(subcategory_id: String) -> String:
	for s in MARTIAL_SUBCATEGORIES:
		if str(s["id"]) == subcategory_id:
			return str(s["label"])
	return subcategory_id


static func get_entry(entry_id: String) -> Dictionary:
	ensure_loaded()
	if _by_id_cache.has(entry_id):
		return _by_id_cache[entry_id]
	return {}


static func get_faction_entry(faction_id: String) -> Dictionary:
	if faction_id == "":
		return {}
	var f := get_entry(faction_id)
	if str(f.get("category", "")) == CAT_FACTION:
		return f
	return {}


static func get_faction_name(faction_id: String) -> String:
	var f := get_faction_entry(faction_id)
	return str(f.get("name", ""))


static func get_entries_by_faction(faction_id: String) -> Array[Dictionary]:
	ensure_loaded()
	var out: Array[Dictionary] = []
	if faction_id == "":
		return out
	for e in _entries_cache:
		if str(e.get("category", "")) == CAT_FACTION:
			continue
		if str(e.get("faction_id", "")) == faction_id:
			out.append(e)
	return out


static func get_available_categories() -> Array[Dictionary]:
	ensure_loaded()
	var out: Array[Dictionary] = []
	for c in CATEGORIES:
		var cid := str(c["id"])
		if cid == CAT_ALL or not get_entries_by_category(cid).is_empty():
			out.append(c)
	return out


static func get_category_label(category_id: String) -> String:
	for c in CATEGORIES:
		if str(c["id"]) == category_id:
			return str(c["label"])
	return category_id


static func has_crack_content(entry: Dictionary) -> bool:
	var tn := str(entry.get("crack_true_name", "")).strip_edges()
	var cn := str(entry.get("crack_note", "")).strip_edges()
	return tn != "" or cn != ""


static func get_preview_texture(entry: Dictionary) -> Texture2D:
	var candidates: Array[String] = []
	var art_slot := str(entry.get("art_slot", "")).strip_edges()
	var fallback := str(entry.get("fallback_art", "")).strip_edges()
	if art_slot != "":
		candidates.append(art_slot)
	if fallback != "":
		candidates.append(fallback)
	for path in candidates:
		if _texture_cache.has(path):
			return _texture_cache[path] as Texture2D
		if ResourceLoader.exists(path):
			var tex := load(path) as Texture2D
			if tex != null:
				_texture_cache[path] = tex
				return tex
	return null


static func get_accent_color(entry: Dictionary) -> Color:
	var hex := str(entry.get("accent", "")).strip_edges()
	if hex != "" and Color.html_is_valid(hex):
		return Color.html(hex)
	return InkTheme.GOLD


static func _load_json_dict(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var txt := f.get_as_text()
	f.close()
	var json := JSON.new()
	if json.parse(txt) == OK and json.data is Dictionary:
		return json.data as Dictionary
	return {}


static func _load_lore_index() -> Dictionary:
	var idx: Dictionary = {}
	var data := _load_json_dict(LORE_PATH)
	for group_pair in [["scrolls", "scroll"], ["steles", "stele"], ["whispers", "whisper"], ["boss_cracks", "boss_crack"]]:
		var arr: Variant = data.get(group_pair[0], [])
		if not (arr is Array):
			continue
		for raw in arr:
			if not (raw is Dictionary):
				continue
			var d := (raw as Dictionary).duplicate(true)
			var lid := str(d.get("id", "")).strip_edges()
			if lid == "":
				continue
			d["_kind"] = group_pair[1]
			idx[lid] = d
	return idx


static func _merge_lore_into_entry(entry: Dictionary, lore: Dictionary) -> void:
	var kind := str(lore.get("_kind", ""))
	if kind == "scroll" or kind == "stele":
		var st := str(lore.get("surface_text", "")).strip_edges()
		if st != "":
			entry["surface_lore"] = st
		var ch := str(lore.get("crack_hint", "")).strip_edges()
		if ch != "":
			entry["crack_note"] = ch
		var ill := str(lore.get("illustration", "")).strip_edges()
		if ill != "":
			entry["art_slot"] = ill
	elif kind == "whisper":
		var txt := str(lore.get("text", "")).strip_edges()
		if txt != "":
			entry["crack_note"] = "散场低语：『%s』" % txt
	elif kind == "boss_crack":
		var true_name := str(lore.get("glitch_true_name", "")).strip_edges()
		if true_name != "" and str(entry.get("crack_true_name", "")).strip_edges() == "":
			entry["crack_true_name"] = true_name
		var whisper := str(lore.get("whisper", "")).strip_edges()
		if whisper != "" and str(entry.get("crack_note", "")).strip_edges() == "":
			entry["crack_note"] = whisper


static func _normalize_entry(entry: Dictionary) -> void:
	entry["id"] = str(entry.get("id", "")).strip_edges()
	entry["category"] = str(entry.get("category", CAT_STELE)).strip_edges()
	entry["subcategory"] = str(entry.get("subcategory", "")).strip_edges()
	entry["name"] = str(entry.get("name", entry["id"]))
	entry["subtitle"] = str(entry.get("subtitle", ""))
	entry["badge"] = str(entry.get("badge", get_category_label(entry["category"])))
	entry["faction_id"] = str(entry.get("faction_id", "")).strip_edges()
	entry["owner"] = str(entry.get("owner", ""))
	entry["trigger_label"] = str(entry.get("trigger_label", ""))
	entry["unlock_mode"] = str(entry.get("unlock_mode", "default"))
	entry["art_slot"] = str(entry.get("art_slot", "res://assets/codex/%s.png" % entry["id"]))
	entry["fallback_art"] = str(entry.get("fallback_art", ""))
	entry["monogram"] = str(entry.get("monogram", entry["name"].left(1)))
	entry["surface_lore"] = str(entry.get("surface_lore", ""))
	entry["rumor_hint"] = str(entry.get("rumor_hint", "江湖未见其详，待入阵一探虚实。"))
	entry["crack_true_name"] = str(entry.get("crack_true_name", ""))
	entry["crack_note"] = str(entry.get("crack_note", ""))
	entry["source_reference"] = str(entry.get("source_reference", ""))
	var mech: Variant = entry.get("mechanics", [])
	var clean_mech: Array[String] = []
	if mech is Array:
		for m in mech:
			var s := str(m).strip_edges()
			if s != "":
				clean_mech.append(s)
	entry["mechanics"] = clean_mech
