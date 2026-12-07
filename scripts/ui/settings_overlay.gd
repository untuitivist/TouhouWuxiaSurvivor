class_name SettingsOverlay
extends Control

## Three-platform ink-style settings overlay:
## Tabs: 声音 / 画面 / 键鼠 / 手柄 / 触控
## Includes 15s desktop video rollback banner and safe key/mouse/gamepad capture.

signal closed

const TABS: Array[String] = ["游玩", "声音", "画面", "控制"]
const CONTROL_SUBTABS: Array[String] = ["键鼠", "手柄", "触控"]
const RESET_ICON_PATH := "res://assets/icons/reset_arrow.svg"

var _reset_icon: Texture2D
var _sfx_preview_player: AudioStreamPlayer
var _last_preview_ms: int = 0
var _active_tab: int = 0
var _active_control_subtab: int = 0 # 0=kbm, 1=gamepad, 2=touch
var _tab_buttons: Array[Button] = []
var _subtab_panel: PanelContainer
var _subtab_buttons: Array[Button] = []
var _content_box: VBoxContainer
var _status_label: Label
var _confirm_banner: PanelContainer
var _confirm_label: Label
var _apply_video_btn: Button

# Draft desktop video fields (applied only on explicit click + 15s confirm)
var _draft_monitor: int = 0
var _draft_mode: int = 0
var _draft_res: Vector2i = Vector2i(1280, 720)
var _draft_vsync: bool = true
var _draft_fps: int = 60

var _confirming_reset_all: bool = false

# Active binding capture state
var _capture_kind: String = "" # "" | "kbm" | "gamepad"
var _capture_action: String = ""
var _capture_slot: int = 0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	process_mode = Node.PROCESS_MODE_ALWAYS
	theme = InkTheme.build_theme()
	visible = false
	if ResourceLoader.exists(RESET_ICON_PATH):
		_reset_icon = load(RESET_ICON_PATH) as Texture2D
	_init_sfx_preview()
	_build_shell()
	Settings.video_confirm_updated.connect(_on_video_confirm_updated)
	Settings.settings_changed.connect(_on_settings_changed)
	InputRig.device_changed.connect(func(_d: String) -> void:
		if visible and _capture_kind == "":
			_update_nav_hint()
	)


func open_settings(initial_tab: int = 0, control_subtab: int = -1) -> void:
	_sync_video_draft()
	_active_tab = clampi(initial_tab, 0, TABS.size() - 1)
	if control_subtab >= 0:
		_active_control_subtab = clampi(control_subtab, 0, CONTROL_SUBTABS.size() - 1)
	else:
		_active_control_subtab = _default_subtab_for_device()
	_cancel_capture()
	visible = true
	_rebuild_tab()
	_update_confirm_banner()
	_focus_active_tab()


func close_settings() -> void:
	_cancel_capture()
	visible = false
	closed.emit()


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if _capture_kind != "":
		_handle_capture_event(event)
		return
	if event is InputEventJoypadButton:
		var jb := event as InputEventJoypadButton
		if jb.pressed:
			if jb.button_index == JOY_BUTTON_B:
				close_settings()
				get_viewport().set_input_as_handled()
				return
			if jb.button_index == JOY_BUTTON_LEFT_SHOULDER:
				_switch_tab(-1)
				get_viewport().set_input_as_handled()
				return
			if jb.button_index == JOY_BUTTON_RIGHT_SHOULDER:
				_switch_tab(1)
				get_viewport().set_input_as_handled()
				return
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_ESCAPE:
		close_settings()
		get_viewport().set_input_as_handled()


