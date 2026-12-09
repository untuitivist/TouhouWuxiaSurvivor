class_name BulletPool
extends RefCounted

## Compact data-array projectile pools (Enemy Danmaku + Player Projectiles) with SpatialHash.
## Zero Area2D/Node overhead so Web & Mobile hold 60 FPS under 1000+ bullets.
## Exposes unified spatial primitives: clear_bullets_in_arc/circle/line, slow_bullets_in_circle.

const MAX_ENEMY_BULLETS := 1400
const MAX_PLAYER_BULLETS := 512

# Enemy bullets (compact parallel dictionaries reused via free_list)
var enemy_bullets: Array[Dictionary] = []
var _enemy_free: Array[int] = []
var enemy_active_count: int = 0
var enemy_hash: SpatialHash = SpatialHash.new(96.0)

# Player projectiles (ofuda, sword waves, flying daggers)
var player_bullets: Array[Dictionary] = []
var _player_free: Array[int] = []
var player_active_count: int = 0


func _init() -> void:
	enemy_bullets.resize(MAX_ENEMY_BULLETS)
	_enemy_free.resize(MAX_ENEMY_BULLETS)
	for i in MAX_ENEMY_BULLETS:
		enemy_bullets[i] = _blank_enemy_bullet()
		_enemy_free[i] = MAX_ENEMY_BULLETS - 1 - i

	player_bullets.resize(MAX_PLAYER_BULLETS)
	_player_free.resize(MAX_PLAYER_BULLETS)
	for i in MAX_PLAYER_BULLETS:
		player_bullets[i] = _blank_player_bullet()
		_player_free[i] = MAX_PLAYER_BULLETS - 1 - i


func spawn_enemy_bullet(pos: Vector2, vel: Vector2, radius: float, damage: float, color: Color, lifetime: float = 8.0, clearable: bool = true) -> int:
	if _enemy_free.is_empty():
		return -1
	var idx: int = _enemy_free.pop_back()
	var b := enemy_bullets[idx]
	b["active"] = true
	b["pos"] = pos
	b["vel"] = vel
	b["radius"] = radius
	b["damage"] = damage
	b["color"] = color
	b["life"] = lifetime
	b["clearable"] = clearable
	b["grazed"] = false
	b["slow_mult"] = 1.0
	enemy_active_count += 1
	return idx


func spawn_player_bullet(pos: Vector2, vel: Vector2, radius: float, damage: float, color: Color, pierce: int = 1, homing: float = 0.0, lifetime: float = 2.4, source_tag: String = "player_proj", clear_enemy_bullets: bool = false) -> int:
	if _player_free.is_empty():
		return -1
	var idx: int = _player_free.pop_back()
	var b := player_bullets[idx]
	b["active"] = true
	b["pos"] = pos
	b["vel"] = vel
	b["radius"] = radius
	b["damage"] = damage
	b["color"] = color
	b["pierce"] = maxi(1, pierce)
	b["homing"] = homing
	b["life"] = lifetime
	b["source_tag"] = source_tag
	b["clear_enemy_bullets"] = clear_enemy_bullets
	(b["hit_ids"] as Dictionary).clear()
	player_active_count += 1
	return idx


func step_enemy_bullets(dt: float, arena_limit: float) -> void:
	enemy_hash.clear()
	for i in MAX_ENEMY_BULLETS:
		var b := enemy_bullets[i]
		if not b["active"]:
			continue
		var life: float = float(b["life"]) - dt
		if life <= 0.0:
			_recycle_enemy(i)
			continue
		var vel: Vector2 = b["vel"]
		var slow: float = float(b["slow_mult"])
		var pos: Vector2 = (b["pos"] as Vector2) + vel * (slow * dt)
		b["slow_mult"] = 1.0 # Reset per-tick slow zone factor; active zones re-apply each step
		if absf(pos.x) > arena_limit or absf(pos.y) > arena_limit:
			_recycle_enemy(i)
			continue
		b["pos"] = pos
		b["life"] = life
		enemy_hash.insert(i, pos)


func step_player_bullets(dt: float, arena_limit: float, enemies: EnemyPool, bus: CombatBus) -> void:
	for i in MAX_PLAYER_BULLETS:
		var b := player_bullets[i]
		if not b["active"]:
			continue
		var life: float = float(b["life"]) - dt
		if life <= 0.0:
			_recycle_player(i)
			continue
		var pos: Vector2 = b["pos"]
		var vel: Vector2 = b["vel"]
		var homing: float = float(b["homing"])
		if homing > 0.0:
			var target_idx := enemies.query_nearest_enemy(pos, 380.0)
			if target_idx >= 0:
				var desired := ((enemies.enemies[target_idx]["pos"] as Vector2) - pos).normalized()
				var spd := vel.length()
				if spd > 1.0 and desired.length_squared() > 0.01:
					var cur_dir := vel / spd
					var next_dir := cur_dir.lerp(desired, clampf(homing * dt, 0.0, 1.0)).normalized()
					vel = next_dir * spd
					b["vel"] = vel
		pos += vel * dt
		if absf(pos.x) > arena_limit or absf(pos.y) > arena_limit:
			_recycle_player(i)
			continue
		b["pos"] = pos
		b["life"] = life

		var br := float(b["radius"])
		if bool(b["clear_enemy_bullets"]):
			clear_bullets_in_circle(pos, br + 10.0, str(b["source_tag"]), "slash", bus)

		var candidates := enemies.enemy_hash.query_circle(pos, br + 36.0)
		var hit_ids: Dictionary = b["hit_ids"]
		var alive := true
		for e_idx in candidates:
			if hit_ids.has(e_idx):
				continue
			var e := enemies.enemies[e_idx]
			if not e["active"]:
				continue
			var sum_r := br + float(e["radius"])
			if pos.distance_squared_to(e["pos"] as Vector2) <= sum_r * sum_r:
				hit_ids[e_idx] = true
				enemies.apply_damage(e_idx, float(b["damage"]), str(b["source_tag"]), bus)
				var rem_pierce := int(b["pierce"]) - 1
				b["pierce"] = rem_pierce
				if rem_pierce <= 0:
					_recycle_player(i)
					alive = false
					break
		if not alive:
			continue


