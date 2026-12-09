class_name BattleHud
extends CanvasLayer

## Read-only Battle HUD + Upgrade 3-Choice + Pause / Result Overlays + TouchOverlay.
## Never mutates BattleWorld arrays directly; emits pure intent signals back to BattleScene.

signal upgrade_picked(choice: Dictionary)
signal skill_node_invested(node_id: String)
signal vital_fallback_picked
signal upgrade_mode_toggled
signal skill_tree_closed
signal pause_resume_requested
signal retry_requested
signal return_title_requested
signal continue_endless_requested

var touch_overlay: TouchOverlay
var skill_tree_overlay: SkillTreeOverlay

var _hero_label: Label
var _hp_bar: ProgressBar
var _hp_text: Label
var _qi_bar: ProgressBar
var _xp_bar: ProgressBar
var _lvl_label: Label
var _timer_label: Label
var _stats_label: Label
var _dash_label: Label
var _fps_label: Label
var _right_top_spacer: Control
var _ult_row: HBoxContainer
var _boss_box: VBoxContainer
var _boss_name_label: Label
var _boss_hp_bar: ProgressBar

var _banner_label: Label
var _banner_timer: float = 0.0

var _upgrade_modal: ColorRect
var _upgrade_cards_box: HBoxContainer
var _current_choices: Array[Dictionary] = []

var _pause_modal: ColorRect
var _result_modal: ColorRect
var _result_title: Label
var _result_body: Label
var _endless_btn: Button


func _ready() -> void:
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_hud()


func _process(delta: float) -> void:
	if _right_top_spacer != null and touch_overlay != null:
		_right_top_spacer.custom_minimum_size.y = 58.0 if touch_overlay.visible else 0.0
	if _fps_label != null:
		_fps_label.visible = Settings.show_fps
		if _fps_label.visible:
			_fps_label.text = "%d FPS" % Engine.get_frames_per_second()
	if _banner_timer > 0.0:
		_banner_timer = maxf(0.0, _banner_timer - delta)
		if _banner_timer <= 0.0:
			_banner_label.visible = false


func _input(event: InputEvent) -> void:
	if not _upgrade_modal.visible:
		return
	if event is InputEventKey:
		var ke := event as InputEventKey
		if ke.pressed and not ke.echo:
			if ke.physical_keycode == KEY_1 and _current_choices.size() >= 1:
				_pick_upgrade(0)
				get_viewport().set_input_as_handled()
			elif ke.physical_keycode == KEY_2 and _current_choices.size() >= 2:
				_pick_upgrade(1)
				get_viewport().set_input_as_handled()
			elif ke.physical_keycode == KEY_3 and _current_choices.size() >= 3:
				_pick_upgrade(2)
				get_viewport().set_input_as_handled()


func update_snapshot(snap: Dictionary) -> void:
	_hero_label.text = str(snap.get("hero_name", ""))
	var hp := float(snap.get("hp", 0.0))
	var max_hp := maxf(1.0, float(snap.get("max_hp", 100.0)))
	_hp_bar.max_value = max_hp
	_hp_bar.value = hp
	_hp_text.text = "%d / %d" % [int(ceil(hp)), int(round(max_hp))]

	_qi_bar.max_value = maxf(1.0, float(snap.get("max_qi", 100.0)))
	_qi_bar.value = float(snap.get("qi", 0.0))

	_xp_bar.max_value = maxf(1.0, float(snap.get("xp_to_next", 35.0)))
	_xp_bar.value = float(snap.get("xp", 0.0))
	_lvl_label.text = "Lv.%d" % int(snap.get("level", 1))

	var sec := int(float(snap.get("elapsed_sec", 0.0)))
	_timer_label.text = "%02d:%02d" % [sec / 60, sec % 60]

	_stats_label.text = "退治 %d  ·  擦弹 %d  ·  破弹 %d" % [
		int(snap.get("kill_count", 0)),
		int(snap.get("graze_count", 0)),
		int(snap.get("cleared_bullet_count", 0)),
	]
	var dash_r := float(snap.get("dash_ready_ratio", 1.0))
	_dash_label.text = "轻功闪身：就绪" if dash_r >= 0.99 else ("轻功调息：%d%%" % int(dash_r * 100.0))

	var boss_on := bool(snap.get("boss_active", false))
	_boss_box.visible = boss_on
	if boss_on:
		_boss_name_label.text = str(snap.get("boss_name", ""))
		_boss_hp_bar.max_value = maxf(1.0, float(snap.get("boss_max_hp", 1.0)))
		_boss_hp_bar.value = float(snap.get("boss_hp", 0.0))

	_refresh_ultimate_badges(snap.get("ultimates", []) as Array)


