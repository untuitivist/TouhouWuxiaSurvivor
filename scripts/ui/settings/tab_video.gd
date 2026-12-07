class_name SettingsTabVideo
extends RefCounted

## Platform-aware display settings (Desktop multi-monitor/window/res/VSync + 15s confirm; Web/Mobile trimmed).


static func build(container: Control, overlay: SettingsOverlay) -> void:
	if PlatformInfo.can_resize_window():
		var screen_count := DisplayServer.get_screen_count()
		if screen_count > 1:
			var mon_labels: Array[String] = []
			for i in screen_count:
				var sz := DisplayServer.screen_get_size(i)
				mon_labels.append("显示器 %d (%d×%d)" % [i + 1, sz.x, sz.y])
			SettingsWidgets.add_choice_row(container, "显示器", mon_labels, clampi(overlay.draft_monitor, 0, screen_count - 1), func(idx: int) -> void:
				overlay.draft_monitor = idx
				overlay.refresh_apply_video_btn()
			)
		SettingsWidgets.add_choice_row(container, "显示模式", ["窗口", "无边框最大化", "全屏"], overlay.draft_mode, func(idx: int) -> void:
			overlay.draft_mode = idx
			overlay.refresh_apply_video_btn()
		)
		var res_labels: Array[String] = []
		var res_idx := 2
		for i in Settings.RESOLUTIONS.size():
			var r := Settings.RESOLUTIONS[i]
			res_labels.append("%d × %d" % [r.x, r.y])
			if r == overlay.draft_res:
				res_idx = i
		SettingsWidgets.add_choice_row(container, "窗口分辨率", res_labels, res_idx, func(idx: int) -> void:
			overlay.draft_res = Settings.RESOLUTIONS[idx]
			overlay.refresh_apply_video_btn()
		)
		SettingsWidgets.add_toggle_row(container, "垂直同步 (VSync)", overlay.draft_vsync, func(on: bool) -> void:
			overlay.draft_vsync = on
			overlay.refresh_apply_video_btn()
		)

	var fps_labels: Array[String] = []
	var fps_idx := 1
	var active_fps := overlay.draft_fps if PlatformInfo.can_resize_window() else Settings.max_fps
	for i in Settings.FRAME_LIMITS.size():
		var f := Settings.FRAME_LIMITS[i]
		fps_labels.append("不限制" if f == 0 else "%d FPS" % f)
		if f == active_fps:
			fps_idx = i
	SettingsWidgets.add_choice_row(container, "帧率上限", fps_labels, fps_idx, func(idx: int) -> void:
		var chosen := Settings.FRAME_LIMITS[idx]
		if PlatformInfo.can_resize_window():
			overlay.draft_fps = chosen
			overlay.refresh_apply_video_btn()
		else:
			Settings.max_fps = chosen
			Settings.apply_video()
			Settings.save_profile()
	)

	SettingsWidgets.add_toggle_row(container, "显示帧率 (FPS)", Settings.show_fps, func(on: bool) -> void:
		Settings.show_fps = on
		Settings.save_profile()
		Settings.settings_changed.emit()
	)

	if PlatformInfo.can_resize_window():
		var action_row := HBoxContainer.new()
		action_row.add_theme_constant_override("separation", 12)
		container.add_child(action_row)

		var apply_btn := Button.new()
		apply_btn.pressed.connect(func() -> void:
			Settings.apply_video_with_confirm(overlay.draft_mode, overlay.draft_res, overlay.draft_vsync, overlay.draft_fps, overlay.draft_monitor)
			overlay.refresh_apply_video_btn()
		)
		action_row.add_child(apply_btn)
		overlay.register_apply_video_btn(apply_btn)

		var reset_btn := Button.new()
		reset_btn.text = "恢复画面默认"
		InkTheme.style_button(reset_btn)
		reset_btn.pressed.connect(func() -> void:
			Settings.reset_video_defaults()
			overlay.sync_video_draft()
			overlay.rebuild_current_tab()
		)
		action_row.add_child(reset_btn)
	elif PlatformInfo.is_web():
		var web_fs := Button.new()
		web_fs.text = "切换浏览器全屏"
		InkTheme.style_button(web_fs, false, true)
		web_fs.pressed.connect(Settings.toggle_fullscreen_with_confirm)
		container.add_child(web_fs)
