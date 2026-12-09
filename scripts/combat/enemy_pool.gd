class_name EnemyPool
extends RefCounted

## Data-Oriented Struct-of-Arrays (SoA) Enemy Pool with flat intrusive SpatialHash.
## Dense active prefix [0 .. e_count) compacted via swap-and-pop at the start of step().
## Mid-frame kills clear FLAG_ALIVE so spatial queries stay valid within the same tick.

const MAX_ENEMIES := 400

const FLAG_ALIVE := 1
const FLAG_BOSS := 2
const FLAG_PHASE_BROKEN := 4

var e_pos: PackedVector2Array = PackedVector2Array()
var e_vel: PackedVector2Array = PackedVector2Array()
var e_hp: PackedFloat32Array = PackedFloat32Array()
var e_max_hp: PackedFloat32Array = PackedFloat32Array()
var e_speed: PackedFloat32Array = PackedFloat32Array()
var e_radius: PackedFloat32Array = PackedFloat32Array()
var e_contact_dmg: PackedFloat32Array = PackedFloat32Array()
var e_pref_range: PackedFloat32Array = PackedFloat32Array()
var e_fire_interval: PackedFloat32Array = PackedFloat32Array()
var e_fire_timer: PackedFloat32Array = PackedFloat32Array()
var e_phase_angle: PackedFloat32Array = PackedFloat32Array()
var e_hit_flash: PackedFloat32Array = PackedFloat32Array()
var e_color: PackedColorArray = PackedColorArray()
var e_flags: PackedByteArray = PackedByteArray()
var e_def_id: PackedStringArray = PackedStringArray()
var e_name: PackedStringArray = PackedStringArray()
var e_pattern_id: PackedStringArray = PackedStringArray()
var e_crack_lore: PackedStringArray = PackedStringArray()
var e_pattern_params: Array[Dictionary] = []

var e_count: int = 0
var active_count: int = 0
var enemy_hash: SpatialHash = SpatialHash.new(96.0, MAX_ENEMIES)
var _encountered: Dictionary = {}


func _init() -> void:
	e_pos.resize(MAX_ENEMIES)
	e_vel.resize(MAX_ENEMIES)
	e_hp.resize(MAX_ENEMIES)
	e_max_hp.resize(MAX_ENEMIES)
	e_speed.resize(MAX_ENEMIES)
	e_radius.resize(MAX_ENEMIES)
	e_contact_dmg.resize(MAX_ENEMIES)
	e_pref_range.resize(MAX_ENEMIES)
	e_fire_interval.resize(MAX_ENEMIES)
	e_fire_timer.resize(MAX_ENEMIES)
	e_phase_angle.resize(MAX_ENEMIES)
	e_hit_flash.resize(MAX_ENEMIES)
	e_color.resize(MAX_ENEMIES)
	e_flags.resize(MAX_ENEMIES)
	e_def_id.resize(MAX_ENEMIES)
	e_name.resize(MAX_ENEMIES)
	e_pattern_id.resize(MAX_ENEMIES)
	e_crack_lore.resize(MAX_ENEMIES)
	e_pattern_params.resize(MAX_ENEMIES)
	for i in MAX_ENEMIES:
		e_pattern_params[i] = {}


func spawn_enemy(def: Dictionary, pos: Vector2, hp_scale: float, bus: CombatBus) -> int:
	if e_count >= MAX_ENEMIES or def.is_empty():
		return -1
	var idx := e_count
	e_count += 1
	active_count += 1

	var eid := str(def.get("id", ""))
	var max_hp := float(def.get("max_hp", 30.0)) * hp_scale
	var is_boss := str(def.get("kind", "minion")) == "boss"
	var fire_iv := float(def.get("fire_interval", 2.4))
	var accent_hex := str(def.get("accent", "#E6B464"))

	e_pos[idx] = pos
	e_vel[idx] = Vector2.ZERO
	e_hp[idx] = max_hp
	e_max_hp[idx] = max_hp
	e_speed[idx] = float(def.get("speed", 90.0))
	e_radius[idx] = float(def.get("radius", 16.0))
	e_contact_dmg[idx] = float(def.get("contact_damage", 10.0))
	e_pref_range[idx] = float(def.get("preferred_range", 180.0))
	e_fire_interval[idx] = fire_iv
	e_fire_timer[idx] = fire_iv * 0.55
	e_phase_angle[idx] = 0.0
	e_hit_flash[idx] = 0.0
	e_color[idx] = Color.html(accent_hex) if Color.html_is_valid(accent_hex) else Color(0.9, 0.7, 0.4)
	e_flags[idx] = FLAG_ALIVE | (FLAG_BOSS if is_boss else 0)
	e_def_id[idx] = eid
	e_name[idx] = str(def.get("name", eid))
	e_pattern_id[idx] = str(def.get("pattern_id", "aimed_single"))
	e_crack_lore[idx] = str(def.get("crack_lore_id", ""))
	e_pattern_params[idx] = (def.get("pattern_params", {}) as Dictionary).duplicate(true)

	if bus != null and eid != "" and not _encountered.has(eid):
		_encountered[eid] = true
		bus.enemy_encountered.emit(eid)
	if is_boss and bus != null:
		bus.boss_spawned.emit(eid, e_name[idx])
	return idx


