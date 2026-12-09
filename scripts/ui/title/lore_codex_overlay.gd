class_name LoreCodexOverlay
extends Control

## Direction-C Antiquarian Thread-Bound Rice-Paper Book ("残卷录").
## - Laid open on a dark walnut night desk: aged Xuan paper spread, stitched center spine,
##   vermilion ruled borders ("朱丝栏"), and 7 protruding right-edge bookmarks.
## - Left Page: Calligraphy title + 6 crisp index entries per page (with real TH10.5 pixel thumbnails
##   or vermilion "未遇" stamps) + antique page turner.
## - Right Page: Live synchronized dossier (mounted artwork + calligraphy title + ChillBitmap 16px
##   martial archive + ancient lore + post-crack crimson marginalia "朱砂裂隙批注" & 出处对照).
## - Supports keyboard/gamepad/touch navigation; Esc / Gamepad B steps Focus Detail -> Index -> Close,
##   preserving exact category, page, and selected entry. Pause-safe (PROCESS_MODE_ALWAYS).

signal closed

const CARDS_PER_PAGE := 6
const THUMB_SIZE := Vector2(44, 44)
const DETAIL_ART_SIZE := Vector2(118, 146)
const DETAIL_SCROLL_STEP := 130

const VIEW_GRID := 0
const VIEW_DETAIL := 1

var progress: CodexProgress = CodexProgress.new()

var _categories: Array[Dictionary] = []
var _active_cat_idx: int = 0
var _active_subcat_id: String = CodexCatalog.SUB_ALL
var _current_page: int = 0
var _view_mode: int = VIEW_GRID
var _current_entries: Array[Dictionary] = []
var _selected_entry_idx: int = 0
var _selected_entry_id: String = ""

var _progress_label: Label
var _bookmark_col: VBoxContainer
var _bookmark_buttons: Array[Button] = []
var _subcat_bar: HBoxContainer
var _subcat_buttons: Array[Button] = []

var _index_list: VBoxContainer
var _row_buttons: Array[Button] = []
var _prev_page_btn: Button
var _page_label: Label
var _next_page_btn: Button
var _hint_label: Label

var _right_scroll: ScrollContainer
var _right_content: VBoxContainer
var _detail_prev_btn: Button
var _detail_next_btn: Button
var _detail_scroll_up_btn: Button
var _detail_scroll_down_btn: Button


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	process_mode = Node.PROCESS_MODE_ALWAYS
	theme = InkTheme.build_theme()
	visible = false
	progress.load_progress()
	_build_book_shell()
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
	_rebuild_bookmarks()
	_active_cat_idx = clampi(initial_category_idx, 0, maxi(0, _categories.size() - 1))
	_active_subcat_id = CodexCatalog.SUB_ALL
	_current_page = 0
	_view_mode = VIEW_GRID
	visible = true
	_refresh_entries_for_category()
	_selected_entry_idx = 0 if not _current_entries.is_empty() else -1
	_selected_entry_id = str(_current_entries[0].get("id", "")) if _selected_entry_idx == 0 else ""
	_render_current_view(true)


func open_entry_by_id(entry_id: String) -> bool:
	if not visible:
		open_codex(0)
	for i in _current_entries.size():
		if str(_current_entries[i].get("id", "")) == entry_id:
			_open_detail(i)
			return true
	_active_cat_idx = 0
	_refresh_entries_for_category()
	for i in _current_entries.size():
		if str(_current_entries[i].get("id", "")) == entry_id:
			_open_detail(i)
			return true
	return false


func select_category(category_id: String, subcategory_id: String = CodexCatalog.SUB_ALL) -> void:
	for i in _categories.size():
		if str(_categories[i]["id"]) == category_id:
			_active_cat_idx = i
			_active_subcat_id = subcategory_id if subcategory_id != "" else CodexCatalog.SUB_ALL
			_current_page = 0
			_view_mode = VIEW_GRID
			_refresh_entries_for_category()
			_selected_entry_idx = 0 if not _current_entries.is_empty() else -1
			_selected_entry_id = str(_current_entries[0].get("id", "")) if _selected_entry_idx == 0 else ""
			_render_current_view(true)
			return


func get_active_subcategory_id() -> String:
	return _active_subcat_id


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
			if jb.button_index == JOY_BUTTON_LEFT_SHOULDER:
				_switch_category(-1)
				get_viewport().set_input_as_handled()
				return
			if jb.button_index == JOY_BUTTON_RIGHT_SHOULDER:
				_switch_category(1)
				get_viewport().set_input_as_handled()
				return
	if event is InputEventKey:
		var ke := event as InputEventKey
		if ke.pressed and not ke.echo:
			if ke.physical_keycode == KEY_ESCAPE:
				_handle_back_action()
				get_viewport().set_input_as_handled()
				return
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


