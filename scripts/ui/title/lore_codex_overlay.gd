class_name LoreCodexOverlay
extends Control

## Unified Compendium x Souls-like Lore Archive ("残卷录").
## - 6 gameplay-projected categories (侠客 / 招式 / 心法 / 绝学 / 异妖 / 残碑) + 全部
## - 3x2 Card Grid (6 cards/page) + Dual-column Detail View
## - Fixed clipped preview frames (80x80 card, 240x216 detail)
## - Anti-spoiler layered unlock (hidden crimson 裂隙注记 & 出处对照 until cracked)
## - Safe from Title and Pause menus; Esc / Gamepad B steps Detail -> Grid -> Parent,
##   restoring category, page, and exact card keyboard/gamepad focus.

signal closed

const CARDS_PER_PAGE := 6
const CARD_THUMB_SIZE := Vector2(80, 80)
const DETAIL_ART_SIZE := Vector2(240, 216)
const DETAIL_SCROLL_STEP := 140

const VIEW_GRID := 0
const VIEW_DETAIL := 1

var progress: CodexProgress = CodexProgress.new()

var _categories: Array[Dictionary] = []
var _active_cat_idx: int = 0
var _current_page: int = 0
var _view_mode: int = VIEW_GRID
var _current_entries: Array[Dictionary] = []
var _selected_entry_idx: int = -1
var _selected_entry_id: String = ""

var _title_label: Label
var _progress_label: Label
var _header_close_btn: Button
var _tab_row: HBoxContainer
var _tab_buttons: Array[Button] = []

var _grid_root: VBoxContainer
var _card_grid: GridContainer
var _card_buttons: Array[Button] = []
var _prev_page_btn: Button
var _page_label: Label
var _next_page_btn: Button
var _grid_hint_label: Label

var _detail_root: VBoxContainer
var _detail_art_holder: CenterContainer
var _detail_meta_box: VBoxContainer
var _detail_scroll: ScrollContainer
var _detail_content_box: VBoxContainer
var _detail_prev_btn: Button
var _detail_next_btn: Button
var _detail_scroll_up_btn: Button
var _detail_scroll_down_btn: Button
var _detail_back_btn: Button


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	process_mode = Node.PROCESS_MODE_ALWAYS
	theme = InkTheme.build_theme()
	visible = false
	progress.load_progress()
	_build_shell()
	var input_rig := get_node_or_null("/root/InputRig")
	if input_rig != null and input_rig.has_signal("device_changed"):
		input_rig.connect("device_changed", func(_d: String) -> void:
			if visible:
				_update_hints()
		)


func open_codex(initial_category_idx: int = 0) -> void:
	CodexCatalog.reload()
	progress.load_progress()
	_categories = CodexCatalog.get_available_categories()
	_rebuild_category_tabs()
	_active_cat_idx = clampi(initial_category_idx, 0, maxi(0, _categories.size() - 1))
	_current_page = 0
	_selected_entry_idx = -1
	_selected_entry_id = ""
	_view_mode = VIEW_GRID
	visible = true
	_refresh_entries_for_category()
	_render_current_view(true)


func open_entry_by_id(entry_id: String) -> bool:
	if not visible:
		open_codex(0)
	for i in _current_entries.size():
		if str(_current_entries[i].get("id", "")) == entry_id:
			_open_detail(i)
			return true
	# Fallback: switch to ALL category and search
	_active_cat_idx = 0
	_refresh_entries_for_category()
	for i in _current_entries.size():
		if str(_current_entries[i].get("id", "")) == entry_id:
			_open_detail(i)
			return true
	return false


func select_category(category_id: String) -> void:
	for i in _categories.size():
		if str(_categories[i]["id"]) == category_id:
			_active_cat_idx = i
			_current_page = 0
			_view_mode = VIEW_GRID
			_refresh_entries_for_category()
			_render_current_view(true)
			return


func close_codex() -> void:
	_view_mode = VIEW_GRID
	visible = false
	closed.emit()


func get_view_mode() -> int:
	return _view_mode


func get_active_category_id() -> String:
	if _active_cat_idx >= 0 and _active_cat_idx < _categories.size():
		return str(_categories[_active_cat_idx]["id"])
	return CodexCatalog.CAT_ALL


func get_current_page() -> int:
	return _current_page


