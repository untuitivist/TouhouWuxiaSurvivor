class_name CharacterSelectOverlay
extends Control

## Direction-C Full-Screen Theatrical Stage Character Select ("入阵试剑").
## Zero side-by-side SaaS boxes:
## - Left stage: full-height break-out TH10.5 portrait + live animated TH10.5 pixel idle sprite
## - Right stage: frameless calligraphy nameplate, vermilion rule, and 3 canonical TH10.5 pixel skill cards
## - Bottom bar: lacquered bamboo nameplate slips to switch characters + launch button.

signal closed
signal start_requested(character_id: String)

const IDLE_META_PATH := "res://assets/sprites/idle_meta.json"
const IDLE_FPS := 8.0

const ROSTER: Array[Dictionary] = [
	{
		"id": "youmu",
		"name": "魂魄妖梦",
		"sect": "白玉剑宗 · 双剑客",
		"seal_word": "剑",
		"accent": Color(0.45, 0.78, 0.68, 1.0),
		"portrait": "res://assets/portraits/youmu_select.png",
		"idle_strip": "res://assets/sprites/heroes/youmu_idle.png",
		"style": "近中程劈弹  ·  疾风居合",
		"quote": "「楼观可斩形、斩气，亦可斩漫天暗器。」",
		"skills": [
			{"name": "楼观斩", "tag": "劈弹生剑意", "icon": "res://assets/codex/tech_youmu_louguan.png"},
			{"name": "白楼居合", "tag": "拔刀墨剑痕", "icon": "res://assets/codex/tech_youmu_hakurou.png"},
			{"name": "半灵协同", "tag": "双影合击斩", "icon": "res://assets/codex/tech_youmu_myon.png"},
		],
		"rival": "关底守关名宿：博丽灵梦",
	},
	{
		"id": "reimu",
		"name": "博丽灵梦",
		"sect": "博丽古观 · 守山巫女",
		"seal_word": "札",
		"accent": Color(0.86, 0.30, 0.26, 1.0),
		"portrait": "res://assets/portraits/reimu_select.png",
		"idle_strip": "res://assets/sprites/heroes/reimu_idle.png",
		"style": "游斗控场  ·  阵法化劲",
		"quote": "「规矩乱了，便该下山以御札结界收拾干净。」",
		"skills": [
			{"name": "灵札飞渡", "tag": "高频追魂札", "icon": "res://assets/codex/tech_reimu_ofuda.png"},
			{"name": "阴阳双玉", "tag": "化劲消弹震", "icon": "res://assets/codex/tech_reimu_yinyang.png"},
			{"name": "封魔结界", "tag": "缓弹擦弹池", "icon": "res://assets/codex/tech_reimu_barrier.png"},
		],
		"rival": "关底守关名宿：魂魄妖梦",
	},
]

var _selected_idx: int = 0
var _idle_meta: Dictionary = {}
var _idle_atlas: AtlasTexture = null
var _idle_frames: int = 1
var _idle_fw: int = 100
var _idle_fh: int = 100
var _idle_timer: float = 0.0
var _idle_frame_idx: int = 0

var _stage_glow: ColorRect
var _portrait_rect: TextureRect
var _sprite_rect: TextureRect
var _name_label: Label
var _sect_label: Label
var _style_label: Label
var _quote_label: Label
var _rival_label: Label
var _accent_rule: ColorRect
var _skills_row: HBoxContainer
var _notice_label: Label
var _slip_buttons: Array[Button] = []
var _start_btn: Button


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	process_mode = Node.PROCESS_MODE_ALWAYS
	theme = InkTheme.build_theme()
	visible = false
	_load_idle_meta()
	_build_stage()


func _process(delta: float) -> void:
	if not visible or _idle_atlas == null or _idle_frames <= 1:
		return
	_idle_timer += delta
	var step := 1.0 / IDLE_FPS
	if _idle_timer >= step:
		_idle_timer -= step
		_idle_frame_idx = (_idle_frame_idx + 1) % _idle_frames
		_idle_atlas.region = Rect2(_idle_frame_idx * _idle_fw, 0, _idle_fw, _idle_fh)


