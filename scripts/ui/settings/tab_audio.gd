class_name SettingsTabAudio
extends RefCounted

## Audio mixer sliders, toggles, and focus-loss mute.


static func build(container: Control, overlay: SettingsOverlay) -> void:
	SettingsWidgets.add_slider_row(container, "总音量", Settings.master_volume, 0.0, 1.0, 0.05, func(v: float) -> void:
		Settings.master_volume = v
		Settings.apply_audio()
		Settings.save_profile()
		overlay.play_sfx_chime()
	)
	SettingsWidgets.add_slider_row(container, "音乐音量", Settings.music_volume, 0.0, 1.0, 0.05, func(v: float) -> void:
		Settings.music_volume = v
		Settings.apply_audio()
		Settings.save_profile()
	)
	SettingsWidgets.add_slider_row(container, "音效音量", Settings.sfx_volume, 0.0, 1.0, 0.05, func(v: float) -> void:
		Settings.sfx_volume = v
		Settings.apply_audio()
		Settings.save_profile()
		overlay.play_sfx_chime()
	)
	SettingsWidgets.add_toggle_row(container, "背景音乐", Settings.music_enabled, func(on: bool) -> void:
		Settings.music_enabled = on
		Settings.apply_audio()
		Settings.save_profile()
	)
	SettingsWidgets.add_toggle_row(container, "战斗与界面音效", Settings.sfx_enabled, func(on: bool) -> void:
		Settings.sfx_enabled = on
		Settings.apply_audio()
		Settings.save_profile()
	)
	SettingsWidgets.add_toggle_row(container, "后台自动静音", Settings.mute_on_focus_loss, func(on: bool) -> void:
		Settings.mute_on_focus_loss = on
		Settings.save_profile()
	)
	SettingsWidgets.add_reset_row(container, "恢复声音默认", func() -> void:
		Settings.reset_audio_defaults()
		overlay.rebuild_current_tab()
	)