func get_selected_entry_id() -> String:
	return _selected_entry_id


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventJoypadButton:
		var jb := event as InputEventJoypadButton
		if jb.pressed:
			if jb.button_index == JOY_BUTTON_B:
				_handle_back_action()
				get_viewport().set_input_as_handled()
				return
			if _view_mode == VIEW_GRID:
				if jb.button_index == JOY_BUTTON_LEFT_SHOULDER:
					_switch_category(-1)
					get_viewport().set_input_as_handled()
					return
				if jb.button_index == JOY_BUTTON_RIGHT_SHOULDER:
					_switch_category(1)
					get_viewport().set_input_as_handled()
					return
			elif _view_mode == VIEW_DETAIL:
				if jb.button_index == JOY_BUTTON_LEFT_SHOULDER:
					_step_detail(-1)
					get_viewport().set_input_as_handled()
					return
				if jb.button_index == JOY_BUTTON_RIGHT_SHOULDER:
					_step_detail(1)
					get_viewport().set_input_as_handled()
					return
	if event is InputEventKey:
		var ke := event as InputEventKey
		if ke.pressed and not ke.echo:
			if ke.physical_keycode == KEY_ESCAPE:
				_handle_back_action()
				get_viewport().set_input_as_handled()
				return
			if _view_mode == VIEW_GRID:
				if ke.physical_keycode == KEY_PAGEUP:
					_change_page(-1)
					get_viewport().set_input_as_handled()
				elif ke.physical_keycode == KEY_PAGEDOWN:
					_change_page(1)
					get_viewport().set_input_as_handled()


func _handle_back_action() -> void:
	if _view_mode == VIEW_DETAIL:
		_return_to_grid()
	else:
		close_codex()


