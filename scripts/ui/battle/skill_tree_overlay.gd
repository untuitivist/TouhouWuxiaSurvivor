class_name SkillTreeOverlay
extends Control

## 20-Minutes-Till-Dawn-inspired interactive DAG Skill Tree ("悟道脉络").
## - Three 1 -> 2 -> 1 diamond school branches + Cross-Branch Synergy nodes ("双脉融合")
## - Hover any tile to inspect instantly; click an unlockable tile to invest 1 skill point
## - Strictly Presentation Layer: emits intent signals back to BattleScene
## - Coexists cleanly with hidden-tree 3-pick-1 ("draft3") mode over the exact same SkillTreeState.

signal node_invest_requested(node_id: String)
signal vital_fallback_requested
signal switch_to_draft_requested
signal closed

const TILE_W := 96.0
const TILE_H := 74.0
const SYN_W := 134.0
const SYN_H := 70.0

var _tree: SkillTreeState = null
var _selected_id: String = ""
var _inspect_only: bool = false

var _title_label: Label
var _points_label: Label
var _mode_btn: Button
var _close_btn: Button
var _graph_canvas: _TreeGraphCanvas
var _node_buttons: Dictionary = {} # node_id -> Button

# Right inspector panel widgets
var _det_tag: Label
var _det_title: Label
var _det_rank: Label
var _det_desc: Label
var _det_bt_box: PanelContainer
var _det_bt_label: Label
var _det_prereq_box: VBoxContainer
var _invest_btn: Button
var _vital_btn: Button


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	_build_ui()


func open_tree(p_tree: SkillTreeState, inspect_only: bool = false) -> void:
	_tree = p_tree
	_inspect_only = inspect_only
	if _tree == null or not _tree.has_tree():
		return
	if _selected_id == "" or not _tree.nodes.has(_selected_id):
		_selected_id = _pick_default_focus_node()
	visible = true
	refresh()


func close_tree() -> void:
	visible = false
	closed.emit()


func refresh() -> void:
	if _tree == null or not _tree.has_tree():
		return
	var hero_name := str(GameData.get_character(_tree.hero_id).get("name", ""))
	_title_label.text = "%s · %s" % [hero_name, _tree.tree_title] if hero_name != "" else _tree.tree_title
	if _tree.skill_points > 0:
		_points_label.text = "可用悟道点：%d" % _tree.skill_points
		_points_label.add_theme_color_override("font_color", InkTheme.GOLD)
	else:
		_points_label.text = "已参悟 %d 阶（无剩余点数）" % _tree.total_invested
		_points_label.add_theme_color_override("font_color", Color(0.68, 0.74, 0.78))

	_close_btn.disabled = (not _inspect_only and _tree.skill_points > 0)
	_close_btn.text = "请先投入悟道点" if _close_btn.disabled else "继续入阵 (Esc)"
	_mode_btn.visible = OS.is_debug_build() and _tree.skill_points > 0

	_rebuild_graph_nodes()
	if not _tree.nodes.has(_selected_id):
		_selected_id = _pick_default_focus_node()
	_refresh_inspector()
	_graph_canvas.queue_redraw()


func _pick_default_focus_node() -> String:
	if _tree == null:
		return ""
	for nid in _tree.node_order:
		if _tree.can_spend_on(nid):
			return nid
	return _tree.node_order[0] if not _tree.node_order.is_empty() else ""


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventKey:
		var ke := event as InputEventKey
		if ke.pressed and not ke.echo:
			if ke.physical_keycode == KEY_ESCAPE or ke.physical_keycode == KEY_TAB:
				if not _close_btn.disabled:
					close_tree()
				get_viewport().set_input_as_handled()
			elif ke.physical_keycode == KEY_ENTER or ke.physical_keycode == KEY_KP_ENTER or ke.physical_keycode == KEY_SPACE:
				if _tree != null and _tree.can_spend_on(_selected_id):
					node_invest_requested.emit(_selected_id)
					get_viewport().set_input_as_handled()