func step(dt: float, player_pos: Vector2, arena_limit: float, bullets: BulletPool, danmaku_rate_mult: float = 1.0) -> void:
	enemy_hash.clear()
	var fire_rate := maxf(0.15, danmaku_rate_mult)
	var limit := arena_limit - 24.0
	var i := 0
	while i < e_count:
		if (e_flags[i] & FLAG_ALIVE) == 0:
			_swap_pop(i)
			continue
		var hf := e_hit_flash[i]
		if hf > 0.0:
			e_hit_flash[i] = maxf(0.0, hf - dt)

		var pos := e_pos[i]
		var to_player := player_pos - pos
		var dist := to_player.length()
		var pref := e_pref_range[i]
		var spd := e_speed[i]
		var move_dir := Vector2.ZERO
		if dist > 1.0:
			var n := to_player / dist
			if dist > pref:
				move_dir = n
			elif dist < pref * 0.62:
				move_dir = Vector2(-n.x * 0.45 - n.y * 0.65, -n.y * 0.45 + n.x * 0.65).normalized()
			else:
				move_dir = Vector2(-n.y, n.x)
		pos += move_dir * (spd * dt)
		pos.x = clampf(pos.x, -limit, limit)
		pos.y = clampf(pos.y, -limit, limit)
		e_pos[i] = pos
		e_vel[i] = move_dir * spd
		enemy_hash.insert(i, pos)

		var ft := e_fire_timer[i] - dt * fire_rate
		if ft <= 0.0 and dist <= 640.0:
			ft = e_fire_interval[i]
			var pa := e_phase_angle[i]
			BulletPatterns.emit_pattern(e_pattern_id[i], pos, player_pos, e_pattern_params[i], pa, bullets)
			e_phase_angle[i] = pa + 0.42
		e_fire_timer[i] = ft
		i += 1


func apply_damage(idx: int, damage: float, source_tag: String, bus: CombatBus, knockback_vec: Vector2 = Vector2.ZERO) -> bool:
	if idx < 0 or idx >= e_count:
		return false
	var fl := e_flags[idx]
	if (fl & FLAG_ALIVE) == 0:
		return false
	var is_boss := (fl & FLAG_BOSS) != 0
	var dmg := maxf(1.0, damage)
	var hp := e_hp[idx] - dmg
	e_hp[idx] = hp
	e_hit_flash[idx] = 0.11
	if knockback_vec.length_squared() > 0.01 and not is_boss:
		e_pos[idx] = e_pos[idx] + knockback_vec
	var pos := e_pos[idx]
	if bus != null:
		bus.enemy_damaged.emit(idx, dmg, pos, source_tag)

	if is_boss and (fl & FLAG_PHASE_BROKEN) == 0 and hp > 0.0 and hp <= e_max_hp[idx] * 0.5:
		e_flags[idx] = fl | FLAG_PHASE_BROKEN
		e_fire_interval[idx] = maxf(0.85, e_fire_interval[idx] * 0.78)
		if bus != null:
			bus.boss_phase_broken.emit(e_def_id[idx], 2, e_crack_lore[idx])

	if hp <= 0.0:
		var def_id := e_def_id[idx]
		e_flags[idx] = e_flags[idx] & ~FLAG_ALIVE
		active_count = maxi(0, active_count - 1)
		if bus != null:
			bus.enemy_killed.emit(def_id, pos, is_boss)
		return true
	return false