func _build_book_shell() -> void:
	# 1. Dark walnut wooden night-desk backdrop
	var desk := ColorRect.new()
	desk.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	desk.mouse_filter = Control.MOUSE_FILTER_STOP
	desk.color = Color(0.055, 0.043, 0.038, 0.94)
	add_child(desk)

	# Subtle top desk strip with close action & gamepad hints (kept completely off the paper!)
	var desk_top := HBoxContainer.new()
	desk_top.anchor_left = 0.0
	desk_top.anchor_right = 1.0
	desk_top.offset_left = 48
	desk_top.offset_right = -48
	desk_top.offset_top = 10
	desk_top.offset_bottom = 44
	add_child(desk_top)

	_hint_label = Label.new()
	_hint_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hint_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	InkTheme.apply_pixel_font(_hint_label, 12)
	_hint_label.add_theme_color_override("font_color", Color(0.84, 0.75, 0.56, 0.88))
	desk_top.add_child(_hint_label)

	var close_btn := Button.new()
	close_btn.text = "合卷返回 (Esc)"
	InkTheme.apply_pixel_font(close_btn, 16)
	InkTheme.style_frameless_menu_button(close_btn, true)
	close_btn.pressed.connect(close_codex)
	desk_top.add_child(close_btn)

	# 2. Centered open-book assembly (Book spread + protruding right-edge bookmarks)
	var center := CenterContainer.new()
	center.anchor_left = 0.0
	center.anchor_right = 1.0
	center.anchor_top = 0.0
	center.anchor_bottom = 1.0
	center.offset_top = 34
	center.offset_bottom = -8
	add_child(center)

	var book_assembly := Control.new()
	book_assembly.custom_minimum_size = Vector2(1216, 626)
	center.add_child(book_assembly)

	# Protruding right-edge paper/silk bookmarks (placed BEHIND the book's right edge shadow!)
	_bookmark_col = VBoxContainer.new()
	_bookmark_col.position = Vector2(1098, 30)
	_bookmark_col.custom_minimum_size = Vector2(114, 560)
	_bookmark_col.add_theme_constant_override("separation", 6)
	book_assembly.add_child(_bookmark_col)

	# Open aged rice-paper thread-bound book image (with clean paper fallback when UI textures are stripped)
	var book_tex := InkTheme.get_gufeng_texture("codex_book_spread.png")
	if book_tex == null:
		var paper_fallback := ColorRect.new()
		paper_fallback.position = Vector2(34, 24)
		paper_fallback.size = Vector2(1052, 578)
		paper_fallback.mouse_filter = Control.MOUSE_FILTER_IGNORE
		paper_fallback.color = Color(0.92, 0.88, 0.78, 1.0)
		book_assembly.add_child(paper_fallback)

		var spine := ColorRect.new()
		spine.position = Vector2(556, 24)
		spine.size = Vector2(8, 578)
		spine.mouse_filter = Control.MOUSE_FILTER_IGNORE
		spine.color = Color(0.76, 0.70, 0.58, 1.0)
		book_assembly.add_child(spine)

	var book_bg := TextureRect.new()
	book_bg.position = Vector2(0, 3)
	book_bg.size = Vector2(1120, 620)
	book_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	book_bg.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	book_bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	book_bg.stretch_mode = TextureRect.STRETCH_SCALE
	book_bg.texture = book_tex
	book_assembly.add_child(book_bg)

	# 3. LEFT PAGE (cleanly inset inside left vermilion border: x 76..518, y 64..558)
	var left_page := VBoxContainer.new()
	left_page.position = Vector2(76, 64)
	left_page.size = Vector2(442, 494)
	left_page.add_theme_constant_override("separation", 7)
	book_assembly.add_child(left_page)

	# Left Page Header: Calligraphy "残卷录" + Vermilion Chop Progress
	var lp_header := HBoxContainer.new()
	lp_header.add_theme_constant_override("separation", 12)
	left_page.add_child(lp_header)

	var book_title := Label.new()
	book_title.text = "残卷录"
	InkTheme.apply_title_font(book_title, 34)
	book_title.add_theme_color_override("font_color", InkTheme.BOOK_INK)
	lp_header.add_child(book_title)

	var colophon := Label.new()
	colophon.text = "稗田阿求手录"
	colophon.size_flags_vertical = Control.SIZE_SHRINK_END
	InkTheme.apply_pixel_font(colophon, 12)
	colophon.add_theme_color_override("font_color", InkTheme.BOOK_MUTED)
	lp_header.add_child(colophon)

	var lp_spacer := Control.new()
	lp_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lp_header.add_child(lp_spacer)

	var chop_panel := PanelContainer.new()
	chop_panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var chop_sb := StyleBoxFlat.new()
	chop_sb.bg_color = Color(0.95, 0.90, 0.80, 0.75)
	chop_sb.border_color = InkTheme.BOOK_VERMILION
	chop_sb.set_border_width_all(1)
	chop_sb.content_margin_left = 8
	chop_sb.content_margin_right = 8
	chop_sb.content_margin_top = 3
	chop_sb.content_margin_bottom = 3
	chop_panel.add_theme_stylebox_override("panel", chop_sb)
	lp_header.add_child(chop_panel)

	_progress_label = Label.new()
	InkTheme.apply_pixel_font(_progress_label, 12)
	_progress_label.add_theme_color_override("font_color", InkTheme.BOOK_VERMILION)
	chop_panel.add_child(_progress_label)

	left_page.add_child(InkTheme.make_book_rule(442.0))

	# Compact subcategory filter strip (visible when active category has subcategories, e.g. 武学 -> 招式/心法/绝学)
	_subcat_bar = HBoxContainer.new()
	_subcat_bar.add_theme_constant_override("separation", 6)
	_subcat_bar.visible = false
	left_page.add_child(_subcat_bar)

	# 6 antique directory rows per page
	_index_list = VBoxContainer.new()
	_index_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_index_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_index_list.add_theme_constant_override("separation", 4)
	left_page.add_child(_index_list)

	# Left Page Footer: Antique page turner
	var lp_footer := HBoxContainer.new()
	lp_footer.add_theme_constant_override("separation", 10)
	left_page.add_child(lp_footer)

	_prev_page_btn = Button.new()
	_prev_page_btn.text = "◀ 上页"
	_prev_page_btn.custom_minimum_size = Vector2(96, 32)
	InkTheme.apply_pixel_font(_prev_page_btn, 16)
	InkTheme.style_paper_button(_prev_page_btn, false)
	_prev_page_btn.pressed.connect(func() -> void: _change_page(-1))
	lp_footer.add_child(_prev_page_btn)

	_page_label = Label.new()
	_page_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_page_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	InkTheme.apply_pixel_font(_page_label, 16)
	_page_label.add_theme_color_override("font_color", InkTheme.BOOK_MUTED)
	lp_footer.add_child(_page_label)

	_next_page_btn = Button.new()
	_next_page_btn.text = "下页 ▶"
	_next_page_btn.custom_minimum_size = Vector2(96, 32)
	InkTheme.apply_pixel_font(_next_page_btn, 16)
	InkTheme.style_paper_button(_next_page_btn, false)
	_next_page_btn.pressed.connect(func() -> void: _change_page(1))
	lp_footer.add_child(_next_page_btn)

	# 4. RIGHT PAGE (cleanly inset inside right vermilion border: x 602..1044, y 64..558)
	var right_page := VBoxContainer.new()
	right_page.position = Vector2(602, 64)
	right_page.size = Vector2(442, 494)
	right_page.add_theme_constant_override("separation", 7)
	book_assembly.add_child(right_page)

	_right_scroll = ScrollContainer.new()
	_right_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_right_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_right_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	right_page.add_child(_right_scroll)

	var rp_pad := MarginContainer.new()
	rp_pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rp_pad.add_theme_constant_override("margin_right", 10)
	rp_pad.add_theme_constant_override("margin_bottom", 6)
	_right_scroll.add_child(rp_pad)

	_right_content = VBoxContainer.new()
	_right_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_right_content.add_theme_constant_override("separation", 10)
	rp_pad.add_child(_right_content)

	# Right Page Footer: Prev/Next entry + Touch-friendly Up/Down scroll buttons
	var rp_footer := HBoxContainer.new()
	rp_footer.add_theme_constant_override("separation", 8)
	right_page.add_child(rp_footer)

	_detail_prev_btn = Button.new()
	_detail_prev_btn.text = "◀ 上条"
	_detail_prev_btn.custom_minimum_size = Vector2(88, 32)
	InkTheme.apply_pixel_font(_detail_prev_btn, 16)
	InkTheme.style_paper_button(_detail_prev_btn, false)
	_detail_prev_btn.pressed.connect(func() -> void: _step_detail(-1))
	rp_footer.add_child(_detail_prev_btn)

	_detail_next_btn = Button.new()
	_detail_next_btn.text = "下条 ▶"
	_detail_next_btn.custom_minimum_size = Vector2(88, 32)
	InkTheme.apply_pixel_font(_detail_next_btn, 16)
	InkTheme.style_paper_button(_detail_next_btn, false)
	_detail_next_btn.pressed.connect(func() -> void: _step_detail(1))
	rp_footer.add_child(_detail_next_btn)

	var rf_spacer := Control.new()
	rf_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rp_footer.add_child(rf_spacer)

	_detail_scroll_up_btn = Button.new()
	_detail_scroll_up_btn.text = "▲"
	_detail_scroll_up_btn.tooltip_text = "向上翻卷"
	_detail_scroll_up_btn.custom_minimum_size = Vector2(44, 32)
	InkTheme.apply_pixel_font(_detail_scroll_up_btn, 16)
	InkTheme.style_paper_button(_detail_scroll_up_btn, false)
	_detail_scroll_up_btn.pressed.connect(func() -> void: _scroll_detail(-DETAIL_SCROLL_STEP))
	rp_footer.add_child(_detail_scroll_up_btn)

	_detail_scroll_down_btn = Button.new()
	_detail_scroll_down_btn.text = "▼"
	_detail_scroll_down_btn.tooltip_text = "向下翻卷"
	_detail_scroll_down_btn.custom_minimum_size = Vector2(44, 32)
	InkTheme.apply_pixel_font(_detail_scroll_down_btn, 16)
	InkTheme.style_paper_button(_detail_scroll_down_btn, false)
	_detail_scroll_down_btn.pressed.connect(func() -> void: _scroll_detail(DETAIL_SCROLL_STEP))
	rp_footer.add_child(_detail_scroll_down_btn)