func _build_ui() -> void:
	var scrim := ColorRect.new()
	scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scrim.color = Color(0.02, 0.03, 0.05, 0.86)
	add_child(scrim)

	var outer := PanelContainer.new()
	outer.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	outer.offset_left = -585
	outer.offset_right = 585
	outer.offset_top = -318
	outer.offset_bottom = 318
	outer.add_theme_stylebox_override("panel", InkTheme.make_panel(Color(0.055, 0.078, 0.108, 0.97), InkTheme.GOLD, 4, 18, 14))
	add_child(outer)

	var root_v := VBoxContainer.new()
	root_v.add_theme_constant_override("separation", 10)
	outer.add_child(root_v)

	# Header bar
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	root_v.add_child(header)

	_title_label = Label.new()
	InkTheme.apply_title_font(_title_label, 30)
	_title_label.add_theme_color_override("font_color", InkTheme.PAPER)
	header.add_child(_title_label)

	var hsp := Control.new()
	hsp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(hsp)

	_points_label = Label.new()
	_points_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	InkTheme.apply_pixel_font(_points_label, 16)
	header.add_child(_points_label)

	_mode_btn = Button.new()
	_mode_btn.text = "三选一视图 [DEV]"
	_mode_btn.custom_minimum_size = Vector2(142, 32)
	InkTheme.style_button(_mode_btn, false)
	_mode_btn.pressed.connect(func() -> void: switch_to_draft_requested.emit())
	header.add_child(_mode_btn)

	_close_btn = Button.new()
	_close_btn.text = "继续入阵 (Esc)"
	_close_btn.custom_minimum_size = Vector2(148, 32)
	InkTheme.style_button(_close_btn, true)
	_close_btn.pressed.connect(func() -> void: close_tree())
	header.add_child(_close_btn)

	var rule := ColorRect.new()
	rule.custom_minimum_size = Vector2(0, 1)
	rule.color = Color(0.75, 0.62, 0.34, 0.38)
	root_v.add_child(rule)

	# Main split: Left = 20MTD-style 1->2->1 + Synergy Diamond Graph, Right = Inspector
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 14)
	root_v.add_child(body)

	var graph_panel := PanelContainer.new()
	graph_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	graph_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	graph_panel.add_theme_stylebox_override("panel", InkTheme.make_panel(Color(0.038, 0.055, 0.080, 0.96), Color(0.28, 0.36, 0.42, 0.72), 2, 10, 10))
	body.add_child(graph_panel)

	_graph_canvas = _TreeGraphCanvas.new()
	_graph_canvas.owner_overlay = self
	_graph_canvas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_graph_canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	graph_panel.add_child(_graph_canvas)

	# Right inspector
	var insp_panel := PanelContainer.new()
	insp_panel.custom_minimum_size = Vector2(325, 0)
	insp_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	insp_panel.add_theme_stylebox_override("panel", InkTheme.make_panel(Color(0.072, 0.095, 0.130, 0.96), Color(0.55, 0.45, 0.28, 0.78), 2, 16, 14))
	body.add_child(insp_panel)

	var iv := VBoxContainer.new()
	iv.add_theme_constant_override("separation", 10)
	insp_panel.add_child(iv)

	_det_tag = Label.new()
	InkTheme.apply_pixel_font(_det_tag, 12)
	iv.add_child(_det_tag)

	_det_title = Label.new()
	_det_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	InkTheme.apply_title_font(_det_title, 26)
	_det_title.add_theme_color_override("font_color", InkTheme.PAPER)
	iv.add_child(_det_title)

	_det_rank = Label.new()
	InkTheme.apply_pixel_font(_det_rank, 14)
	_det_rank.add_theme_color_override("font_color", InkTheme.GOLD)
	iv.add_child(_det_rank)

	_det_desc = Label.new()
	_det_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	InkTheme.apply_pixel_font(_det_desc, 14)
	_det_desc.add_theme_color_override("font_color", Color(0.86, 0.89, 0.92))
	iv.add_child(_det_desc)

	_det_bt_box = PanelContainer.new()
	_det_bt_box.visible = false
	_det_bt_box.add_theme_stylebox_override("panel", InkTheme.make_panel(Color(0.16, 0.12, 0.06, 0.92), InkTheme.GOLD, 2, 10, 8))
	iv.add_child(_det_bt_box)

	_det_bt_label = Label.new()
	_det_bt_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	InkTheme.apply_pixel_font(_det_bt_label, 13)
	_det_bt_label.add_theme_color_override("font_color", InkTheme.GOLD)
	_det_bt_box.add_child(_det_bt_label)

	var pre_head := Label.new()
	pre_head.text = "前置脉络"
	InkTheme.apply_pixel_font(pre_head, 12)
	pre_head.add_theme_color_override("font_color", Color(0.68, 0.74, 0.78))
	iv.add_child(pre_head)

	_det_prereq_box = VBoxContainer.new()
	_det_prereq_box.add_theme_constant_override("separation", 4)
	iv.add_child(_det_prereq_box)

	var isp := Control.new()
	isp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	iv.add_child(isp)

	var tip := Label.new()
	tip.text = "悬停查看脉络详情；点击可点亮节点或按 Enter 直接投入悟道点。"
	tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	InkTheme.apply_pixel_font(tip, 12)
	tip.add_theme_color_override("font_color", Color(0.60, 0.66, 0.72))
	iv.add_child(tip)

	_invest_btn = Button.new()
	_invest_btn.custom_minimum_size = Vector2(0, 42)
	InkTheme.style_button(_invest_btn, true)
	_invest_btn.pressed.connect(func() -> void:
		if _tree != null and _tree.can_spend_on(_selected_id):
			node_invest_requested.emit(_selected_id)
	)
	iv.add_child(_invest_btn)

	_vital_btn = Button.new()
	_vital_btn.text = "全脉圆满 · 调息固本 (+30气血 / +6%伤)"
	_vital_btn.visible = false
	_vital_btn.custom_minimum_size = Vector2(0, 38)
	InkTheme.style_button(_vital_btn, true)
	_vital_btn.pressed.connect(func() -> void: vital_fallback_requested.emit())
	iv.add_child(_vital_btn)


