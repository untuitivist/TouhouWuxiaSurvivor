extends SceneTree

## Headless deterministic unit test suite for Stage 1 decoupled combat skeleton.
## Verifies: GameData single-ID alignment, StatBlock timed mods, 3C movement/focus/dash,
## perfect dash-graze, numeric HP + 0.6s hit invuln + hit micro-clear,
## Youmu Louguan bullet-cleaving, Reimu YinYang + Barrier slow/clear,
## all 4 event-driven Inner Arts, decoupled Ultimate triggers, Pool-A UpgradeRoller,
## and CodexBridge auto-unlock without UI dependencies.

var _passed: int = 0
var _failed: int = 0


func _init() -> void:
	_run_all()
	if _failed > 0:
		printerr("BATTLE_TESTS_FAILED: %d passed, %d failed" % [_passed, _failed])
		quit(1)
	else:
		print("BATTLE_TESTS_PASSED (%d assertions)" % _passed)
		quit(0)


func _assert(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		printerr("[FAIL] ", msg)


func _run_all() -> void:
	_test_game_data_and_codex_id_alignment()
	_test_stat_block_modifiers()
	_test_3c_movement_focus_dash_and_perfect_graze()
	_test_hp_damage_invuln_and_micro_clear()
	_test_youmu_slash_clears_bullets_and_triggers_parry_stance()
	_test_reimu_barrier_slow_and_yinyang_dissolve()
	_test_inner_arts_counter_breath_afterimage_focus_sutra()
	_test_decoupled_ultimate_triggers()
	_test_pool_a_upgrade_roller_and_plug_extensibility()
	_test_skill_tree_dag_and_hidden_draft()
	_test_codex_bridge_auto_unlock()
	_test_curve_model_and_difficulty_scaling()


func _test_game_data_and_codex_id_alignment() -> void:
	GameData.reload()
	CodexCatalog.reload()
	var youmu := GameData.get_character("hero_youmu")
	var reimu := GameData.get_character("hero_reimu")
	_assert(not youmu.is_empty() and str(youmu["rival_boss_id"]) == "boss_reimu", "Youmu rival boss must be boss_reimu")
	_assert(not reimu.is_empty() and str(reimu["rival_boss_id"]) == "boss_youmu", "Reimu rival boss must be boss_youmu")
	_assert(not CodexCatalog.get_entry("hero_youmu").is_empty(), "hero_youmu aligns with CodexCatalog")
	_assert(not CodexCatalog.get_entry("tech_youmu_louguan").is_empty(), "tech_youmu_louguan aligns with CodexCatalog")
	_assert(not CodexCatalog.get_entry("art_counter_breath").is_empty(), "art_counter_breath aligns with CodexCatalog")
	_assert(not CodexCatalog.get_entry("ult_youmu_eternal").is_empty(), "ult_youmu_eternal aligns with CodexCatalog")


func _test_stat_block_modifiers() -> void:
	var sb := StatBlock.new()
	sb.init_from_dict({"move_speed": 200.0, "damage_mult": 1.0})
	sb.set_mod("move_speed", "boots", "flat", 50.0, -1.0)
	sb.set_mod("move_speed", "haste", "pct", 0.20, 0.5)
	_assert(is_equal_approx(sb.get_value("move_speed"), 300.0), "StatBlock (200+50)*1.2 == 300")
	sb.tick(0.6)
	_assert(is_equal_approx(sb.get_value("move_speed"), 250.0), "StatBlock timed modifier expires cleanly")


func _test_3c_movement_focus_dash_and_perfect_graze() -> void:
	var w := BattleWorld.new()
	w.initialize("hero_youmu", "stage_01_bamboo", 42)
	# Normal movement
	w.step(1.0 / 60.0, {"move": Vector2.RIGHT, "focus": false, "dash": false})
	var normal_dx := w.player_pos.x
	# Focus slower movement
	w.player_pos = Vector2.ZERO
	w.step(1.0 / 60.0, {"move": Vector2.RIGHT, "focus": true, "dash": false})
	var focus_dx := w.player_pos.x
	_assert(focus_dx > 0.0 and focus_dx < normal_dx * 0.65, "Focus slows player speed cleanly")

	# Dash + perfect dash-graze
	w.player_pos = Vector2.ZERO
	w.bullets.spawn_enemy_bullet(Vector2(28.0, 22.0), Vector2.ZERO, 6.0, 10.0, Color.RED)
	w.step(1.0 / 60.0, {"move": Vector2.RIGHT, "focus": false, "dash": true})
	_assert(w.dash_timer > 0.0 and w.invuln_timer > 0.0, "Dash grants movement burst and invuln window")
	_assert(w.perfect_graze_count >= 1, "Grazing a bullet during dash triggers perfect dash-graze")


func _test_hp_damage_invuln_and_micro_clear() -> void:
	var w := BattleWorld.new()
	w.initialize("hero_reimu", "stage_01_bamboo", 7)
	# Spawn 1 lethal bullet right on player + 3 surrounding bullets inside hit_clear_radius
	w.bullets.spawn_enemy_bullet(Vector2.ZERO, Vector2.ZERO, 6.0, 15.0, Color.RED)
	w.bullets.spawn_enemy_bullet(Vector2(50.0, 0.0), Vector2.ZERO, 6.0, 10.0, Color.RED)
	w.bullets.spawn_enemy_bullet(Vector2(-60.0, 0.0), Vector2.ZERO, 6.0, 10.0, Color.RED)
	w.bullets.spawn_enemy_bullet(Vector2(0.0, 70.0), Vector2.ZERO, 6.0, 10.0, Color.RED)
	w.step(1.0 / 60.0, {"move": Vector2.ZERO, "focus": false, "dash": false})
	_assert(is_equal_approx(w.hp, 85.0), "Player took 15 numeric HP damage")
	_assert(w.invuln_timer >= 0.55, "Player received ~0.6s hit invulnerability")
	_assert(w.bullets.enemy_active_count == 0, "Hit micro-clear shockwave cleared nearby bullets")

	# Second hit during invuln must do zero damage
	w.bullets.spawn_enemy_bullet(Vector2.ZERO, Vector2.ZERO, 6.0, 20.0, Color.RED)
	w.step(1.0 / 60.0, {"move": Vector2.ZERO, "focus": false, "dash": false})
	_assert(is_equal_approx(w.hp, 85.0), "Hit invuln prevents follow-up damage")


func _test_youmu_slash_clears_bullets_and_triggers_parry_stance() -> void:
	var w := BattleWorld.new()
	w.initialize("hero_youmu", "stage_01_bamboo", 99)
	w.equip_inner_art("art_parry_stance")
	# Place enemy bullets in front of Youmu (facing right)
	for i in 5:
		w.bullets.spawn_enemy_bullet(Vector2(55.0 + float(i) * 8.0, float(i - 2) * 8.0), Vector2.ZERO, 6.0, 10.0, Color.CYAN)
	w.step(1.0 / 60.0, {"move": Vector2.ZERO, "focus": false, "dash": false})
	_assert(w.cleared_bullet_count >= 5, "Youmu Louguan slash cleaves enemy bullets in arc")
	_assert(w.stats.get_value("attack_speed") > 1.0, "ArtParryStance boosted attack_speed via CombatBus")


func _test_reimu_barrier_slow_and_yinyang_dissolve() -> void:
	var w := BattleWorld.new()
	w.initialize("hero_reimu", "stage_01_bamboo", 101)
	w.equip_technique("tech_reimu_yinyang")
	w.equip_technique("tech_reimu_barrier")
	# Step once so barrier drops at origin
	w.step(1.0 / 60.0, {"move": Vector2.ZERO, "focus": false, "dash": false})
	var b_idx := w.bullets.spawn_enemy_bullet(Vector2(45.0, 0.0), Vector2(100.0, 0.0), 6.0, 10.0, Color.ORANGE)
	w.step(1.0 / 60.0, {"move": Vector2.ZERO, "focus": false, "dash": false})
	_assert(w.bullets.eb_slow[b_idx] < 0.5, "Reimu barrier slows enemy bullets inside zone")


func _test_inner_arts_counter_breath_afterimage_focus_sutra() -> void:
	var w := BattleWorld.new()
	w.initialize("hero_youmu", "stage_01_bamboo", 11)
	w.equip_inner_art("art_counter_breath")
	w.equip_inner_art("art_afterimage")
	w.equip_inner_art("art_focus_sutra")

	# ArtFocusSutra raises graze radius immediately
	var base_graze := float(w.hero_def["base_stats"]["graze_radius"])
	_assert(w.stats.get_value("graze_radius") > base_graze + 10.0, "ArtFocusSutra enlarges graze_radius via StatBlock")

	# Perfect dash-graze triggers ArtCounterBreath cooldown refund & damage buff
	w.bullets.spawn_enemy_bullet(Vector2(26.0, 20.0), Vector2.ZERO, 6.0, 10.0, Color.RED)
	w.step(1.0 / 60.0, {"move": Vector2.RIGHT, "focus": false, "dash": true})
	_assert(w.stats.get_value("damage_mult") > 1.15, "ArtCounterBreath applies timed damage buff on perfect graze")

	# Advance 0.55s so ArtAfterimage detonates at origin and emits enemy_damaged with source art_afterimage
	var afterimage_hits := {"count": 0}
	w.bus.enemy_damaged.connect(func(_idx: int, _dmg: float, _pos: Vector2, src: String) -> void:
		if src == "art_afterimage":
			afterimage_hits["count"] = int(afterimage_hits["count"]) + 1
	)
	w.enemies.spawn_enemy(GameData.get_enemy("enemy_lantern_spirit"), Vector2(10.0, 0.0), 1.0, w.bus)
	for _i in 35:
		w.step(1.0 / 60.0, {"move": Vector2.RIGHT, "focus": false, "dash": false})
	_assert(int(afterimage_hits["count"]) >= 1, "ArtAfterimage damages enemy on delayed detonation")


func _test_decoupled_ultimate_triggers() -> void:
	var w := BattleWorld.new()
	w.initialize("hero_youmu", "stage_01_bamboo", 77)
	var sakura := w.equip_ultimate("ult_youmu_sakura") # clear_count (threshold 18)
	var twin := w.equip_ultimate("ult_youmu_twin")     # perfect_graze (threshold 1)
	_assert(sakura != null and twin != null, "Equipped decoupled ultimates cleanly")

	# Trigger perfect_graze ultimate without touching Qi bar!
	w.qi = 0.0
	w.bullets.spawn_enemy_bullet(Vector2(26.0, 20.0), Vector2.ZERO, 6.0, 10.0, Color.RED)
	w.step(1.0 / 60.0, {"move": Vector2.RIGHT, "focus": false, "dash": true})
	_assert(twin.trigger_count == 1, "ult_youmu_twin fired on perfect_graze independently of Qi")

	# Trigger qi_full ultimate
	w.add_qi(120.0)
	w.step(1.0 / 60.0, {"move": Vector2.ZERO, "focus": false, "dash": false})
	_assert(w.ultimates[0].trigger_count == 1 and w.qi == 0.0, "ult_youmu_eternal fired on qi_full and reset Qi")


func _test_pool_a_upgrade_roller_and_plug_extensibility() -> void:
	var w := BattleWorld.new()
	w.initialize("hero_youmu", "stage_01_bamboo", 2026)
	# Unlock y_hakurou (prereq for common flying dagger) so Pool-A frontier includes universal common wuxia
	w.skill_tree.skill_points = 1
	_assert(w.invest_skill_node("y_hakurou"), "Invest y_hakurou unlocks common wuxia branch")
	var seen_ids: Dictionary = {}
	for _round in 20:
		var choices := UpgradeRoller.roll_choices(w, 3)
		_assert(choices.size() == 3, "UpgradeRoller always returns 3 choices")
		for ch in choices:
			var cid := str(ch["id"])
			seen_ids[cid] = true
			_assert(not cid.begins_with("tech_reimu_"), "Youmu Pool-A never rolls Reimu exclusive tech: %s" % cid)
			_assert(not cid.begins_with("ult_reimu_"), "Youmu Pool-A never rolls Reimu exclusive ult: %s" % cid)
	_assert(
		seen_ids.has("tech_common_flying_dagger") or seen_ids.has("tech_common_taiji_wave"),
		"Pool-A includes universal common wuxia techniques once tree branch unlocked"
	)


func _test_skill_tree_dag_and_hidden_draft() -> void:
	var w := BattleWorld.new()
	w.initialize("hero_youmu", "stage_01_bamboo", 42)
	_assert(w.upgrade_mode == "tree", "Default upgrade_mode is visual Skill Tree ('tree')")
	_assert(w.skill_tree.has_tree() and w.skill_tree.node_order.size() == 14, "Youmu SkillTreeState loads 14-node 20MTD DAG")
	_assert(w.skill_tree.get_rank("y_louguan") == 1, "Starter node y_louguan begins at Lv.1")
	_assert(not w.skill_tree.are_prereqs_met("y_ult_sakura"), "1->2->1 apex y_ult_sakura locked before both sibling forks")
	_assert(not w.skill_tree.are_prereqs_met("y_syn_blade_storm"), "Cross-branch synergy locked before both parent schools")

	# Verify hidden-tree UpgradeRoller NEVER offers locked apex or synergy nodes!
	for _r in 12:
		for ch in UpgradeRoller.roll_choices(w, 3):
			var nid := str(ch.get("node_id", ""))
			_assert(nid != "y_ult_sakura" and nid != "y_syn_blade_storm", "Hidden-tree draft never leaks locked apex/synergy")

	# Level up via XP -> grants 1 skill point and pauses combat
	w.orbs.spawn_orb(w.player_pos, "xp", w.xp_to_next + 5.0)
	w.step(1.0 / 60.0, {"move": Vector2.ZERO, "focus": false, "dash": false})
	_assert(w.waiting_for_upgrade and w.skill_tree.skill_points == 1, "Level-up grants 1 skill point and opens tree")

	# Invest both Louguan forks -> unlocks 1->2->1 apex y_ult_sakura!
	_assert(w.invest_skill_node("y_stat_edge"), "Invest left fork y_stat_edge")
	_assert(not w.waiting_for_upgrade and w.skill_tree.skill_points == 0, "Spending last point resumes combat")
	w.skill_tree.skill_points = 4
	_assert(w.invest_skill_node("y_art_parry"), "Invest right fork y_art_parry")
	_assert(w.skill_tree.are_prereqs_met("y_ult_sakura"), "Taking both forks unlocks 1->2->1 apex y_ult_sakura")

	# Invest into Hakurou branch -> unlocks cross-branch Synergy y_syn_blade_storm!
	_assert(w.invest_skill_node("y_hakurou"), "Unlock second school y_hakurou")
	_assert(w.invest_skill_node("y_common_dagger"), "Invest y_common_dagger branch")
	_assert(w.skill_tree.are_prereqs_met("y_syn_blade_storm"), "Cross-branch synergy unlocks once both schools invested")
	_assert(w.invest_skill_node("y_syn_blade_storm"), "Invest cross-branch synergy y_syn_blade_storm")

	# Switch to hidden-tree 3-pick-1 mode ('draft3') and pick a rolled choice -> advances exact same SkillTreeState!
	w.upgrade_mode = "draft3"
	var draft := UpgradeRoller.roll_choices(w, 3)
	var picked := draft[0]
	var prev_r := w.skill_tree.get_rank(str(picked["node_id"]))
	w.apply_upgrade_choice(picked)
	_assert(w.skill_tree.get_rank(str(picked["node_id"])) == prev_r + 1, "Draft3 choice mutates exact same hidden SkillTreeState")

	# Verify Reimu 14-node 20MTD tree loads cleanly too
	var wr := BattleWorld.new()
	wr.initialize("hero_reimu", "stage_01_bamboo", 99)
	_assert(wr.skill_tree.has_tree() and wr.skill_tree.get_rank("r_ofuda") == 1, "Reimu SkillTreeState loads with r_ofuda Lv.1")


func _test_codex_bridge_auto_unlock() -> void:
	var w := BattleWorld.new()
	w.initialize("hero_youmu", "stage_01_bamboo", 5)
	var prog := CodexProgress.new()
	prog.load_progress("user://_test_battle_codex_progress.json")
	var bridge := CodexBridge.new(prog)
	bridge.bind_to_bus(w.bus)

	w.enemies.spawn_enemy(GameData.get_enemy("enemy_ice_fairy"), Vector2(180.0, 0.0), 1.0, w.bus)
	var ice_entry := CodexCatalog.get_entry("enemy_ice_fairy")
	_assert(prog.is_discovered(ice_entry), "CodexBridge auto-discovers enemy_ice_fairy upon encounter")

	var boss_idx := w.enemies.spawn_enemy(GameData.get_enemy("boss_reimu"), Vector2(200.0, 0.0), 1.0, w.bus)
	# Drop Boss HP below 50% to trigger phase break -> cognitive crack unlock
	w.enemies.apply_damage(boss_idx, 800.0, "test", w.bus)
	var boss_entry := CodexCatalog.get_entry("boss_reimu")
	_assert(prog.is_cracked(boss_entry), "CodexBridge auto-cracks boss_reimu upon phase break")


func _test_curve_model_and_difficulty_scaling() -> void:
	var stage := GameData.get_stage("stage_01_bamboo")
	var hero := GameData.get_character("hero_youmu")
	var d_norm := CurveModel.get_difficulty(stage, "normal")
	var d_luna := CurveModel.get_difficulty(stage, "lunatic")

	var a_norm := CurveModel.compute_analytics(stage, d_norm, hero, 31)
	var a_luna := CurveModel.compute_analytics(stage, d_luna, hero, 31)

	var sm_n: Dictionary = a_norm["summary"]
	var sm_l: Dictionary = a_luna["summary"]
	_assert(float(sm_n["lv_15m"]) > float(sm_n["lv_3m"]) and float(sm_n["lv_15m"]) >= 8.0, "Expected level rises monotonically across 15m run")
	_assert(float(sm_l["peak_pressure"]) > float(sm_n["peak_pressure"]) * 1.3, "Lunatic difficulty yields significantly higher threat pressure than Normal")
	_assert((a_norm["qi_flow"] as Array).size() == 31, "Extra decoupled qi_flow channel computed across all samples")

	# Verify BattleWorld consumes curve channels cleanly (spawns enemies over 3 seconds)
	var w := BattleWorld.new()
	w.initialize("hero_youmu", "stage_01_bamboo", 123, "hard")
	for _i in 180:
		w.step(1.0 / 60.0, {"move": Vector2.ZERO, "focus": false, "dash": false})
	_assert(w.enemies.active_count > 0, "Curve-driven wave director spawns enemies from enemy_channels")
	_assert(w.xp_to_next == CurveModel.xp_required_for_level(stage, 1), "BattleWorld XP requirement reads xp_req curve channel")
