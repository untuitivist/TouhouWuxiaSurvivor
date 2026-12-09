class_name BulletPool
extends RefCounted

## Data-Oriented Struct-of-Arrays (SoA) Projectile Pool with flat intrusive SpatialHash.
## - Zero Dictionary hashing, zero per-frame allocations, cache-contiguous Packed*Arrays.
## - Dense active prefix [0 .. eb_count) & [0 .. pb_count) compacted via swap-and-pop.
## - Mid-frame clears mark FLAG_DEAD so spatial indices remain valid within the same tick,
##   while enemy_active_count updates immediately.

const MAX_ENEMY_BULLETS := 2400
const MAX_PLAYER_BULLETS := 512

const FLAG_ALIVE := 1
const FLAG_CLEARABLE := 2
const FLAG_GRAZED := 4

# --- Enemy Danmaku SoA ---
var eb_pos: PackedVector2Array = PackedVector2Array()
var eb_vel: PackedVector2Array = PackedVector2Array()
var eb_radius: PackedFloat32Array = PackedFloat32Array()
var eb_damage: PackedFloat32Array = PackedFloat32Array()
var eb_life: PackedFloat32Array = PackedFloat32Array()
var eb_slow: PackedFloat32Array = PackedFloat32Array()
var eb_color: PackedColorArray = PackedColorArray()
var eb_flags: PackedByteArray = PackedByteArray()
var eb_count: int = 0
var enemy_active_count: int = 0
var enemy_hash: SpatialHash = SpatialHash.new(96.0, MAX_ENEMY_BULLETS)

# --- Player Projectile SoA ---
var pb_pos: PackedVector2Array = PackedVector2Array()
var pb_vel: PackedVector2Array = PackedVector2Array()
var pb_radius: PackedFloat32Array = PackedFloat32Array()
var pb_damage: PackedFloat32Array = PackedFloat32Array()
var pb_life: PackedFloat32Array = PackedFloat32Array()
var pb_homing: PackedFloat32Array = PackedFloat32Array()
var pb_pierce: PackedInt32Array = PackedInt32Array()
var pb_color: PackedColorArray = PackedColorArray()
var pb_flags: PackedByteArray = PackedByteArray() # bit 0: clear_enemy_bullets
var pb_source: PackedStringArray = PackedStringArray()
var pb_hit_ids: Array[PackedInt32Array] = []
var pb_count: int = 0
var player_active_count: int = 0


func _init() -> void:
	eb_pos.resize(MAX_ENEMY_BULLETS)
	eb_vel.resize(MAX_ENEMY_BULLETS)
	eb_radius.resize(MAX_ENEMY_BULLETS)
	eb_damage.resize(MAX_ENEMY_BULLETS)
	eb_life.resize(MAX_ENEMY_BULLETS)
	eb_slow.resize(MAX_ENEMY_BULLETS)
	eb_color.resize(MAX_ENEMY_BULLETS)
	eb_flags.resize(MAX_ENEMY_BULLETS)

	pb_pos.resize(MAX_PLAYER_BULLETS)
	pb_vel.resize(MAX_PLAYER_BULLETS)
	pb_radius.resize(MAX_PLAYER_BULLETS)
	pb_damage.resize(MAX_PLAYER_BULLETS)
	pb_life.resize(MAX_PLAYER_BULLETS)
	pb_homing.resize(MAX_PLAYER_BULLETS)
	pb_pierce.resize(MAX_PLAYER_BULLETS)
	pb_color.resize(MAX_PLAYER_BULLETS)
	pb_flags.resize(MAX_PLAYER_BULLETS)
	pb_source.resize(MAX_PLAYER_BULLETS)
	pb_hit_ids.resize(MAX_PLAYER_BULLETS)
	for i in MAX_PLAYER_BULLETS:
		pb_hit_ids[i] = PackedInt32Array()


func spawn_enemy_bullet(pos: Vector2, vel: Vector2, radius: float, damage: float, color: Color, lifetime: float = 8.0, clearable: bool = true) -> int:
	if eb_count >= MAX_ENEMY_BULLETS:
		return -1
	var idx := eb_count
	eb_count += 1
	enemy_active_count += 1
	eb_pos[idx] = pos
	eb_vel[idx] = vel
	eb_radius[idx] = radius
	eb_damage[idx] = damage
	eb_life[idx] = lifetime
	eb_slow[idx] = 1.0
	eb_color[idx] = color
	eb_flags[idx] = FLAG_ALIVE | (FLAG_CLEARABLE if clearable else 0)
	return idx


