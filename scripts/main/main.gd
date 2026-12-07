extends Control

## Main entry shell (Stage 0.5: Controls & Settings Foundation).
## Hosts live KB/M + Gamepad + Touch verification, global FPS/F3 overlay, and SettingsOverlay.

var _settings_overlay: SettingsOverlay
var _touch_overlay: TouchOverlay
var _fps_label: Label
var _debug_label: Label
var _global_confirm_bar: PanelContainer
var _global_confirm_label: Label
var _live_state_label: Label
var _hints_label: Label
var _settings_btn: Button
var _touch_preview_btn: Button

var _show_debug: bool = false
var _touch_preview_active: bool = false
var _last_action_flash: String = "无"
var _last_action_timer: float = 0.0


func _ready() -> void:
	_build_ui()
	Settings.settings_changed.connect(_refresh_hud)
	Settings.bindings_changed.connect(_refresh_hud)
	Settings.video_confirm_updated.connect(_on_video_confirm_updated)
	InputRig.device_changed.connect(func(_d: String) -> void: _refresh_hud())
	InputRig.debug_toggled.connect(func() -> void:
		_show_debug = not _show_debug
		_debug_label.visible = _show_debug
	)
	InputRig.pause_requested.connect(_on_pause_requested)
	_refresh_hud()


func _process(delta: float) -> void:
	if _fps_label.visible:
		_fps_label.text = "%d FPS" % Engine.get_frames_per_second()
	if _debug_label.visible:
		var vp := get_viewport_rect().size
		_debug_label.text = "F3 诊断 | %d FPS | %s | 视口 %.0f×%.0f | 设备: %s" % [
			Engine.get_frames_per_second(),
			ProjectSettings.get_setting("rendering/renderer/rendering_method", "gl_compatibility"),
			vp.x,
			vp.y,
			InputRig.active_device.to_upper(),
		]

	if _settings_overlay.visible:
		return

	if InputRig.consume_dash_pressed():
		_flash_action("轻功闪身 (Dash)")
		Settings.trigger_rumble(0.35, 0.15, 0.1)
	if InputRig.consume_spell_pressed():
		_flash_action("绝学符卡 (Spell Card)")
		Settings.trigger_rumble(0.6, 0.45, 0.2)

	if _last_action_timer > 0.0:
		_last_action_timer = maxf(0.0, _last_action_timer - delta)
		if _last_action_timer <= 0.0:
			_last_action_flash = "无"

	var mv := InputRig.get_move_vector()
	var focus_str := "凝神中" if InputRig.is_focusing() else "常态"
	_live_state_label.text = "当前设备: %s  |  移动向量: (%.2f, %.2f)  |  状态: %s  |  触发: %s" % [
		_device_label(InputRig.active_device),
		mv.x,
		mv.y,
		focus_str,
		_last_action_flash,
	]