func _rebuild_bookmarks() -> void:
	for child in _bookmark_col.get_children():
		child.queue_free()
	_bookmark_buttons.clear()

	for i in _categories.size():
		var cat: Dictionary = _categories[i]
		var bm := Button.new()
		bm.text = str(cat["label"])
		bm.custom_minimum_size = Vector2(102, 46)
		bm.alignment = HORIZONTAL_ALIGNMENT_CENTER
		InkTheme.apply_pixel_font(bm, 16)
		bm.pressed.connect(func() -> void:
			_active_cat_idx = i
			_active_subcat_id = CodexCatalog.SUB_ALL
			_current_page = 0
			_view_mode = VIEW_GRID
			_refresh_entries_for_category()
			_selected_entry_idx = 0 if not _current_entries.is_empty() else -1
			_selected_entry_id = str(_current_entries[0].get("id", "")) if _selected_entry_idx == 0 else ""
			_render_current_view(true)
		)
		_bookmark_col.add_child(bm)
		_bookmark_buttons.append(bm)


func _rebuild_subcat_bar() -> void:
	if not is_instance_valid(_subcat_bar):
		return
	for child in _subcat_bar.get_children():
		child.queue_free()
	_subcat_buttons.clear()

	var subs := CodexCatalog.get_subcategories_for(get_active_category_id())
	if subs.is_empty():
		_subcat_bar.visible = false
		return
	_subcat_bar.visible = true
	for sc in subs:
		var sid := str(sc["id"])
		var btn := Button.new()
		btn.text = str(sc["label"])
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0, 26)
		InkTheme.apply_pixel_font(btn, 12)
		InkTheme.style_paper_button(btn, sid == _active_subcat_id)
		btn.pressed.connect(func() -> void:
			_active_subcat_id = sid
			_current_page = 0
			_view_mode = VIEW_GRID
			_refresh_entries_for_category()
			_selected_entry_idx = 0 if not _current_entries.is_empty() else -1
			_selected_entry_id = str(_current_entries[0].get("id", "")) if _selected_entry_idx == 0 else ""
			_render_current_view(true)
		)
		_subcat_bar.add_child(btn)
		_subcat_buttons.append(btn)


