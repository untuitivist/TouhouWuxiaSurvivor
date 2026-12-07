extends Control

## Real-renderer UI screenshot capture harness.
## Run with: godot --path . res://tests/capture_ui_screenshots.tscn
## Saves 8 PNGs under artifacts/ui_screenshots/ and exits cleanly.

const OUT_DIR := "res://artifacts/ui_screenshots"


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var abs_dir := ProjectSettings.globalize_path(OUT_DIR)
	DirAccess.make_dir_recursive_absolute(abs_dir)

	var main: Control = load("res://scenes/main/Main.tscn").instantiate()
	add_child(main)
	await _wait_frames(4)

	# 1. Main screen
	await _snap("01_main.png")

	# 2. Touch HUD preview
	main._toggle_touch_preview()
	await _wait_frames(3)
	await _snap("02_touch_preview.png")
	main._toggle_touch_preview()
	await _wait_frames(2)

	# 3-8. All 4 top tabs + 3 control subtabs
	var overlay: SettingsOverlay = main._settings_overlay
	var shots := [
		{"tab": 0, "sub": -1, "dev": "kbm", "file": "03_settings_gameplay.png"},
		{"tab": 1, "sub": -1, "dev": "kbm", "file": "04_settings_audio.png"},
		{"tab": 2, "sub": -1, "dev": "kbm", "file": "05_settings_video.png"},
		{"tab": 3, "sub": 0, "dev": "kbm", "file": "06_settings_kbm.png"},
		{"tab": 3, "sub": 1, "dev": "gamepad", "file": "07_settings_gamepad.png"},
		{"tab": 3, "sub": 2, "dev": "kbm", "file": "08_settings_touch.png"},
	]
	for s in shots:
		InputRig.active_device = s["dev"]
		overlay.open_settings(s["tab"], s["sub"])
		await _wait_frames(4)
		await _snap(s["file"])

	print("CAPTURED_8_SCREENSHOTS_OK")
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
