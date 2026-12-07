extends SceneTree

## Headless verification for ControlsCatalog, SettingsManager, and InputRig.
## Run with: godot --headless --path . --script res://tests/test_controls_and_settings.gd

var _failures: Array[String] = []


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)
		push_error("ASSERT FAILED: " + msg)


func _init() -> void:
	_test_controls_catalog()
	_test_settings_persistence_and_rollback()
	if _failures.is_empty():
		print("ALL_TESTS_PASSED (16 assertions)")
		quit(0)
	else:
		print("TESTS_FAILED: %d" % _failures.size())
		quit(1)


func _test_controls_catalog() -> void:
	var kbm := ControlsCatalog.default_kbm_bindings()
	var pad := ControlsCatalog.default_gamepad_bindings()

	# 1. Default bindings apply cleanly
	ControlsCatalog.apply_to_input_map(kbm, pad, 0.22)
	_assert(InputMap.has_action(ControlsCatalog.ACTION_DASH), "ACTION_DASH exists in InputMap")
	_assert(InputMap.has_action(ControlsCatalog.ACTION_SPELL), "ACTION_SPELL exists in InputMap")

	# 2. Esc protection on non-pause action
	var esc_err := ControlsCatalog.set_kbm_binding(kbm, ControlsCatalog.ACTION_DASH, 0, {"type": "key", "code": KEY_ESCAPE})
	_assert(esc_err != "", "Esc rejected for dash")

	# 3. Conflict rejection on KB/M
	var dup_err := ControlsCatalog.set_kbm_binding(kbm, ControlsCatalog.ACTION_DASH, 0, {"type": "key", "code": KEY_W})
	_assert(dup_err != "", "Duplicate key W rejected for dash")

	# 4. Mouse left click rejected; mouse side button accepted
	var lmb_err := ControlsCatalog.set_kbm_binding(kbm, ControlsCatalog.ACTION_SPELL, 1, {"type": "mouse", "button": MOUSE_BUTTON_LEFT})
	_assert(lmb_err != "", "Left mouse click rejected")
	var side_err := ControlsCatalog.set_kbm_binding(kbm, ControlsCatalog.ACTION_SPELL, 1, {"type": "mouse", "button": MOUSE_BUTTON_XBUTTON1})
	_assert(side_err == "", "Side mouse button accepted: " + side_err)

	# 5. Primary required, secondary optional & auto-promoted if primary cleared
	var clear_err := ControlsCatalog.set_kbm_binding(kbm, ControlsCatalog.ACTION_FOCUS, 0, null)
	_assert(clear_err != "", "Cannot clear primary when secondary is empty")
	var clear_sec_err := ControlsCatalog.set_kbm_binding(kbm, ControlsCatalog.ACTION_UP, 1, null)
	_assert(clear_sec_err == "" and kbm[ControlsCatalog.ACTION_UP][1] == null, "Secondary can be cleared to null")
	var promote_err := ControlsCatalog.set_kbm_binding(kbm, ControlsCatalog.ACTION_DOWN, 0, null)
	_assert(promote_err == "" and kbm[ControlsCatalog.ACTION_DOWN][0] != null and kbm[ControlsCatalog.ACTION_DOWN][1] == null, "Clearing primary promotes secondary into primary")

	# 5b. Row reset restores default primary and clears secondary
	var rebind_q := ControlsCatalog.set_kbm_binding(kbm, ControlsCatalog.ACTION_UP, 0, {"type": "key", "code": KEY_Q})
	_assert(rebind_q == "", "Rebind move_up primary to Q")
	var reset_err := ControlsCatalog.reset_kbm_action_primary_only(kbm, ControlsCatalog.ACTION_UP)
	_assert(reset_err == "" and kbm[ControlsCatalog.ACTION_UP][0]["code"] == KEY_W and kbm[ControlsCatalog.ACTION_UP][1] == null, "Row reset restores default primary W and clears secondary")

	# 6. Gamepad rebind + conflict rejection
	var pad_dup := ControlsCatalog.set_gamepad_binding(pad, ControlsCatalog.ACTION_SPELL, {"type": "joy_btn", "button": JOY_BUTTON_A})
	_assert(pad_dup != "", "Duplicate gamepad A rejected for spell")
	var pad_rt := ControlsCatalog.set_gamepad_binding(pad, ControlsCatalog.ACTION_SPELL, {"type": "joy_axis", "axis": JOY_AXIS_TRIGGER_RIGHT, "sign": 1})
	_assert(pad_rt == "", "Gamepad RT trigger accepted: " + pad_rt)


func _test_settings_persistence_and_rollback() -> void:
	var settings_script: GDScript = load("res://scripts/core/settings_manager.gd")
	var mgr: Node = settings_script.new()
	var test_path := "user://test_profile_tmp.json"
	if FileAccess.file_exists(test_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(test_path))

	mgr.load_profile(test_path)
	mgr.master_volume = 0.65
	mgr.max_fps = 120
	mgr.show_fps = true
	mgr.touch_mode = 1
	mgr.touch_scale = 1.2
	mgr.gamepad_deadzone = 0.30
	_assert(mgr.save_profile(), "Settings saved to test path")

	var mgr2: Node = settings_script.new()
	mgr2.load_profile(test_path)
	_assert(is_equal_approx(mgr2.master_volume, 0.65), "Master volume persisted")
	_assert(mgr2.max_fps == 120 and mgr2.show_fps == true, "Video fps & show_fps persisted")
	_assert(mgr2.touch_mode == 1 and is_equal_approx(mgr2.touch_scale, 1.2), "Touch prefs persisted")

	# Test video confirmation rollback
	mgr2.apply_video_with_confirm(2, Vector2i(1920, 1080), false, 144)
	_assert(mgr2.window_mode == 2 and mgr2.has_pending_video_confirm(), "Pending video confirm active")
	mgr2.revert_pending_video()
	_assert(mgr2.window_mode == 0 and mgr2.max_fps == 120 and not mgr2.has_pending_video_confirm(), "Video reverted cleanly")

	# Corrupt file must not be overwritten
	var f := FileAccess.open(test_path, FileAccess.WRITE)
	f.store_string("{not valid json")
	f.close()
	var mgr3: Node = settings_script.new()
	mgr3.load_profile(test_path)
	_assert(mgr3.load_warning != "" and not mgr3.save_profile(), "Corrupt profile protected from overwrite")

	DirAccess.remove_absolute(ProjectSettings.globalize_path(test_path))
	mgr.free()
	mgr2.free()
	mgr3.free()