func _build_shell() -> void:
	var backdrop := ColorRect.new()
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	backdrop.color = Color(0.02, 0.03, 0.04, 0.82)
	add_child(backdrop)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 60)
	margin.add_theme_constant_override("margin_right", 60)
	margin.add_theme_constant_override("margin_top", 28)
	margin.add_theme_constant_override("margin_bottom", 28)
	add_child(margin)

	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", InkTheme.make_panel(InkTheme.BG_INK, InkTheme.BORDER_PAPER, 8, 22, 16))
	margin.add_child(panel)

	var root_vbox := VBoxContainer.new()
	root_vbox.add_theme_constant_override("separation", 12)
	panel.add_child(root_vbox)

	# Header bar
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	root_vbox.add_child(header)

	var title := Label.new()
	title.text = "游戏设置"
	title.add_theme_font_size_override("font_size", 26)
	title.add_theme_color_override("font_color", InkTheme.PAPER)
	header.add_child(title)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(spacer)

	var close_btn := Button.new()
	close_btn.text = "返回 (Esc)"
	InkTheme.style_button(close_btn, true)
	close_btn.pressed.connect(close_settings)
	header.add_child(close_btn)

	# Tabs row
	var tab_row := HBoxContainer.new()
	tab_row.add_theme_constant_override("separation", 10)
	root_vbox.add_child(tab_row)
	_tab_buttons.clear()
	for i in TABS.size():
		var tb := Button.new()
		tb.text = TABS[i]
		tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tb.pressed.connect(func() -> void:
			_cancel_capture()
			_active_tab = i
			if i == 3:
				_active_control_subtab = _default_subtab_for_device()
			_rebuild_tab()
		)
		tab_row.add_child(tb)
		_tab_buttons.append(tb)

	# Sticky secondary tab bar shown only under "控制"
	_subtab_panel = PanelContainer.new()
	_subtab_panel.add_theme_stylebox_override("panel", InkTheme.make_panel(Color(0.075, 0.095, 0.125, 0.92), InkTheme.BORDER_MUTED, 5, 8, 6))
	_subtab_panel.visible = false
	root_vbox.add_child(_subtab_panel)

	var sub_row := HBoxContainer.new()
	sub_row.add_theme_constant_override("separation", 8)
	_subtab_panel.add_child(sub_row)
	_subtab_buttons.clear()
	for i in CONTROL_SUBTABS.size():
		var sb := Button.new()
		sb.text = CONTROL_SUBTABS[i]
		sb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sb.pressed.connect(func() -> void:
			_cancel_capture()
			_active_control_subtab = i
			_rebuild_tab()
		)
		sub_row.add_child(sb)
		_subtab_buttons.append(sb)

	# 15s desktop video confirm banner
	_confirm_banner = PanelContainer.new()
	_confirm_banner.add_theme_stylebox_override("panel", InkTheme.make_panel(Color(0.28, 0.13, 0.11, 0.95), InkTheme.GOLD, 6, 14, 10))
	_confirm_banner.visible = false
	root_vbox.add_child(_confirm_banner)

	var cb_row := HBoxContainer.new()
	cb_row.add_theme_constant_override("separation", 12)
	_confirm_banner.add_child(cb_row)

	_confirm_label = Label.new()
	_confirm_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_confirm_label.add_theme_color_override("font_color", InkTheme.PAPER)
	cb_row.add_child(_confirm_label)

	var keep_btn := Button.new()
	keep_btn.text = "保留新画面"
	InkTheme.style_button(keep_btn, false, true)
	keep_btn.pressed.connect(Settings.confirm_pending_video)
	cb_row.add_child(keep_btn)

	var revert_btn := Button.new()
	revert_btn.text = "恢复原画面"
	InkTheme.style_button(revert_btn, true)
	revert_btn.pressed.connect(Settings.revert_pending_video)
	cb_row.add_child(revert_btn)

	# Scrollable content area with right & bottom breathing room
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.custom_minimum_size = Vector2(0, 260)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	root_vbox.add_child(scroll)

	var content_pad := MarginContainer.new()
	content_pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content_pad.add_theme_constant_override("margin_right", 14)
	content_pad.add_theme_constant_override("margin_top", 4)
	content_pad.add_theme_constant_override("margin_bottom", 10)
	scroll.add_child(content_pad)

	_content_box = VBoxContainer.new()
	_content_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content_box.add_theme_constant_override("separation", 9)
	content_pad.add_child(_content_box)

	# Footer bar (status + version)
	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 12)
	root_vbox.add_child(footer)

	_status_label = Label.new()
	_status_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status_label.add_theme_font_size_override("font_size", 14)
	_status_label.add_theme_color_override("font_color", InkTheme.GOLD)
	footer.add_child(_status_label)

	var ver_lbl := Label.new()
	ver_lbl.text = "v%s" % str(ProjectSettings.get_setting("application/config/version", "0.1.0"))
	ver_lbl.add_theme_font_size_override("font_size", 13)
	ver_lbl.add_theme_color_override("font_color", InkTheme.MUTED)
	footer.add_child(ver_lbl)