func _build_shell() -> void:
	var backdrop := ColorRect.new()
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	backdrop.color = Color(0.02, 0.03, 0.045, 0.86)
	add_child(backdrop)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 52)
	margin.add_theme_constant_override("margin_right", 52)
	margin.add_theme_constant_override("margin_top", 26)
	margin.add_theme_constant_override("margin_bottom", 26)
	add_child(margin)

	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panel.add_theme_stylebox_override("panel", InkTheme.make_panel(InkTheme.BG_INK, InkTheme.BORDER_PAPER, 0, 24, 18))
	margin.add_child(panel)

	var root_vbox := VBoxContainer.new()
	root_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root_vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root_vbox.add_theme_constant_override("separation", 12)
	panel.add_child(root_vbox)

	# Header
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 14)
	root_vbox.add_child(header)

	_title_label = Label.new()
	_title_label.text = "残卷录"
	_title_label.add_theme_font_size_override("font_size", 26)
	_title_label.add_theme_color_override("font_color", InkTheme.PAPER)
	header.add_child(_title_label)

	var prog_box := PanelContainer.new()
	prog_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	prog_box.add_theme_stylebox_override("panel", InkTheme.make_pixel_box("card_lacquer.png", 8, 12, 4))
	header.add_child(prog_box)

	_progress_label = Label.new()
	_progress_label.add_theme_font_size_override("font_size", 13)
	_progress_label.add_theme_color_override("font_color", InkTheme.GOLD)
	prog_box.add_child(_progress_label)

	var h_spacer := Control.new()
	h_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(h_spacer)

	_header_close_btn = Button.new()
	_header_close_btn.text = "返回 (Esc)"
	InkTheme.style_button(_header_close_btn, true)
	_header_close_btn.pressed.connect(_handle_back_action)
	header.add_child(_header_close_btn)

	# Category tab bar (visible in Grid View)
	_tab_row = HBoxContainer.new()
	_tab_row.add_theme_constant_override("separation", 8)
	root_vbox.add_child(_tab_row)

	# View A: 3x2 Card Grid
	_grid_root = VBoxContainer.new()
	_grid_root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid_root.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_grid_root.add_theme_constant_override("separation", 12)
	root_vbox.add_child(_grid_root)

	_card_grid = GridContainer.new()
	_card_grid.columns = 3
	_card_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_card_grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_card_grid.add_theme_constant_override("h_separation", 12)
	_card_grid.add_theme_constant_override("v_separation", 12)
	_grid_root.add_child(_card_grid)

	var grid_footer := HBoxContainer.new()
	grid_footer.add_theme_constant_override("separation", 12)
	_grid_root.add_child(grid_footer)

	_prev_page_btn = Button.new()
	_prev_page_btn.text = "◀ 上一页"
	_prev_page_btn.custom_minimum_size = Vector2(128, 38)
	InkTheme.style_button(_prev_page_btn)
	_prev_page_btn.pressed.connect(func() -> void: _change_page(-1))
	grid_footer.add_child(_prev_page_btn)

	_page_label = Label.new()
	_page_label.custom_minimum_size = Vector2(104, 0)
	_page_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_page_label.add_theme_font_size_override("font_size", 15)
	_page_label.add_theme_color_override("font_color", InkTheme.PAPER)
	grid_footer.add_child(_page_label)

	_next_page_btn = Button.new()
	_next_page_btn.text = "下一页 ▶"
	_next_page_btn.custom_minimum_size = Vector2(128, 38)
	InkTheme.style_button(_next_page_btn)
	_next_page_btn.pressed.connect(func() -> void: _change_page(1))
	grid_footer.add_child(_next_page_btn)

	var gf_spacer := Control.new()
	gf_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid_footer.add_child(gf_spacer)

	_grid_hint_label = Label.new()
	_grid_hint_label.add_theme_font_size_override("font_size", 13)
	_grid_hint_label.add_theme_color_override("font_color", InkTheme.GOLD)
	grid_footer.add_child(_grid_hint_label)

	# View B: Dual-Column Detail View
	_detail_root = VBoxContainer.new()
	_detail_root.visible = false
	_detail_root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_detail_root.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_detail_root.add_theme_constant_override("separation", 12)
	root_vbox.add_child(_detail_root)

	var detail_cols := HBoxContainer.new()
	detail_cols.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detail_cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	detail_cols.add_theme_constant_override("separation", 18)
	_detail_root.add_child(detail_cols)

	# Left column: fixed 240x216 art box + metadata card
	var left_col := VBoxContainer.new()
	left_col.custom_minimum_size = Vector2(276, 0)
	left_col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left_col.add_theme_constant_override("separation", 12)
	detail_cols.add_child(left_col)

	var art_panel := PanelContainer.new()
	art_panel.custom_minimum_size = Vector2(276, 240)
	art_panel.add_theme_stylebox_override("panel", InkTheme.make_pixel_box("card_lacquer.png", 8, 12, 10))
	left_col.add_child(art_panel)

	_detail_art_holder = CenterContainer.new()
	_detail_art_holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_detail_art_holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	art_panel.add_child(_detail_art_holder)

	var meta_panel := PanelContainer.new()
	meta_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	meta_panel.add_theme_stylebox_override("panel", InkTheme.make_pixel_box("card_lacquer.png", 8, 14, 12))
	left_col.add_child(meta_panel)

	_detail_meta_box = VBoxContainer.new()
	_detail_meta_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_detail_meta_box.add_theme_constant_override("separation", 8)
	meta_panel.add_child(_detail_meta_box)

	# Right column: scrollable dual-layer dossier
	var right_panel := PanelContainer.new()
	right_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_panel.add_theme_stylebox_override("panel", InkTheme.make_pixel_box("card_lacquer.png", 8, 18, 14))
	detail_cols.add_child(right_panel)

	_detail_scroll = ScrollContainer.new()
	_detail_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_detail_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_detail_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	right_panel.add_child(_detail_scroll)

	var detail_pad := MarginContainer.new()
	detail_pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detail_pad.add_theme_constant_override("margin_right", 14)
	detail_pad.add_theme_constant_override("margin_bottom", 8)
	_detail_scroll.add_child(detail_pad)

	_detail_content_box = VBoxContainer.new()
	_detail_content_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_detail_content_box.add_theme_constant_override("separation", 12)
	detail_pad.add_child(_detail_content_box)

	# Detail footer: prev/next entry + explicit touch scroll buttons + back to grid
	var detail_footer := HBoxContainer.new()
	detail_footer.add_theme_constant_override("separation", 10)
	_detail_root.add_child(detail_footer)

	_detail_prev_btn = Button.new()
	_detail_prev_btn.text = "◀ 上一条"
	_detail_prev_btn.custom_minimum_size = Vector2(118, 38)
	InkTheme.style_button(_detail_prev_btn)
	_detail_prev_btn.pressed.connect(func() -> void: _step_detail(-1))
	detail_footer.add_child(_detail_prev_btn)

	_detail_next_btn = Button.new()
	_detail_next_btn.text = "下一条 ▶"
	_detail_next_btn.custom_minimum_size = Vector2(118, 38)
	InkTheme.style_button(_detail_next_btn)
	_detail_next_btn.pressed.connect(func() -> void: _step_detail(1))
	detail_footer.add_child(_detail_next_btn)

	var df_spacer := Control.new()
	df_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detail_footer.add_child(df_spacer)

	_detail_scroll_up_btn = Button.new()
	_detail_scroll_up_btn.text = "▲ 上翻"
	_detail_scroll_up_btn.custom_minimum_size = Vector2(96, 38)
	InkTheme.style_button(_detail_scroll_up_btn)
	_detail_scroll_up_btn.pressed.connect(func() -> void: _scroll_detail(-DETAIL_SCROLL_STEP))
	detail_footer.add_child(_detail_scroll_up_btn)

	_detail_scroll_down_btn = Button.new()
	_detail_scroll_down_btn.text = "▼ 下翻"
	_detail_scroll_down_btn.custom_minimum_size = Vector2(96, 38)
	InkTheme.style_button(_detail_scroll_down_btn)
	_detail_scroll_down_btn.pressed.connect(func() -> void: _scroll_detail(DETAIL_SCROLL_STEP))
	detail_footer.add_child(_detail_scroll_down_btn)

	_detail_back_btn = Button.new()
	_detail_back_btn.text = "返回列表"
	_detail_back_btn.custom_minimum_size = Vector2(124, 38)
	InkTheme.style_button(_detail_back_btn, false, true)
	_detail_back_btn.pressed.connect(_return_to_grid)
	detail_footer.add_child(_detail_back_btn)


