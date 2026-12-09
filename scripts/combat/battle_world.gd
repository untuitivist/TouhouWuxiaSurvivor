class_name BattleWorld
extends RefCounted

## Pure 60Hz deterministic combat simulator (Simulation Layer).
## Zero dependency on SceneTree, Sprite2D, Audio, or HUD nodes.
## Driven strictly by step(dt, input_snapshot); all cross-system hooks flow via CombatBus.

var bus: CombatBus = CombatBus.new()
var rng: RandomNumberGenerator = RandomNumberGenerator.new()

var hero_id: String = "hero_youmu"
var hero_def: Dictionary = {}
var stage_def: Dictionary = {}
var difficulty_def: Dictionary = {}
var stats: StatBlock = StatBlock.new()

var bullets: BulletPool = BulletPool.new()
var enemies: EnemyPool = EnemyPool.new()
var orbs: OrbPool = OrbPool.new()

var techniques: Array[TechniqueBase] = []
var inner_arts: Array[InnerArtBase] = []
var ultimates: Array[UltimateSlot] = []
var skill_tree: SkillTreeState = SkillTreeState.new()
var upgrade_mode: String = "tree"

# Player kinematic & vital state
var player_pos: Vector2 = Vector2.ZERO
var player_vel: Vector2 = Vector2.ZERO
var facing_dir: Vector2 = Vector2.RIGHT
var is_focusing: bool = false
var focus_held_sec: float = 0.0

var hp: float = 100.0
var qi: float = 0.0
var xp: float = 0.0
var xp_to_next: float = 35.0
var level: int = 1

var dash_timer: float = 0.0
var dash_cooldown_left: float = 0.0
var dash_dir: Vector2 = Vector2.RIGHT
var dash_speed: float = 0.0
var dash_graze_window: float = 0.0
var invuln_timer: float = 0.0

# Run telemetry & progression
var elapsed_sec: float = 0.0
var arena_half_size: float = 1400.0
var graze_count: int = 0
var perfect_graze_count: int = 0
var cleared_bullet_count: int = 0
var kill_count: int = 0
var is_game_over: bool = false
var victory_achieved: bool = false
var endless_mode: bool = false
var waiting_for_upgrade: bool = false
var pending_choices: Array[Dictionary] = []

# Wave director internal accumulators (per enemy channel)
var _channel_accum: Dictionary = {}
var _fired_events: Dictionary = {}
var _boss_spawned: bool = false
var _vital_bonus_stacks: int = 0


func initialize(
	p_hero_id: String,
	stage_id: String = "stage_01_bamboo",
	seed_val: int = 0,
	difficulty_id: String = "normal",
	stage_override: Dictionary = {}
) -> void:
	hero_def = GameData.get_character(p_hero_id)
	if hero_def.is_empty():
		hero_def = GameData.get_character("hero_youmu")
	hero_id = str(hero_def.get("id", "hero_youmu"))

	stage_def = stage_override.duplicate(true) if not stage_override.is_empty() else GameData.get_stage(stage_id)
	difficulty_def = CurveModel.get_difficulty(stage_def, difficulty_id)
	arena_half_size = float(stage_def.get("arena_half_size", 1400.0))

	if seed_val != 0:
		rng.seed = seed_val
	else:
		rng.randomize()

	stats.init_from_dict(hero_def.get("base_stats", {}) as Dictionary)
	hp = stats.get_value("max_hp", 100.0)
	qi = 0.0
	xp = 0.0
	level = 1
	xp_to_next = CurveModel.xp_required_for_level(stage_def, level)
	player_pos = Vector2.ZERO
	player_vel = Vector2.ZERO
	facing_dir = Vector2.RIGHT
	_channel_accum.clear()

	bus.bullet_cleared.connect(_on_bullet_cleared_telemetry)
	bus.enemy_killed.connect(_on_enemy_killed)

	var starter_tech := str(hero_def.get("starter_technique", ""))
	if starter_tech != "":
		equip_technique(starter_tech)
	var starter_ult := str(hero_def.get("starter_ultimate", ""))
	if starter_ult != "":
		equip_ultimate(starter_ult)

	upgrade_mode = GameData.get_default_upgrade_mode()
	skill_tree.initialize(hero_id)