func _refresh_entries_for_category() -> void:
	var cid := get_active_category_id()
	var sub := _active_subcat_id if not CodexCatalog.get_subcategories_for(cid).is_empty() else ""
	_current_entries = CodexCatalog.get_entries_by_category(cid, sub)
	var total_pages := _total_pages()
	_current_page = clampi(_current_page, 0, total_pages - 1)


func _total_pages() -> int:
	if _current_entries.is_empty():
		return 1
	return int(ceil(float(_current_entries.size()) / float(CARDS_PER_PAGE)))


func _render_current_view(auto_focus: bool = false) -> void:
	_update_header_progress()
	_update_hints()

	for i in _bookmark_buttons.size():
		InkTheme.style_bookmark_button(_bookmark_buttons[i], i == _active_cat_idx)
	_rebuild_subcat_bar()

	_render_left_index(auto_focus and _view_mode == VIEW_GRID)
	_render_right_page()

	if auto_focus and _view_mode == VIEW_DETAIL:
		_detail_scroll_down_btn.call_deferred("grab_focus")


func _update_header_progress() -> void:
	var summary := progress.count_summary(CodexCatalog.get_all_entries())
	var disc := int(summary["discovered"])
	var total := int(summary["total"])
	var cracked := int(summary["cracked"])
	if cracked > 0:
		_progress_label.text = "已录 %d/%d · 裂隙 %d" % [disc, total, cracked]
	else:
		_progress_label.text = "已录 %d / %d" % [disc, total]


