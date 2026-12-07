class_name SettingsTabControls
extends RefCounted

## Builds the 3 subtabs under "控制": 键鼠 (dual-slot), 手柄 (one-screen 2-column grid), and 触控.


static func build_kbm(container: Control, overlay: SettingsOverlay) -> void:
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 10)
	container.add_child(header)

	var h_act := Label.new()
	h_act.text = "操作"
	h_act.custom_minimum_size = Vector2(220, 0)
	h_act.add_theme_color_override("font_color", InkTheme.MUTED)
	header.add_child(h_act)

	for col_title in ["主键", "副键（可无）"]:
		var hc := Label.new()
		hc.text = col_title
		hc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		hc.add_theme_color_override("font_color", InkTheme.MUTED)
		header.add_child(hc)

	var h_reset := Control.new()
	h_reset.custom_minimum_size = Vector2(44, 0)
	header.add_child(h_reset)

	for def in ControlsCatalog.ACTIONS:
		var aid: String = def["id"]
		var pair: Array = Settings.kbm_bindings.get(aid, [null, null])
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		container.add_child(row)

		var lbl := Label.new()
		lbl.text = def["label"]
		lbl.custom_minimum_size = Vector2(220, 0)
		lbl.add_theme_color_override("font_color", InkTheme.PAPER)
		row.add_child(lbl)

		for slot in 2:
			var is_cap := overlay.is_capturing("kbm", aid, slot)
			var btn := Button.new()
			btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			btn.text = "请按键或鼠标键..." if is_cap else ControlsCatalog.entry_text(pair[slot], "无")
			InkTheme.style_button(btn, is_cap)
			btn.pressed.connect(func() -> void: overlay.begin_capture("kbm", aid, slot))
			row.add_child(btn)

		var reset_btn := SettingsWidgets.make_reset_icon_button(
			overlay.reset_icon,
			"主键恢复默认并清空副键",
			func() -> void:
				overlay.cancel_capture()
				var err := Settings.reset_kbm_action(aid)
				overlay.set_status(err if err != "" else "「%s」主键已恢复默认并清空副键。" % def["label"])
				overlay.rebuild_current_tab()
		)
		row.add_child(reset_btn)

	SettingsWidgets.add_reset_row(container, "恢复默认键鼠映射", func() -> void:
		Settings.reset_kbm_defaults()
		overlay.set_status("已恢复默认键鼠映射。")
		overlay.rebuild_current_tab()
	)