func open_select() -> void:
	visible = true
	_notice_label.text = ""
	_refresh_stage()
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
		if jb.pressed:
			if jb.button_index == JOY_BUTTON_B:
				close_select()
				get_viewport().set_input_as_handled()
				return
			if jb.button_index == JOY_BUTTON_LEFT_SHOULDER:
				_switch_character(-1)
				get_viewport().set_input_as_handled()
				return
			if jb.button_index == JOY_BUTTON_RIGHT_SHOULDER:
				_switch_character(1)
				get_viewport().set_input_as_handled()
				return
	if event is InputEventKey:
		var ke := event as InputEventKey
		if ke.pressed and not ke.echo:
			if ke.physical_keycode == KEY_ESCAPE:
				close_select()
				get_viewport().set_input_as_handled()
			elif ke.physical_keycode == KEY_LEFT or ke.physical_keycode == KEY_A:
				_switch_character(-1)
				get_viewport().set_input_as_handled()
			elif ke.physical_keycode == KEY_RIGHT or ke.physical_keycode == KEY_D:
				_switch_character(1)
				get_viewport().set_input_as_handled()


func _switch_character(delta: int) -> void:
	_selected_idx = posmod(_selected_idx + delta, ROSTER.size())
	_notice_label.text = ""
	_refresh_stage()


func _load_idle_meta() -> void:
	if not FileAccess.file_exists(IDLE_META_PATH):
		return
	var f := FileAccess.open(IDLE_META_PATH, FileAccess.READ)
	if f == null:
		return
	var json := JSON.new()
	if json.parse(f.get_as_text()) == OK and json.data is Dictionary:
		_idle_meta = json.data
	f.close()