func _render_left_index(auto_focus: bool) -> void:
	for child in _index_list.get_children():
		child.queue_free()
	_row_buttons.clear()

	var total_pages := _total_pages()
	_current_page = clampi(_current_page, 0, total_pages - 1)
	var start_idx := _current_page * CARDS_PER_PAGE
	var end_idx := mini(start_idx + CARDS_PER_PAGE, _current_entries.size())

	var focus_target: Button = null
	for i in range(start_idx, end_idx):
		var entry: Dictionary = _current_entries[i]
		var is_sel := (i == _selected_entry_idx)
		var row_btn := _build_index_row(entry, i, is_sel)
		_index_list.add_child(row_btn)
		_row_buttons.append(row_btn)
		if is_sel or (_selected_entry_id != "" and str(entry.get("id", "")) == _selected_entry_id):
			focus_target = row_btn

	# Keep uniform page rhythm when fewer than 6 items on last page
	var rendered := end_idx - start_idx
	for _pad in range(rendered, CARDS_PER_PAGE):
		var sp := Control.new()
		sp.custom_minimum_size = Vector2(0, 58)
		sp.size_flags_vertical = Control.SIZE_EXPAND_FILL
		_index_list.add_child(sp)

	_page_label.text = "第 %d / %d 页" % [_current_page + 1, total_pages]
	_prev_page_btn.disabled = (_current_page <= 0)
	_next_page_btn.disabled = (_current_page >= total_pages - 1)

	if auto_focus:
		if focus_target != null:
			focus_target.call_deferred("grab_focus")
		elif not _row_buttons.is_empty():
			_row_buttons[0].call_deferred("grab_focus")


func _build_index_row(entry: Dictionary, entry_index: int, is_selected: bool) -> Button:
	var discovered := progress.is_discovered(entry)
	var cracked := progress.is_cracked(entry)
	var unread := progress.has_unread_mark(entry)

	var btn := Button.new()
	btn.text = ""
	btn.custom_minimum_size = Vector2(0, 58)
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.size_flags_vertical = Control.SIZE_EXPAND_FILL
	btn.clip_contents = true
	btn.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

	var n_file := "book_row_active.png" if is_selected else "book_row_idle.png"
	var h_file := "book_row_active.png" if is_selected else "book_row_hover.png"
	btn.add_theme_stylebox_override("normal", InkTheme.make_gufeng_box(n_file, 6, 6, 4))
	btn.add_theme_stylebox_override("hover", InkTheme.make_gufeng_box(h_file, 6, 6, 4))
	btn.add_theme_stylebox_override("focus", InkTheme.make_gufeng_box("book_row_active.png", 6, 6, 4))
	btn.add_theme_stylebox_override("pressed", InkTheme.make_gufeng_box("book_row_active.png", 6, 6, 4))

	btn.pressed.connect(func() -> void: _open_detail(entry_index))

	var pad := MarginContainer.new()
	pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pad.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	pad.add_theme_constant_override("margin_left", 10)
	pad.add_theme_constant_override("margin_right", 10)
	pad.add_theme_constant_override("margin_top", 6)
	pad.add_theme_constant_override("margin_bottom", 6)
	btn.add_child(pad)

	var hbox := HBoxContainer.new()
	hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.add_theme_constant_override("separation", 12)
	pad.add_child(hbox)

	hbox.add_child(CodexArtFrame.create(entry, discovered, cracked, THUMB_SIZE, false))

	var tv := VBoxContainer.new()
	tv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tv.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tv.add_theme_constant_override("separation", 3)
	hbox.add_child(tv)

	var name_lbl := Label.new()
	name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	name_lbl.clip_text = true
	name_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_lbl.text = str(entry.get("name", "")) if discovered else "？？？"
	InkTheme.apply_pixel_font(name_lbl, 16)
	name_lbl.add_theme_color_override("font_color", InkTheme.BOOK_VERMILION if (is_selected and discovered) else (InkTheme.BOOK_INK if discovered else InkTheme.BOOK_MUTED))
	tv.add_child(name_lbl)

	var cat_label := CodexCatalog.get_category_label(str(entry.get("category", "")))
	var sub_id := str(entry.get("subcategory", ""))
	if sub_id != "":
		cat_label = "%s·%s" % [cat_label, CodexCatalog.get_subcategory_label(sub_id)]
	var badge := str(entry.get("badge", ""))
	var sub_lbl := Label.new()
	sub_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sub_lbl.clip_text = true
	sub_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	if not discovered:
		sub_lbl.text = "%s · 江湖未遇" % cat_label
	elif badge != "":
		sub_lbl.text = "%s · %s" % [cat_label, badge]
	else:
		sub_lbl.text = str(entry.get("subtitle", cat_label))
	InkTheme.apply_pixel_font(sub_lbl, 12)
	sub_lbl.add_theme_color_override("font_color", InkTheme.BOOK_JADE if (discovered and sub_id == CodexCatalog.SUB_ULTIMATE) else InkTheme.BOOK_MUTED)
	tv.add_child(sub_lbl)

	# Right compact status seal
	var mark_text := ""
	var mark_color := InkTheme.BOOK_MUTED
	if not discovered:
		mark_text = "未遇"
		mark_color = InkTheme.BOOK_MUTED
	elif cracked:
		mark_text = "裂隙"
		mark_color = InkTheme.BOOK_VERMILION
	elif unread:
		mark_text = "新录"
		mark_color = InkTheme.BOOK_GOLD_INK
	elif is_selected:
		mark_text = "▶"
		mark_color = InkTheme.BOOK_VERMILION

	if mark_text != "":
		var ml := Label.new()
		ml.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ml.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		ml.text = mark_text
		InkTheme.apply_pixel_font(ml, 12)
		ml.add_theme_color_override("font_color", mark_color)
		hbox.add_child(ml)

	return btn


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
		_selected_entry_idx = next_idx
		_selected_entry_id = str(_current_entries[next_idx].get("id", ""))
		_current_page = floori(float(next_idx) / float(CARDS_PER_PAGE))
		progress.mark_seen(_current_entries[next_idx])
		_render_current_view(false)