func show_banner(text: String, accent: Color = InkTheme.GOLD, duration: float = 2.4) -> void:
	_banner_label.text = text
	_banner_label.add_theme_color_override("font_color", accent)
	_banner_label.visible = true
	_banner_timer = duration


func open_upgrade_choices(new_level: int, choices: Array[Dictionary]) -> void:
	if skill_tree_overlay != null:
		skill_tree_overlay.visible = false
	_current_choices = choices.duplicate(true)
	for c in _upgrade_cards_box.get_children():
		c.queue_free()
	for i in _current_choices.size():
		var ch := _current_choices[i]
		var card := _make_upgrade_card(i, ch)
		_upgrade_cards_box.add_child(card)
	if new_level > 0:
		show_banner("境界突破 · Lv.%d" % new_level, InkTheme.GOLD, 1.4)
	_upgrade_modal.visible = true
	if touch_overlay != null:
		touch_overlay.set_combat_active(false)


func open_skill_tree(tree: SkillTreeState, inspect_only: bool = false, new_level: int = 0) -> void:
	_upgrade_modal.visible = false
	if new_level > 0:
		show_banner("境界突破 · Lv.%d" % new_level, InkTheme.GOLD, 1.4)
	if skill_tree_overlay != null:
		skill_tree_overlay.open_tree(tree, inspect_only)
	if touch_overlay != null:
		touch_overlay.set_combat_active(false)


func refresh_skill_tree() -> void:
	if skill_tree_overlay != null and skill_tree_overlay.visible:
		skill_tree_overlay.refresh()


func close_skill_tree() -> void:
	if skill_tree_overlay != null:
		skill_tree_overlay.visible = false
	if touch_overlay != null:
		touch_overlay.set_combat_active(not _pause_modal.visible and not _upgrade_modal.visible and not _result_modal.visible)


func set_pause_visible(show_pause: bool) -> void:
	_pause_modal.visible = show_pause
	var tree_vis := skill_tree_overlay != null and skill_tree_overlay.visible
	if touch_overlay != null:
		touch_overlay.set_combat_active(not show_pause and not _upgrade_modal.visible and not tree_vis and not _result_modal.visible)


func open_result(victory: bool, summary: Dictionary) -> void:
	_result_title.text = "破阵凯旋" if victory else "力竭退隐"
	var sec := int(float(summary.get("elapsed_sec", 0.0)))
	_result_body.text = "%s  ·  坚持 %02d:%02d  ·  Lv.%d\n退治 %d  ·  擦弹 %d（惊鸿 %d） ·  破弹 %d" % [
		str(summary.get("hero_name", "")),
		sec / 60,
		sec % 60,
		int(summary.get("level", 1)),
		int(summary.get("kill_count", 0)),
		int(summary.get("graze_count", 0)),
		int(summary.get("perfect_graze_count", 0)),
		int(summary.get("cleared_bullet_count", 0)),
	]
	_endless_btn.visible = victory
	_result_modal.visible = true
	if touch_overlay != null:
		touch_overlay.set_combat_active(false)


func _pick_upgrade(idx: int) -> void:
	if idx < 0 or idx >= _current_choices.size():
		return
	var picked := _current_choices[idx]
	_upgrade_modal.visible = false
	_current_choices.clear()
	if touch_overlay != null:
		touch_overlay.set_combat_active(true)
	upgrade_picked.emit(picked)