func _rebuild_category_tabs() -> void:
	for child in _tab_row.get_children():
		child.queue_free()
	_tab_buttons.clear()

	for i in _categories.size():
		var cat: Dictionary = _categories[i]
		var tb := Button.new()
		tb.text = str(cat["label"])
		tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tb.custom_minimum_size = Vector2(0, 36)
		tb.pressed.connect(func() -> void:
			_active_cat_idx = i
			_current_page = 0
			_selected_entry_idx = -1
			_selected_entry_id = ""
			_refresh_entries_for_category()
			_render_current_view(true)
		)
		_tab_row.add_child(tb)
		_tab_buttons.append(tb)


func _refresh_entries_for_category() -> void:
	_current_entries = CodexCatalog.get_entries_by_category(get_active_category_id())
	var total_pages := _total_pages()
	_current_page = clampi(_current_page, 0, total_pages - 1)


func _total_pages() -> int:
	if _current_entries.is_empty():
		return 1
	return int(ceil(float(_current_entries.size()) / float(CARDS_PER_PAGE)))


func _render_current_view(auto_focus: bool = false) -> void:
	_update_header_progress()
	_update_hints()

	if _view_mode == VIEW_GRID:
		_tab_row.visible = true
		_grid_root.visible = true
		_detail_root.visible = false
		_title_label.text = "残卷录"
		_header_close_btn.text = "返回 (Esc)"
		_render_grid(auto_focus)
	else:
		_tab_row.visible = false
		_grid_root.visible = false
		_detail_root.visible = true
		_header_close_btn.text = "返回列表 (Esc)"
		_render_detail(auto_focus)


func _update_header_progress() -> void:
	var summary := progress.count_summary(CodexCatalog.get_all_entries())
	var disc := int(summary["discovered"])
	var total := int(summary["total"])
	var cracked := int(summary["cracked"])
	if cracked > 0:
		_progress_label.text = "已录 %d / %d  ·  裂隙 %d" % [disc, total, cracked]
	else:
		_progress_label.text = "已录 %d / %d" % [disc, total]


