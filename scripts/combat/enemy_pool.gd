class_name EnemyPool
extends RefCounted

## Compact struct-array enemy pool + SpatialHash.
## Handles movement, pattern firing, boss phase breaks, and unified area-damage queries.

const MAX_ENEMIES := 360

var enemies: Array[Dictionary] = []
var _free: Array[int] = []
var active_count: int = 0
var enemy_hash: SpatialHash = SpatialHash.new(96.0)
var _encountered: Dictionary = {}


func _init() -> void:
	enemies.resize(MAX_ENEMIES)
	_free.resize(MAX_ENEMIES)
	for i in MAX_ENEMIES:
		enemies[i] = _blank_enemy()
		_free[i] = MAX_ENEMIES - 1 - i


func spawn_enemy(def: Dictionary, pos: Vector2, hp_scale: float, bus: CombatBus) -> int:
	if _free.is_empty() or def.is_empty():
		return -1
	var idx: int = _free.pop_back()
	var e := enemies[idx]
	var eid := str(def.get("id", ""))
	var max_hp := float(def.get("max_hp", 30.0)) * hp_scale
	var kind := str(def.get("kind", "minion"))
	e["active"] = true
	e["def_id"] = eid
	e["name"] = str(def.get("name", eid))
	e["kind"] = kind
	e["is_boss"] = kind == "boss"
	e["pos"] = pos
	e["vel"] = Vector2.ZERO
	e["hp"] = max_hp
	e["max_hp"] = max_hp
	e["speed"] = float(def.get("speed", 90.0))
	e["radius"] = float(def.get("radius", 16.0))
	e["contact_damage"] = float(def.get("contact_damage", 10.0))
	e["xp_value"] = float(def.get("xp_value", 10.0))
	e["qi_value"] = float(def.get("qi_value", 4.0))
	e["preferred_range"] = float(def.get("preferred_range", 180.0))
	e["fire_interval"] = float(def.get("fire_interval", 2.4))
	e["fire_timer"] = float(def.get("fire_interval", 2.4)) * 0.55
	e["pattern_id"] = str(def.get("pattern_id", "aimed_single"))
	e["pattern_params"] = (def.get("pattern_params", {}) as Dictionary).duplicate(true)
	e["crack_lore_id"] = str(def.get("crack_lore_id", ""))
	e["phase_broken"] = false
	e["hit_flash"] = 0.0
	e["phase_angle"] = 0.0
	e["art_slot"] = str(def.get("art_slot", ""))
	var accent_hex := str(def.get("accent", "#E6B464"))
	e["color"] = Color.html(accent_hex) if Color.html_is_valid(accent_hex) else Color(0.9, 0.7, 0.4)
	active_count += 1

	if bus != null and eid != "" and not _encountered.has(eid):
		_encountered[eid] = true
		bus.enemy_encountered.emit(eid)
	if bool(e["is_boss"]) and bus != null:
		bus.boss_spawned.emit(eid, str(e["name"]))
	return idx


func step(dt: float, player_pos: Vector2, arena_limit: float, bullets: BulletPool, danmaku_rate_mult: float = 1.0) -> void:
	enemy_hash.clear()
	var fire_rate := maxf(0.15, danmaku_rate_mult)
	for i in MAX_ENEMIES:
		var e := enemies[i]
		if not e["active"]:
			continue
		if float(e["hit_flash"]) > 0.0:
			e["hit_flash"] = maxf(0.0, float(e["hit_flash"]) - dt)

		var pos: Vector2 = e["pos"]
		var to_player := player_pos - pos
		var dist := to_player.length()
		var pref_range: float = float(e["preferred_range"])
		var spd: float = float(e["speed"])
		var move_dir := Vector2.ZERO
		if dist > 1.0:
			var n := to_player / dist
			if dist > pref_range:
				move_dir = n
			elif dist < pref_range * 0.62:
				move_dir = -n * 0.45 + Vector2(-n.y, n.x) * 0.65
			else:
				move_dir = Vector2(-n.y, n.x) * 0.55
		pos += move_dir.normalized() * spd * dt
		pos.x = clampf(pos.x, -arena_limit + 24.0, arena_limit - 24.0)
		pos.y = clampf(pos.y, -arena_limit + 24.0, arena_limit - 24.0)
		e["pos"] = pos
		e["vel"] = move_dir * spd
		enemy_hash.insert(i, pos)

		var fire_t: float = float(e["fire_timer"]) - dt * fire_rate
		if fire_t <= 0.0 and dist <= 640.0:
			fire_t = float(e["fire_interval"])
			BulletPatterns.emit_pattern(
				str(e["pattern_id"]),
				pos,
				player_pos,
				e["pattern_params"] as Dictionary,
				float(e["phase_angle"]),
				bullets
			)
			e["phase_angle"] = float(e["phase_angle"]) + 0.42
		e["fire_timer"] = fire_t


func count_by_def_id(def_id: String) -> int:
	var n := 0
	for i in MAX_ENEMIES:
		var e := enemies[i]
		if e["active"] and str(e["def_id"]) == def_id:
			n += 1
	return n