func _build_hud() -> void:
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = InkTheme.build_theme()
	add_child(root)

	# Top bar safe-margin container
	var top_margin := MarginContainer.new()
	top_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	top_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_margin.add_theme_constant_override("margin_left", 22)
	top_margin.add_theme_constant_override("margin_right", 22)
	top_margin.add_theme_constant_override("margin_top", 16)
	top_margin.add_theme_constant_override("margin_bottom", 18)
	root.add_child(top_margin)

	var frame_v := VBoxContainer.new()
	frame_v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_margin.add_child(frame_v)

	var top_row := HBoxContainer.new()
	top_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame_v.add_child(top_row)

	# Top-left vitals
	var left_v := VBoxContainer.new()
	left_v.custom_minimum_size = Vector2(260, 0)
	left_v.add_theme_constant_override("separation", 4)
	top_row.add_child(left_v)

	var name_row := HBoxContainer.new()
	left_v.add_child(name_row)

	_hero_label = Label.new()
	InkTheme.apply_pixel_font(_hero_label, 18)
	_hero_label.add_theme_color_override("font_color", InkTheme.PAPER)
	name_row.add_child(_hero_label)

	var nl_sp := Control.new()
	nl_sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_row.add_child(nl_sp)

	_lvl_label = Label.new()
	InkTheme.apply_pixel_font(_lvl_label, 16)
	_lvl_label.add_theme_color_override("font_color", InkTheme.GOLD)
	name_row.add_child(_lvl_label)

	var hp_row := HBoxContainer.new()
	hp_row.add_theme_constant_override("separation", 8)
	left_v.add_child(hp_row)

	_hp_bar = _make_bar(Color(0.80, 0.25, 0.22, 0.96), 14)
	_hp_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hp_row.add_child(_hp_bar)

	_hp_text = Label.new()
	InkTheme.apply_pixel_font(_hp_text, 12)
	_hp_text.add_theme_color_override("font_color", InkTheme.PAPER)
	hp_row.add_child(_hp_text)

	_qi_bar = _make_bar(Color(0.88, 0.72, 0.34, 0.95), 8)
	left_v.add_child(_qi_bar)

	_xp_bar = _make_bar(Color(0.42, 0.80, 0.68, 0.92), 6)
	left_v.add_child(_xp_bar)

	# Top-center timer & boss bar
	var center_v := VBoxContainer.new()
	center_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center_v.alignment = BoxContainer.ALIGNMENT_BEGIN
	center_v.add_theme_constant_override("separation", 6)
	top_row.add_child(center_v)

	_timer_label = Label.new()
	_timer_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	InkTheme.apply_pixel_font(_timer_label, 24)
	_timer_label.add_theme_color_override("font_color", InkTheme.PAPER)
	center_v.add_child(_timer_label)

	_boss_box = VBoxContainer.new()
	_boss_box.visible = false
	_boss_box.custom_minimum_size = Vector2(420, 0)
	_boss_box.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	center_v.add_child(_boss_box)

	_boss_name_label = Label.new()
	_boss_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	InkTheme.apply_pixel_font(_boss_name_label, 16)
	_boss_name_label.add_theme_color_override("font_color", Color(0.96, 0.50, 0.45))
	_boss_box.add_child(_boss_name_label)

	_boss_hp_bar = _make_bar(Color(0.84, 0.24, 0.26, 0.96), 12)
	_boss_box.add_child(_boss_hp_bar)

	_banner_label = Label.new()
	_banner_label.visible = false
	_banner_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	InkTheme.apply_title_font(_banner_label, 34)
	_banner_label.add_theme_color_override("font_outline_color", Color(0.02, 0.03, 0.05, 1.0))
	_banner_label.add_theme_constant_override("outline_size", 4)
	center_v.add_child(_banner_label)

	# Top-right telemetry (auto-shifts below TouchOverlay 构筑/暂停 chips when touch HUD is visible!)
	var right_v := VBoxContainer.new()
	right_v.custom_minimum_size = Vector2(260, 0)
	right_v.add_theme_constant_override("separation", 4)
	top_row.add_child(right_v)

	_right_top_spacer = Control.new()
	_right_top_spacer.custom_minimum_size = Vector2(0, 0)
	right_v.add_child(_right_top_spacer)

	_stats_label = Label.new()
	_stats_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	InkTheme.apply_pixel_font(_stats_label, 14)
	_stats_label.add_theme_color_override("font_color", InkTheme.PAPER)
	right_v.add_child(_stats_label)

	_dash_label = Label.new()
	_dash_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	InkTheme.apply_pixel_font(_dash_label, 12)
	_dash_label.add_theme_color_override("font_color", InkTheme.GOLD)
	right_v.add_child(_dash_label)

	_fps_label = Label.new()
	_fps_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_fps_label.visible = Settings.show_fps
	InkTheme.apply_pixel_font(_fps_label, 14)
	_fps_label.add_theme_color_override("font_color", Color(0.55, 0.92, 0.72))
	right_v.add_child(_fps_label)

	var mid_sp := Control.new()
	mid_sp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	mid_sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame_v.add_child(mid_sp)

	# Bottom-center decoupled Ultimate badges
	_ult_row = HBoxContainer.new()
	_ult_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_ult_row.add_theme_constant_override("separation", 12)
	_ult_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame_v.add_child(_ult_row)

	# TouchOverlay (mobile/web adaptive)
	touch_overlay = TouchOverlay.new()
	root.add_child(touch_overlay)
	touch_overlay.set_combat_active(true)

	# Upgrade 3-choice overlay
	_upgrade_modal = _make_modal_scrim()
	root.add_child(_upgrade_modal)
	var up_v := VBoxContainer.new()
	up_v.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	up_v.offset_left = -450
	up_v.offset_right = 450
	up_v.offset_top = -180
	up_v.offset_bottom = 180
	up_v.add_theme_constant_override("separation", 18)
	_upgrade_modal.add_child(up_v)

	var up_title := Label.new()
	up_title.text = "参悟残卷 · 择一精进（按 1 / 2 / 3 或点击）"
	up_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	InkTheme.apply_pixel_font(up_title, 22)
	up_title.add_theme_color_override("font_color", InkTheme.GOLD)
	up_v.add_child(up_title)

	_upgrade_cards_box = HBoxContainer.new()
	_upgrade_cards_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_upgrade_cards_box.add_theme_constant_override("separation", 18)
	up_v.add_child(_upgrade_cards_box)

	# Interactive Skill Tree Overlay (primary upgrade view; 3-choice draft above uses same hidden SkillTreeState)
	skill_tree_overlay = SkillTreeOverlay.new()
	root.add_child(skill_tree_overlay)
	skill_tree_overlay.node_invest_requested.connect(func(nid: String) -> void: skill_node_invested.emit(nid))
	skill_tree_overlay.vital_fallback_requested.connect(func() -> void: vital_fallback_picked.emit())
	skill_tree_overlay.switch_to_draft_requested.connect(func() -> void: upgrade_mode_toggled.emit())
	skill_tree_overlay.closed.connect(func() -> void:
		if touch_overlay != null:
			touch_overlay.set_combat_active(not _pause_modal.visible and not _upgrade_modal.visible and not _result_modal.visible)
		skill_tree_closed.emit()
	)

	# Pause modal
	_pause_modal = _make_modal_scrim()
	root.add_child(_pause_modal)
	var p_panel := PanelContainer.new()
	p_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	p_panel.offset_left = -180
	p_panel.offset_right = 180
	p_panel.offset_top = -130
	p_panel.offset_bottom = 130
	p_panel.add_theme_stylebox_override("panel", InkTheme.make_panel(Color(0.08, 0.10, 0.13, 0.96), InkTheme.GOLD, 4, 22, 20))
	_pause_modal.add_child(p_panel)

	var pv := VBoxContainer.new()
	pv.add_theme_constant_override("separation", 12)
	p_panel.add_child(pv)

	var p_lbl := Label.new()
	p_lbl.text = "调息暂停"
	p_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	InkTheme.apply_title_font(p_lbl, 34)
	p_lbl.add_theme_color_override("font_color", InkTheme.PAPER)
	pv.add_child(p_lbl)

	var btn_resume := Button.new()
	btn_resume.text = "继续入阵"
	InkTheme.style_button(btn_resume, true)
	btn_resume.pressed.connect(func() -> void: pause_resume_requested.emit())
	pv.add_child(btn_resume)

	var btn_retry := Button.new()
	btn_retry.text = "重开本局"
	InkTheme.style_button(btn_retry, false)
	btn_retry.pressed.connect(func() -> void: retry_requested.emit())
	pv.add_child(btn_retry)

	var btn_home := Button.new()
	btn_home.text = "返回主菜单"
	InkTheme.style_button(btn_home, false)
	btn_home.pressed.connect(func() -> void: return_title_requested.emit())
	pv.add_child(btn_home)

	# Result modal
	_result_modal = _make_modal_scrim()
	root.add_child(_result_modal)
	var r_panel := PanelContainer.new()
	r_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	r_panel.offset_left = -240
	r_panel.offset_right = 240
	r_panel.offset_top = -150
	r_panel.offset_bottom = 150
	r_panel.add_theme_stylebox_override("panel", InkTheme.make_panel(Color(0.08, 0.10, 0.13, 0.96), InkTheme.GOLD, 4, 24, 20))
	_result_modal.add_child(r_panel)

	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", 14)
	r_panel.add_child(rv)

	_result_title = Label.new()
	_result_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	InkTheme.apply_title_font(_result_title, 40)
	_result_title.add_theme_color_override("font_color", InkTheme.GOLD)
	rv.add_child(_result_title)

	_result_body = Label.new()
	_result_body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	InkTheme.apply_pixel_font(_result_body, 15)
	_result_body.add_theme_color_override("font_color", InkTheme.PAPER)
	rv.add_child(_result_body)

	var r_btns := HBoxContainer.new()
	r_btns.alignment = BoxContainer.ALIGNMENT_CENTER
	r_btns.add_theme_constant_override("separation", 12)
	rv.add_child(r_btns)

	_endless_btn = Button.new()
	_endless_btn.text = "无尽续战"
	InkTheme.style_button(_endless_btn, true)
	_endless_btn.pressed.connect(func() -> void:
		_result_modal.visible = false
		if touch_overlay != null:
			touch_overlay.set_combat_active(true)
		continue_endless_requested.emit()
	)
	r_btns.add_child(_endless_btn)

	var r_retry := Button.new()
	r_retry.text = "再试一局"
	InkTheme.style_button(r_retry, false)
	r_retry.pressed.connect(func() -> void: retry_requested.emit())
	r_btns.add_child(r_retry)

	var r_home := Button.new()
	r_home.text = "返回主菜单"
	InkTheme.style_button(r_home, false)
	r_home.pressed.connect(func() -> void: return_title_requested.emit())
	r_btns.add_child(r_home)