func _node_center_pos(nd: Dictionary) -> Vector2:
	# Maps normalized 20MTD coordinates (x in 0..6, y in 0..3) cleanly inside ~770x505 canvas
	var p: Array = nd.get("pos", [0.0, 0.0]) as Array
	var gx := float(p[0]) if p.size() >= 1 else 0.0
	var gy := float(p[1]) if p.size() >= 2 else 0.0
	var base_x := 22.0 + gx * 121.0
	var base_y := 74.0 + gy * 124.0
	return Vector2(base_x, base_y)


func _tile_size_for(nd: Dictionary) -> Vector2:
	return Vector2(SYN_W, SYN_H) if str(nd.get("kind", "")) == "synergy" else Vector2(TILE_W, TILE_H)


func _rebuild_graph_nodes() -> void:
	for child in _graph_canvas.get_children():
		child.queue_free()
	_node_buttons.clear()
	if _tree == null:
		return

	# Branch headers centered over each 1->2->1 diamond school
	for br in _tree.branches:
		var col_x := float(br.get("col_x", 1.0))
		var cx := 22.0 + col_x * 121.0
		var bl := Label.new()
		bl.text = str(br.get("label", ""))
		bl.position = Vector2(cx - 72.0, 8.0)
		bl.custom_minimum_size = Vector2(144.0, 22.0)
		bl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		InkTheme.apply_pixel_font(bl, 13)
		var bhex := str(br.get("color", "#E6B85C"))
		bl.add_theme_color_override("font_color", Color.html(bhex) if Color.html_is_valid(bhex) else InkTheme.GOLD)
		_graph_canvas.add_child(bl)

	# Synergy section banner
	var syn_lbl := Label.new()
	syn_lbl.text = "── 跨脉融合秘传 ──"
	syn_lbl.position = Vector2(22.0 + 3.0 * 121.0 - 95.0, 386.0)
	syn_lbl.custom_minimum_size = Vector2(190.0, 20.0)
	syn_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	InkTheme.apply_pixel_font(syn_lbl, 11)
	syn_lbl.add_theme_color_override("font_color", Color(0.95, 0.74, 0.34, 0.85))
	_graph_canvas.add_child(syn_lbl)

	for nid in _tree.node_order:
		var info := _tree.get_node_display(nid)
		var nd: Dictionary = _tree.nodes[nid] as Dictionary
		var center := _node_center_pos(nd)
		var tsz := _tile_size_for(nd)
		var btn := _make_node_button(nid, info, tsz)
		btn.position = center - tsz * 0.5
		btn.size = tsz
		_graph_canvas.add_child(btn)
		_node_buttons[nid] = btn