func step(dt: float, input: Dictionary) -> void:
	if is_game_over or waiting_for_upgrade:
		return
	var safe_dt := clampf(dt, 0.0, 0.05)
	elapsed_sec += safe_dt

	stats.tick(safe_dt)
	_step_player(safe_dt, input)
	_step_wave_director(safe_dt)
	var t_min := elapsed_sec / 60.0
	var dm_mult := CurveModel.sample_global(stage_def, "danmaku_rate", t_min, 1.0) * float(difficulty_def.get("danmaku_mult", 1.0))
	enemies.step(safe_dt, player_pos, arena_half_size, bullets, dm_mult)
	bullets.step_enemy_bullets(safe_dt, arena_half_size + 160.0)
	bullets.step_player_bullets(safe_dt, arena_half_size + 160.0, enemies, bus)
	_step_abilities(safe_dt)
	_step_player_collisions()
	_step_orbs(safe_dt)


func equip_technique(tech_id: String) -> TechniqueBase:
	for existing in techniques:
		if existing.id == tech_id:
			existing.on_upgrade(self)
			return existing
	var created := BehaviorRegistry.create_technique(tech_id)
	if created == null:
		return null
	techniques.append(created)
	created.on_equip(self)
	return created


func equip_inner_art(art_id: String) -> InnerArtBase:
	for existing in inner_arts:
		if existing.id == art_id:
			existing.on_upgrade(self)
			return existing
	var created := BehaviorRegistry.create_inner_art(art_id)
	if created == null:
		return null
	inner_arts.append(created)
	created.on_equip(self)
	return created


func equip_ultimate(ult_id: String) -> UltimateSlot:
	for existing in ultimates:
		if existing.id == ult_id:
			return existing
	var def := GameData.get_ultimate(ult_id)
	if def.is_empty():
		return null
	var slot := UltimateSlot.new()
	slot.setup(def)
	slot.bind_world(self)
	ultimates.append(slot)
	return slot


func invest_skill_node(node_id: String) -> bool:
	if not skill_tree.has_tree():
		return false
	var ok := skill_tree.invest_node(node_id, self, true)
	if not ok:
		return false
	if skill_tree.skill_points <= 0:
		waiting_for_upgrade = false
		pending_choices.clear()
	else:
		pending_choices = UpgradeRoller.roll_choices(self, 3)
	return true


func apply_vital_fallback() -> void:
	if skill_tree.skill_points > 0:
		skill_tree.skill_points = maxi(0, skill_tree.skill_points - 1)
	hp = minf(stats.get_value("max_hp", 100.0), hp + 30.0)
	_vital_bonus_stacks += 1
	stats.set_mod("damage_mult", "vital_elixir", "pct", 0.06 * float(_vital_bonus_stacks), -1.0)
	if skill_tree.skill_points <= 0:
		waiting_for_upgrade = false
		pending_choices.clear()


func apply_upgrade_choice(choice: Dictionary) -> void:
	var node_id := str(choice.get("node_id", ""))
	if node_id != "" and skill_tree.has_tree():
		var spend := skill_tree.skill_points > 0
		if skill_tree.invest_node(node_id, self, spend):
			if skill_tree.skill_points <= 0:
				waiting_for_upgrade = false
				pending_choices.clear()
			else:
				pending_choices = UpgradeRoller.roll_choices(self, 3)
			return
	var kind := str(choice.get("kind", ""))
	var cid := str(choice.get("id", ""))
	if kind == "technique":
		equip_technique(cid)
	elif kind == "inner_art":
		equip_inner_art(cid)
	elif kind == "ultimate":
		equip_ultimate(cid)
	elif kind == "vitality":
		apply_vital_fallback()
		return
	if skill_tree.skill_points > 0:
		skill_tree.skill_points = maxi(0, skill_tree.skill_points - 1)
	waiting_for_upgrade = false
	pending_choices.clear()


func add_qi(amount: float) -> void:
	if amount <= 0.0:
		return
	var t_min := elapsed_sec / 60.0
	var qi_curve := CurveModel.sample_global(stage_def, "qi_drop_mult", t_min, 1.0)
	var qi_diff := float(difficulty_def.get("qi_mult", 1.0))
	var max_q := stats.get_value("max_qi", 100.0)
	qi = minf(max_q, qi + amount * stats.get_value("qi_gain_mult", 1.0) * qi_curve * qi_diff)


func grant_invuln(duration: float) -> void:
	invuln_timer = maxf(invuln_timer, duration)


func refund_dash_cooldown_ratio(ratio: float) -> void:
	var full_cd := stats.get_value("dash_cooldown", 1.35)
	dash_cooldown_left = maxf(0.0, dash_cooldown_left - full_cd * clampf(ratio, 0.0, 1.0))


func get_aim_direction(max_range: float = 380.0) -> Vector2:
	var near_idx := enemies.query_nearest_enemy(player_pos, max_range)
	if near_idx >= 0:
		var diff := enemies.e_pos[near_idx] - player_pos
		if diff.length_squared() > 0.01:
			return diff.normalized()
	return facing_dir if facing_dir.length_squared() > 0.01 else Vector2.RIGHT