func _render_grid(auto_focus: bool) -> void:
	for i in _tab_buttons.size():
		InkTheme.style_button(_tab_buttons[i], false, i == _active_cat_idx)

	for child in _card_grid.get_children():
		child.queue_free()
	_card_buttons.clear()

	var total_pages := _total_pages()
	_current_page = clampi(_current_page, 0, total_pages - 1)
	var start_idx := _current_page * CARDS_PER_PAGE
	var end_idx := mini(start_idx + CARDS_PER_PAGE, _current_entries.size())

	var focus_target: Button = null
	for i in range(start_idx, end_idx):
		var entry: Dictionary = _current_entries[i]
		var card_btn := _build_grid_card(entry, i)
		_card_grid.add_child(card_btn)
		_card_buttons.append(card_btn)
		if i == _selected_entry_idx or (_selected_entry_id != "" and str(entry.get("id", "")) == _selected_entry_id):
			focus_target = card_btn

	# Fill remaining cells in the 3x2 grid with empty spacers so cards keep uniform geometry.
	var rendered_count := end_idx - start_idx
	for _pad in range(rendered_count, CARDS_PER_PAGE):
		var spacer := Control.new()
		spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
		spacer.custom_minimum_size = Vector2(320, 196)
		_card_grid.add_child(spacer)

	_page_label.text = "%d / %d 页" % [_current_page + 1, total_pages]
	_prev_page_btn.disabled = (_current_page <= 0)
	_next_page_btn.disabled = (_current_page >= total_pages - 1)

	if auto_focus:
		if focus_target != null:
			focus_target.call_deferred("grab_focus")
		elif not _card_buttons.is_empty():
			_card_buttons[0].call_deferred("grab_focus")
		elif _active_cat_idx >= 0 and _active_cat_idx < _tab_buttons.size():
			_tab_buttons[_active_cat_idx].call_deferred("grab_focus")


func _build_grid_card(entry: Dictionary, entry_index: int) -> Button:
	var discovered := progress.is_discovered(entry)
	var cracked := progress.is_cracked(entry)
	var unread := progress.has_unread_mark(entry)
	var accent := CodexCatalog.get_accent_color(entry)

	var btn := Button.new()
	btn.text = ""
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.size_flags_vertical = Control.SIZE_EXPAND_FILL
	btn.custom_minimum_size = Vector2(320, 196)
	btn.clip_contents = true
	btn.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

	var normal_tex := "confirm_banner.png" if (cracked and discovered) else "card_lacquer.png"
	btn.add_theme_stylebox_override("normal", InkTheme.make_pixel_box(normal_tex, 8, 8, 8))
	btn.add_theme_stylebox_override("hover", InkTheme.make_pixel_box("btn_hover.png", 8, 8, 8))
	btn.add_theme_stylebox_override("focus", InkTheme.make_pixel_box("btn_focus.png", 8, 8, 8))
	btn.add_theme_stylebox_override("pressed", InkTheme.make_pixel_box("btn_active.png", 8, 8, 8))
	btn.pressed.connect(func() -> void: _open_detail(entry_index))

	var pad := MarginContainer.new()
	pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pad.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	pad.add_theme_constant_override("margin_left", 14)
	pad.add_theme_constant_override("margin_right", 14)
	pad.add_theme_constant_override("margin_top", 12)
	pad.add_theme_constant_override("margin_bottom", 12)
	btn.add_child(pad)

	var hbox := HBoxContainer.new()
	hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.add_theme_constant_override("separation", 12)
	pad.add_child(hbox)

	var art := CodexArtFrame.create(entry, discovered, cracked, CARD_THUMB_SIZE, false)
	hbox.add_child(art)

	var info := VBoxContainer.new()
	info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.size_flags_vertical = Control.SIZE_EXPAND_FILL
	info.add_theme_constant_override("separation", 5)
	hbox.add_child(info)

	# Top meta tag row
	var tag_row := HBoxContainer.new()
	tag_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tag_row.add_theme_constant_override("separation", 6)
	info.add_child(tag_row)

	var cat_label := CodexCatalog.get_category_label(str(entry.get("category", "")))
	var badge := str(entry.get("badge", ""))
	var tag := Label.new()
	tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tag.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tag.clip_text = true
	tag.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	tag.text = "%s · %s" % [cat_label, badge] if (discovered and badge != "") else cat_label
	tag.add_theme_font_size_override("font_size", 12)
	tag.add_theme_color_override("font_color", accent if discovered else InkTheme.MUTED)
	tag_row.add_child(tag)

	if not discovered:
		tag_row.add_child(_make_status_pill("未遇", Color(0.50, 0.54, 0.62, 0.95)))
	elif cracked:
		tag_row.add_child(_make_status_pill("裂隙", InkTheme.VERMILION))
	elif unread:
		tag_row.add_child(_make_status_pill("新录", InkTheme.GOLD))

	# Entry name
	var name_lbl := Label.new()
	name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	name_lbl.clip_text = true
	name_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_lbl.text = str(entry.get("name", "")) if discovered else "？？？"
	name_lbl.add_theme_font_size_override("font_size", 17)
	name_lbl.add_theme_color_override("font_color", InkTheme.PAPER if discovered else InkTheme.MUTED)
	info.add_child(name_lbl)

	# Subtitle / owner
	var sub_lbl := Label.new()
	sub_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sub_lbl.clip_text = true
	sub_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	sub_lbl.text = str(entry.get("subtitle", "")) if discovered else "江湖未录 · 尚待亲历"
	sub_lbl.add_theme_font_size_override("font_size", 12)
	sub_lbl.add_theme_color_override("font_color", InkTheme.GOLD if (discovered and str(entry.get("category", "")) == CodexCatalog.CAT_ULTIMATE) else InkTheme.MUTED)
	info.add_child(sub_lbl)

	# Compact 2-line excerpt
	var excerpt := Label.new()
	excerpt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	excerpt.size_flags_vertical = Control.SIZE_EXPAND_FILL
	excerpt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	excerpt.clip_text = true
	excerpt.max_lines_visible = 3
	excerpt.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	if not discovered:
		excerpt.text = str(entry.get("rumor_hint", ""))
	else:
		var trig := str(entry.get("trigger_label", "")).strip_edges()
		if trig != "":
			excerpt.text = trig + "\n" + str(entry.get("surface_lore", ""))
		else:
			excerpt.text = str(entry.get("surface_lore", ""))
	excerpt.add_theme_font_size_override("font_size", 12)
	excerpt.add_theme_color_override("font_color", Color(0.82, 0.80, 0.75, 0.92) if discovered else Color(0.56, 0.60, 0.68, 0.85))
	info.add_child(excerpt)

	return btn