static func build_gamepad(container: Control, overlay: SettingsOverlay) -> void:
	var pads := Input.get_connected_joypads()
	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 12)
	container.add_child(top_row)

	var vib_lbl := Label.new()
	vib_lbl.text = "手柄震动反馈"
	vib_lbl.custom_minimum_size = Vector2(148, 0)
	vib_lbl.add_theme_color_override("font_color", InkTheme.PAPER)
	top_row.add_child(vib_lbl)

	var vib_btn := Button.new()
	vib_btn.toggle_mode = true
	vib_btn.button_pressed = Settings.gamepad_vibration
	vib_btn.text = "开启" if Settings.gamepad_vibration else "关闭"
	InkTheme.style_button(vib_btn, false, Settings.gamepad_vibration)
	vib_btn.toggled.connect(func(on: bool) -> void:
		vib_btn.text = "开启" if on else "关闭"
		InkTheme.style_button(vib_btn, false, on)
		Settings.gamepad_vibration = on
		Settings.save_profile()
		if on:
			Settings.trigger_rumble(0.3, 0.15, 0.12)
	)
	top_row.add_child(vib_btn)

	var pad_spacer := Control.new()
	pad_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_row.add_child(pad_spacer)

	var pad_state := Label.new()
	pad_state.text = "已连接：%s" % (Input.get_joy_name(pads[0]) if not pads.is_empty() else "未检测到手柄")
	pad_state.add_theme_color_override("font_color", InkTheme.JADE if not pads.is_empty() else InkTheme.MUTED)
	top_row.add_child(pad_state)

	SettingsWidgets.add_slider_row(container, "左摇杆死区", Settings.gamepad_deadzone, 0.10, 0.45, 0.02, func(v: float) -> void:
		Settings.set_gamepad_deadzone(v)
	, 148.0)

	var grid := GridContainer.new()
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 20)
	grid.add_theme_constant_override("v_separation", 7)
	container.add_child(grid)

	for def in ControlsCatalog.ACTIONS:
		var aid: String = def["id"]
		if aid == ControlsCatalog.ACTION_FULLSCREEN:
			continue
		var entry: Variant = Settings.gamepad_bindings.get(aid, null)
		var cell := HBoxContainer.new()
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cell.add_theme_constant_override("separation", 8)
		grid.add_child(cell)

		var lbl := Label.new()
		lbl.text = def["label"]
		lbl.custom_minimum_size = Vector2(148, 0)
		lbl.add_theme_color_override("font_color", InkTheme.PAPER)
		cell.add_child(lbl)

		var is_cap := overlay.is_capturing("gamepad", aid, 0)
		var btn := Button.new()
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.text = "请按手柄键..." if is_cap else ControlsCatalog.entry_text(entry, "无")
		InkTheme.style_button(btn, is_cap)
		btn.pressed.connect(func() -> void: overlay.begin_capture("gamepad", aid, 0))
		cell.add_child(btn)

		var reset_btn := SettingsWidgets.make_reset_icon_button(
			overlay.reset_icon,
			"恢复该项默认手柄键",
			func() -> void:
				overlay.cancel_capture()
				var err := Settings.reset_gamepad_action(aid)
				overlay.set_status(err if err != "" else "「%s」手柄按键已恢复默认。" % def["label"])
				overlay.rebuild_current_tab()
		, 40.0)
		cell.add_child(reset_btn)

	SettingsWidgets.add_reset_row(container, "恢复默认手柄映射", func() -> void:
		Settings.reset_gamepad_defaults()
		overlay.set_status("已恢复默认手柄映射。")
		overlay.rebuild_current_tab()
	)


static func build_touch(container: Control, overlay: SettingsOverlay) -> void:
	SettingsWidgets.add_choice_row(container, "触控界面显示", ["自动检测", "始终显示", "隐藏"], Settings.touch_mode, func(idx: int) -> void:
		Settings.touch_mode = idx
		Settings.save_profile()
		Settings.settings_changed.emit()
	)
	SettingsWidgets.add_toggle_row(container, "左侧浮动摇杆（按哪出哪）", Settings.touch_floating_stick, func(on: bool) -> void:
		Settings.touch_floating_stick = on
		Settings.save_profile()
		Settings.settings_changed.emit()
	)
	SettingsWidgets.add_toggle_row(container, "左右手布局互换", Settings.touch_swap_sides, func(on: bool) -> void:
		Settings.touch_swap_sides = on
		Settings.save_profile()
		Settings.settings_changed.emit()
	)
	var scale_idx := Settings.TOUCH_SCALES.find(Settings.touch_scale)
	if scale_idx < 0:
		scale_idx = 1
	SettingsWidgets.add_choice_row(container, "触控按键大小", ["小", "中", "大"], scale_idx, func(idx: int) -> void:
		Settings.touch_scale = Settings.TOUCH_SCALES[idx]
		Settings.save_profile()
		Settings.settings_changed.emit()
	)
	SettingsWidgets.add_slider_row(container, "触控透明度", Settings.touch_opacity, 0.35, 1.0, 0.05, func(v: float) -> void:
		Settings.touch_opacity = v
		Settings.save_profile()
		Settings.settings_changed.emit()
	)
	SettingsWidgets.add_reset_row(container, "恢复触控默认", func() -> void:
		Settings.reset_touch_defaults()
		overlay.rebuild_current_tab()
	)
