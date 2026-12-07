extends Control

## Real-renderer UI screenshot capture harness.
## Run with: godot --path . --windowed --resolution 1280x720 res://tests/visual/capture_ui_screenshots.tscn
## Saves Title Screen, Character Select, Lore Codex, and Settings tabs under artifacts/ui_screenshots/.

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

	# 2. Character Select overlay
	main._select_overlay.open_select()
	await _wait_frames(4)
	await _snap("02_character_select.png")
	main._select_overlay.close_select()
	await _wait_frames(2)

	# 3. Lore Codex overlay (fragments.json)
	main._codex_overlay.open_codex(0)
	await _wait_frames(4)
	await _snap("03_lore_codex.png")
	main._codex_overlay.close_codex()
	await _wait_frames(2)

	# 4-9. Settings tabs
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

	print("CAPTURED_9_SCREENSHOTS_OK")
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