func _make_upgrade_card(idx: int, ch: Dictionary) -> Button:
	var btn := Button.new()
	btn.custom_minimum_size = Vector2(276, 220)
	var accent_hex := str(ch.get("accent", "#E8C35A"))
	var accent := Color.html(accent_hex) if Color.html_is_valid(accent_hex) else InkTheme.GOLD
	btn.add_theme_stylebox_override("normal", InkTheme.make_panel(Color(0.08, 0.11, 0.14, 0.96), accent, 4, 16, 14))
	btn.add_theme_stylebox_override("hover", InkTheme.make_panel(Color(0.13, 0.17, 0.22, 0.98), InkTheme.GOLD, 4, 16, 14))
	btn.add_theme_stylebox_override("focus", InkTheme.make_panel(Color(0.13, 0.17, 0.22, 0.98), InkTheme.GOLD, 4, 16, 14))
	btn.pressed.connect(func() -> void: _pick_upgrade(idx))

	var v := VBoxContainer.new()
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_theme_constant_override("separation", 8)
	btn.add_child(v)

	var tag := Label.new()
	tag.text = "[%d] %s" % [idx + 1, str(ch.get("tag", ""))]
	InkTheme.apply_pixel_font(tag, 12)
	tag.add_theme_color_override("font_color", accent)
	v.add_child(tag)

	var title := Label.new()
	title.text = str(ch.get("title", ""))
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	InkTheme.apply_pixel_font(title, 18)
	title.add_theme_color_override("font_color", InkTheme.PAPER)
	v.add_child(title)

	var desc := Label.new()
	desc.text = str(ch.get("desc", ""))
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	InkTheme.apply_pixel_font(desc, 13)
	desc.add_theme_color_override("font_color", Color(0.82, 0.80, 0.74, 0.95))
	v.add_child(desc)
	return btn


