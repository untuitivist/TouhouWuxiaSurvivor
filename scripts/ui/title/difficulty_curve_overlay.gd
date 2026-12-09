class_name DifficultyCurveOverlay
extends Control

## Pre-run Night Difficulty Selector + Release-Hidden PS-RGBA Dev Curve Studio.
## Appears right after Character Select, right before Battle.tscn.
## - Release builds (not OS.is_debug_build()): shows ONLY the 3 atmospheric Difficulty presets.
## - Debug/Dev builds: includes a toggleable "曲线调谐 [DEV]" button revealing the interactive
##   multi-channel curve editor with live Threat / Hero Power / Expected Level / Qi Flow overlays
##   and direct JSON write-back.

signal back_requested
signal launch_requested(hero_id: String, difficulty_id: String, stage_override: Dictionary)

var _hero_id: String = "hero_youmu"
var _stage_id: String = "stage_01_bamboo"
var _stage_def: Dictionary = {}
var _selected_diff_id: String = "normal"
var _dev_studio_open: bool = false
var _stage_dirty: bool = false

var _hero_badge_label: Label
var _diff_cards_row: HBoxContainer
var _dev_toggle_btn: Button
var _dev_studio_panel: PanelContainer
var _channel_list_box: VBoxContainer
var _overlay_toggles_box: HBoxContainer
var _curve_canvas: CurveCanvas
var _summary_label: Label
var _interp_btn: Button
var _status_label: Label
var _launch_btn: Button


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	process_mode = Node.PROCESS_MODE_ALWAYS
	theme = InkTheme.build_theme()
	visible = false
	_build_ui()


func open_for_hero(raw_hero_id: String, stage_id: String = "stage_01_bamboo") -> void:
	_hero_id = RunSession.normalize_hero_id(raw_hero_id)
	_stage_id = stage_id
	_stage_def = GameData.get_stage(_stage_id)
	_stage_dirty = false
	_dev_studio_open = false

	var hero_def := GameData.get_character(_hero_id)
	_hero_badge_label.text = "%s  ·  %s" % [str(hero_def.get("name", _hero_id)), str(hero_def.get("sect", ""))]
	_dev_toggle_btn.visible = OS.is_debug_build()
	_dev_studio_panel.visible = false
	_status_label.text = ""

	_rebuild_difficulty_cards()
	_sync_canvas_state()
	visible = true
	_launch_btn.call_deferred("grab_focus")


func close_overlay() -> void:
	visible = false
	back_requested.emit()


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventKey:
		var ke := event as InputEventKey
		if ke.pressed and not ke.echo and ke.physical_keycode == KEY_ESCAPE:
			close_overlay()
			get_viewport().set_input_as_handled()