func _rebuild_tab() -> void:
	for i in _tab_buttons.size():
		InkTheme.style_button(_tab_buttons[i], false, i == _active_tab)
	_subtab_panel.visible = (_active_tab == 3)
	for i in _subtab_buttons.size():
		InkTheme.style_button(_subtab_buttons[i], false, i == _active_control_subtab)
	for child in _content_box.get_children():
		child.queue_free()
	if _capture_kind == "":
		_update_nav_hint()

	match _active_tab:
		0: _build_gameplay_tab()
		1: _build_audio_tab()
		2: _build_video_tab()
		3: _build_controls_tab()


func _build_gameplay_tab() -> void:
	_add_slider_row("己方招式特效透明度", Settings.player_vfx_opacity, 0.30, 1.0, 0.05, func(v: float) -> void:
		Settings.player_vfx_opacity = v
		Settings.save_profile()
		Settings.settings_changed.emit()
	)
	_add_toggle_row("始终显示判定点", Settings.always_show_hitbox, func(on: bool) -> void:
		Settings.always_show_hitbox = on
		Settings.save_profile()
		Settings.settings_changed.emit()
	)
	_add_toggle_row("显示伤害数字", Settings.show_damage_numbers, func(on: bool) -> void:
		Settings.show_damage_numbers = on
		Settings.save_profile()
		Settings.settings_changed.emit()
	)
	_add_choice_row("凝神触发方式", ["按住生效", "点按切换"], 1 if Settings.focus_toggle_mode else 0, func(idx: int) -> void:
		Settings.focus_toggle_mode = (idx == 1)
		InputRig.clear_transient_state()
		Settings.save_profile()
		Settings.settings_changed.emit()
	)
	_add_toggle_row("满真气自动释放绝学", Settings.auto_spell_card, func(on: bool) -> void:
		Settings.auto_spell_card = on
		Settings.save_profile()
		Settings.settings_changed.emit()
	)
	var shake_idx := Settings.SHAKE_LEVELS.find(Settings.screen_shake)
	if shake_idx < 0:
		shake_idx = 2
	_add_choice_row("震屏强度", ["关闭", "适中 (50%)", "标准 (100%)"], shake_idx, func(idx: int) -> void:
		Settings.screen_shake = Settings.SHAKE_LEVELS[idx]
		Settings.save_profile()
		Settings.settings_changed.emit()
	)
	_add_toggle_row("减少强闪与裂隙特效", Settings.reduced_motion, func(on: bool) -> void:
		Settings.reduced_motion = on
		Settings.save_profile()
		Settings.settings_changed.emit()
	)
	_add_toggle_row("窗口失焦自动暂停", Settings.pause_on_focus_loss, func(on: bool) -> void:
		Settings.pause_on_focus_loss = on
		Settings.save_profile()
		Settings.settings_changed.emit()
	)
	_add_choice_row("界面语言", ["简体中文", "English (预留)"], 1 if Settings.language == "en" else 0, func(idx: int) -> void:
		Settings.language = "en" if idx == 1 else "zh"
		Settings.save_profile()
		Settings.settings_changed.emit()
	)

	var reset_row := HBoxContainer.new()
	reset_row.add_theme_constant_override("separation", 12)
	_content_box.add_child(reset_row)

	var gp_reset := Button.new()
	gp_reset.text = "恢复游玩默认"
	InkTheme.style_button(gp_reset)
	gp_reset.pressed.connect(func() -> void:
		_confirming_reset_all = false
		Settings.reset_gameplay_defaults()
		_rebuild_tab()
	)
	reset_row.add_child(gp_reset)

	var all_reset := Button.new()
	all_reset.text = "再次点击确认清空全部自定义设置" if _confirming_reset_all else "恢复全部默认设置"
	InkTheme.style_button(all_reset, _confirming_reset_all)
	all_reset.pressed.connect(func() -> void:
		if not _confirming_reset_all:
			_confirming_reset_all = true
			_rebuild_tab()
			return
		_confirming_reset_all = false
		Settings.reset_all_defaults()
		_sync_video_draft()
		_status_label.text = "已恢复全部默认设置。"
		_rebuild_tab()
	)
	reset_row.add_child(all_reset)


