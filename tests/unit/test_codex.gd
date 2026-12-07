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
	_assert(all_entries.size() >= 25, "At least 25 codex entries loaded (got %d)" % all_entries.size())

	var seen_ids: Dictionary = {}
	for e in all_entries:
		var eid := str(e.get("id", ""))
		_assert(eid != "" and not seen_ids.has(eid), "Unique non-empty ID: " + eid)
		seen_ids[eid] = true

	var cats := CodexCatalog.get_available_categories()
	_assert(cats.size() == 7, "All 6 categories + ALL available (got %d)" % cats.size())

	for cid in [
		CodexCatalog.CAT_HERO,
		CodexCatalog.CAT_TECHNIQUE,
		CodexCatalog.CAT_INNER_ART,
		CodexCatalog.CAT_ULTIMATE,
		CodexCatalog.CAT_ENEMY,
		CodexCatalog.CAT_STELE,
	]:
		var list := CodexCatalog.get_entries_by_category(cid)
		_assert(not list.is_empty(), "Category %s has entries" % cid)

	# Verify lore merging from fragments.json
	var louguan := CodexCatalog.get_entry("tech_youmu_louguan")
	_assert(str(louguan.get("crack_note", "")).contains("切莫劈开天空"), "tech_youmu_louguan merged crack_hint from fragments.json")

	var stele := CodexCatalog.get_entry("stele_hakurei_gate")
	_assert(str(stele.get("surface_lore", "")).contains("三百载"), "stele_hakurei_gate merged surface_text from fragments.json")

	# Verify decoupled multi-trigger ultimates carry explicit trigger_label
	var ults := CodexCatalog.get_entries_by_category(CodexCatalog.CAT_ULTIMATE)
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

	overlay._handle_back_action()
	_assert(overlay.visible and overlay.get_view_mode() == LoreCodexOverlay.VIEW_GRID, "First back returns Detail -> Grid without closing overlay")
	_assert(overlay.get_current_page() == 1, "Returning from detail preserved exact page")

	# Switch to Ultimates category
	overlay.select_category(CodexCatalog.CAT_ULTIMATE)
	_assert(overlay.get_active_category_id() == CodexCatalog.CAT_ULTIMATE and overlay.get_current_page() == 0, "Category switch resets to page 0 of ultimates")

	overlay._handle_back_action()
	_assert(not overlay.visible, "Second back closes overlay from Grid")

	if FileAccess.file_exists(ui_tmp):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(ui_tmp))
	overlay.queue_free()
