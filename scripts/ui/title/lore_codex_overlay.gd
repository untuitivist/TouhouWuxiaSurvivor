class_name LoreCodexOverlay
extends Control

## Souls-like fragment codex ("残卷录"). Reads directly from res://data/lore/fragments.json.
## Boss cognitive-crack true names stay hidden from the title screen to preserve in-battle discovery.

signal closed

const LORE_PATH := "res://data/lore/fragments.json"
const TABS: Array[String] = ["残卷物语", "古碑铭文", "敌妖低语"]

var _data: Dictionary = {}
var _active_tab: int = 0
var _tab_buttons: Array[Button] = []
var _list_box: VBoxContainer
var _hint_label: Label


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	process_mode = Node.PROCESS_MODE_ALWAYS
	theme = InkTheme.build_theme()
	visible = false
	_load_lore()
	_build_shell()
	InputRig.device_changed.connect(func(_d: String) -> void:
		if visible:
			_update_hint()
	)


func open_codex(initial_tab: int = 0) -> void:
	_load_lore()
	_active_tab = clampi(initial_tab, 0, TABS.size() - 1)
	visible = true
	_rebuild_list()
	_update_hint()
	_focus_active_tab()


func close_codex() -> void:
	visible = false
	closed.emit()


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventJoypadButton:
		var jb := event as InputEventJoypadButton
		if jb.pressed:
			if jb.button_index == JOY_BUTTON_B:
				close_codex()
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
		close_codex()
		get_viewport().set_input_as_handled()


func _load_lore() -> void:
	if not FileAccess.file_exists(LORE_PATH):
		_data = {}
		return
	var f := FileAccess.open(LORE_PATH, FileAccess.READ)
	if f == null:
		return
	var json := JSON.new()
	if json.parse(f.get_as_text()) == OK and json.data is Dictionary:
		_data = json.data
	f.close()


func _build_shell() -> void:
	var backdrop := ColorRect.new()
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	backdrop.color = Color(0.02, 0.03, 0.04, 0.84)
	add_child(backdrop)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 72)
	margin.add_theme_constant_override("margin_right", 72)
	margin.add_theme_constant_override("margin_top", 36)
	margin.add_theme_constant_override("margin_bottom", 36)
	add_child(margin)

	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", InkTheme.make_panel(InkTheme.BG_INK, InkTheme.BORDER_PAPER, 8, 24, 18))
	margin.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 14)
	panel.add_child(vbox)

	var header := HBoxContainer.new()
	vbox.add_child(header)

	var title := Label.new()
	title.text = "残卷录"
	title.add_theme_font_size_override("font_size", 26)
	title.add_theme_color_override("font_color", InkTheme.PAPER)
	header.add_child(title)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(spacer)

	var close_btn := Button.new()
	close_btn.text = "返回 (Esc)"
	InkTheme.style_button(close_btn, true)
	close_btn.pressed.connect(close_codex)
	header.add_child(close_btn)

	var tab_row := HBoxContainer.new()
	tab_row.add_theme_constant_override("separation", 10)
	vbox.add_child(tab_row)
	_tab_buttons.clear()
	for i in TABS.size():
		var tb := Button.new()
		tb.text = TABS[i]
		tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tb.pressed.connect(func() -> void:
			_active_tab = i
			_rebuild_list()
		)
		tab_row.add_child(tb)
		_tab_buttons.append(tb)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	vbox.add_child(scroll)

	var pad := MarginContainer.new()
	pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pad.add_theme_constant_override("margin_right", 14)
	pad.add_theme_constant_override("margin_bottom", 8)
	scroll.add_child(pad)

	_list_box = VBoxContainer.new()
	_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_box.add_theme_constant_override("separation", 12)
	pad.add_child(_list_box)

	_hint_label = Label.new()
	_hint_label.add_theme_font_size_override("font_size", 14)
	_hint_label.add_theme_color_override("font_color", InkTheme.GOLD)
	vbox.add_child(_hint_label)


func _rebuild_list() -> void:
	for i in _tab_buttons.size():
		InkTheme.style_button(_tab_buttons[i], false, i == _active_tab)
	for child in _list_box.get_children():
		child.queue_free()

	match _active_tab:
		0: _populate_cards(_data.get("scrolls", []), "title", "surface_text", "crack_hint")
		1: _populate_cards(_data.get("steles", []), "title", "surface_text", "crack_hint")
		2: _populate_cards(_data.get("whispers", []), "speaker_tag", "text", "")


func _populate_cards(items: Variant, title_key: String, body_key: String, hint_key: String) -> void:
	if not (items is Array) or items.is_empty():
		var empty_lbl := Label.new()
		empty_lbl.text = "尚未收录相关残卷。"
		empty_lbl.add_theme_color_override("font_color", InkTheme.MUTED)
		_list_box.add_child(empty_lbl)
		return

	for raw in items:
		if not (raw is Dictionary):
			continue
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", InkTheme.make_panel(InkTheme.CARD_INK, InkTheme.BORDER_MUTED, 6, 18, 14))
		_list_box.add_child(card)

		var ch := HBoxContainer.new()
		ch.add_theme_constant_override("separation", 16)
		card.add_child(ch)

		# Optional illustration slot (auto-renders when fragments.json provides an existing image path)
		var ill_path := str(raw.get("illustration", "")).strip_edges()
		if ill_path != "" and ResourceLoader.exists(ill_path):
			var ill := TextureRect.new()
			ill.custom_minimum_size = Vector2(96, 96)
			ill.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			ill.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
			ill.texture = load(ill_path) as Texture2D
			ch.add_child(ill)

		var cv := VBoxContainer.new()
		cv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cv.add_theme_constant_override("separation", 8)
		ch.add_child(cv)

		var h := Label.new()
		h.text = str(raw.get(title_key, ""))
		h.add_theme_font_size_override("font_size", 18)
		h.add_theme_color_override("font_color", InkTheme.GOLD)
		cv.add_child(h)

		var body := Label.new()
		body.text = str(raw.get(body_key, ""))
		body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		body.add_theme_font_size_override("font_size", 16)
		body.add_theme_color_override("font_color", InkTheme.PAPER)
		cv.add_child(body)

		if hint_key != "":
			var crack_str := str(raw.get(hint_key, "")).strip_edges()
			if crack_str != "":
				var crack := Label.new()
				crack.text = crack_str
				crack.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				crack.add_theme_font_size_override("font_size", 14)
				crack.add_theme_color_override("font_color", Color(0.84, 0.45, 0.42, 0.92))
				cv.add_child(crack)


func _switch_tab(delta: int) -> void:
	_active_tab = posmod(_active_tab + delta, TABS.size())
	_rebuild_list()
	_focus_active_tab()


func _focus_active_tab() -> void:
	if _active_tab >= 0 and _active_tab < _tab_buttons.size():
		_tab_buttons[_active_tab].call_deferred("grab_focus")


func _update_hint() -> void:
	if InputRig.active_device == "gamepad":
		_hint_label.text = "[LB/RB] 切页签  ·  [B] 返回主界面"
	else:
		_hint_label.text = ""
