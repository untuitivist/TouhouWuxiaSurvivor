class_name StatBlock
extends RefCounted

## Unified attribute modifier pipeline.
## Final value = (base + sum(flat)) * max(0.05, 1.0 + sum(pct)) * product(mult).
## Supports permanent named modifiers and auto-expiring timed buffs so inner arts,
## upgrades, and status effects never overwrite or corrupt each other.

var _base: Dictionary = {}
var _mods: Array[Dictionary] = []
var _cache: Dictionary = {}
var _dirty: bool = true


func init_from_dict(base_stats: Dictionary) -> void:
	_base.clear()
	_mods.clear()
	for k in base_stats.keys():
		_base[str(k)] = float(base_stats[k])
	_dirty = true


func set_base(stat: String, value: float) -> void:
	_base[stat] = value
	_dirty = true


func get_base(stat: String, fallback: float = 0.0) -> float:
	return float(_base.get(stat, fallback))


func set_mod(stat: String, source_id: String, op: String, value: float, duration: float = -1.0) -> void:
	# Replace existing modifier with the same (stat, source_id, op) to stay idempotent.
	for m in _mods:
		if m["stat"] == stat and m["source"] == source_id and m["op"] == op:
			m["value"] = value
			m["remaining"] = duration
			_dirty = true
			return
	_mods.append({
		"stat": stat,
		"source": source_id,
		"op": op, # "flat" | "pct" | "mult"
		"value": value,
		"remaining": duration, # < 0 means permanent
	})
	_dirty = true


func remove_source(source_id: String) -> void:
	var kept: Array[Dictionary] = []
	var changed := false
	for m in _mods:
		if m["source"] == source_id:
			changed = true
		else:
			kept.append(m)
	if changed:
		_mods = kept
		_dirty = true


func tick(dt: float) -> void:
	if _mods.is_empty():
		return
	var write_idx := 0
	var expired := false
	for i in _mods.size():
		var m := _mods[i]
		var rem: float = m["remaining"]
		if rem >= 0.0:
			rem -= dt
			if rem <= 0.0:
				expired = true
				continue
			m["remaining"] = rem
		_mods[write_idx] = m
		write_idx += 1
	if expired:
		_mods.resize(write_idx)
		_dirty = true


func get_value(stat: String, fallback: float = 0.0) -> float:
	if _dirty:
		_recompute()
	return float(_cache.get(stat, fallback))


func _recompute() -> void:
	_cache.clear()
	var flats: Dictionary = {}
	var pcts: Dictionary = {}
	var mults: Dictionary = {}
	var stat_keys: Dictionary = {}

	for k in _base.keys():
		stat_keys[k] = true
	for m in _mods:
		var s: String = m["stat"]
		stat_keys[s] = true
		var op: String = m["op"]
		var val: float = m["value"]
		if op == "flat":
			flats[s] = float(flats.get(s, 0.0)) + val
		elif op == "pct":
			pcts[s] = float(pcts.get(s, 0.0)) + val
		elif op == "mult":
			mults[s] = float(mults.get(s, 1.0)) * val

	for s in stat_keys.keys():
		var b := float(_base.get(s, 0.0))
		var f := float(flats.get(s, 0.0))
		var p := maxf(0.05, 1.0 + float(pcts.get(s, 0.0)))
		var mu := float(mults.get(s, 1.0))
		_cache[s] = (b + f) * p * mu
	_dirty = false