func _build_audio_tab() -> void:
	_add_slider_row("总音量", Settings.master_volume, 0.0, 1.0, 0.05, func(v: float) -> void:
		Settings.master_volume = v
		Settings.apply_audio()
		Settings.save_profile()
		_play_sfx_chime()
	)
	_add_slider_row("音乐音量", Settings.music_volume, 0.0, 1.0, 0.05, func(v: float) -> void:
		Settings.music_volume = v
		Settings.apply_audio()
		Settings.save_profile()
	)
	_add_slider_row("音效音量", Settings.sfx_volume, 0.0, 1.0, 0.05, func(v: float) -> void:
		Settings.sfx_volume = v
		Settings.apply_audio()
		Settings.save_profile()
		_play_sfx_chime()
	)
	_add_toggle_row("背景音乐", Settings.music_enabled, func(on: bool) -> void:
		Settings.music_enabled = on
		Settings.apply_audio()
		Settings.save_profile()
	)
	_add_toggle_row("战斗与界面音效", Settings.sfx_enabled, func(on: bool) -> void:
		Settings.sfx_enabled = on
		Settings.apply_audio()
		Settings.save_profile()
	)
	_add_toggle_row("后台自动静音", Settings.mute_on_focus_loss, func(on: bool) -> void:
		Settings.mute_on_focus_loss = on
		Settings.save_profile()
	)
	_add_reset_row("恢复声音默认", func() -> void:
		Settings.reset_audio_defaults()
		_rebuild_tab()
	)


func _build_video_tab() -> void:
	if PlatformInfo.can_resize_window():
		var screen_count := DisplayServer.get_screen_count()
		if screen_count > 1:
			var mon_labels: Array[String] = []
			for i in screen_count:
				var sz := DisplayServer.screen_get_size(i)
				mon_labels.append("显示器 %d (%d×%d)" % [i + 1, sz.x, sz.y])
			_add_choice_row("显示器", mon_labels, clampi(_draft_monitor, 0, screen_count - 1), func(idx: int) -> void:
				_draft_monitor = idx
				_refresh_apply_video_btn()
			)
		_add_choice_row("显示模式", ["窗口", "无边框最大化", "全屏"], _draft_mode, func(idx: int) -> void:
			_draft_mode = idx
			_refresh_apply_video_btn()
		)
		var res_labels: Array[String] = []
		var res_idx := 2
		for i in Settings.RESOLUTIONS.size():
			var r := Settings.RESOLUTIONS[i]
			res_labels.append("%d × %d" % [r.x, r.y])
			if r == _draft_res:
				res_idx = i
		_add_choice_row("窗口分辨率", res_labels, res_idx, func(idx: int) -> void:
			_draft_res = Settings.RESOLUTIONS[idx]
			_refresh_apply_video_btn()
		)
		_add_toggle_row("垂直同步 (VSync)", _draft_vsync, func(on: bool) -> void:
			_draft_vsync = on
			_refresh_apply_video_btn()
		)

	var fps_labels: Array[String] = []
	var fps_idx := 1
	for i in Settings.FRAME_LIMITS.size():
		var f := Settings.FRAME_LIMITS[i]
		fps_labels.append("不限制" if f == 0 else "%d FPS" % f)
		if f == (_draft_fps if PlatformInfo.can_resize_window() else Settings.max_fps):
			fps_idx = i
	_add_choice_row("帧率上限", fps_labels, fps_idx, func(idx: int) -> void:
		var chosen := Settings.FRAME_LIMITS[idx]
		if PlatformInfo.can_resize_window():
			_draft_fps = chosen
			_refresh_apply_video_btn()
		else:
			Settings.max_fps = chosen
			Settings.apply_video()
			Settings.save_profile()
	)

	_add_toggle_row("显示帧率 (FPS)", Settings.show_fps, func(on: bool) -> void:
		Settings.show_fps = on
		Settings.save_profile()
		Settings.settings_changed.emit()
	)

	if PlatformInfo.can_resize_window():
		var action_row := HBoxContainer.new()
		action_row.add_theme_constant_override("separation", 12)
		_content_box.add_child(action_row)

		_apply_video_btn = Button.new()
		_apply_video_btn.pressed.connect(func() -> void:
			Settings.apply_video_with_confirm(_draft_mode, _draft_res, _draft_vsync, _draft_fps, _draft_monitor)
			_refresh_apply_video_btn()
		)
		action_row.add_child(_apply_video_btn)
		_refresh_apply_video_btn()

		var reset_btn := Button.new()
		reset_btn.text = "恢复画面默认"
		InkTheme.style_button(reset_btn)
		reset_btn.pressed.connect(func() -> void:
			Settings.reset_video_defaults()
			_sync_video_draft()
			_rebuild_tab()
		)
		action_row.add_child(reset_btn)
	elif PlatformInfo.is_web():
		var web_fs := Button.new()
		web_fs.text = "切换浏览器全屏"
		InkTheme.style_button(web_fs, false, true)
		web_fs.pressed.connect(Settings.toggle_fullscreen_with_confirm)
		_content_box.add_child(web_fs)