func _scroll_detail(delta_px: int) -> void:
	if is_instance_valid(_right_scroll):
		_right_scroll.scroll_vertical = maxi(0, _right_scroll.scroll_vertical + delta_px)


func _render_right_page() -> void:
	for child in _right_content.get_children():
		child.queue_free()
	_right_scroll.scroll_vertical = 0

	if _current_entries.is_empty():
		var empty := Label.new()
		empty.text = "此卷尚为空页。"
		InkTheme.apply_pixel_font(empty, 16)
		empty.add_theme_color_override("font_color", InkTheme.BOOK_MUTED)
		_right_content.add_child(empty)
		_detail_prev_btn.disabled = true
		_detail_next_btn.disabled = true
		return

	_selected_entry_idx = clampi(_selected_entry_idx, 0, _current_entries.size() - 1)
	var entry: Dictionary = _current_entries[_selected_entry_idx]
	_selected_entry_id = str(entry.get("id", ""))
	var discovered := progress.is_discovered(entry)
	var cracked := progress.is_cracked(entry)
	var cat_label := CodexCatalog.get_category_label(str(entry.get("category", "")))
	var sub_id := str(entry.get("subcategory", ""))
	if sub_id != "":
		cat_label = "%s · %s" % [cat_label, CodexCatalog.get_subcategory_label(sub_id)]

	# Top illustrated header (left mounted artwork + right calligraphy title & metadata)
	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 14)
	_right_content.add_child(top_row)

	top_row.add_child(CodexArtFrame.create(entry, discovered, cracked, DETAIL_ART_SIZE, true))

	var head_v := VBoxContainer.new()
	head_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head_v.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head_v.add_theme_constant_override("separation", 6)
	top_row.add_child(head_v)

	var meta_kicker := Label.new()
	var owner_str := str(entry.get("owner", "")).strip_edges()
	if owner_str == "":
		owner_str = CodexCatalog.get_faction_name(str(entry.get("faction_id", "")))
	meta_kicker.text = "%s  ·  %s" % [cat_label, owner_str] if (discovered and owner_str != "") else cat_label
	InkTheme.apply_pixel_font(meta_kicker, 12)
	meta_kicker.add_theme_color_override("font_color", InkTheme.BOOK_VERMILION if discovered else InkTheme.BOOK_MUTED)
	head_v.add_child(meta_kicker)

	var name_lbl := Label.new()
	name_lbl.text = str(entry.get("name", "")) if discovered else "？？？"
	name_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	InkTheme.apply_title_font(name_lbl, 28)
	name_lbl.add_theme_color_override("font_color", InkTheme.BOOK_INK)
	head_v.add_child(name_lbl)

	var sub_lbl := Label.new()
	sub_lbl.text = str(entry.get("subtitle", "")) if discovered else "夜境未遇 · 传闻残影"
	sub_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	InkTheme.apply_pixel_font(sub_lbl, 12)
	sub_lbl.add_theme_color_override("font_color", InkTheme.BOOK_JADE if discovered else InkTheme.BOOK_MUTED)
	head_v.add_child(sub_lbl)

	# Trigger condition ribbon for decoupled ultimates
	var trig_str := str(entry.get("trigger_label", "")).strip_edges()
	if discovered and trig_str != "":
		var trig_panel := PanelContainer.new()
		var tsb := StyleBoxFlat.new()
		tsb.bg_color = Color(0.84, 0.89, 0.84, 0.75)
		tsb.border_color = InkTheme.BOOK_JADE
		tsb.set_border_width_all(1)
		tsb.content_margin_left = 8
		tsb.content_margin_right = 8
		tsb.content_margin_top = 4
		tsb.content_margin_bottom = 4
		trig_panel.add_theme_stylebox_override("panel", tsb)
		head_v.add_child(trig_panel)

		var tl := Label.new()
		tl.text = trig_str
		tl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		InkTheme.apply_pixel_font(tl, 12)
		tl.add_theme_color_override("font_color", InkTheme.BOOK_JADE)
		trig_panel.add_child(tl)

	# Crimson split true name (ONLY revealed when cracked!)
	if discovered and cracked and str(entry.get("crack_true_name", "")).strip_edges() != "":
		var true_lbl := Label.new()
		true_lbl.text = "真名显现 ⇄ %s" % str(entry.get("crack_true_name", ""))
		true_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		InkTheme.apply_pixel_font(true_lbl, 16)
		true_lbl.add_theme_color_override("font_color", InkTheme.BOOK_VERMILION)
		head_v.add_child(true_lbl)

	_right_content.add_child(InkTheme.make_book_rule(430.0))

	if discovered and CodexAnimStage.can_display(entry):
		_right_content.add_child(CodexAnimStage.create(entry))

	if not discovered:
		_add_book_section("【阿求采风传闻】", InkTheme.BOOK_GOLD_INK)
		var rumor := Label.new()
		rumor.text = str(entry.get("rumor_hint", ""))
		rumor.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		InkTheme.apply_pixel_font(rumor, 16)
		rumor.add_theme_color_override("font_color", InkTheme.BOOK_INK)
		_right_content.add_child(rumor)

		var tip := Label.new()
		tip.text = "稗田书斋暂仅闻市井风声，待侠客亲身入阵遭遇后，阿求方可据实补录。"
		tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		InkTheme.apply_pixel_font(tip, 12)
		tip.add_theme_color_override("font_color", InkTheme.BOOK_MUTED)
		_right_content.add_child(tip)
	else:
		# Section 1: Gameplay rules projection (Perfect Memento in Strict Sense / 求闻史纪 voice)
		var sec1_title := "【武学实录】"
		var cat_id := str(entry.get("category", ""))
		if cat_id == CodexCatalog.CAT_FACTION:
			sec1_title = "【稗田考略】"
		elif cat_id == CodexCatalog.CAT_ENEMY:
			sec1_title = "【异妖实录 · 对策】"
		elif cat_id == CodexCatalog.CAT_STELE:
			sec1_title = "【拓片纪要】"
		elif cat_id == CodexCatalog.CAT_HERO:
			sec1_title = "【侠客评录】"

		var mechs: Variant = entry.get("mechanics", [])
		if mechs is Array and not (mechs as Array).is_empty():
			_add_book_section(sec1_title, InkTheme.BOOK_JADE)
			for m in mechs:
				var ml := Label.new()
				ml.text = "· %s" % str(m)
				ml.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				InkTheme.apply_pixel_font(ml, 16)
				ml.add_theme_color_override("font_color", InkTheme.BOOK_INK)
				_right_content.add_child(ml)

		# Section 1.5: Linked roster & arts for Faction entries (respects anti-spoiler!)
		if cat_id == CodexCatalog.CAT_FACTION:
			var linked := CodexCatalog.get_entries_by_faction(str(entry.get("id", "")))
			if not linked.is_empty():
				_add_book_section("【门下与关涉名录】", InkTheme.BOOK_VERMILION)
				var roster_lines: Array[String] = []
				for le in linked:
					var lcat := str(le.get("category", ""))
					if lcat != CodexCatalog.CAT_HERO and lcat != CodexCatalog.CAT_ENEMY:
						continue
					var ldisc := progress.is_discovered(le)
					var lname := str(le.get("name", "")) if ldisc else "？？？"
					var lsub := str(le.get("subtitle", "")) if ldisc else "夜境未遇 · 传闻残影"
					roster_lines.append("· %s（%s）" % [lname, lsub])
				if roster_lines.is_empty():
					roster_lines.append("· 暂未录得门下人物。")
				for rl in roster_lines:
					var rlbl := Label.new()
					rlbl.text = rl
					rlbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
					InkTheme.apply_pixel_font(rlbl, 16)
					rlbl.add_theme_color_override("font_color", InkTheme.BOOK_INK)
					_right_content.add_child(rlbl)

		# Section 2: Surface Wuxia flavor lore (Akyuu's ink record)
		var surf := str(entry.get("surface_lore", "")).strip_edges()
		if surf != "":
			_add_book_section("【阿求手录 · 残卷题记】", InkTheme.BOOK_GOLD_INK)
			var lore_lbl := Label.new()
			lore_lbl.text = surf
			lore_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			InkTheme.apply_pixel_font(lore_lbl, 16)
			lore_lbl.add_theme_color_override("font_color", InkTheme.BOOK_INK_SOFT)
			_right_content.add_child(lore_lbl)

		# Section 3: Crimson ink marginalia slashed onto the rice-paper (ONLY when cracked!)
		if cracked:
			var crack_box := PanelContainer.new()
			crack_box.add_theme_stylebox_override("panel", InkTheme.make_gufeng_box("crack_parchment_box.png", 8, 14, 10))
			_right_content.add_child(crack_box)

			var cv := VBoxContainer.new()
			cv.add_theme_constant_override("separation", 6)
			crack_box.add_child(cv)

			var ch := Label.new()
			ch.text = "【阿求朱砂眉批】"
			InkTheme.apply_pixel_font(ch, 16)
			ch.add_theme_color_override("font_color", InkTheme.BOOK_VERMILION)
			cv.add_child(ch)

			var cn := str(entry.get("crack_note", "")).strip_edges()
			if cn != "":
				var cl := Label.new()
				cl.text = cn
				cl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				InkTheme.apply_pixel_font(cl, 16)
				cl.add_theme_color_override("font_color", Color(0.46, 0.11, 0.09, 1.0))
				cv.add_child(cl)

			var src_ref := str(entry.get("source_reference", "")).strip_edges()
			if src_ref != "":
				var sr := Label.new()
				sr.text = "出处对照：%s" % src_ref
				sr.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				InkTheme.apply_pixel_font(sr, 12)
				sr.add_theme_color_override("font_color", InkTheme.BOOK_MUTED)
				cv.add_child(sr)

	_detail_prev_btn.disabled = (_selected_entry_idx <= 0)
	_detail_next_btn.disabled = (_selected_entry_idx >= _current_entries.size() - 1)


