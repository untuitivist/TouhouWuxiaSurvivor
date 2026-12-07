extends SceneTree

## Headless unit verification for CodexCatalog, CodexProgress, and LoreCodexOverlay state.
## Run with: godot --headless --path . --script res://tests/unit/test_codex.gd

var _failures: Array[String] = []
var _assertions: int = 0
var _ran: bool = false


func _assert(cond: bool, msg: String) -> void:
	_assertions += 1
	if not cond:
		_failures.append(msg)
		push_error("ASSERT FAILED: " + msg)


func _process(_delta: float) -> bool:
	if _ran:
		return true
	_ran = true
	_test_catalog_projection()
	_test_progress_layered_unlock_and_corrupt_guard()
	_test_overlay_navigation_state()
	if _failures.is_empty():
		print("CODEX_TESTS_PASSED (%d assertions)" % _assertions)
		quit(0)
	else:
		print("CODEX_TESTS_FAILED: %d" % _failures.size())
		quit(1)
	return true


func _test_catalog_projection() -> void:
	CodexCatalog.reload()
	var all_entries := CodexCatalog.get_all_entries()
	_assert(all_entries.size() >= 72, "At least 72 codex entries loaded (got %d)" % all_entries.size())

	var seen_ids: Dictionary = {}
	for e in all_entries:
		var eid := str(e.get("id", ""))
		_assert(eid != "" and not seen_ids.has(eid), "Unique non-empty ID: " + eid)
		seen_ids[eid] = true

	var cats := CodexCatalog.get_available_categories()
	_assert(cats.size() == 6, "All 5 categories + ALL available (got %d)" % cats.size())

	for cid in [
		CodexCatalog.CAT_FACTION,
		CodexCatalog.CAT_HERO,
		CodexCatalog.CAT_MARTIAL,
		CodexCatalog.CAT_ENEMY,
		CodexCatalog.CAT_STELE,
	]:
		var list := CodexCatalog.get_entries_by_category(cid)
		_assert(not list.is_empty(), "Category %s has entries" % cid)

	# Verify martial subcategories (招式 / 心法 / 绝学)
	var martials := CodexCatalog.get_entries_by_category(CodexCatalog.CAT_MARTIAL)
	_assert(martials.size() == 16, "16 total martial entries (got %d)" % martials.size())
	_assert(CodexCatalog.get_entries_by_category(CodexCatalog.CAT_MARTIAL, CodexCatalog.SUB_TECHNIQUE).size() == 6, "6 techniques under martial")
	_assert(CodexCatalog.get_entries_by_category(CodexCatalog.CAT_MARTIAL, CodexCatalog.SUB_INNER_ART).size() == 4, "4 inner arts under martial")

	# Verify 17 independent factions, zero '&' merged names, and valid faction_id foreign keys
	var factions := CodexCatalog.get_entries_by_category(CodexCatalog.CAT_FACTION)
	_assert(factions.size() == 17, "17 independent factions cataloged (got %d)" % factions.size())
	for f in factions:
		var fname := str(f.get("name", ""))
		_assert(not fname.contains("&"), "Faction name has no '&': " + fname)
	for e in all_entries:
		var fid := str(e.get("faction_id", ""))
		if fid != "":
			_assert(not CodexCatalog.get_faction_entry(fid).is_empty(), "Valid faction_id %s on %s" % [fid, str(e.get("id", ""))])

	# Verify all 2026 Popularity Poll Top 10 characters are cataloged and linked to their factions
	for top10_id in [
		"hero_koishi", "hero_marisa", "hero_reimu", "boss_flandre", "boss_remilia",
		"hero_sakuya", "hero_youmu", "boss_satori", "hero_mokou", "enemy_cirno",
	]:
		var te := CodexCatalog.get_entry(top10_id)
		_assert(not te.is_empty(), "2026 Top 10 entry exists: " + top10_id)
		_assert(str(te.get("faction_id", "")) != "", "2026 Top 10 entry has faction_id: " + top10_id)

	# Solo wanderers & fairies are independent factions; Three Fairies, Cirno Ice, Chireiden & Scarlet link members
	_assert(CodexCatalog.get_entries_by_faction("faction_marisa_solo").size() == 1, "Marisa solo faction has 1 member")
	_assert(CodexCatalog.get_entries_by_faction("faction_alice_solo").size() == 1, "Alice solo faction has 1 member")
	_assert(CodexCatalog.get_entries_by_faction("faction_mokou_solo").size() == 1, "Mokou solo faction has 1 member")
	_assert(CodexCatalog.get_entries_by_faction("faction_lily_solo").size() == 1, "Lily White solo faction has 1 member")
	_assert(CodexCatalog.get_entries_by_faction("faction_clownpiece_solo").size() == 1, "Clownpiece solo faction has 1 member")
	_assert(CodexCatalog.get_entries_by_faction("faction_larva_solo").size() == 1, "Eternity Larva solo faction has 1 member")
	_assert(CodexCatalog.get_entries_by_faction("faction_three_fairies").size() == 3, "Three Fairies faction links Sunny/Luna/Star")
	_assert(CodexCatalog.get_entries_by_faction("faction_cirno_ice").size() == 3, "Cirno Ice faction links Cirno/Daiyousei/IceFairy")
	_assert(CodexCatalog.get_entries_by_faction("faction_hieda").size() == 2, "Hieda Study links Akyuu + Preface")
	_assert(CodexCatalog.get_entries_by_faction("faction_chireiden").size() >= 3, "Chireiden links Koishi + Satori + Stele")
	_assert(CodexCatalog.get_entries_by_faction("faction_scarlet").size() >= 5, "Scarlet links Flandre/Remilia/Sakuya/Meiling/Patchouli")

	# Verify lore merging from fragments.json
	var louguan := CodexCatalog.get_entry("tech_youmu_louguan")
	_assert(str(louguan.get("crack_note", "")).contains("切莫劈开天空"), "tech_youmu_louguan merged crack_hint from fragments.json")

	var stele := CodexCatalog.get_entry("stele_hakurei_gate")
	_assert(str(stele.get("surface_lore", "")).contains("三百载"), "stele_hakurei_gate merged surface_text from fragments.json")

	var well_stele := CodexCatalog.get_entry("stele_chireiden_seal")
	_assert(str(well_stele.get("crack_note", "")).contains("姐姐说外头今天忽然变成江湖了"), "stele_chireiden_seal merged crack_hint from fragments.json")

	var akyuu_preface := CodexCatalog.get_entry("stele_akyuu_preface")
	_assert(str(akyuu_preface.get("crack_note", "")).contains("前八世所录从未有过所谓武林"), "stele_akyuu_preface merged crack_hint from fragments.json")

	# Verify decoupled multi-trigger ultimates carry explicit trigger_label
	var ults := CodexCatalog.get_entries_by_category(CodexCatalog.CAT_MARTIAL, CodexCatalog.SUB_ULTIMATE)
	_assert(ults.size() == 6, "6 decoupled ultimates cataloged")
	for u in ults:
		_assert(str(u.get("trigger_label", "")).strip_edges() != "", "Ultimate %s has trigger_label" % str(u.get("id", "")))
		_assert(CodexCatalog.has_crack_content(u), "Ultimate %s has crack true-name/note content" % str(u.get("id", "")))