func _build_stage() -> void:
	# Deep sumi-e night curtain over the title landscape (keeps subtle mood, zero modal box!)
	var backdrop := ColorRect.new()
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	backdrop.color = Color(0.032, 0.038, 0.052, 0.90)
	add_child(backdrop)

	# Subtle colored diagonal ink aura band behind character portrait on left half
	_stage_glow = ColorRect.new()
	_stage_glow.anchor_left = 0.0
	_stage_glow.anchor_right = 0.52
	_stage_glow.anchor_top = 0.0
	_stage_glow.anchor_bottom = 1.0
	_stage_glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage_glow.color = Color(0.10, 0.18, 0.16, 0.28)
	add_child(_stage_glow)

	# Full-screen margined theatrical stage
	var outer := MarginContainer.new()
	outer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	outer.add_theme_constant_override("margin_left", 64)
	outer.add_theme_constant_override("margin_right", 64)
	outer.add_theme_constant_override("margin_top", 32)
	outer.add_theme_constant_override("margin_bottom", 30)
	add_child(outer)

	var root_v := VBoxContainer.new()
	root_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root_v.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root_v.add_theme_constant_override("separation", 14)
	outer.add_child(root_v)

	# Top header bar (frameless calligraphy title + frameless back)
	var header := HBoxContainer.new()
	root_v.add_child(header)

	var title_box := HBoxContainer.new()
	title_box.add_theme_constant_override("separation", 16)
	header.add_child(title_box)

	var title_lbl := Label.new()
	title_lbl.text = "入阵试剑"
	InkTheme.apply_title_font(title_lbl, 44)
	title_lbl.add_theme_color_override("font_color", InkTheme.PAPER)
	title_lbl.add_theme_color_override("font_outline_color", Color(0.02, 0.03, 0.05, 1.0))
	title_lbl.add_theme_constant_override("outline_size", 4)
	title_box.add_child(title_lbl)

	var sub_hdr := Label.new()
	sub_hdr.text = "择一人踏入古夜江湖"
	sub_hdr.size_flags_vertical = Control.SIZE_SHRINK_END
	InkTheme.apply_pixel_font(sub_hdr, 16)
	sub_hdr.add_theme_color_override("font_color", Color(0.70, 0.66, 0.58, 0.88))
	title_box.add_child(sub_hdr)

	var h_spacer := Control.new()
	h_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(h_spacer)

	var back_btn := Button.new()
	back_btn.text = "返回 (Esc)"
	InkTheme.apply_pixel_font(back_btn, 16)
	InkTheme.style_frameless_menu_button(back_btn, false)
	back_btn.pressed.connect(close_select)
	header.add_child(back_btn)

	# Center stage: Left portrait + animated pixel sprite | Right frameless dossier
	var stage_row := HBoxContainer.new()
	stage_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stage_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stage_row.add_theme_constant_override("separation", 32)
	root_v.add_child(stage_row)

	# Left showcase area (break-out portrait + living TH10.5 idle pixel sprite)
	var showcase := Control.new()
	showcase.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	showcase.size_flags_vertical = Control.SIZE_EXPAND_FILL
	showcase.size_flags_stretch_ratio = 1.05
	stage_row.add_child(showcase)

	_portrait_rect = TextureRect.new()
	_portrait_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_portrait_rect.offset_left = -8
	_portrait_rect.offset_top = -4
	_portrait_rect.offset_right = 8
	_portrait_rect.offset_bottom = 8
	_portrait_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_portrait_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_portrait_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	showcase.add_child(_portrait_rect)

	# Live animated TH10.5 pixel idle sprite standing beside the portrait (no redundant caption)
	var sprite_pedestal := VBoxContainer.new()
	sprite_pedestal.anchor_left = 0.64
	sprite_pedestal.anchor_right = 0.98
	sprite_pedestal.anchor_top = 0.56
	sprite_pedestal.anchor_bottom = 0.98
	sprite_pedestal.alignment = BoxContainer.ALIGNMENT_END
	showcase.add_child(sprite_pedestal)

	_sprite_rect = TextureRect.new()
	_sprite_rect.custom_minimum_size = Vector2(210, 180)
	_sprite_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_sprite_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_sprite_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	sprite_pedestal.add_child(_sprite_rect)

	# Right frameless dossier column
	var right_col := VBoxContainer.new()
	right_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_col.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	right_col.size_flags_stretch_ratio = 0.95
	right_col.add_theme_constant_override("separation", 14)
	stage_row.add_child(right_col)

	_sect_label = Label.new()
	InkTheme.apply_pixel_font(_sect_label, 16)
	right_col.add_child(_sect_label)

	_name_label = Label.new()
	InkTheme.apply_title_font(_name_label, 62)
	_name_label.add_theme_color_override("font_color", InkTheme.PAPER)
	_name_label.add_theme_color_override("font_outline_color", Color(0.02, 0.03, 0.05, 1.0))
	_name_label.add_theme_constant_override("outline_size", 5)
	right_col.add_child(_name_label)

	_accent_rule = ColorRect.new()
	_accent_rule.custom_minimum_size = Vector2(360, 2)
	_accent_rule.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	right_col.add_child(_accent_rule)

	_style_label = Label.new()
	InkTheme.apply_pixel_font(_style_label, 16)
	_style_label.add_theme_color_override("font_color", InkTheme.GOLD)
	right_col.add_child(_style_label)

	_quote_label = Label.new()
	_quote_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	InkTheme.apply_pixel_font(_quote_label, 16)
	_quote_label.add_theme_color_override("font_color", Color(0.86, 0.83, 0.77, 0.92))
	right_col.add_child(_quote_label)

	# Three canonical TH10.5 pixel skill cards (compact horizontal showcase, zero heavy outer card!)
	var skill_hdr := Label.new()
	skill_hdr.text = "初始三招"
	InkTheme.apply_pixel_font(skill_hdr, 12)
	skill_hdr.add_theme_color_override("font_color", Color(0.68, 0.65, 0.60, 0.9))
	right_col.add_child(skill_hdr)

	_skills_row = HBoxContainer.new()
	_skills_row.add_theme_constant_override("separation", 18)
	right_col.add_child(_skills_row)

	_rival_label = Label.new()
	InkTheme.apply_pixel_font(_rival_label, 12)
	_rival_label.add_theme_color_override("font_color", Color(0.84, 0.50, 0.45, 0.92))
	right_col.add_child(_rival_label)

	_notice_label = Label.new()
	InkTheme.apply_pixel_font(_notice_label, 16)
	_notice_label.add_theme_color_override("font_color", InkTheme.GOLD)
	right_col.add_child(_notice_label)

	# Bottom bar: bamboo character switcher slips on left | launch seal button on right
	var bottom_row := HBoxContainer.new()
	bottom_row.add_theme_constant_override("separation", 14)
	root_v.add_child(bottom_row)

	var slip_label := Label.new()
	slip_label.text = "择侠："
	slip_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	InkTheme.apply_pixel_font(slip_label, 16)
	slip_label.add_theme_color_override("font_color", InkTheme.MUTED)
	bottom_row.add_child(slip_label)

	_slip_buttons.clear()
	for i in ROSTER.size():
		var c: Dictionary = ROSTER[i]
		var slip := Button.new()
		slip.text = "%s · %s" % [str(c["seal_word"]), str(c["name"])]
		slip.custom_minimum_size = Vector2(168, 42)
		InkTheme.apply_pixel_font(slip, 16)
		slip.pressed.connect(func() -> void:
			_selected_idx = i
			_notice_label.text = ""
			_refresh_stage()
		)
		bottom_row.add_child(slip)
		_slip_buttons.append(slip)

	var b_spacer := Control.new()
	b_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bottom_row.add_child(b_spacer)

	_start_btn = Button.new()
	_start_btn.custom_minimum_size = Vector2(228, 48)
	InkTheme.apply_pixel_font(_start_btn, 16)
	InkTheme.style_button(_start_btn, true)
	_start_btn.pressed.connect(func() -> void:
		start_requested.emit(str(ROSTER[_selected_idx]["id"]))
	)
	bottom_row.add_child(_start_btn)