func _make_node_button(nid: String, info: Dictionary, tsz: Vector2) -> Button:
	var btn := Button.new()
	btn.focus_mode = Control.FOCUS_NONE
	btn.clip_contents = true
	var rank := int(info["rank"])
	var max_r := int(info["max_rank"])
	var maxed := bool(info["maxed"])
	var can_spend := bool(info["can_spend"])
	var unlocked := bool(info["prereqs_met"])
	var is_sel := (nid == _selected_id)
	var kind := str(info["kind"])
	var is_ult := kind == "ultimate"
	var is_syn := kind == "synergy"
	var accent := Color.html(str(info["accent"])) if Color.html_is_valid(str(info["accent"])) else InkTheme.GOLD

	var bg := Color(0.055, 0.075, 0.105, 0.94)
	var border := Color(0.26, 0.31, 0.37, 0.72)
	var bw := 2
	if maxed:
		bg = Color(0.16, 0.15, 0.09, 0.97)
		border = InkTheme.GOLD
		bw = 2
	elif can_spend:
		bg = Color(0.17, 0.13, 0.06, 0.98) if (is_syn or is_ult) else Color(0.09, 0.16, 0.17, 0.98)
		border = InkTheme.GOLD if (is_syn or is_ult) else accent.lightened(0.20)
		bw = 2
	elif rank > 0:
		bg = Color(0.08, 0.12, 0.15, 0.96)
		border = accent
		bw = 2
	elif not unlocked:
		bg = Color(0.042, 0.052, 0.070, 0.88)
		border = Color(0.20, 0.23, 0.28, 0.52)

	if is_sel:
		border = Color(1.0, 0.94, 0.66, 1.0)
		bw = 3

	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(bw)
	var cr := 10 if is_syn else (7 if is_ult else 4)
	sb.corner_radius_top_left = cr
	sb.corner_radius_top_right = cr
	sb.corner_radius_bottom_left = cr
	sb.corner_radius_bottom_right = cr
	sb.content_margin_left = 4
	sb.content_margin_right = 4
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4
	btn.add_theme_stylebox_override("normal", sb)
	var hsb := sb.duplicate() as StyleBoxFlat
	hsb.bg_color = bg.lightened(0.09)
	btn.add_theme_stylebox_override("hover", hsb)
	btn.add_theme_stylebox_override("pressed", hsb)

	var v := VBoxContainer.new()
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_theme_constant_override("separation", 2)
	btn.add_child(v)

	# Centered Glyph Crest (iconic 20MTD tile focus!)
	var glyph_lbl := Label.new()
	glyph_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	glyph_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	glyph_lbl.text = str(info.get("glyph", "武"))
	InkTheme.apply_title_font(glyph_lbl, 22 if not is_syn else 20)
	var gcol := InkTheme.GOLD if (maxed or is_syn or bool(info["next_is_breakthrough"])) else (accent.lightened(0.15) if (unlocked or rank > 0) else Color(0.40, 0.45, 0.52))
	glyph_lbl.add_theme_color_override("font_color", gcol)
	v.add_child(glyph_lbl)

	# Centered concise node name
	var name_lbl := Label.new()
	name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_lbl.text = str(info["name"]).replace("融合 · ", "")
	name_lbl.clip_text = true
	name_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	InkTheme.apply_pixel_font(name_lbl, 11)
	name_lbl.add_theme_color_override("font_color", InkTheme.PAPER if (unlocked or rank > 0) else Color(0.50, 0.55, 0.62))
	v.add_child(name_lbl)

	# Visual Rank Pips row (■ ■ □ □ □)
	var pip_row := HBoxContainer.new()
	pip_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pip_row.alignment = BoxContainer.ALIGNMENT_CENTER
	pip_row.add_theme_constant_override("separation", 3)
	v.add_child(pip_row)
	for i in max_r:
		var pip := ColorRect.new()
		pip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pip.custom_minimum_size = Vector2(9.0 if max_r <= 3 else 7.0, 4.0)
		if i < rank:
			pip.color = InkTheme.GOLD if (maxed or is_syn or is_ult) else accent
		elif i == rank and can_spend:
			pip.color = Color(0.95, 0.88, 0.55, 0.62)
		else:
			pip.color = Color(0.22, 0.26, 0.32, 0.85)
		pip_row.add_child(pip)

	# Hover immediately inspects (20MTD snappy feel); click invests directly if spendable!
	btn.mouse_entered.connect(func() -> void:
		if _selected_id != nid:
			_selected_id = nid
			_refresh_inspector()
			_graph_canvas.queue_redraw()
	)
	btn.pressed.connect(func() -> void:
		if _tree != null and _tree.can_spend_on(nid):
			_selected_id = nid
			node_invest_requested.emit(nid)
		else:
			_selected_id = nid
			refresh()
	)
	return btn