func _test_progress_layered_unlock_and_corrupt_guard() -> void:
	var test_path := "user://test_codex_progress_tmp.json"
	var abs_path := ProjectSettings.globalize_path(test_path)
	if FileAccess.file_exists(test_path):
		DirAccess.remove_absolute(abs_path)

	var prog := CodexProgress.new()
	prog.load_progress(test_path)

	var hero := CodexCatalog.get_entry("hero_youmu")
	var boss := CodexCatalog.get_entry("boss_reimu")
	var ult := CodexCatalog.get_entry("ult_youmu_eternal")

	# Anti-spoiler defaults: default hero/ult discovered, encounter boss locked, NO cracks revealed
	_assert(prog.is_discovered(hero), "Default hero discovered out of the box")
	_assert(prog.is_discovered(ult), "Default ultimate surface rules discovered out of the box")
	_assert(not prog.is_discovered(boss), "Encounter boss hidden as silhouette initially")
	_assert(not prog.is_cracked(ult), "Ultimate cognitive crack hidden initially (anti-spoiler)")
	_assert(not prog.is_cracked(boss), "Boss cognitive crack hidden initially (anti-spoiler)")

	# Mark encounter + crack and reload
	_assert(prog.mark_discovered("boss_reimu"), "mark_discovered returns true on first unlock")
	_assert(prog.has_unread_mark(boss), "Newly encountered boss shows unread mark")
	_assert(prog.mark_cracked("ult_youmu_eternal"), "mark_cracked unlocks crack")
	_assert(prog.mark_seen(boss), "mark_seen clears encounter unread mark")
	_assert(not prog.has_unread_mark(boss), "Boss unread mark cleared after viewing")

	var prog2 := CodexProgress.new()
	prog2.load_progress(test_path)
	_assert(prog2.is_discovered(boss), "Discovered boss persisted across reload")
	_assert(prog2.is_cracked(ult), "Cracked ultimate persisted across reload")
	_assert(prog2.is_seen("boss_reimu"), "Seen flag persisted across reload")

	var summary := prog2.count_summary(CodexCatalog.get_all_entries())
	_assert(int(summary["cracked"]) == 1, "Summary reports exactly 1 cracked entry")

	# Corrupt file must enter read-only guard and refuse overwrite
	var f := FileAccess.open(test_path, FileAccess.WRITE)
	f.store_string("{corrupt codex json")
	f.close()

	var prog3 := CodexProgress.new()
	prog3.load_progress(test_path)
	_assert(prog3.load_warning != "" and not prog3.save_progress(), "Corrupt codex progress protected from overwrite")

	DirAccess.remove_absolute(abs_path)