func _make_status_pill(text_str: String, color: Color) -> Label:
	var lbl := Label.new()
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.text = "[%s]" % text_str
	lbl.add_theme_font_size_override("font_size", 12)
	lbl.add_theme_color_override("font_color", color)
	return lbl


func _open_detail(entry_index: int) -> void:
	if entry_index < 0 or entry_index >= _current_entries.size():
		return
	_selected_entry_idx = entry_index
	var entry: Dictionary = _current_entries[entry_index]
	_selected_entry_id = str(entry.get("id", ""))
	_current_page = floori(float(entry_index) / float(CARDS_PER_PAGE))
	progress.mark_seen(entry)
	_view_mode = VIEW_DETAIL
	_render_current_view(true)


func _return_to_grid() -> void:
	_view_mode = VIEW_GRID
	if _selected_entry_idx >= 0 and _selected_entry_idx < _current_entries.size():
		_current_page = floori(float(_selected_entry_idx) / float(CARDS_PER_PAGE))
	_render_current_view(true)


func _step_detail(delta: int) -> void:
	if _current_entries.is_empty():
		return
	var next_idx := clampi(_selected_entry_idx + delta, 0, _current_entries.size() - 1)
	if next_idx != _selected_entry_idx:
		_open_detail(next_idx)


func _scroll_detail(delta_px: int) -> void:
	if is_instance_valid(_detail_scroll):
		_detail_scroll.scroll_vertical = maxi(0, _detail_scroll.scroll_vertical + delta_px)