func _build_controls_tab() -> void:
	match _active_control_subtab:
		0: _build_kbm_tab()
		1: _build_gamepad_tab()
		2: _build_touch_tab()


func _build_kbm_tab() -> void:
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 10)
	_content_box.add_child(header)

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
		_content_box.add_child(row)

		var lbl := Label.new()
		lbl.text = def["label"]
		lbl.custom_minimum_size = Vector2(220, 0)
		lbl.add_theme_color_override("font_color", InkTheme.PAPER)
		row.add_child(lbl)

		for slot in 2:
			var is_cap := (_capture_kind == "kbm" and _capture_action == aid and _capture_slot == slot)
			var btn := Button.new()
			btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			btn.text = "请按键或鼠标键..." if is_cap else ControlsCatalog.entry_text(pair[slot], "无")
			InkTheme.style_button(btn, is_cap)
			btn.pressed.connect(func() -> void:
				_begin_capture("kbm", aid, slot)
			)
			row.add_child(btn)

		var reset_btn := Button.new()
		reset_btn.custom_minimum_size = Vector2(44, 0)
		reset_btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		if _reset_icon != null:
			reset_btn.icon = _reset_icon
		else:
			reset_btn.text = "↺"
		reset_btn.tooltip_text = "主键恢复默认并清空副键"
		InkTheme.style_button(reset_btn)
		reset_btn.pressed.connect(func() -> void:
			_cancel_capture()
			var err := Settings.reset_kbm_action(aid)
			_status_label.text = err if err != "" else "「%s」主键已恢复默认并清空副键。" % def["label"]
			_rebuild_tab()
		)
		row.add_child(reset_btn)

	_add_reset_row("恢复默认键鼠映射", func() -> void:
		Settings.reset_kbm_defaults()
		_status_label.text = "已恢复默认键鼠映射。"
		_rebuild_tab()
	)


