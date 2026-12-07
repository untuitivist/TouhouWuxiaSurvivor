class_name CharacterSelectOverlay
extends Control

## Pre-run character selection overlay ("入阵试剑": 魂魄妖梦 / 博丽灵梦).
## Emits start_requested(character_id) for seamless transition into Stage 1 Battle scene.

signal closed
signal start_requested(character_id: String)

const ROSTER: Array[Dictionary] = [
	{
		"id": "youmu",
		"name": "魂魄妖梦",
		"title": "白玉剑宗 · 双剑客",
		"accent": Color(0.45, 0.76, 0.67, 1.0),
		"portrait": "res://assets/portraits/youmu_portrait.png",
		"style": "近中程劈弹 / 疾风居合",
		"skills": "楼观斩（劈弹生剑意） · 白楼居合 · 半灵协同",
		"rival": "关底名宿：博丽灵梦",
	},
	{
		"id": "reimu",
		"name": "博丽灵梦",
		"title": "博丽古观 · 守山巫女",
		"accent": Color(0.81, 0.25, 0.22, 1.0),
		"portrait": "res://assets/portraits/reimu_portrait.png",
		"style": "游斗控场 / 阵法化劲",
		"skills": "灵札飞渡 · 阴阳双玉（化劲消弹） · 封魔结界",
		"rival": "关底名宿：魂魄妖梦",
	},
]

var _selected_idx: int = 0
var _card_buttons: Array[Button] = []
var _start_btn: Button
var _notice_label: Label


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	process_mode = Node.PROCESS_MODE_ALWAYS
	theme = InkTheme.build_theme()
	visible = false
	_build_shell()


func open_select() -> void:
	visible = true
	_notice_label.text = ""
	_refresh_selection()
	_start_btn.call_deferred("grab_focus")


func close_select() -> void:
	visible = false
	closed.emit()


func show_stage_notice(msg: String) -> void:
	_notice_label.text = msg


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventJoypadButton:
		var jb := event as InputEventJoypadButton
		if jb.pressed and jb.button_index == JOY_BUTTON_B:
			close_select()
			get_viewport().set_input_as_handled()
			return
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_ESCAPE:
		close_select()
		get_viewport().set_input_as_handled()


func _build_shell() -> void:
	var backdrop := ColorRect.new()
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	backdrop.color = Color(0.02, 0.03, 0.04, 0.84)
	add_child(backdrop)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(860, 0)
	panel.add_theme_stylebox_override("panel", InkTheme.make_panel(InkTheme.BG_INK, InkTheme.BORDER_PAPER, 8, 28, 22))
	center.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 18)
	panel.add_child(vbox)

	var header := HBoxContainer.new()
	vbox.add_child(header)

	var title := Label.new()
	title.text = "入阵试剑"
	title.add_theme_font_size_override("font_size", 26)
	title.add_theme_color_override("font_color", InkTheme.PAPER)
	header.add_child(title)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(spacer)

	var close_btn := Button.new()
	close_btn.text = "返回 (Esc)"
	InkTheme.style_button(close_btn, true)
	close_btn.pressed.connect(close_select)
	header.add_child(close_btn)

	var cards_row := HBoxContainer.new()
	cards_row.add_theme_constant_override("separation", 16)
	vbox.add_child(cards_row)

	_card_buttons.clear()
	for i in ROSTER.size():
		var c: Dictionary = ROSTER[i]
		var card_panel := PanelContainer.new()
		card_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card_panel.add_theme_stylebox_override("panel", InkTheme.make_panel(InkTheme.CARD_INK, c["accent"], 6, 18, 16))
		cards_row.add_child(card_panel)

		var cv := VBoxContainer.new()
		cv.add_theme_constant_override("separation", 10)
		card_panel.add_child(cv)

		# Portrait / Key-art slot (auto-loads assets/portraits/<id>_portrait.png when present)
		cv.add_child(_build_portrait_slot(c))

		var name_lbl := Label.new()
		name_lbl.text = "%s  ·  %s" % [c["name"], c["title"]]
		name_lbl.add_theme_font_size_override("font_size", 20)
		name_lbl.add_theme_color_override("font_color", InkTheme.PAPER)
		cv.add_child(name_lbl)

		var style_lbl := Label.new()
		style_lbl.text = c["style"]
		style_lbl.add_theme_font_size_override("font_size", 15)
		style_lbl.add_theme_color_override("font_color", c["accent"])
		cv.add_child(style_lbl)

		var skills_lbl := Label.new()
		skills_lbl.text = c["skills"]
		skills_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		skills_lbl.add_theme_font_size_override("font_size", 14)
		skills_lbl.add_theme_color_override("font_color", InkTheme.PAPER)
		cv.add_child(skills_lbl)

		var rival_lbl := Label.new()
		rival_lbl.text = c["rival"]
		rival_lbl.add_theme_font_size_override("font_size", 13)
		rival_lbl.add_theme_color_override("font_color", InkTheme.MUTED)
		cv.add_child(rival_lbl)

		var pick_btn := Button.new()
		pick_btn.text = "择此身入阵"
		pick_btn.pressed.connect(func() -> void:
			_selected_idx = i
			_notice_label.text = ""
			_refresh_selection()
		)
		cv.add_child(pick_btn)
		_card_buttons.append(pick_btn)

	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 14)
	vbox.add_child(footer)

	_notice_label = Label.new()
	_notice_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_notice_label.add_theme_font_size_override("font_size", 14)
	_notice_label.add_theme_color_override("font_color", InkTheme.GOLD)
	footer.add_child(_notice_label)

	_start_btn = Button.new()
	_start_btn.custom_minimum_size = Vector2(180, 44)
	InkTheme.style_button(_start_btn, true)
	_start_btn.pressed.connect(func() -> void:
		start_requested.emit(ROSTER[_selected_idx]["id"])
	)
	footer.add_child(_start_btn)


func _build_portrait_slot(c: Dictionary) -> Control:
	var frame := PanelContainer.new()
	frame.custom_minimum_size = Vector2(0, 210)
	frame.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var accent: Color = c["accent"]
	frame.add_theme_stylebox_override("panel", InkTheme.make_pixel_box("card_lacquer.png", 8, 6, 6))

	var path: String = c["portrait"]
	if ResourceLoader.exists(path):
		var tex := TextureRect.new()
		tex.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		tex.texture = load(path) as Texture2D
		frame.add_child(tex)
		return frame

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	frame.add_child(center)

	var ph_box := VBoxContainer.new()
	ph_box.alignment = BoxContainer.ALIGNMENT_CENTER
	ph_box.add_theme_constant_override("separation", 6)
	center.add_child(ph_box)

	var tag := Label.new()
	tag.text = "[ %s · 立绘占位 ]" % c["name"]
	tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tag.add_theme_font_size_override("font_size", 16)
	tag.add_theme_color_override("font_color", Color(accent, 0.9))
	ph_box.add_child(tag)

	var spec := Label.new()
	spec.text = "%s\n建议尺寸 640×420 或 512×640 PNG" % path.replace("res://", "")
	spec.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	spec.add_theme_font_size_override("font_size", 12)
	spec.add_theme_color_override("font_color", InkTheme.MUTED)
	ph_box.add_child(spec)
	return frame


func _refresh_selection() -> void:
	for i in _card_buttons.size():
		var picked := (i == _selected_idx)
		_card_buttons[i].text = "已选定" if picked else "择此身入阵"
		InkTheme.style_button(_card_buttons[i], false, picked)
	_start_btn.text = "以%s踏入夜境" % ROSTER[_selected_idx]["name"]