func _test_overlay_navigation_state() -> void:
	var overlay := LoreCodexOverlay.new()
	root.add_child(overlay)
	_assert(overlay.process_mode == Node.PROCESS_MODE_ALWAYS, "Codex overlay is pause-safe (PROCESS_MODE_ALWAYS)")

	overlay.open_codex(0)
	var ui_tmp := "user://_test_codex_ui_tmp.json"
	overlay.progress.load_progress(ui_tmp)
	_assert(overlay.visible and overlay.get_view_mode() == LoreCodexOverlay.VIEW_GRID, "Opens in grid view")

	# Jump to ALL page 2 -> open entry -> return to grid -> verify page & category preserved
	overlay._change_page(1)
	_assert(overlay.get_current_page() == 1, "Paged forward to page 2 (index 1)")

	var opened := overlay.open_entry_by_id("art_counter_breath")
	_assert(opened and overlay.get_view_mode() == LoreCodexOverlay.VIEW_DETAIL, "Opened detail view by ID")
	_assert(overlay.get_selected_entry_id() == "art_counter_breath", "Selected entry ID tracked")
	var detail_page := overlay.get_current_page()
	_assert(detail_page >= 1, "art_counter_breath resolves onto a non-zero page (got %d)" % detail_page)

	overlay._handle_back_action()
	_assert(overlay.visible and overlay.get_view_mode() == LoreCodexOverlay.VIEW_GRID, "First back returns Detail -> Grid without closing overlay")
	_assert(overlay.get_current_page() == detail_page, "Returning from detail preserved exact page")

	# Switch to Faction category and inspect Chireiden roster linkage
	overlay.select_category(CodexCatalog.CAT_FACTION)
	_assert(overlay.get_active_category_id() == CodexCatalog.CAT_FACTION and overlay.get_current_page() == 0, "Category switch opens Faction tab at page 0")
	_assert(overlay.open_entry_by_id("faction_chireiden"), "Opened Chireiden faction dossier cleanly")
	overlay._handle_back_action()

	# Switch to Martial -> Ultimates subcategory
	overlay.select_category(CodexCatalog.CAT_MARTIAL, CodexCatalog.SUB_ULTIMATE)
	_assert(overlay.get_active_category_id() == CodexCatalog.CAT_MARTIAL and overlay.get_active_subcategory_id() == CodexCatalog.SUB_ULTIMATE and overlay.get_current_page() == 0, "Category switch resets to page 0 of martial ultimates")

	overlay._handle_back_action()
	_assert(not overlay.visible, "Second back closes overlay from Grid")

	if FileAccess.file_exists(ui_tmp):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(ui_tmp))
	overlay.queue_free()