func _refresh_inspector() -> void:
	if _tree == null or _selected_id == "":
		return
	var info := _tree.get_node_display(_selected_id)
	if info.is_empty():
		return
	var accent := Color.html(str(info["accent"])) if Color.html_is_valid(str(info["accent"])) else InkTheme.GOLD
	_det_tag.text = str(info["tag"])
	_det_tag.add_theme_color_override("font_color", accent)
	_det_title.text = str(info["name"])
	_det_rank.text = "当前境界：Lv.%d / %d%s" % [int(info["rank"]), int(info["max_rank"]), "（圆满）" if bool(info["maxed"]) else ""]
	_det_desc.text = str(info["base_desc"])

	var bt_note := str(info["breakthrough_note"])
	_det_bt_box.visible = (bt_note != "")
	if _det_bt_box.visible:
		_det_bt_label.text = "下阶破境 · " + bt_note

	for c in _det_prereq_box.get_children():
		c.queue_free()
	var prereqs: Array = info.get("prereqs", []) as Array
	if prereqs.is_empty():
		var l := Label.new()
		l.text = "✓ 脉络起手（可直接修习）"
		InkTheme.apply_pixel_font(l, 12)
		l.add_theme_color_override("font_color", Color(0.50, 0.86, 0.68))
		_det_prereq_box.add_child(l)
	else:
		for pr in prereqs:
			var pd := pr as Dictionary
			var met := bool(pd.get("met", false))
			var l := Label.new()
			l.text = "%s %s" % ["✓" if met else "✗ 需", str(pd.get("label", ""))]
			InkTheme.apply_pixel_font(l, 12)
			l.add_theme_color_override("font_color", Color(0.50, 0.86, 0.68) if met else Color(0.90, 0.44, 0.40))
			_det_prereq_box.add_child(l)

	var can_spend := bool(info["can_spend"])
	_invest_btn.disabled = not can_spend
	if bool(info["maxed"]):
		_invest_btn.text = "此节点已圆满"
	elif not bool(info["prereqs_met"]):
		_invest_btn.text = "前置脉络未通"
	elif _tree.skill_points <= 0:
		_invest_btn.text = "无可用悟道点"
	else:
		_invest_btn.text = "投入悟道点 (+1)"

	_vital_btn.visible = (_tree.skill_points > 0 and not _tree.has_any_investable())


func _draw_graph_edges(canvas: Control) -> void:
	if _tree == null:
		return

	# Soft vertical branch backplates behind the 3 diamond schools
	for br in _tree.branches:
		var cx := 22.0 + float(br.get("col_x", 1.0)) * 121.0
		var bhex := str(br.get("color", "#73C2AB"))
		var bc := Color.html(bhex) if Color.html_is_valid(bhex) else InkTheme.GOLD
		canvas.draw_rect(Rect2(cx - 114.0, 32.0, 228.0, 336.0), Color(bc.r, bc.g, bc.b, 0.045), true)
		canvas.draw_rect(Rect2(cx - 114.0, 32.0, 228.0, 336.0), Color(bc.r, bc.g, bc.b, 0.14), false, 1.0)

	# Draw clean diagonal diamond & cross-branch synergy edges
	for nid in _tree.node_order:
		var nd: Dictionary = _tree.nodes[nid] as Dictionary
		var dst := _node_center_pos(nd)
		var is_syn := str(nd.get("kind", "")) == "synergy"
		var reqs: Variant = nd.get("requires", [])
		if not (reqs is Array):
			continue
		for r in reqs:
			if not (r is Dictionary):
				continue
			var src_id := str((r as Dictionary).get("node", ""))
			if not _tree.nodes.has(src_id):
				continue
			var min_r := int((r as Dictionary).get("min_rank", 1))
			var src := _node_center_pos(_tree.nodes[src_id] as Dictionary)
			var met := _tree.get_rank(src_id) >= min_r
			var both_active := met and _tree.get_rank(nid) > 0
			var col: Color
			if both_active:
				col = InkTheme.GOLD
			elif met:
				col = Color(0.95, 0.74, 0.34, 0.90) if is_syn else Color(0.45, 0.84, 0.72, 0.88)
			else:
				col = Color(0.55, 0.44, 0.24, 0.36) if is_syn else Color(0.28, 0.34, 0.40, 0.50)
			var width := 3.2 if both_active else (2.2 if met else 1.5)
			canvas.draw_line(src, dst, col, width, true)


class _TreeGraphCanvas extends Control:
	var owner_overlay: SkillTreeOverlay = null

	func _draw() -> void:
		if owner_overlay != null:
			owner_overlay._draw_graph_edges(self)