func _refresh_stage() -> void:
	var c: Dictionary = ROSTER[_selected_idx]
	var accent: Color = c["accent"]

	_stage_glow.color = Color(accent.r * 0.22, accent.g * 0.22, accent.b * 0.22, 0.24)
	_accent_rule.color = Color(accent, 0.85)
	_sect_label.text = str(c["sect"])
	_sect_label.add_theme_color_override("font_color", accent)
	_name_label.text = str(c["name"])
	_style_label.text = str(c["style"])
	_quote_label.text = str(c["quote"])
	_rival_label.text = str(c["rival"])
	_start_btn.text = "以%s踏入夜境" % str(c["name"])

	# Load break-out TH10.5 portrait
	var portrait_path := str(c["portrait"])
	if ResourceLoader.exists(portrait_path):
		_portrait_rect.texture = load(portrait_path) as Texture2D
	else:
		_portrait_rect.texture = null

	# Setup live animated TH10.5 pixel idle sprite
	_setup_idle_sprite(str(c["id"]), str(c["idle_strip"]))

	# Rebuild 3 skill cards
	for child in _skills_row.get_children():
		child.queue_free()
	var skills: Variant = c.get("skills", [])
	if skills is Array:
		for sk in skills:
			if not (sk is Dictionary):
				continue
			var sv := VBoxContainer.new()
			sv.custom_minimum_size = Vector2(134, 0)
			sv.add_theme_constant_override("separation", 5)
			_skills_row.add_child(sv)

			var icon_box := HBoxContainer.new()
			icon_box.add_theme_constant_override("separation", 10)
			sv.add_child(icon_box)

			var ipath := str(sk.get("icon", ""))
			if ipath != "" and ResourceLoader.exists(ipath):
				var itr := TextureRect.new()
				itr.custom_minimum_size = Vector2(46, 68)
				itr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
				itr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
				itr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
				itr.texture = load(ipath) as Texture2D
				icon_box.add_child(itr)

			var txt_v := VBoxContainer.new()
			txt_v.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			txt_v.add_theme_constant_override("separation", 4)
			icon_box.add_child(txt_v)

			var sn := Label.new()
			sn.text = str(sk.get("name", ""))
			InkTheme.apply_pixel_font(sn, 16)
			sn.add_theme_color_override("font_color", InkTheme.PAPER)
			txt_v.add_child(sn)

			var st := Label.new()
			st.text = str(sk.get("tag", ""))
			InkTheme.apply_pixel_font(st, 12)
			st.add_theme_color_override("font_color", accent)
			txt_v.add_child(st)

	# Refresh bottom bamboo slips
	for i in _slip_buttons.size():
		InkTheme.style_bamboo_slip(_slip_buttons[i], i == _selected_idx)


func _setup_idle_sprite(cid: String, strip_path: String) -> void:
	_idle_atlas = null
	_idle_timer = 0.0
	_idle_frame_idx = 0
	if not ResourceLoader.exists(strip_path):
		_sprite_rect.texture = null
		return
	var strip_tex := load(strip_path) as Texture2D
	if strip_tex == null:
		_sprite_rect.texture = null
		return
	var meta_path := "res://assets/sprites/heroes/%s_meta.json" % cid
	var info: Dictionary = {}
	if FileAccess.file_exists(meta_path):
		var mf := FileAccess.open(meta_path, FileAccess.READ)
		if mf != null:
			var j := JSON.new()
			if j.parse(mf.get_as_text()) == OK and j.data is Dictionary:
				info = ((j.data as Dictionary).get("idle", {}) as Dictionary)
			mf.close()
	_idle_frames = maxi(1, int(info.get("frames", 1)))
	_idle_fw = maxi(1, int(info.get("frame_w", strip_tex.get_width())))
	_idle_fh = maxi(1, int(info.get("frame_h", strip_tex.get_height())))
	_idle_atlas = AtlasTexture.new()
	_idle_atlas.atlas = strip_tex
	_idle_atlas.region = Rect2(0, 0, _idle_fw, _idle_fh)
	_sprite_rect.texture = _idle_atlas