func _render_detail(auto_focus: bool) -> void:
	if _selected_entry_idx < 0 or _selected_entry_idx >= _current_entries.size():
		_return_to_grid()
		return

	var entry: Dictionary = _current_entries[_selected_entry_idx]
	var discovered := progress.is_discovered(entry)
	var cracked := progress.is_cracked(entry)
	var accent := CodexCatalog.get_accent_color(entry)
	var cat_label := CodexCatalog.get_category_label(str(entry.get("category", "")))

	_title_label.text = "残卷录 · %s" % cat_label
	_detail_scroll.scroll_vertical = 0

	# Left column: 240x216 clipped art frame
	for child in _detail_art_holder.get_children():
		child.queue_free()
	_detail_art_holder.add_child(CodexArtFrame.create(entry, discovered, cracked, DETAIL_ART_SIZE, true))

	# Left column: metadata box
	for child in _detail_meta_box.get_children():
		child.queue_free()

	_add_meta_row("卷目分类", cat_label, accent)
	if discovered:
		var owner_str := str(entry.get("owner", "")).strip_edges()
		if owner_str != "":
			_add_meta_row("所属脉络", owner_str, InkTheme.PAPER)
		var badge_str := str(entry.get("badge", "")).strip_edges()
		if badge_str != "":
			_add_meta_row("武学特征", badge_str, InkTheme.GOLD)
		var trig_str := str(entry.get("trigger_label", "")).strip_edges()
		if trig_str != "":
			var trig_box := PanelContainer.new()
			trig_box.add_theme_stylebox_override("panel", InkTheme.make_pixel_box("btn_active.png", 8, 14, 7))
			_detail_meta_box.add_child(trig_box)
			var tl := Label.new()
			tl.text = trig_str
			tl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			tl.add_theme_font_size_override("font_size", 13)
			tl.add_theme_color_override("font_color", InkTheme.GOLD)
			trig_box.add_child(tl)
		if CodexCatalog.get_preview_texture(entry) == null:
			var slot_lbl := Label.new()
			slot_lbl.text = "柄图槽位：%s" % str(entry.get("art_slot", "")).replace("res://", "")
			slot_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			slot_lbl.add_theme_font_size_override("font_size", 11)
			slot_lbl.add_theme_color_override("font_color", Color(0.56, 0.62, 0.70, 0.85))
			_detail_meta_box.add_child(slot_lbl)
	else:
		_add_meta_row("收录状态", "尚未遭遇", InkTheme.VERMILION)

	# Right column: Dual-layer dossier
	for child in _detail_content_box.get_children():
		child.queue_free()

	var title_lbl := Label.new()
	title_lbl.text = str(entry.get("name", "")) if discovered else "？？？"
	title_lbl.add_theme_font_size_override("font_size", 24)
	title_lbl.add_theme_color_override("font_color", InkTheme.PAPER)
	_detail_content_box.add_child(title_lbl)

	var sub_lbl := Label.new()
	sub_lbl.text = str(entry.get("subtitle", "")) if discovered else "夜境未遇 · 传闻残影"
	sub_lbl.add_theme_font_size_override("font_size", 14)
	sub_lbl.add_theme_color_override("font_color", accent if discovered else InkTheme.MUTED)
	_detail_content_box.add_child(sub_lbl)

	if discovered and cracked and str(entry.get("crack_true_name", "")).strip_edges() != "":
		var true_lbl := Label.new()
		true_lbl.text = "认知撕裂真名  ⇄  %s" % str(entry.get("crack_true_name", ""))
		true_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		true_lbl.add_theme_font_size_override("font_size", 15)
		true_lbl.add_theme_color_override("font_color", Color(0.95, 0.44, 0.40, 1.0))
		_detail_content_box.add_child(true_lbl)

	_detail_content_box.add_child(InkTheme.make_divider(460.0))

	if not discovered:
		_add_section_heading("江湖传闻", InkTheme.GOLD)
		var rumor := Label.new()
		rumor.text = str(entry.get("rumor_hint", ""))
		rumor.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		rumor.add_theme_font_size_override("font_size", 16)
		rumor.add_theme_color_override("font_color", InkTheme.PAPER)
		_detail_content_box.add_child(rumor)

		var tip := Label.new()
		tip.text = "在夜境中遭遇此物或拾取对应残卷后，实录与题记将自动补全。"
		tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		tip.add_theme_font_size_override("font_size", 13)
		tip.add_theme_color_override("font_color", InkTheme.MUTED)
		_detail_content_box.add_child(tip)
	else:
		# Section 1: Gameplay rules projection
		var sec1_title := "武学实录"
		var cat_id := str(entry.get("category", ""))
		if cat_id == CodexCatalog.CAT_ENEMY:
			sec1_title = "异妖特征"
		elif cat_id == CodexCatalog.CAT_STELE:
			sec1_title = "残碑纪要"
		elif cat_id == CodexCatalog.CAT_HERO:
			sec1_title = "侠客档案"

		var mechs: Variant = entry.get("mechanics", [])
		if mechs is Array and not (mechs as Array).is_empty():
			_add_section_heading(sec1_title, InkTheme.JADE)
			for m in mechs:
				var ml := Label.new()
				ml.text = "·  %s" % str(m)
				ml.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				ml.add_theme_font_size_override("font_size", 15)
				ml.add_theme_color_override("font_color", InkTheme.PAPER)
				_detail_content_box.add_child(ml)

		# Section 2: Surface Wuxia lore
		var surf := str(entry.get("surface_lore", "")).strip_edges()
		if surf != "":
			_add_section_heading("残卷题记", InkTheme.GOLD)
			var lore_lbl := Label.new()
			lore_lbl.text = surf
			lore_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			lore_lbl.add_theme_font_size_override("font_size", 15)
			lore_lbl.add_theme_color_override("font_color", Color(0.92, 0.88, 0.80, 0.96))
			_detail_content_box.add_child(lore_lbl)

		# Section 3: Hidden crimson Cognitive Crack truth + Source Reference (ONLY when cracked!)
		if cracked:
			var crack_box := PanelContainer.new()
			crack_box.add_theme_stylebox_override("panel", InkTheme.make_pixel_box("confirm_banner.png", 8, 16, 12))
			_detail_content_box.add_child(crack_box)

			var cv := VBoxContainer.new()
			cv.add_theme_constant_override("separation", 8)
			crack_box.add_child(cv)

			var ch := Label.new()
			ch.text = "裂隙注记"
			ch.add_theme_font_size_override("font_size", 15)
			ch.add_theme_color_override("font_color", InkTheme.GOLD)
			cv.add_child(ch)

			var cn := str(entry.get("crack_note", "")).strip_edges()
			if cn != "":
				var cl := Label.new()
				cl.text = cn
				cl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				cl.add_theme_font_size_override("font_size", 15)
				cl.add_theme_color_override("font_color", Color(0.98, 0.90, 0.88, 1.0))
				cv.add_child(cl)

			var src_ref := str(entry.get("source_reference", "")).strip_edges()
			if src_ref != "":
				var sr := Label.new()
				sr.text = "出处对照：%s" % src_ref
				sr.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				sr.add_theme_font_size_override("font_size", 12)
				sr.add_theme_color_override("font_color", Color(0.86, 0.74, 0.68, 0.92))
				cv.add_child(sr)

	_detail_prev_btn.disabled = (_selected_entry_idx <= 0)
	_detail_next_btn.disabled = (_selected_entry_idx >= _current_entries.size() - 1)

	if auto_focus:
		_detail_back_btn.call_deferred("grab_focus")


