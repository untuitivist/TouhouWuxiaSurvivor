class_name SettingsTabGameplay
extends RefCounted

## Gameplay, danmaku readability, focus mode, and full-reset controls.


static func build(container: Control, overlay: SettingsOverlay) -> void:
	SettingsWidgets.add_slider_row(container, "己方招式特效透明度", Settings.player_vfx_opacity, 0.30, 1.0, 0.05, func(v: float) -> void:
		Settings.player_vfx_opacity = v
		Settings.save_profile()
		Settings.settings_changed.emit()
	)
	SettingsWidgets.add_toggle_row(container, "始终显示判定点", Settings.always_show_hitbox, func(on: bool) -> void:
		Settings.always_show_hitbox = on
		Settings.save_profile()
		Settings.settings_changed.emit()
	)
	SettingsWidgets.add_toggle_row(container, "显示伤害数字", Settings.show_damage_numbers, func(on: bool) -> void:
		Settings.show_damage_numbers = on
		Settings.save_profile()
		Settings.settings_changed.emit()
	)
	SettingsWidgets.add_choice_row(container, "凝神触发方式", ["按住生效", "点按切换"], 1 if Settings.focus_toggle_mode else 0, func(idx: int) -> void:
		Settings.focus_toggle_mode = (idx == 1)
		InputRig.clear_transient_state()
		Settings.save_profile()
		Settings.settings_changed.emit()
	)
	SettingsWidgets.add_toggle_row(container, "满真气自动释放绝学", Settings.auto_spell_card, func(on: bool) -> void:
		Settings.auto_spell_card = on
		Settings.save_profile()
		Settings.settings_changed.emit()
	)
	var shake_idx := Settings.SHAKE_LEVELS.find(Settings.screen_shake)
	if shake_idx < 0:
		shake_idx = 2
	SettingsWidgets.add_choice_row(container, "震屏强度", ["关闭", "适中 (50%)", "标准 (100%)"], shake_idx, func(idx: int) -> void:
		Settings.screen_shake = Settings.SHAKE_LEVELS[idx]
		Settings.save_profile()
		Settings.settings_changed.emit()
	)
	SettingsWidgets.add_toggle_row(container, "减少强闪与裂隙特效", Settings.reduced_motion, func(on: bool) -> void:
		Settings.reduced_motion = on
		Settings.save_profile()
		Settings.settings_changed.emit()
	)
	SettingsWidgets.add_toggle_row(container, "窗口失焦自动暂停", Settings.pause_on_focus_loss, func(on: bool) -> void:
		Settings.pause_on_focus_loss = on
		Settings.save_profile()
		Settings.settings_changed.emit()
	)
	SettingsWidgets.add_choice_row(container, "界面语言", ["简体中文", "English (预留)"], 1 if Settings.language == "en" else 0, func(idx: int) -> void:
		Settings.language = "en" if idx == 1 else "zh"
		Settings.save_profile()
		Settings.settings_changed.emit()
	)

	var reset_row := HBoxContainer.new()
	reset_row.add_theme_constant_override("separation", 12)
	container.add_child(reset_row)

	var gp_reset := Button.new()
	gp_reset.text = "恢复游玩默认"
	InkTheme.style_button(gp_reset)
	gp_reset.pressed.connect(func() -> void:
		overlay.confirming_reset_all = false
		Settings.reset_gameplay_defaults()
		overlay.rebuild_current_tab()
	)
	reset_row.add_child(gp_reset)

	var all_reset := Button.new()
	all_reset.text = "再次点击确认清空全部自定义设置" if overlay.confirming_reset_all else "恢复全部默认设置"
	InkTheme.style_button(all_reset, overlay.confirming_reset_all)
	all_reset.pressed.connect(func() -> void:
		if not overlay.confirming_reset_all:
			overlay.confirming_reset_all = true
			overlay.rebuild_current_tab()
			return
		overlay.confirming_reset_all = false
		Settings.reset_all_defaults()
		overlay.sync_video_draft()
		overlay.set_status("已恢复全部默认设置。")
		overlay.rebuild_current_tab()
	)
	reset_row.add_child(all_reset)