func _add_book_section(title_str: String, color: Color) -> void:
	var h := Label.new()
	h.text = title_str
	InkTheme.apply_pixel_font(h, 16)
	h.add_theme_color_override("font_color", color)
	_right_content.add_child(h)


func _switch_category(delta: int) -> void:
	if _categories.is_empty():
		return
	_active_cat_idx = posmod(_active_cat_idx + delta, _categories.size())
	_active_subcat_id = CodexCatalog.SUB_ALL
	_current_page = 0
	_view_mode = VIEW_GRID
	_refresh_entries_for_category()
	_selected_entry_idx = 0 if not _current_entries.is_empty() else -1
	_selected_entry_id = str(_current_entries[0].get("id", "")) if _selected_entry_idx == 0 else ""
	_render_current_view(true)


func _change_page(delta: int) -> void:
	var total_pages := _total_pages()
	var next_page := clampi(_current_page + delta, 0, total_pages - 1)
	if next_page != _current_page:
		_current_page = next_page
		_selected_entry_idx = mini(_current_page * CARDS_PER_PAGE, maxi(0, _current_entries.size() - 1))
		_selected_entry_id = str(_current_entries[_selected_entry_idx].get("id", "")) if _selected_entry_idx >= 0 else ""
		_render_current_view(true)


func _update_hints() -> void:
	var input_rig: Node = get_node_or_null("/root/InputRig") if is_inside_tree() else null
	if input_rig != null and str(input_rig.get("active_device")) == "gamepad":
		_hint_label.text = "[LB/RB] 切书签  ·  [A] 详阅右页  ·  [B] 返回"
	else:
		_hint_label.text = ""