func apply_damage(idx: int, damage: float, source_tag: String, bus: CombatBus, knockback_vec: Vector2 = Vector2.ZERO) -> bool:
	if idx < 0 or idx >= MAX_ENEMIES:
		return false
	var e := enemies[idx]
	if not e["active"]:
		return false
	var dmg := maxf(1.0, damage)
	var hp := float(e["hp"]) - dmg
	e["hp"] = hp
	e["hit_flash"] = 0.11
	if knockback_vec.length_squared() > 0.01 and not bool(e["is_boss"]):
		e["pos"] = (e["pos"] as Vector2) + knockback_vec
	var pos: Vector2 = e["pos"]
	if bus != null:
		bus.enemy_damaged.emit(idx, dmg, pos, source_tag)

	if bool(e["is_boss"]) and not bool(e["phase_broken"]) and hp > 0.0 and hp <= float(e["max_hp"]) * 0.5:
		e["phase_broken"] = true
		e["fire_interval"] = maxf(0.85, float(e["fire_interval"]) * 0.78)
		if bus != null:
			bus.boss_phase_broken.emit(str(e["def_id"]), 2, str(e["crack_lore_id"]))

	if hp <= 0.0:
		var def_id := str(e["def_id"])
		var is_boss := bool(e["is_boss"])
		e["active"] = false
		active_count = maxi(0, active_count - 1)
		_free.append(idx)
		if bus != null:
			bus.enemy_killed.emit(def_id, pos, is_boss)
		return true
	return false


func damage_enemies_in_circle(center: Vector2, radius: float, damage: float, source_tag: String, bus: CombatBus, knockback: float = 0.0) -> int:
	var hits := 0
	var candidates := enemy_hash.query_circle(center, radius + 36.0)
	for idx in candidates:
		var e := enemies[idx]
		if not e["active"]:
			continue
		var pos: Vector2 = e["pos"]
		var limit := radius + float(e["radius"])
		if center.distance_squared_to(pos) <= limit * limit:
			var kb := Vector2.ZERO
			if knockback > 0.0:
				var diff := pos - center
				kb = (diff.normalized() if diff.length_squared() > 0.1 else Vector2.RIGHT) * knockback * 0.22
			apply_damage(idx, damage, source_tag, bus, kb)
			hits += 1
	return hits


func damage_enemies_in_arc(origin: Vector2, dir: Vector2, radius: float, half_angle_rad: float, damage: float, source_tag: String, bus: CombatBus) -> int:
	var hits := 0
	var norm_dir := dir.normalized() if dir.length_squared() > 0.0001 else Vector2.RIGHT
	var cos_limit := cos(half_angle_rad)
	var candidates := enemy_hash.query_circle(origin, radius + 36.0)
	for idx in candidates:
		var e := enemies[idx]
		if not e["active"]:
			continue
		var pos: Vector2 = e["pos"]
		var offset := pos - origin
		var limit := radius + float(e["radius"])
		var d2 := offset.length_squared()
		if d2 > limit * limit:
			continue
		if d2 > 16.0 and offset.normalized().dot(norm_dir) < cos_limit:
			continue
		apply_damage(idx, damage, source_tag, bus)
		hits += 1
	return hits


func damage_enemies_in_line(start_pos: Vector2, end_pos: Vector2, half_width: float, damage: float, source_tag: String, bus: CombatBus) -> int:
	var hits := 0
	var center := (start_pos + end_pos) * 0.5
	var query_r := start_pos.distance_to(end_pos) * 0.5 + half_width + 36.0
	var candidates := enemy_hash.query_circle(center, query_r)
	for idx in candidates:
		var e := enemies[idx]
		if not e["active"]:
			continue
		var pos: Vector2 = e["pos"]
		var closest := Geometry2D.get_closest_point_to_segment(pos, start_pos, end_pos)
		var limit := half_width + float(e["radius"])
		if pos.distance_squared_to(closest) <= limit * limit:
			apply_damage(idx, damage, source_tag, bus)
			hits += 1
	return hits


func query_nearest_enemy(origin: Vector2, max_range: float = 520.0) -> int:
	var best_idx := -1
	var best_d2 := max_range * max_range
	var candidates := enemy_hash.query_circle(origin, max_range)
	for idx in candidates:
		var e := enemies[idx]
		if not e["active"]:
			continue
		var d2 := origin.distance_squared_to(e["pos"] as Vector2)
		if d2 < best_d2:
			best_d2 = d2
			best_idx = idx
	return best_idx


func get_active_boss() -> Dictionary:
	for i in MAX_ENEMIES:
		var e := enemies[i]
		if e["active"] and bool(e["is_boss"]):
			return e
	return {}


static func _blank_enemy() -> Dictionary:
	return {
		"active": false,
		"def_id": "",
		"name": "",
		"kind": "minion",
		"is_boss": false,
		"pos": Vector2.ZERO,
		"vel": Vector2.ZERO,
		"hp": 0.0,
		"max_hp": 1.0,
		"speed": 80.0,
		"radius": 16.0,
		"contact_damage": 10.0,
		"xp_value": 10.0,
		"qi_value": 4.0,
		"preferred_range": 180.0,
		"fire_interval": 2.4,
		"fire_timer": 1.2,
		"pattern_id": "aimed_single",
		"pattern_params": {},
		"crack_lore_id": "",
		"phase_broken": false,
		"hit_flash": 0.0,
		"phase_angle": 0.0,
		"art_slot": "",
		"color": Color.WHITE,
	}