func _build_gamepad_tab() -> void:
	var pads := Input.get_connected_joypads()
	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 12)
	_content_box.add_child(top_row)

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

	var dz_row := HBoxContainer.new()
	dz_row.add_theme_constant_override("separation", 10)
	_content_box.add_child(dz_row)

	var dz_lbl := Label.new()
	dz_lbl.text = "左摇杆死区"
	dz_lbl.custom_minimum_size = Vector2(148, 0)
	dz_lbl.add_theme_color_override("font_color", InkTheme.PAPER)
	dz_row.add_child(dz_lbl)

	var dz_slider := HSlider.new()
	dz_slider.min_value = 0.10
	dz_slider.max_value = 0.45
	dz_slider.step = 0.02
	dz_slider.value = Settings.gamepad_deadzone
	dz_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dz_row.add_child(dz_slider)

	var dz_val := Label.new()
	dz_val.custom_minimum_size = Vector2(56, 0)
	dz_val.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	dz_val.text = "%d%%" % int(round(Settings.gamepad_deadzone * 100.0))
	dz_val.add_theme_color_override("font_color", InkTheme.JADE)
	dz_row.add_child(dz_val)

	dz_slider.value_changed.connect(func(v: float) -> void:
		dz_val.text = "%d%%" % int(round(v * 100.0))
		Settings.set_gamepad_deadzone(v)
	)

	var grid := GridContainer.new()
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 20)
	grid.add_theme_constant_override("v_separation", 7)
	_content_box.add_child(grid)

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

		var is_cap := (_capture_kind == "gamepad" and _capture_action == aid)
		var btn := Button.new()
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.text = "请按手柄键..." if is_cap else ControlsCatalog.entry_text(entry, "无")
		InkTheme.style_button(btn, is_cap)
		btn.pressed.connect(func() -> void:
			_begin_capture("gamepad", aid, 0)
		)
		cell.add_child(btn)

		var reset_btn := Button.new()
		reset_btn.custom_minimum_size = Vector2(40, 0)
		reset_btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		if _reset_icon != null:
			reset_btn.icon = _reset_icon
		else:
			reset_btn.text = "↺"
		reset_btn.tooltip_text = "恢复该项默认手柄键"
		InkTheme.style_button(reset_btn)
		reset_btn.pressed.connect(func() -> void:
			_cancel_capture()
			var err := Settings.reset_gamepad_action(aid)
			_status_label.text = err if err != "" else "「%s」手柄按键已恢复默认。" % def["label"]
			_rebuild_tab()
		)
		cell.add_child(reset_btn)

	_add_reset_row("恢复默认手柄映射", func() -> void:
		Settings.reset_gamepad_defaults()
		_status_label.text = "已恢复默认手柄映射。"
		_rebuild_tab()
	)


func _build_touch_tab() -> void:
	_add_choice_row("触控界面显示", ["自动检测", "始终显示", "隐藏"], Settings.touch_mode, func(idx: int) -> void:
		Settings.touch_mode = idx
		Settings.save_profile()
		Settings.settings_changed.emit()
	)
	_add_toggle_row("左侧浮动摇杆（按哪出哪）", Settings.touch_floating_stick, func(on: bool) -> void:
		Settings.touch_floating_stick = on
		Settings.save_profile()
		Settings.settings_changed.emit()
	)
	_add_toggle_row("左右手布局互换", Settings.touch_swap_sides, func(on: bool) -> void:
		Settings.touch_swap_sides = on
		Settings.save_profile()
		Settings.settings_changed.emit()
	)
	var scale_idx := Settings.TOUCH_SCALES.find(Settings.touch_scale)
	if scale_idx < 0:
		scale_idx = 1
	_add_choice_row("触控按键大小", ["小", "中", "大"], scale_idx, func(idx: int) -> void:
		Settings.touch_scale = Settings.TOUCH_SCALES[idx]
		Settings.save_profile()
		Settings.settings_changed.emit()
	)
	_add_slider_row("触控透明度", Settings.touch_opacity, 0.35, 1.0, 0.05, func(v: float) -> void:
		Settings.touch_opacity = v
		Settings.save_profile()
		Settings.settings_changed.emit()
	)
	_add_reset_row("恢复触控默认", func() -> void:
		Settings.reset_touch_defaults()
		_rebuild_tab()
	)


func _begin_capture(kind: String, action_id: String, slot: int) -> void:
	_capture_kind = kind
	_capture_action = action_id
	_capture_slot = slot
	InputRig.is_capturing_binding = true
	_status_label.text = "正在捕获「%s」：请按下目标按键，按 Esc 取消。" % ControlsCatalog.action_label(action_id)
	_rebuild_tab()


func _cancel_capture() -> void:
	_capture_kind = ""
	_capture_action = ""
	_capture_slot = 0
	InputRig.is_capturing_binding = false