func _add_meta_row(label_text: String, value_text: String, value_color: Color) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	_detail_meta_box.add_child(row)

	var k := Label.new()
	k.text = label_text
	k.custom_minimum_size = Vector2(76, 0)
	k.add_theme_font_size_override("font_size", 13)
	k.add_theme_color_override("font_color", InkTheme.MUTED)
	row.add_child(k)

	var v := Label.new()
	v.text = value_text
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_theme_font_size_override("font_size", 14)
	v.add_theme_color_override("font_color", value_color)
	row.add_child(v)


func _add_section_heading(text_str: String, color: Color) -> void:
	var h := Label.new()
	h.text = text_str
	h.add_theme_font_size_override("font_size", 15)
	h.add_theme_color_override("font_color", color)
	_detail_content_box.add_child(h)


func _switch_category(delta: int) -> void:
	if _categories.is_empty():
		return
	_active_cat_idx = posmod(_active_cat_idx + delta, _categories.size())
	_current_page = 0
	_selected_entry_idx = -1
	_selected_entry_id = ""
	_refresh_entries_for_category()
	_render_current_view(true)


func _change_page(delta: int) -> void:
	var total_pages := _total_pages()
	var next_page := clampi(_current_page + delta, 0, total_pages - 1)
	if next_page != _current_page:
		_current_page = next_page
		_selected_entry_idx = -1
		_selected_entry_id = ""
		_render_current_view(true)


func _update_hints() -> void:
	var input_rig: Node = get_node_or_null("/root/InputRig") if is_inside_tree() else null
	if input_rig != null and str(input_rig.get("active_device")) == "gamepad":
		_grid_hint_label.text = "[LB/RB] 切类  ·  [A] 详阅  ·  [B] 返回"
	else:
		_grid_hint_label.text = ""