func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.032, 0.038, 0.052, 0.94)
	add_child(bg)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 44)
	margin.add_theme_constant_override("margin_right", 44)
	margin.add_theme_constant_override("margin_top", 24)
	margin.add_theme_constant_override("margin_bottom", 24)
	add_child(margin)

	var root_v := VBoxContainer.new()
	root_v.add_theme_constant_override("separation", 14)
	margin.add_child(root_v)

	# Header
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 14)
	root_v.add_child(header)

	var title_lbl := Label.new()
	title_lbl.text = "夜境险度"
	InkTheme.apply_title_font(title_lbl, 42)
	title_lbl.add_theme_color_override("font_color", InkTheme.PAPER)
	header.add_child(title_lbl)

	_hero_badge_label = Label.new()
	_hero_badge_label.size_flags_vertical = Control.SIZE_SHRINK_END
	InkTheme.apply_pixel_font(_hero_badge_label, 16)
	_hero_badge_label.add_theme_color_override("font_color", InkTheme.GOLD)
	header.add_child(_hero_badge_label)

	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(sp)

	# Release-hidden Dev Curve Studio button (hidden automatically in release exports!)
	_dev_toggle_btn = Button.new()
	_dev_toggle_btn.text = "曲线调谐 [DEV]"
	_dev_toggle_btn.visible = OS.is_debug_build()
	InkTheme.apply_pixel_font(_dev_toggle_btn, 14)
	InkTheme.style_button(_dev_toggle_btn, false)
	_dev_toggle_btn.pressed.connect(_toggle_dev_studio)
	header.add_child(_dev_toggle_btn)

	var back_btn := Button.new()
	back_btn.text = "重选侠客 (Esc)"
	InkTheme.apply_pixel_font(back_btn, 15)
	InkTheme.style_frameless_menu_button(back_btn, false)
	back_btn.pressed.connect(close_overlay)
	header.add_child(back_btn)

	# Player-facing Difficulty Preset Cards (always visible; covers the curve editor in Release!)
	_diff_cards_row = HBoxContainer.new()
	_diff_cards_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_diff_cards_row.add_theme_constant_override("separation", 18)
	root_v.add_child(_diff_cards_row)

	# Dev-only PS RGBA Curve Studio Panel
	_dev_studio_panel = PanelContainer.new()
	_dev_studio_panel.visible = false
	_dev_studio_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_dev_studio_panel.add_theme_stylebox_override("panel", InkTheme.make_panel(Color(0.055, 0.068, 0.088, 0.98), Color(0.55, 0.46, 0.28, 0.85), 4, 14, 12))
	root_v.add_child(_dev_studio_panel)

	var studio_v := VBoxContainer.new()
	studio_v.add_theme_constant_override("separation", 10)
	_dev_studio_panel.add_child(studio_v)

	# Overlay toggle bar (Threat / Power / Expected Level / Qi Flow / Heat)
	var top_tools := HBoxContainer.new()
	top_tools.add_theme_constant_override("separation", 10)
	studio_v.add_child(top_tools)

	var ov_lbl := Label.new()
	ov_lbl.text = "分析叠层："
	InkTheme.apply_pixel_font(ov_lbl, 13)
	ov_lbl.add_theme_color_override("font_color", InkTheme.MUTED)
	top_tools.add_child(ov_lbl)

	_overlay_toggles_box = HBoxContainer.new()
	_overlay_toggles_box.add_theme_constant_override("separation", 8)
	top_tools.add_child(_overlay_toggles_box)

	var tool_sp := Control.new()
	tool_sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_tools.add_child(tool_sp)

	_interp_btn = Button.new()
	_interp_btn.text = "插值：平滑"
	InkTheme.apply_pixel_font(_interp_btn, 12)
	InkTheme.style_button(_interp_btn, false)
	_interp_btn.pressed.connect(_toggle_interpolation)
	top_tools.add_child(_interp_btn)

	var reset_btn := Button.new()
	reset_btn.text = "重置默认"
	InkTheme.apply_pixel_font(reset_btn, 12)
	InkTheme.style_button(reset_btn, false)
	reset_btn.pressed.connect(_reset_stage_curves)
	top_tools.add_child(reset_btn)

	var save_btn := Button.new()
	save_btn.text = "写入 JSON"
	InkTheme.apply_pixel_font(save_btn, 12)
	InkTheme.style_button(save_btn, false, true)
	save_btn.pressed.connect(_save_stage_curves)
	top_tools.add_child(save_btn)

	# Middle split: Left PS Channels list | Right interactive CurveCanvas
	var split := HBoxContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.add_theme_constant_override("separation", 12)
	studio_v.add_child(split)

	var ch_scroll := ScrollContainer.new()
	ch_scroll.custom_minimum_size = Vector2(236, 0)
	split.add_child(ch_scroll)

	_channel_list_box = VBoxContainer.new()
	_channel_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_channel_list_box.add_theme_constant_override("separation", 6)
	ch_scroll.add_child(_channel_list_box)

	_curve_canvas = CurveCanvas.new()
	_curve_canvas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_curve_canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_curve_canvas.curve_modified.connect(_on_curve_modified)
	split.add_child(_curve_canvas)

	_summary_label = Label.new()
	InkTheme.apply_pixel_font(_summary_label, 13)
	_summary_label.add_theme_color_override("font_color", InkTheme.GOLD)
	studio_v.add_child(_summary_label)

	# Bottom launch row
	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 14)
	root_v.add_child(footer)

	_status_label = Label.new()
	_status_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	InkTheme.apply_pixel_font(_status_label, 14)
	_status_label.add_theme_color_override("font_color", InkTheme.GOLD)
	footer.add_child(_status_label)

	_launch_btn = Button.new()
	_launch_btn.text = "踏入古夜竹林"
	_launch_btn.custom_minimum_size = Vector2(240, 48)
	InkTheme.apply_pixel_font(_launch_btn, 18)
	InkTheme.style_button(_launch_btn, true)
	_launch_btn.pressed.connect(_on_launch_pressed)
	footer.add_child(_launch_btn)

	_build_overlay_toggle_buttons()


func _build_overlay_toggle_buttons() -> void:
	for c in _overlay_toggles_box.get_children():
		c.queue_free()
	var specs := [
		["threat", "总威胁", "#F5F2EC"],
		["power", "人物强度带", "#52D1A0"],
		["level", "预期等级", "#F2C96B"],
		["qi_flow", "真气流速", "#E6B85C"],
		["heat", "压力热区", "#E05252"],
	]
	for sp in specs:
		var key: String = sp[0]
		var lbl: String = sp[1]
		var col := Color.html(sp[2])
		var cb := CheckButton.new()
		cb.text = lbl
		cb.button_pressed = bool(_curve_canvas.overlay_flags.get(key, true))
		InkTheme.apply_pixel_font(cb, 12)
		cb.add_theme_color_override("font_color", col)
		cb.toggled.connect(func(on: bool) -> void:
			_curve_canvas.overlay_flags[key] = on
			_curve_canvas.queue_redraw()
		)
		_overlay_toggles_box.add_child(cb)