func get_render_objects() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for t in techniques:
		out.append_array(t.get_render_objects())
	for a in inner_arts:
		out.append_array(a.get_render_objects())
	return out


func get_hud_snapshot() -> Dictionary:
	var ult_list: Array[Dictionary] = []
	for u in ultimates:
		ult_list.append({
			"id": u.id,
			"name": str(u.def.get("name", u.id)),
			"trigger_kind": u.trigger_kind,
			"ratio": u.get_progress_ratio(),
			"cooldown_left": u.cooldown_left,
			"accent": str(u.def.get("accent", "#E8C35A")),
		})
	var boss := enemies.get_active_boss()
	return {
		"hero_id": hero_id,
		"hero_name": str(hero_def.get("name", hero_id)),
		"hp": hp,
		"max_hp": stats.get_value("max_hp", 100.0),
		"qi": qi,
		"max_qi": stats.get_value("max_qi", 100.0),
		"xp": xp,
		"xp_to_next": xp_to_next,
		"level": level,
		"elapsed_sec": elapsed_sec,
		"graze_count": graze_count,
		"perfect_graze_count": perfect_graze_count,
		"cleared_bullet_count": cleared_bullet_count,
		"kill_count": kill_count,
		"enemy_count": enemies.active_count,
		"bullet_count": bullets.enemy_active_count,
		"dash_ready_ratio": 1.0 - clampf(dash_cooldown_left / maxf(0.1, stats.get_value("dash_cooldown", 1.35)), 0.0, 1.0),
		"is_focusing": is_focusing,
		"ultimates": ult_list,
		"boss_active": not boss.is_empty(),
		"boss_name": str(boss.get("name", "")),
		"boss_hp": float(boss.get("hp", 0.0)),
		"boss_max_hp": float(boss.get("max_hp", 1.0)),
		"is_game_over": is_game_over,
		"victory_achieved": victory_achieved,
		"waiting_for_upgrade": waiting_for_upgrade,
	}


func get_run_summary() -> Dictionary:
	return {
		"hero_id": hero_id,
		"hero_name": str(hero_def.get("name", hero_id)),
		"elapsed_sec": elapsed_sec,
		"level": level,
		"kill_count": kill_count,
		"graze_count": graze_count,
		"perfect_graze_count": perfect_graze_count,
		"cleared_bullet_count": cleared_bullet_count,
		"victory": victory_achieved,
	}


func _step_player(dt: float, input: Dictionary) -> void:
	if invuln_timer > 0.0:
		invuln_timer = maxf(0.0, invuln_timer - dt)
	if dash_cooldown_left > 0.0:
		dash_cooldown_left = maxf(0.0, dash_cooldown_left - dt)
	if dash_graze_window > 0.0:
		dash_graze_window = maxf(0.0, dash_graze_window - dt)

	var move_vec: Vector2 = (input.get("move", Vector2.ZERO) as Vector2).limit_length(1.0)
	var want_focus := bool(input.get("focus", false))
	var want_dash := bool(input.get("dash", false))

	if move_vec.length_squared() > 0.01:
		facing_dir = move_vec.normalized()

	if want_focus:
		is_focusing = true
		focus_held_sec += dt
		bus.focus_tick.emit(dt, focus_held_sec)
	else:
		if is_focusing and focus_held_sec > 0.0:
			bus.focus_released.emit(focus_held_sec, player_pos)
		is_focusing = false
		focus_held_sec = 0.0

	if want_dash and dash_timer <= 0.0 and dash_cooldown_left <= 0.0:
		var dur := maxf(0.06, stats.get_value("dash_duration", 0.16))
		var dist := stats.get_value("dash_distance", 160.0)
		dash_dir = move_vec.normalized() if move_vec.length_squared() > 0.01 else facing_dir
		dash_timer = dur
		dash_speed = dist / dur
		dash_cooldown_left = stats.get_value("dash_cooldown", 1.35)
		dash_graze_window = dur + 0.12
		grant_invuln(stats.get_value("dash_invuln", 0.24))
		bus.dash_started.emit(player_pos, dash_dir)

	if dash_timer > 0.0:
		dash_timer -= dt
		player_vel = dash_dir * dash_speed
		if dash_timer <= 0.0:
			dash_timer = 0.0
			bus.dash_finished.emit(player_pos)
	else:
		var spd := stats.get_value("focus_speed", 118.0) if is_focusing else stats.get_value("move_speed", 255.0)
		player_vel = move_vec * spd

	player_pos += player_vel * dt
	player_pos.x = clampf(player_pos.x, -arena_half_size + 28.0, arena_half_size - 28.0)
	player_pos.y = clampf(player_pos.y, -arena_half_size + 28.0, arena_half_size - 28.0)