func _handle_capture_event(event: InputEvent) -> void:
	if event is InputEventKey:
		var key_ev := event as InputEventKey
		if not key_ev.pressed or key_ev.echo:
			return
		var code: int = key_ev.physical_keycode
		if code == KEY_ESCAPE:
			_cancel_capture()
			_status_label.text = "已取消按键修改。"
			_rebuild_tab()
			get_viewport().set_input_as_handled()
			return
		if _capture_kind == "kbm":
			var err := Settings.rebind_kbm(_capture_action, _capture_slot, {"type": "key", "code": code})
			_cancel_capture()
			_status_label.text = err if err != "" else "按键映射已保存。"
			_rebuild_tab()
			get_viewport().set_input_as_handled()
			return

	if _capture_kind == "kbm" and event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if not mb.pressed or mb.button_index == MOUSE_BUTTON_LEFT:
			return
		var err := Settings.rebind_kbm(_capture_action, _capture_slot, {"type": "mouse", "button": int(mb.button_index)})
		_cancel_capture()
		_status_label.text = err if err != "" else "鼠标按键映射已保存。"
		_rebuild_tab()
		get_viewport().set_input_as_handled()
		return

	if _capture_kind == "gamepad":
		if event is InputEventJoypadButton:
			var jb := event as InputEventJoypadButton
			if not jb.pressed:
				return
			var err := Settings.rebind_gamepad(_capture_action, {"type": "joy_btn", "button": int(jb.button_index)})
			_cancel_capture()
			_status_label.text = err if err != "" else "手柄按键映射已保存。"
			_rebuild_tab()
			get_viewport().set_input_as_handled()
			return
		if event is InputEventJoypadMotion:
			var jm := event as InputEventJoypadMotion
			if absf(jm.axis_value) > 0.65 and jm.axis in [JOY_AXIS_TRIGGER_LEFT, JOY_AXIS_TRIGGER_RIGHT]:
				var err := Settings.rebind_gamepad(_capture_action, {"type": "joy_axis", "axis": int(jm.axis), "sign": 1})
				_cancel_capture()
				_status_label.text = err if err != "" else "手柄扳机映射已保存。"
				_rebuild_tab()
				get_viewport().set_input_as_handled()


func _add_slider_row(label_text: String, initial: float, min_v: float, max_v: float, step_v: float, on_change: Callable) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	_content_box.add_child(row)

	var lbl := Label.new()
	lbl.text = label_text
	lbl.custom_minimum_size = Vector2(220, 0)
	lbl.add_theme_color_override("font_color", InkTheme.PAPER)
	row.add_child(lbl)

	var slider := HSlider.new()
	slider.min_value = min_v
	slider.max_value = max_v
	slider.step = step_v
	slider.value = initial
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(slider)

	var val_lbl := Label.new()
	val_lbl.custom_minimum_size = Vector2(68, 0)
	val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	val_lbl.text = "%d%%" % int(round(initial * 100.0))
	val_lbl.add_theme_color_override("font_color", InkTheme.JADE)
	row.add_child(val_lbl)

	slider.value_changed.connect(func(v: float) -> void:
		val_lbl.text = "%d%%" % int(round(v * 100.0))
		on_change.call(v)
	)


func _add_toggle_row(label_text: String, initial: bool, on_change: Callable) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	_content_box.add_child(row)

	var lbl := Label.new()
	lbl.text = label_text
	lbl.custom_minimum_size = Vector2(220, 0)
	lbl.add_theme_color_override("font_color", InkTheme.PAPER)
	row.add_child(lbl)

	var btn := Button.new()
	btn.toggle_mode = true
	btn.button_pressed = initial
	btn.text = "开启" if initial else "关闭"
	InkTheme.style_button(btn, false, initial)
	btn.toggled.connect(func(on: bool) -> void:
		btn.text = "开启" if on else "关闭"
		InkTheme.style_button(btn, false, on)
		on_change.call(on)
	)
	row.add_child(btn)


func _add_choice_row(label_text: String, choices: Array[String], selected: int, on_change: Callable) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	_content_box.add_child(row)

	var lbl := Label.new()
	lbl.text = label_text
	lbl.custom_minimum_size = Vector2(220, 0)
	lbl.add_theme_color_override("font_color", InkTheme.PAPER)
	row.add_child(lbl)

	var opt := OptionButton.new()
	opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for c in choices:
		opt.add_item(c)
	opt.selected = clampi(selected, 0, maxi(0, choices.size() - 1))
	InkTheme.style_button(opt)
	opt.item_selected.connect(on_change)
	row.add_child(opt)