func _refresh_ultimate_badges(ultimates: Array) -> void:
	while _ult_row.get_child_count() > ultimates.size():
		_ult_row.get_child(_ult_row.get_child_count() - 1).queue_free()
	while _ult_row.get_child_count() < ultimates.size():
		var chip := PanelContainer.new()
		chip.custom_minimum_size = Vector2(180, 34)
		chip.add_theme_stylebox_override("panel", InkTheme.make_panel(Color(0.07, 0.09, 0.12, 0.84), InkTheme.GOLD, 3, 10, 4))
		var lbl := Label.new()
		lbl.name = "Txt"
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		InkTheme.apply_pixel_font(lbl, 12)
		lbl.add_theme_color_override("font_color", InkTheme.PAPER)
		chip.add_child(lbl)
		_ult_row.add_child(chip)

	for i in ultimates.size():
		var u := ultimates[i] as Dictionary
		var chip := _ult_row.get_child(i) as PanelContainer
		var lbl := chip.get_node("Txt") as Label
		var pct := int(round(float(u.get("ratio", 0.0)) * 100.0))
		lbl.text = "%s %d%%" % [str(u.get("name", "")), pct]


func _make_bar(fill_col: Color, h: int) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.custom_minimum_size = Vector2(0, h)
	bar.show_percentage = false
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.06, 0.07, 0.09, 0.88)
	var fg := StyleBoxFlat.new()
	fg.bg_color = fill_col
	bar.add_theme_stylebox_override("background", bg)
	bar.add_theme_stylebox_override("fill", fg)
	return bar


func _make_modal_scrim() -> ColorRect:
	var scrim := ColorRect.new()
	scrim.visible = false
	scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scrim.color = Color(0.02, 0.03, 0.05, 0.76)
	scrim.mouse_filter = Control.MOUSE_FILTER_STOP
	return scrim