func _step_abilities(dt: float) -> void:
	for t in techniques:
		t.on_tick(self, dt)
	for a in inner_arts:
		a.on_tick(self, dt)
	for u in ultimates:
		u.tick(self, dt)


func _step_player_collisions() -> void:
	var hit_r := stats.get_value("hitbox_radius", 5.5)
	var graze_r := stats.get_value("graze_radius", 40.0)
	var b_n := bullets.enemy_hash.query_circle_scratch(player_pos, graze_r + 24.0)
	var b_scratch := bullets.enemy_hash.get_scratch()

	for k in b_n:
		var idx := b_scratch[k]
		var fl := bullets.eb_flags[idx]
		if (fl & BulletPool.FLAG_ALIVE) == 0:
			continue
		var bpos := bullets.eb_pos[idx]
		var br := bullets.eb_radius[idx]
		var d2 := player_pos.distance_squared_to(bpos)

		# Inner core hit check
		var hit_sum := hit_r + br
		if invuln_timer <= 0.0 and d2 <= hit_sum * hit_sum:
			var dmg := bullets.eb_damage[idx]
			bullets.kill_enemy_bullet(idx)
			_apply_player_damage(dmg)
			continue

		# Outer graze ring check (once per bullet)
		if (fl & BulletPool.FLAG_GRAZED) == 0:
			var graze_sum := graze_r + br
			if d2 <= graze_sum * graze_sum:
				bullets.eb_flags[idx] = fl | BulletPool.FLAG_GRAZED
				graze_count += 1
				var is_perfect := dash_graze_window > 0.0
				if is_perfect:
					perfect_graze_count += 1
					add_qi(6.5)
				else:
					add_qi(2.2)
				bus.bullet_grazed.emit(bpos, is_perfect)

	# Contact collision against enemies
	if invuln_timer <= 0.0:
		var e_n := enemies.enemy_hash.query_circle_scratch(player_pos, 48.0)
		var e_scratch := enemies.enemy_hash.get_scratch()
		for k in e_n:
			var e_idx := e_scratch[k]
			if (enemies.e_flags[e_idx] & EnemyPool.FLAG_ALIVE) == 0:
				continue
			var limit := hit_r + enemies.e_radius[e_idx]
			if player_pos.distance_squared_to(enemies.e_pos[e_idx]) <= limit * limit:
				_apply_player_damage(enemies.e_contact_dmg[e_idx])
				break


func _apply_player_damage(damage: float) -> void:
	if invuln_timer > 0.0 or is_game_over:
		return
	var max_hp := stats.get_value("max_hp", 100.0)
	hp = maxf(0.0, hp - maxf(1.0, damage))
	grant_invuln(stats.get_value("hit_invuln", 0.60))

	# Pillars contract: taking a hit triggers a tight protective bullet micro-clear + pushback
	var clear_r := stats.get_value("hit_clear_radius", 115.0)
	bullets.clear_bullets_in_circle(player_pos, clear_r, "hit_recovery", "hit_clear", bus)
	enemies.damage_enemies_in_circle(player_pos, clear_r, 4.0, "hit_recovery", bus, 140.0)
	bus.shockwave_vfx.emit(player_pos, clear_r, Color(0.95, 0.32, 0.28, 0.92))
	bus.player_damaged.emit(damage, hp, max_hp, player_pos)

	if hp <= 0.0:
		is_game_over = true
		bus.run_ended.emit(false, get_run_summary())


func _step_orbs(dt: float) -> void:
	var pickup_r := stats.get_value("pickup_radius", 100.0) * (1.28 if is_focusing else 1.0)
	var gained := orbs.step(dt, player_pos, pickup_r, bus)
	if float(gained["qi"]) > 0.0:
		add_qi(float(gained["qi"]))
	if float(gained["heal"]) > 0.0:
		hp = minf(stats.get_value("max_hp", 100.0), hp + float(gained["heal"]))
	if float(gained["xp"]) > 0.0:
		xp += float(gained["xp"]) * float(difficulty_def.get("xp_mult", 1.0))
		if xp >= xp_to_next:
			xp -= xp_to_next
			level += 1
			xp_to_next = CurveModel.xp_required_for_level(stage_def, level)
			skill_tree.skill_points += 1
			pending_choices = UpgradeRoller.roll_choices(self, 3)
			waiting_for_upgrade = true
			bus.level_up_ready.emit(level, pending_choices)