func spawn_player_bullet(pos: Vector2, vel: Vector2, radius: float, damage: float, color: Color, pierce: int = 1, homing: float = 0.0, lifetime: float = 2.4, source_tag: String = "player_proj", clear_enemy_bullets: bool = false) -> int:
	if pb_count >= MAX_PLAYER_BULLETS:
		return -1
	var idx := pb_count
	pb_count += 1
	player_active_count += 1
	pb_pos[idx] = pos
	pb_vel[idx] = vel
	pb_radius[idx] = radius
	pb_damage[idx] = damage
	pb_life[idx] = lifetime
	pb_homing[idx] = homing
	pb_pierce[idx] = maxi(1, pierce)
	pb_color[idx] = color
	pb_flags[idx] = 1 if clear_enemy_bullets else 0
	pb_source[idx] = source_tag
	pb_hit_ids[idx] = PackedInt32Array()
	return idx


func step_enemy_bullets(dt: float, arena_limit: float) -> void:
	enemy_hash.clear()
	var i := 0
	while i < eb_count:
		var fl := eb_flags[i]
		if (fl & FLAG_ALIVE) == 0:
			_swap_pop_eb(i)
			continue
		var life := eb_life[i] - dt
		if life <= 0.0:
			enemy_active_count = maxi(0, enemy_active_count - 1)
			_swap_pop_eb(i)
			continue
		var slow := eb_slow[i]
		var pos := eb_pos[i] + eb_vel[i] * (slow * dt)
		eb_slow[i] = 1.0
		if absf(pos.x) > arena_limit or absf(pos.y) > arena_limit:
			enemy_active_count = maxi(0, enemy_active_count - 1)
			_swap_pop_eb(i)
			continue
		eb_pos[i] = pos
		eb_life[i] = life
		enemy_hash.insert(i, pos)
		i += 1


func step_player_bullets(dt: float, arena_limit: float, enemies: EnemyPool, bus: CombatBus) -> void:
	var e_scratch := enemies.enemy_hash.get_scratch()
	var i := 0
	while i < pb_count:
		var life := pb_life[i] - dt
		if life <= 0.0:
			_swap_pop_pb(i)
			continue
		var pos := pb_pos[i]
		var vel := pb_vel[i]
		var homing := pb_homing[i]
		if homing > 0.0:
			var target_idx := enemies.query_nearest_enemy(pos, 380.0)
			if target_idx >= 0:
				var desired := (enemies.e_pos[target_idx] - pos).normalized()
				var spd := vel.length()
				if spd > 1.0 and desired.length_squared() > 0.01:
					vel = (vel / spd).lerp(desired, clampf(homing * dt, 0.0, 1.0)).normalized() * spd
					pb_vel[i] = vel
		pos += vel * dt
		if absf(pos.x) > arena_limit or absf(pos.y) > arena_limit:
			_swap_pop_pb(i)
			continue
		pb_pos[i] = pos
		pb_life[i] = life

		var br := pb_radius[i]
		if (pb_flags[i] & 1) != 0:
			clear_bullets_in_circle(pos, br + 10.0, pb_source[i], "slash", bus)

		var cand_n := enemies.enemy_hash.query_circle_scratch(pos, br + 36.0)
		var hit_arr := pb_hit_ids[i]
		var alive := true
		for k in cand_n:
			var e_idx := e_scratch[k]
			if (enemies.e_flags[e_idx] & EnemyPool.FLAG_ALIVE) == 0:
				continue
			if hit_arr.has(e_idx):
				continue
			var sum_r := br + enemies.e_radius[e_idx]
			if pos.distance_squared_to(enemies.e_pos[e_idx]) <= sum_r * sum_r:
				hit_arr.append(e_idx)
				pb_hit_ids[i] = hit_arr
				enemies.apply_damage(e_idx, pb_damage[i], pb_source[i], bus)
				var rem_p := pb_pierce[i] - 1
				pb_pierce[i] = rem_p
				if rem_p <= 0:
					_swap_pop_pb(i)
					alive = false
					break
		if alive:
			i += 1


func apply_slow_zone(center: Vector2, radius: float, slow_factor: float) -> void:
	var r2 := radius * radius
	var n := enemy_hash.query_circle_scratch(center, radius + 16.0)
	var scratch := enemy_hash.get_scratch()
	for k in n:
		var idx := scratch[k]
		if (eb_flags[idx] & FLAG_ALIVE) == 0:
			continue
		if center.distance_squared_to(eb_pos[idx]) <= r2:
			eb_slow[idx] = minf(eb_slow[idx], slow_factor)