func _rebuild_difficulty_cards() -> void:
	for c in _diff_cards_row.get_children():
		c.queue_free()
	var diffs: Array = _stage_def.get("difficulties", []) as Array
	var compact := _dev_studio_open
	for d_raw in diffs:
		var d := d_raw as Dictionary
		var did := str(d.get("id", "normal"))
		var accent_hex := str(d.get("accent", "#73C2AB"))
		var accent := Color.html(accent_hex) if Color.html_is_valid(accent_hex) else InkTheme.GOLD
		var selected := did == _selected_diff_id

		var card := Button.new()
		card.custom_minimum_size = Vector2(280 if compact else 340, 74 if compact else 210)
		var bg_col := Color(0.11, 0.14, 0.18, 0.98) if selected else Color(0.06, 0.08, 0.10, 0.92)
		var border := accent if selected else Color(0.32, 0.35, 0.40, 0.72)
		card.add_theme_stylebox_override("normal", InkTheme.make_panel(bg_col, border, 4, 16, 12))
		card.add_theme_stylebox_override("hover", InkTheme.make_panel(Color(0.13, 0.16, 0.21, 0.98), accent, 4, 16, 12))
		card.add_theme_stylebox_override("focus", InkTheme.make_panel(Color(0.13, 0.16, 0.21, 0.98), accent, 4, 16, 12))
		card.pressed.connect(func() -> void:
			_selected_diff_id = did
			_rebuild_difficulty_cards()
			_sync_canvas_state()
		)

		var v := VBoxContainer.new()
		v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		v.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_theme_constant_override("separation", 6)
		card.add_child(v)

		var top := HBoxContainer.new()
		top.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(top)

		var name_l := Label.new()
		name_l.text = str(d.get("name", did))
		InkTheme.apply_pixel_font(name_l, 20 if not compact else 16)
		name_l.add_theme_color_override("font_color", accent if selected else InkTheme.PAPER)
		top.add_child(name_l)

		var tsp := Control.new()
		tsp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tsp.mouse_filter = Control.MOUSE_FILTER_IGNORE
		top.add_child(tsp)

		var badge_l := Label.new()
		badge_l.text = "【%s】" % str(d.get("badge", ""))
		InkTheme.apply_pixel_font(badge_l, 12)
		badge_l.add_theme_color_override("font_color", accent)
		top.add_child(badge_l)

		if not compact:
			var sub_l := Label.new()
			sub_l.text = str(d.get("subtitle", ""))
			sub_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			InkTheme.apply_pixel_font(sub_l, 14)
			sub_l.add_theme_color_override("font_color", Color(0.84, 0.81, 0.76, 0.94))
			v.add_child(sub_l)

		_diff_cards_row.add_child(card)


func _rebuild_channel_list() -> void:
	for c in _channel_list_box.get_children():
		c.queue_free()

	_add_channel_section("敌妖刷新通道", _stage_def.get("enemy_channels", []) as Array)
	_add_channel_section("全局与成长通道", _stage_def.get("global_channels", []) as Array)