func _step_wave_director(dt: float) -> void:
	if stage_def.is_empty():
		return

	var dur_min := maxf(1.0, float(stage_def.get("duration_min", 15.0)))
	var t_min := elapsed_sec / 60.0
	var smooth := str(stage_def.get("curve_interpolation", "smooth")) == "smooth"
	var spawn_mult := float(difficulty_def.get("spawn_mult", 1.0))
	var hp_mult := float(difficulty_def.get("hp_mult", 1.0))

	# Endless scaling beyond duration_min
	var endless_cfg: Dictionary = stage_def.get("endless", {}) as Dictionary
	var extra_min := maxf(0.0, t_min - dur_min)
	var endless_spawn := 1.0 + extra_min * float(endless_cfg.get("spawn_scale_per_min", 0.14))
	var hp_scale := (CurveModel.sample_global(stage_def, "hp_scale", minf(t_min, dur_min), 1.0) + extra_min * float(endless_cfg.get("hp_scale_per_min", 0.24))) * hp_mult
	var global_cap := int(endless_cfg.get("max_enemies_cap", 110))

	# Scheduled landmark/miniboss events
	var events: Variant = stage_def.get("scheduled_events", [])
	if events is Array:
		for i in events.size():
			if _fired_events.has(i):
				continue
			var ev := events[i] as Dictionary
			if elapsed_sec >= float(ev.get("time_sec", 99999.0)):
				_fired_events[i] = true
				var eid := str(ev.get("enemy_id", ""))
				if eid != "":
					var def := GameData.get_enemy(eid)
					enemies.spawn_enemy(def, _pick_ring_spawn_pos(440.0), hp_scale, bus)

	# Rival Boss arrival (never mirror-match current hero)
	var boss_sec := float(stage_def.get("boss_spawn_sec", 780.0))
	if not _boss_spawned and elapsed_sec >= boss_sec:
		_boss_spawned = true
		var rival_id := str(hero_def.get("rival_boss_id", "boss_reimu"))
		var bdef := GameData.get_enemy(rival_id)
		if not bdef.is_empty():
			enemies.spawn_enemy(bdef, _pick_ring_spawn_pos(460.0), hp_mult, bus)

	# Per-enemy independent curve channels (data-driven: adding a JSON channel spawns automatically)
	var channels: Variant = stage_def.get("enemy_channels", [])
	if channels is Array:
		for ch_raw in channels:
			var ch := ch_raw as Dictionary
			var eid := str(ch.get("id", ""))
			if eid == "":
				continue
			var rate := CurveModel.sample_points(ch.get("points", []) as Array, minf(t_min, dur_min), smooth) * spawn_mult * endless_spawn
			if rate <= 0.0001:
				continue
			var acc := float(_channel_accum.get(eid, 0.35)) + rate * dt
			if acc >= 1.0:
				var max_conc := int(ch.get("max_concurrent", 48))
				var cur_same := enemies.count_by_def_id(eid)
				var edef := GameData.get_enemy(eid)
				while acc >= 1.0:
					acc -= 1.0
					if enemies.active_count < global_cap and cur_same < max_conc and not edef.is_empty():
						enemies.spawn_enemy(edef, _pick_ring_spawn_pos(rng.randf_range(430.0, 560.0)), hp_scale, bus)
						cur_same += 1
			_channel_accum[eid] = acc


func _pick_ring_spawn_pos(dist: float) -> Vector2:
	var ang := rng.randf_range(0.0, TAU)
	var pos := player_pos + Vector2.from_angle(ang) * dist
	pos.x = clampf(pos.x, -arena_half_size + 40.0, arena_half_size - 40.0)
	pos.y = clampf(pos.y, -arena_half_size + 40.0, arena_half_size - 40.0)
	return pos


func _on_bullet_cleared_telemetry(_pos: Vector2, _source_tag: String, _clear_type: String) -> void:
	cleared_bullet_count += 1


func _on_enemy_killed(def_id: String, pos: Vector2, is_boss: bool) -> void:
	kill_count += 1
	var def := GameData.get_enemy(def_id)
	var xp_v := float(def.get("xp_value", 10.0))
	var qi_v := float(def.get("qi_value", 4.0))
	orbs.spawn_orb(pos + Vector2(-8.0, 0.0), "xp", xp_v)
	orbs.spawn_orb(pos + Vector2(8.0, 0.0), "qi", qi_v)
	if is_boss:
		victory_achieved = true
		endless_mode = true
		bus.run_ended.emit(true, get_run_summary())
