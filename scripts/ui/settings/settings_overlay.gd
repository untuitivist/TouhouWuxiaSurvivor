class_name SettingsOverlay
extends Control

## Three-platform ink-style settings modal shell.
## Coordinates top tabs (游玩 / 声音 / 画面 / 控制), sticky control subtabs (键鼠 / 手柄 / 触控),
## 15s video rollback banner, gamepad navigation, and key/mouse/gamepad capture.

signal closed

const TABS: Array[String] = ["游玩", "声音", "画面", "控制"]
const CONTROL_SUBTABS: Array[String] = ["键鼠", "手柄", "触控"]
const RESET_ICON_PATH := "res://assets/ui/pixel/reset_arrow_px.png"

var reset_icon: Texture2D
var confirming_reset_all: bool = false

# Draft desktop video fields (applied only on explicit click + 15s confirm)
var draft_monitor: int = 0
var draft_mode: int = 0
var draft_res: Vector2i = Vector2i(1280, 720)
var draft_vsync: bool = true
var draft_fps: int = 60

var _sfx_preview_player: AudioStreamPlayer
var _last_preview_ms: int = 0
var _active_tab: int = 0
var _active_control_subtab: int = 0
var _tab_buttons: Array[Button] = []
var _subtab_panel: PanelContainer
var _subtab_buttons: Array[Button] = []
var _content_box: VBoxContainer
var _status_label: Label
var _confirm_banner: PanelContainer
var _confirm_label: Label
var _apply_video_btn: Button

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
		reset_icon = load(RESET_ICON_PATH) as Texture2D
	_sfx_preview_player = SettingsWidgets.create_sfx_chime_player(self)
	_build_shell()
	Settings.video_confirm_updated.connect(_on_video_confirm_updated)
	Settings.settings_changed.connect(_on_settings_changed)
	InputRig.device_changed.connect(func(_d: String) -> void:
		if visible and _capture_kind == "":
			_update_nav_hint()
	)


func open_settings(initial_tab: int = 0, control_subtab: int = -1) -> void:
	sync_video_draft()
	_active_tab = clampi(initial_tab, 0, TABS.size() - 1)
	_active_control_subtab = clampi(control_subtab, 0, CONTROL_SUBTABS.size() - 1) if control_subtab >= 0 else _default_subtab_for_device()
	cancel_capture()
	visible = true
	rebuild_current_tab()
	_confirm_banner.visible = Settings.has_pending_video_confirm()
	_focus_active_tab()


func close_settings() -> void:
	cancel_capture()
	visible = false
	closed.emit()


func rebuild_current_tab() -> void:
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
		0: SettingsTabGameplay.build(_content_box, self)
		1: SettingsTabAudio.build(_content_box, self)
		2: SettingsTabVideo.build(_content_box, self)
		3:
			match _active_control_subtab:
				0: SettingsTabControls.build_kbm(_content_box, self)
				1: SettingsTabControls.build_gamepad(_content_box, self)
				2: SettingsTabControls.build_touch(_content_box, self)


func set_status(text: String) -> void:
	_status_label.text = text


func is_capturing(kind: String, action_id: String, slot: int) -> bool:
	return _capture_kind == kind and _capture_action == action_id and _capture_slot == slot


func begin_capture(kind: String, action_id: String, slot: int) -> void:
	_capture_kind = kind
	_capture_action = action_id
	_capture_slot = slot
	InputRig.is_capturing_binding = true
	_status_label.text = "正在捕获「%s」：请按下目标按键，按 Esc 取消。" % ControlsCatalog.action_label(action_id)
	rebuild_current_tab()


func cancel_capture() -> void:
	_capture_kind = ""
	_capture_action = ""
	_capture_slot = 0
	InputRig.is_capturing_binding = false


func sync_video_draft() -> void:
	draft_monitor = Settings.monitor_index
	draft_mode = Settings.window_mode
	draft_res = Settings.resolution
	draft_vsync = Settings.vsync
	draft_fps = Settings.max_fps


func register_apply_video_btn(btn: Button) -> void:
	_apply_video_btn = btn
	refresh_apply_video_btn()


func refresh_apply_video_btn() -> void:
	if not is_instance_valid(_apply_video_btn):
		return
	var dirty := (
		draft_monitor != Settings.monitor_index
		or draft_mode != Settings.window_mode
		or draft_res != Settings.resolution
		or draft_vsync != Settings.vsync
		or draft_fps != Settings.max_fps
	)
	_apply_video_btn.text = "应用画面更改（15秒确认）" if dirty else "画面已是当前设置"
	_apply_video_btn.disabled = not dirty
	InkTheme.style_button(_apply_video_btn, dirty)