func _add_reset_row(label_text: String, callback: Callable) -> void:
	var row := HBoxContainer.new()
	_content_box.add_child(row)
	var btn := Button.new()
	btn.text = label_text
	InkTheme.style_button(btn)
	btn.pressed.connect(callback)
	row.add_child(btn)


func _switch_tab(delta: int) -> void:
	_cancel_capture()
	_active_tab = posmod(_active_tab + delta, TABS.size())
	if _active_tab == 3:
		_active_control_subtab = _default_subtab_for_device()
	_rebuild_tab()
	_focus_active_tab()


func _default_subtab_for_device() -> int:
	match InputRig.active_device:
		"gamepad": return 1
		"touch": return 2
		_: return 0


func _focus_active_tab() -> void:
	if _active_tab >= 0 and _active_tab < _tab_buttons.size():
		_tab_buttons[_active_tab].call_deferred("grab_focus")


func _update_nav_hint() -> void:
	if Settings.load_warning != "":
		_status_label.text = Settings.load_warning
	elif InputRig.active_device == "gamepad":
		_status_label.text = "[摇杆/十字键] 移动光标  ·  [A] 确认  ·  [B] 返回  ·  [LB/RB] 切页签"
	else:
		_status_label.text = ""


func _sync_video_draft() -> void:
	_draft_monitor = Settings.monitor_index
	_draft_mode = Settings.window_mode
	_draft_res = Settings.resolution
	_draft_vsync = Settings.vsync
	_draft_fps = Settings.max_fps


func _has_video_draft_changes() -> bool:
	return (
		_draft_monitor != Settings.monitor_index
		or _draft_mode != Settings.window_mode
		or _draft_res != Settings.resolution
		or _draft_vsync != Settings.vsync
		or _draft_fps != Settings.max_fps
	)


func _refresh_apply_video_btn() -> void:
	if not is_instance_valid(_apply_video_btn):
		return
	var dirty := _has_video_draft_changes()
	_apply_video_btn.text = "应用画面更改（15秒确认）" if dirty else "画面已是当前设置"
	_apply_video_btn.disabled = not dirty
	InkTheme.style_button(_apply_video_btn, dirty)


func _init_sfx_preview() -> void:
	# Tiny procedural jade-chime WAV (0.09s, 22050Hz 8-bit) so audio sliders give instant tactile feedback with 0 external files.
	_sfx_preview_player = AudioStreamPlayer.new()
	_sfx_preview_player.bus = &"SFX"
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_8_BITS
	wav.mix_rate = 22050
	wav.stereo = false
	var count := 1984 # ~0.09s
	var bytes := PackedByteArray()
	bytes.resize(count)
	for i in count:
		var t := float(i) / 22050.0
		var env := exp(-t * 34.0)
		var sample := (sin(TAU * 880.0 * t) * 0.65 + sin(TAU * 1320.0 * t) * 0.35) * env * 0.35
		bytes[i] = int(clampf(sample * 127.0, -127.0, 127.0)) & 0xFF
	wav.data = bytes
	_sfx_preview_player.stream = wav
	add_child(_sfx_preview_player)


func _play_sfx_chime() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var now := Time.get_ticks_msec()
	if now - _last_preview_ms < 120:
		return
	_last_preview_ms = now
	if is_instance_valid(_sfx_preview_player):
		_sfx_preview_player.play()


func _on_video_confirm_updated(seconds_left: float, active: bool) -> void:
	if not is_instance_valid(_confirm_banner):
		return
	_confirm_banner.visible = active
	if active:
		_confirm_label.text = "画面已更改，将在 %d 秒后自动恢复原画面。" % int(ceil(seconds_left))


func _update_confirm_banner() -> void:
	_confirm_banner.visible = Settings.has_pending_video_confirm()


func _on_settings_changed() -> void:
	if visible and _active_tab == 2 and not Settings.has_pending_video_confirm():
		_sync_video_draft()