func apply_slow_zone(center: Vector2, radius: float, slow_factor: float) -> void:
	var r2 := radius * radius
	var candidates := enemy_hash.query_circle(center, radius + 16.0)
	for idx in candidates:
		var b := enemy_bullets[idx]
		if not b["active"]:
			continue
		if center.distance_squared_to(b["pos"] as Vector2) <= r2:
			b["slow_mult"] = minf(float(b["slow_mult"]), slow_factor)


func clear_bullets_in_circle(center: Vector2, radius: float, source_tag: String, clear_type: String, bus: CombatBus) -> int:
	var cleared := 0
	var candidates := enemy_hash.query_circle(center, radius + 16.0)
	for idx in candidates:
		var b := enemy_bullets[idx]
		if not b["active"] or not b["clearable"]:
			continue
		var sum_r := radius + float(b["radius"])
		var bpos: Vector2 = b["pos"]
		if center.distance_squared_to(bpos) <= sum_r * sum_r:
			_recycle_enemy(idx)
			cleared += 1
			if bus != null:
				bus.bullet_cleared.emit(bpos, source_tag, clear_type)
	return cleared


func clear_bullets_in_arc(origin: Vector2, dir: Vector2, radius: float, half_angle_rad: float, source_tag: String, clear_type: String, bus: CombatBus) -> int:
	var cleared := 0
	var norm_dir := dir.normalized() if dir.length_squared() > 0.0001 else Vector2.RIGHT
	var cos_limit := cos(half_angle_rad)
	var candidates := enemy_hash.query_circle(origin, radius + 16.0)
	for idx in candidates:
		var b := enemy_bullets[idx]
		if not b["active"] or not b["clearable"]:
			continue
		var bpos: Vector2 = b["pos"]
		var offset := bpos - origin
		var max_r := radius + float(b["radius"])
		var dist_sq := offset.length_squared()
		if dist_sq > max_r * max_r:
			continue
		if dist_sq > 9.0 and offset.normalized().dot(norm_dir) < cos_limit:
			continue
		_recycle_enemy(idx)
		cleared += 1
		if bus != null:
			bus.bullet_cleared.emit(bpos, source_tag, clear_type)
	return cleared


func clear_bullets_in_line(start_pos: Vector2, end_pos: Vector2, half_width: float, source_tag: String, clear_type: String, bus: CombatBus) -> int:
	var cleared := 0
	var center := (start_pos + end_pos) * 0.5
	var query_r := start_pos.distance_to(end_pos) * 0.5 + half_width + 16.0
	var candidates := enemy_hash.query_circle(center, query_r)
	for idx in candidates:
		var b := enemy_bullets[idx]
		if not b["active"] or not b["clearable"]:
			continue
		var bpos: Vector2 = b["pos"]
		var closest := Geometry2D.get_closest_point_to_segment(bpos, start_pos, end_pos)
		var limit := half_width + float(b["radius"])
		if bpos.distance_squared_to(closest) <= limit * limit:
			_recycle_enemy(idx)
			cleared += 1
			if bus != null:
				bus.bullet_cleared.emit(bpos, source_tag, clear_type)
	return cleared


func recycle_enemy_bullet(idx: int) -> void:
	if idx >= 0 and idx < MAX_ENEMY_BULLETS and enemy_bullets[idx]["active"]:
		_recycle_enemy(idx)


func _recycle_enemy(idx: int) -> void:
	enemy_bullets[idx]["active"] = false
	enemy_active_count = maxi(0, enemy_active_count - 1)
	_enemy_free.append(idx)


func _recycle_player(idx: int) -> void:
	player_bullets[idx]["active"] = false
	player_active_count = maxi(0, player_active_count - 1)
	_player_free.append(idx)


static func _blank_enemy_bullet() -> Dictionary:
	return {
		"active": false,
		"pos": Vector2.ZERO,
		"vel": Vector2.ZERO,
		"radius": 6.0,
		"damage": 10.0,
		"color": Color.WHITE,
		"life": 0.0,
		"clearable": true,
		"grazed": false,
		"slow_mult": 1.0,
	}


static func _blank_player_bullet() -> Dictionary:
	return {
		"active": false,
		"pos": Vector2.ZERO,
		"vel": Vector2.ZERO,
		"radius": 8.0,
		"damage": 12.0,
		"color": Color.WHITE,
		"pierce": 1,
		"homing": 0.0,
		"life": 0.0,
		"source_tag": "",
		"clear_enemy_bullets": false,
		"hit_ids": {},
	}