func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.051, 0.067, 0.086, 1.0)
	add_child(bg)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(720, 0)
	card.add_theme_stylebox_override("panel", InkTheme.make_panel(InkTheme.PANEL_INK, InkTheme.BORDER_PAPER, 8, 36, 30))
	center.add_child(card)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 18)
	card.add_child(vbox)

	var title := Label.new()
	title.text = "幻想武林 · 残卷异闻"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 40)
	title.add_theme_color_override("font_color", InkTheme.PAPER)
	vbox.add_child(title)

	_hints_label = Label.new()
	_hints_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hints_label.add_theme_font_size_override("font_size", 15)
	_hints_label.add_theme_color_override("font_color", InkTheme.MUTED)
	vbox.add_child(_hints_label)

	var probe_panel := PanelContainer.new()
	probe_panel.add_theme_stylebox_override("panel", InkTheme.make_panel(InkTheme.CARD_INK, InkTheme.BORDER_MUTED, 6, 16, 12))
	vbox.add_child(probe_panel)

	_live_state_label = Label.new()
	_live_state_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_live_state_label.add_theme_font_size_override("font_size", 15)
	_live_state_label.add_theme_color_override("font_color", InkTheme.JADE)
	probe_panel.add_child(_live_state_label)

	var btn_row := HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_row.add_theme_constant_override("separation", 14)
	vbox.add_child(btn_row)

	_settings_btn = Button.new()
	_settings_btn.text = "打开游戏设置"
	InkTheme.style_button(_settings_btn, true)
	_settings_btn.pressed.connect(func() -> void: _settings_overlay.open_settings(0))
	btn_row.add_child(_settings_btn)

	_touch_preview_btn = Button.new()
	_touch_preview_btn.text = "预览触控摇杆"
	InkTheme.style_button(_touch_preview_btn)
	_touch_preview_btn.pressed.connect(_toggle_touch_preview)
	btn_row.add_child(_touch_preview_btn)

	if PlatformInfo.is_desktop():
		var quit_btn := Button.new()
		quit_btn.text = "退出游戏"
		InkTheme.style_button(quit_btn)
		quit_btn.pressed.connect(func() -> void: get_tree().quit())
		btn_row.add_child(quit_btn)

	# Touch HUD layer (for live preview & upcoming combat scenes)
	_touch_overlay = TouchOverlay.new()
	add_child(_touch_overlay)

	# Top-left FPS / F3 diagnostic labels
	var top_left := VBoxContainer.new()
	top_left.position = Vector2(18, 14)
	add_child(top_left)

	_fps_label = Label.new()
	_fps_label.add_theme_font_size_override("font_size", 15)
	_fps_label.add_theme_color_override("font_color", InkTheme.GOLD)
	top_left.add_child(_fps_label)

	_debug_label = Label.new()
	_debug_label.visible = false
	_debug_label.add_theme_font_size_override("font_size", 14)
	_debug_label.add_theme_color_override("font_color", InkTheme.PAPER)
	top_left.add_child(_debug_label)

	# Global fullscreen confirm banner (shown when F11 is pressed outside SettingsOverlay)
	_global_confirm_bar = PanelContainer.new()
	_global_confirm_bar.visible = false
	_global_confirm_bar.anchor_left = 0.25
	_global_confirm_bar.anchor_right = 0.75
	_global_confirm_bar.offset_top = 14
	_global_confirm_bar.offset_bottom = 68
	_global_confirm_bar.add_theme_stylebox_override("panel", InkTheme.make_panel(Color(0.28, 0.13, 0.11, 0.96), InkTheme.GOLD, 6, 14, 8))
	add_child(_global_confirm_bar)

	var gc_row := HBoxContainer.new()
	gc_row.add_theme_constant_override("separation", 10)
	_global_confirm_bar.add_child(gc_row)

	_global_confirm_label = Label.new()
	_global_confirm_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_global_confirm_label.add_theme_color_override("font_color", InkTheme.PAPER)
	gc_row.add_child(_global_confirm_label)

	var g_keep := Button.new()
	g_keep.text = "保留"
	InkTheme.style_button(g_keep, false, true)
	g_keep.pressed.connect(Settings.confirm_pending_video)
	gc_row.add_child(g_keep)

	var g_revert := Button.new()
	g_revert.text = "恢复"
	InkTheme.style_button(g_revert, true)
	g_revert.pressed.connect(Settings.revert_pending_video)
	gc_row.add_child(g_revert)

	# Settings modal overlay (always on top)
	_settings_overlay = SettingsOverlay.new()
	_settings_overlay.closed.connect(func() -> void: _settings_btn.call_deferred("grab_focus"))
	add_child(_settings_overlay)
	_settings_btn.call_deferred("grab_focus")


func _refresh_hud() -> void:
	_fps_label.visible = Settings.show_fps
	_hints_label.text = "闪身 [%s]  ·  凝神 [%s]  ·  绝学 [%s]  ·  设置 [%s]  ·  诊断 [%s]" % [
		InputRig.get_action_hint(ControlsCatalog.ACTION_DASH),
		InputRig.get_action_hint(ControlsCatalog.ACTION_FOCUS),
		InputRig.get_action_hint(ControlsCatalog.ACTION_SPELL),
		InputRig.get_action_hint(ControlsCatalog.ACTION_PAUSE),
		InputRig.get_action_hint(ControlsCatalog.ACTION_DEBUG),
	]
	_touch_overlay.set_combat_active(_touch_preview_active)


func _toggle_touch_preview() -> void:
	_touch_preview_active = not _touch_preview_active
	if _touch_preview_active and Settings.touch_mode == 2:
		Settings.touch_mode = 1
	elif _touch_preview_active and not InputRig.should_show_touch_hud():
		Settings.touch_mode = 1
	_touch_overlay.set_combat_active(_touch_preview_active)
	_touch_preview_btn.text = "关闭触控预览" if _touch_preview_active else "预览触控摇杆"
	InkTheme.style_button(_touch_preview_btn, false, _touch_preview_active)


func _on_pause_requested() -> void:
	if _settings_overlay.visible:
		return
	_settings_overlay.open_settings(0)


func _on_video_confirm_updated(seconds_left: float, active: bool) -> void:
	_global_confirm_bar.visible = active and not _settings_overlay.visible
	if active:
		_global_confirm_label.text = "画面已切换，%d 秒后自动恢复。" % int(ceil(seconds_left))


func _flash_action(text: String) -> void:
	_last_action_flash = text
	_last_action_timer = 0.8


func _device_label(dev: String) -> String:
	match dev:
		"gamepad": return "手柄"
		"touch": return "触控屏"
		_: return "键鼠"