func _add_channel_section(header_text: String, list: Array) -> void:
	var hdr := Label.new()
	hdr.text = header_text
	InkTheme.apply_pixel_font(hdr, 12)
	hdr.add_theme_color_override("font_color", InkTheme.MUTED)
	_channel_list_box.add_child(hdr)

	for raw in list:
		var ch := raw as Dictionary
		var cid := str(ch.get("id", ""))
		var col_hex := str(ch.get("color", "#FFFFFF"))
		var col := Color.html(col_hex) if Color.html_is_valid(col_hex) else Color.WHITE
		var is_active := cid == _curve_canvas.active_channel_id
		var is_vis := bool(_curve_canvas.visible_channels.get(cid, true))
		var is_solo := _curve_canvas.solo_channel_id == cid

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 4)
		_channel_list_box.add_child(row)

		var eye := Button.new()
		eye.text = "显" if is_vis else "隐"
		eye.custom_minimum_size = Vector2(30, 28)
		InkTheme.apply_pixel_font(eye, 11)
		eye.pressed.connect(func() -> void:
			_curve_canvas.visible_channels[cid] = not bool(_curve_canvas.visible_channels.get(cid, true))
			_rebuild_channel_list()
			_curve_canvas.queue_redraw()
		)
		row.add_child(eye)

		var sel := Button.new()
		sel.text = str(ch.get("label", cid))
		sel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sel.custom_minimum_size = Vector2(0, 28)
		InkTheme.apply_pixel_font(sel, 12)
		sel.add_theme_color_override("font_color", col if is_active else InkTheme.PAPER)
		sel.add_theme_stylebox_override("normal", InkTheme.make_panel(Color(0.14, 0.18, 0.23, 0.95) if is_active else Color(0.06, 0.08, 0.11, 0.85), col if is_active else Color(0.24, 0.28, 0.34, 0.6), 3, 8, 3))
		sel.pressed.connect(func() -> void:
			_curve_canvas.active_channel_id = cid
			_curve_canvas.visible_channels[cid] = true
			_rebuild_channel_list()
			_curve_canvas.queue_redraw()
		)
		row.add_child(sel)

		var solo := Button.new()
		solo.text = "S"
		solo.custom_minimum_size = Vector2(26, 28)
		InkTheme.apply_pixel_font(solo, 11)
		if is_solo:
			solo.add_theme_color_override("font_color", InkTheme.GOLD)
		solo.pressed.connect(func() -> void:
			_curve_canvas.solo_channel_id = "" if _curve_canvas.solo_channel_id == cid else cid
			_rebuild_channel_list()
			_curve_canvas.queue_redraw()
		)
		row.add_child(solo)


func _toggle_dev_studio() -> void:
	if not OS.is_debug_build():
		return
	_dev_studio_open = not _dev_studio_open
	_dev_studio_panel.visible = _dev_studio_open
	_dev_toggle_btn.text = "收起曲线面板 [DEV]" if _dev_studio_open else "曲线调谐 [DEV]"
	_rebuild_difficulty_cards()
	if _dev_studio_open:
		_rebuild_channel_list()
		_sync_canvas_state()


func _toggle_interpolation() -> void:
	var cur := str(_stage_def.get("curve_interpolation", "smooth"))
	var next := "linear" if cur == "smooth" else "smooth"
	_stage_def["curve_interpolation"] = next
	_interp_btn.text = "插值：平滑" if next == "smooth" else "插值：折线"
	_stage_dirty = true
	_sync_canvas_state()


func _reset_stage_curves() -> void:
	GameData.reload()
	_stage_def = GameData.get_stage(_stage_id)
	_stage_dirty = false
	_status_label.text = "已恢复磁盘 JSON 默认曲线。"
	_rebuild_channel_list()
	_sync_canvas_state()


func _save_stage_curves() -> void:
	if CurveModel.save_stage_json(_stage_id, _stage_def):
		_stage_dirty = false
		_status_label.text = "已写入 res://data/waves/%s.json" % _stage_id
	else:
		_status_label.text = "写入失败（仅开发模式可写盘）。"


func _sync_canvas_state() -> void:
	_curve_canvas.stage_def = _stage_def
	_curve_canvas.diff_def = CurveModel.get_difficulty(_stage_def, _selected_diff_id)
	_curve_canvas.hero_def = GameData.get_character(_hero_id)
	_interp_btn.text = "插值：平滑" if str(_stage_def.get("curve_interpolation", "smooth")) == "smooth" else "插值：折线"
	_curve_canvas.refresh_analytics()
	_update_summary_text()


func _on_curve_modified() -> void:
	_stage_dirty = true
	_update_summary_text()
	_status_label.text = "曲线已修改（可直接入阵实测，或点击「写入 JSON」保存）。"


func _update_summary_text() -> void:
	var sm: Dictionary = _curve_canvas.analytics.get("summary", {}) as Dictionary
	if sm.is_empty():
		_summary_label.text = ""
		return
	_summary_label.text = "预期成长：3m Lv.%.1f · 7m Lv.%.1f · 11m Lv.%.1f · 15m Lv.%.1f  |  压力峰值 %.2f× (%.1fm)  |  预计总刷怪 %d 只" % [
		float(sm.get("lv_3m", 1.0)),
		float(sm.get("lv_7m", 1.0)),
		float(sm.get("lv_11m", 1.0)),
		float(sm.get("lv_15m", 1.0)),
		float(sm.get("peak_pressure", 0.0)),
		float(sm.get("peak_threat_min", 0.0)),
		int(sm.get("est_total_spawns", 0)),
	]


func _on_launch_pressed() -> void:
	var override_dict := _stage_def.duplicate(true) if (_stage_dirty and OS.is_debug_build()) else {}
	launch_requested.emit(_hero_id, _selected_diff_id, override_dict)
