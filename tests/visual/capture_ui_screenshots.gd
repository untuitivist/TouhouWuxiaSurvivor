extends Control

## Real-renderer UI screenshot capture harness.
## Run with: godot --path . --windowed --resolution 1280x720 res://tests/visual/capture_ui_screenshots.tscn
## Saves Title Screen, Character Select, Lore Codex (grid/categories/detail/crack), and Settings tabs
## under artifacts/ui_screenshots/.

const OUT_DIR := "res://artifacts/ui_screenshots"


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var abs_dir := ProjectSettings.globalize_path(OUT_DIR)
	DirAccess.make_dir_recursive_absolute(abs_dir)

	var main: Control = load("res://scenes/main/Main.tscn").instantiate()
	add_child(main)
	await _wait_frames(5)

	# 1. Formal ink-wash Title Screen
	await _snap("01_title_screen.png")

	# 2. Character Select Stage (Youmu + Reimu)
	main._title_layer.visible = false
	main._select_overlay.open_select()
	await _wait_frames(5)
	await _snap("02_character_select.png")
	main._select_overlay._switch_character(1)
	await _wait_frames(5)
	await _snap("02b_character_select_reimu.png")
	main._select_overlay.close_select()
	await _wait_frames(2)

	# 3. Lore Codex overlay (use isolated in-memory progress path so real save is untouched)
	main._title_layer.visible = false
	var codex: LoreCodexOverlay = main._codex_overlay
	codex.open_codex(0)
	codex.progress.load_progress("user://_capture_codex_tmp.json")
	codex._render_current_view(false)
	await _wait_frames(4)
	await _snap("03_lore_codex_grid.png")

	# 3b. Ultimates category (6 decoupled multi-trigger ultimates)
	codex.select_category(CodexCatalog.CAT_ULTIMATE)
	await _wait_frames(4)
	await _snap("03b_lore_codex_ultimates.png")

	# 3c. Enemies category (mix of discovered + undiscovered silhouette cards)
	codex.select_category(CodexCatalog.CAT_ENEMY)
	await _wait_frames(4)
	await _snap("03c_lore_codex_enemies.png")

	# 3d. Detail view (surface anti-spoiler state: NO crack note shown)
	codex.select_category(CodexCatalog.CAT_ULTIMATE)
	codex.open_entry_by_id("ult_youmu_eternal")
	await _wait_frames(4)
	await _snap("03d_lore_codex_detail_surface.png")

	# 3e. Detail view (post-crack state: crimson 裂隙注记 + 真名 + 出处对照 revealed)
	codex.progress.mark_cracked("ult_youmu_eternal", false)
	codex._render_current_view(false)
	await _wait_frames(4)
	await _snap("03e_lore_codex_detail_cracked.png")

	codex.close_codex()
	var tmp_prog := ProjectSettings.globalize_path("user://_capture_codex_tmp.json")
	if FileAccess.file_exists("user://_capture_codex_tmp.json"):
		DirAccess.remove_absolute(tmp_prog)
	await _wait_frames(2)

	# 4-9. Settings tabs
	main._title_layer.visible = false
	var overlay: SettingsOverlay = main._settings_overlay
	var shots := [
		{"tab": 0, "sub": -1, "dev": "kbm", "file": "04_settings_gameplay.png"},
		{"tab": 1, "sub": -1, "dev": "kbm", "file": "05_settings_audio.png"},
		{"tab": 2, "sub": -1, "dev": "kbm", "file": "06_settings_video.png"},
		{"tab": 3, "sub": 0, "dev": "kbm", "file": "07_settings_kbm.png"},
		{"tab": 3, "sub": 1, "dev": "gamepad", "file": "08_settings_gamepad.png"},
		{"tab": 3, "sub": 2, "dev": "kbm", "file": "09_settings_touch.png"},
	]
	for s in shots:
		InputRig.active_device = s["dev"]
		overlay.open_settings(s["tab"], s["sub"])
		await _wait_frames(4)
		await _snap(s["file"])

	print("CAPTURED_13_SCREENSHOTS_OK")
	get_tree().quit(0)


func _wait_frames(count: int) -> void:
	for _i in count:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw


func _snap(filename: String) -> void:
	var img := get_viewport().get_texture().get_image()
	var full_path := ProjectSettings.globalize_path(OUT_DIR.path_join(filename))
	var err := img.save_png(full_path)
	if err != OK:
		push_error("Failed to save screenshot: %s (%s)" % [full_path, error_string(err)])
	else:
		print("[SHOT] %s (%dx%d)" % [filename, img.get_width(), img.get_height()])