func play_sfx_chime() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var now := Time.get_ticks_msec()
	if now - _last_preview_ms < 120:
		return
	_last_preview_ms = now
	if is_instance_valid(_sfx_preview_player):
		_sfx_preview_player.play()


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

	# Header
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

	# Primary tabs
	var tab_row := HBoxContainer.new()
	tab_row.add_theme_constant_override("separation", 10)
	root_vbox.add_child(tab_row)
	_tab_buttons.clear()
	for i in TABS.size():
		var tb := Button.new()
		tb.text = TABS[i]
		tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tb.pressed.connect(func() -> void:
			cancel_capture()
			_active_tab = i
			if i == 3:
				_active_control_subtab = _default_subtab_for_device()
			rebuild_current_tab()
		)
		tab_row.add_child(tb)
		_tab_buttons.append(tb)

	# Sticky secondary tab bar under "控制"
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
			cancel_capture()
			_active_control_subtab = i
			rebuild_current_tab()
		)
		sub_row.add_child(sb)
		_subtab_buttons.append(sb)

	# 15s desktop video confirmation banner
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

	# Scrollable tab body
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

	# Footer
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


func _handle_capture_event(event: InputEvent) -> void:
	if event is InputEventKey:
		var key_ev := event as InputEventKey
		if not key_ev.pressed or key_ev.echo:
			return
		var code: int = key_ev.physical_keycode
		if code == KEY_ESCAPE:
			cancel_capture()
			_status_label.text = "已取消按键修改。"
			rebuild_current_tab()
			get_viewport().set_input_as_handled()
			return
		if _capture_kind == "kbm":
			var err := Settings.rebind_kbm(_capture_action, _capture_slot, {"type": "key", "code": code})
			cancel_capture()
			_status_label.text = err if err != "" else "按键映射已保存。"
			rebuild_current_tab()
			get_viewport().set_input_as_handled()
			return

	if _capture_kind == "kbm" and event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if not mb.pressed or mb.button_index == MOUSE_BUTTON_LEFT:
			return
		var err := Settings.rebind_kbm(_capture_action, _capture_slot, {"type": "mouse", "button": int(mb.button_index)})
		cancel_capture()
		_status_label.text = err if err != "" else "鼠标按键映射已保存。"
		rebuild_current_tab()
		get_viewport().set_input_as_handled()
		return

	if _capture_kind == "gamepad":
		if event is InputEventJoypadButton:
			var jb := event as InputEventJoypadButton
			if not jb.pressed:
				return
			var err := Settings.rebind_gamepad(_capture_action, {"type": "joy_btn", "button": int(jb.button_index)})
			cancel_capture()
			_status_label.text = err if err != "" else "手柄按键映射已保存。"
			rebuild_current_tab()
			get_viewport().set_input_as_handled()
			return
		if event is InputEventJoypadMotion:
			var jm := event as InputEventJoypadMotion
			if absf(jm.axis_value) > 0.65 and jm.axis in [JOY_AXIS_TRIGGER_LEFT, JOY_AXIS_TRIGGER_RIGHT]:
				var err := Settings.rebind_gamepad(_capture_action, {"type": "joy_axis", "axis": int(jm.axis), "sign": 1})
				cancel_capture()
				_status_label.text = err if err != "" else "手柄扳机映射已保存。"
				rebuild_current_tab()
				get_viewport().set_input_as_handled()


func _switch_tab(delta: int) -> void:
	cancel_capture()
	_active_tab = posmod(_active_tab + delta, TABS.size())
	if _active_tab == 3:
		_active_control_subtab = _default_subtab_for_device()
	rebuild_current_tab()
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


func _on_video_confirm_updated(seconds_left: float, active: bool) -> void:
	if not is_instance_valid(_confirm_banner):
		return
	_confirm_banner.visible = active
	if active:
		_confirm_label.text = "画面已更改，将在 %d 秒后自动恢复原画面。" % int(ceil(seconds_left))


func _on_settings_changed() -> void:
	if visible and _active_tab == 2 and not Settings.has_pending_video_confirm():
		sync_video_draft()
		refresh_apply_video_btn()