func damage_enemies_in_circle(center: Vector2, radius: float, damage: float, source_tag: String, bus: CombatBus, knockback: float = 0.0) -> int:
	var hits := 0
	var n := enemy_hash.query_circle_scratch(center, radius + 36.0)
	var scratch := enemy_hash.get_scratch()
	for k in n:
		var idx := scratch[k]
		if (e_flags[idx] & FLAG_ALIVE) == 0:
			continue
		var pos := e_pos[idx]
		var limit := radius + e_radius[idx]
		if center.distance_squared_to(pos) <= limit * limit:
			var kb := Vector2.ZERO
			if knockback > 0.0:
				var diff := pos - center
				kb = (diff.normalized() if diff.length_squared() > 0.1 else Vector2.RIGHT) * (knockback * 0.22)
			apply_damage(idx, damage, source_tag, bus, kb)
			hits += 1
	return hits


func damage_enemies_in_arc(origin: Vector2, dir: Vector2, radius: float, half_angle_rad: float, damage: float, source_tag: String, bus: CombatBus) -> int:
	var hits := 0
	var norm_dir := dir.normalized() if dir.length_squared() > 0.0001 else Vector2.RIGHT
	var cos_limit := cos(half_angle_rad)
	var n := enemy_hash.query_circle_scratch(origin, radius + 36.0)
	var scratch := enemy_hash.get_scratch()
	for k in n:
		var idx := scratch[k]
		if (e_flags[idx] & FLAG_ALIVE) == 0:
			continue
		var pos := e_pos[idx]
		var offset := pos - origin
		var limit := radius + e_radius[idx]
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
	var n := enemy_hash.query_circle_scratch(center, query_r)
	var scratch := enemy_hash.get_scratch()
	for k in n:
		var idx := scratch[k]
		if (e_flags[idx] & FLAG_ALIVE) == 0:
			continue
		var pos := e_pos[idx]
		var closest := Geometry2D.get_closest_point_to_segment(pos, start_pos, end_pos)
		var limit := half_width + e_radius[idx]
		if pos.distance_squared_to(closest) <= limit * limit:
			apply_damage(idx, damage, source_tag, bus)
			hits += 1
	return hits


func query_nearest_enemy(origin: Vector2, max_range: float = 520.0) -> int:
	var best_idx := -1
	var best_d2 := max_range * max_range
	var n := enemy_hash.query_circle_scratch(origin, max_range)
	var scratch := enemy_hash.get_scratch()
	for k in n:
		var idx := scratch[k]
		if (e_flags[idx] & FLAG_ALIVE) == 0:
			continue
		var d2 := origin.distance_squared_to(e_pos[idx])
		if d2 < best_d2:
			best_d2 = d2
			best_idx = idx
	return best_idx


func count_by_def_id(def_id: String) -> int:
	var n := 0
	for i in e_count:
		if (e_flags[i] & FLAG_ALIVE) != 0 and e_def_id[i] == def_id:
			n += 1
	return n


func get_active_boss() -> Dictionary:
	for i in e_count:
		if (e_flags[i] & (FLAG_ALIVE | FLAG_BOSS)) == (FLAG_ALIVE | FLAG_BOSS):
			return {"name": e_name[i], "hp": e_hp[i], "max_hp": e_max_hp[i], "def_id": e_def_id[i]}
	return {}


func _swap_pop(idx: int) -> void:
	var last := e_count - 1
	e_count = last
	if idx != last:
		e_pos[idx] = e_pos[last]
		e_vel[idx] = e_vel[last]
		e_hp[idx] = e_hp[last]
		e_max_hp[idx] = e_max_hp[last]
		e_speed[idx] = e_speed[last]
		e_radius[idx] = e_radius[last]
		e_contact_dmg[idx] = e_contact_dmg[last]
		e_pref_range[idx] = e_pref_range[last]
		e_fire_interval[idx] = e_fire_interval[last]
		e_fire_timer[idx] = e_fire_timer[last]
		e_phase_angle[idx] = e_phase_angle[last]
		e_hit_flash[idx] = e_hit_flash[last]
		e_color[idx] = e_color[last]
		e_flags[idx] = e_flags[last]
		e_def_id[idx] = e_def_id[last]
		e_name[idx] = e_name[last]
		e_pattern_id[idx] = e_pattern_id[last]
		e_crack_lore[idx] = e_crack_lore[last]
		e_pattern_params[idx] = e_pattern_params[last]