func clear_bullets_in_circle(center: Vector2, radius: float, source_tag: String, clear_type: String, bus: CombatBus) -> int:
	var cleared := 0
	var n := enemy_hash.query_circle_scratch(center, radius + 16.0)
	var scratch := enemy_hash.get_scratch()
	for k in n:
		var idx := scratch[k]
		var fl := eb_flags[idx]
		if (fl & (FLAG_ALIVE | FLAG_CLEARABLE)) != (FLAG_ALIVE | FLAG_CLEARABLE):
			continue
		var sum_r := radius + eb_radius[idx]
		var bpos := eb_pos[idx]
		if center.distance_squared_to(bpos) <= sum_r * sum_r:
			eb_flags[idx] = fl & ~FLAG_ALIVE
			enemy_active_count = maxi(0, enemy_active_count - 1)
			cleared += 1
			if bus != null:
				bus.bullet_cleared.emit(bpos, source_tag, clear_type)
	return cleared


func clear_bullets_in_arc(origin: Vector2, dir: Vector2, radius: float, half_angle_rad: float, source_tag: String, clear_type: String, bus: CombatBus) -> int:
	var cleared := 0
	var norm_dir := dir.normalized() if dir.length_squared() > 0.0001 else Vector2.RIGHT
	var cos_limit := cos(half_angle_rad)
	var n := enemy_hash.query_circle_scratch(origin, radius + 16.0)
	var scratch := enemy_hash.get_scratch()
	for k in n:
		var idx := scratch[k]
		var fl := eb_flags[idx]
		if (fl & (FLAG_ALIVE | FLAG_CLEARABLE)) != (FLAG_ALIVE | FLAG_CLEARABLE):
			continue
		var bpos := eb_pos[idx]
		var offset := bpos - origin
		var max_r := radius + eb_radius[idx]
		var d2 := offset.length_squared()
		if d2 > max_r * max_r:
			continue
		if d2 > 9.0 and offset.normalized().dot(norm_dir) < cos_limit:
			continue
		eb_flags[idx] = fl & ~FLAG_ALIVE
		enemy_active_count = maxi(0, enemy_active_count - 1)
		cleared += 1
		if bus != null:
			bus.bullet_cleared.emit(bpos, source_tag, clear_type)
	return cleared


func clear_bullets_in_line(start_pos: Vector2, end_pos: Vector2, half_width: float, source_tag: String, clear_type: String, bus: CombatBus) -> int:
	var cleared := 0
	var center := (start_pos + end_pos) * 0.5
	var query_r := start_pos.distance_to(end_pos) * 0.5 + half_width + 16.0
	var n := enemy_hash.query_circle_scratch(center, query_r)
	var scratch := enemy_hash.get_scratch()
	for k in n:
		var idx := scratch[k]
		var fl := eb_flags[idx]
		if (fl & (FLAG_ALIVE | FLAG_CLEARABLE)) != (FLAG_ALIVE | FLAG_CLEARABLE):
			continue
		var bpos := eb_pos[idx]
		var closest := Geometry2D.get_closest_point_to_segment(bpos, start_pos, end_pos)
		var limit := half_width + eb_radius[idx]
		if bpos.distance_squared_to(closest) <= limit * limit:
			eb_flags[idx] = fl & ~FLAG_ALIVE
			enemy_active_count = maxi(0, enemy_active_count - 1)
			cleared += 1
			if bus != null:
				bus.bullet_cleared.emit(bpos, source_tag, clear_type)
	return cleared


func kill_enemy_bullet(idx: int) -> void:
	if idx >= 0 and idx < eb_count and (eb_flags[idx] & FLAG_ALIVE) != 0:
		eb_flags[idx] = eb_flags[idx] & ~FLAG_ALIVE
		enemy_active_count = maxi(0, enemy_active_count - 1)


func _swap_pop_eb(idx: int) -> void:
	var last := eb_count - 1
	eb_count = last
	if idx != last:
		eb_pos[idx] = eb_pos[last]
		eb_vel[idx] = eb_vel[last]
		eb_radius[idx] = eb_radius[last]
		eb_damage[idx] = eb_damage[last]
		eb_life[idx] = eb_life[last]
		eb_slow[idx] = eb_slow[last]
		eb_color[idx] = eb_color[last]
		eb_flags[idx] = eb_flags[last]


func _swap_pop_pb(idx: int) -> void:
	var last := pb_count - 1
	pb_count = last
	player_active_count = last
	if idx != last:
		pb_pos[idx] = pb_pos[last]
		pb_vel[idx] = pb_vel[last]
		pb_radius[idx] = pb_radius[last]
		pb_damage[idx] = pb_damage[last]
		pb_life[idx] = pb_life[last]
		pb_homing[idx] = pb_homing[last]
		pb_pierce[idx] = pb_pierce[last]
		pb_color[idx] = pb_color[last]
		pb_flags[idx] = pb_flags[last]
		pb_source[idx] = pb_source[last]
		pb_hit_ids[idx] = pb_hit_ids[last]
