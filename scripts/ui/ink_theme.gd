class_name InkTheme
extends RefCounted

## Direction-C Hybrid Touhou x Wuxia Theme:
## - Calligraphy brush titles (MaShanZheng OFL) + native crisp pixel CJK body (ChillBitmap 16px & Fusion Pixel 12px OFL)
## - Dark sumi-e frameless brush-wash chrome for Title & Character Select Stage
## - Aged rice-paper thread-bound book chrome for "残卷录" (Codex)
## - Crisp 2x pixel 9-slice lacquer frames for Settings

const PIXEL_DIR := "res://assets/ui/pixel/"
const GUFENG_DIR := "res://assets/ui/gufeng/"

const TITLE_FONT_PATH := "res://assets/fonts/MaShanZheng-Regular.ttf"
const BODY_FONT_PATH := "res://assets/fonts/ChillBitmap_16px.ttf"
const SMALL_FONT_PATH := "res://assets/fonts/fusion-pixel-12px-proportional-zh_hans.ttf"

# Dark Sumi-e Stage palette (Title / Character Select / Settings)
const BG_INK := Color(0.063, 0.086, 0.133, 0.96)
const PANEL_INK := Color(0.082, 0.110, 0.165, 0.96)
const CARD_INK := Color(0.095, 0.125, 0.185, 0.95)
const BORDER_MUTED := Color(0.35, 0.40, 0.48, 0.9)
const BORDER_PAPER := Color(0.83, 0.65, 0.31, 0.95)
const PAPER := Color(0.933, 0.894, 0.824, 1.0)
const MUTED := Color(0.64, 0.69, 0.76, 1.0)
const VERMILION := Color(0.84, 0.30, 0.27, 1.0)
const JADE := Color(0.35, 0.72, 0.62, 1.0)
const GOLD := Color(0.969, 0.878, 0.596, 1.0)

# Aged Xuan Rice-Paper Book palette (Codex)
const BOOK_INK := Color(0.145, 0.114, 0.090, 1.0)
const BOOK_INK_SOFT := Color(0.28, 0.22, 0.17, 1.0)
const BOOK_MUTED := Color(0.45, 0.37, 0.29, 1.0)
const BOOK_VERMILION := Color(0.62, 0.18, 0.15, 1.0)
const BOOK_JADE := Color(0.15, 0.40, 0.34, 1.0)
const BOOK_GOLD_INK := Color(0.56, 0.38, 0.14, 1.0)
const BOOK_RULE := Color(0.62, 0.23, 0.19, 0.55)

static var _tex_cache: Dictionary = {}
static var _title_font: Font = null
static var _body_font: Font = null
static var _small_font: Font = null
static var _fonts_loaded: bool = false


static func _ensure_fonts() -> void:
	if _fonts_loaded:
		return
	_fonts_loaded = true
	if ResourceLoader.exists(TITLE_FONT_PATH):
		var tf := load(TITLE_FONT_PATH) as FontFile
		if tf != null:
			_title_font = tf
	if ResourceLoader.exists(BODY_FONT_PATH):
		var bf := load(BODY_FONT_PATH) as FontFile
		if bf != null:
			bf.antialiasing = TextServer.FONT_ANTIALIASING_NONE
			bf.generate_mipmaps = false
			bf.hinting = TextServer.HINTING_NONE
			bf.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_DISABLED
			_body_font = bf
	if ResourceLoader.exists(SMALL_FONT_PATH):
		var sf := load(SMALL_FONT_PATH) as FontFile
		if sf != null:
			sf.antialiasing = TextServer.FONT_ANTIALIASING_NONE
			sf.generate_mipmaps = false
			sf.hinting = TextServer.HINTING_NONE
			sf.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_DISABLED
			_small_font = sf


static func get_title_font() -> Font:
	_ensure_fonts()
	return _title_font if _title_font != null else _body_font


static func get_body_font() -> Font:
	_ensure_fonts()
	return _body_font if _body_font != null else _small_font


static func get_small_font() -> Font:
	_ensure_fonts()
	return _small_font if _small_font != null else _body_font


static func apply_title_font(ctrl: Control, size: int) -> void:
	var f := get_title_font()
	if f != null:
		ctrl.add_theme_font_override("font", f)
	ctrl.add_theme_font_size_override("font_size", size)


static func apply_pixel_font(ctrl: Control, size: int = 16) -> void:
	var f: Font = get_small_font() if (size <= 12 or size == 24) else get_body_font()
	if f != null:
		ctrl.add_theme_font_override("font", f)
	ctrl.add_theme_font_size_override("font_size", size)


static func get_pixel_texture(filename: String) -> Texture2D:
	return _load_tex_from(PIXEL_DIR + filename)


static func get_gufeng_texture(filename: String) -> Texture2D:
	return _load_tex_from(GUFENG_DIR + filename)


static func _load_tex_from(path: String) -> Texture2D:
	if _tex_cache.has(path):
		return _tex_cache[path] as Texture2D
	if ResourceLoader.exists(path):
		var tex := load(path) as Texture2D
		_tex_cache[path] = tex
		return tex
	return null


static func make_pixel_box(filename: String, margin_px: int = 8, pad_x: int = 16, pad_y: int = 10, modulate: Color = Color.WHITE) -> StyleBox:
	return _make_tex_box(get_pixel_texture(filename), margin_px, pad_x, pad_y, modulate)


static func make_gufeng_box(filename: String, margin_px: int = 8, pad_x: int = 14, pad_y: int = 8, modulate: Color = Color.WHITE) -> StyleBox:
	return _make_tex_box(get_gufeng_texture(filename), margin_px, pad_x, pad_y, modulate)


static func _make_tex_box(tex: Texture2D, margin_px: int, pad_x: int, pad_y: int, modulate: Color) -> StyleBox:
	if tex == null:
		var fb := StyleBoxFlat.new()
		fb.bg_color = PANEL_INK
		fb.border_color = BORDER_PAPER
		fb.set_border_width_all(2)
		fb.content_margin_left = pad_x
		fb.content_margin_right = pad_x
		fb.content_margin_top = pad_y
		fb.content_margin_bottom = pad_y
		return fb

	var sb := StyleBoxTexture.new()
	sb.texture = tex
	sb.texture_margin_left = margin_px
	sb.texture_margin_right = margin_px
	sb.texture_margin_top = margin_px
	sb.texture_margin_bottom = margin_px
	sb.content_margin_left = pad_x
	sb.content_margin_right = pad_x
	sb.content_margin_top = pad_y
	sb.content_margin_bottom = pad_y
	sb.modulate_color = modulate
	return sb


static func make_panel(bg: Color = PANEL_INK, border: Color = BORDER_PAPER, _radius: int = 0, pad_x: int = 20, pad_y: int = 16) -> StyleBox:
	var is_confirm := bg.r > 0.22 and bg.r > bg.b * 1.4
	if is_confirm:
		return make_pixel_box("confirm_banner.png", 8, pad_x, pad_y)
	var is_main_frame := (border == BORDER_PAPER and pad_x >= 20)
	if is_main_frame:
		return make_pixel_box("panel_lacquer.png", 14, pad_x, pad_y)
	return make_pixel_box("card_lacquer.png", 8, pad_x, pad_y)


static func make_seal_panel() -> StyleBox:
	return make_pixel_box("seal_vermilion.png", 6, 12, 6)


static func make_divider(width: float = 260.0) -> Control:
	var tex := get_pixel_texture("divider_px.png")
	if tex != null:
		var tr := TextureRect.new()
		tr.texture = tex
		tr.custom_minimum_size = Vector2(width, 8)
		tr.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		tr.stretch_mode = TextureRect.STRETCH_SCALE
		tr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		return tr
	var line := ColorRect.new()
	line.custom_minimum_size = Vector2(width, 2)
	line.color = BORDER_PAPER
	return line


static func make_book_rule(width: float = 420.0) -> Control:
	var line := ColorRect.new()
	line.custom_minimum_size = Vector2(width, 2)
	line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.color = BOOK_RULE
	return line


static func build_theme() -> Theme:
	var t := Theme.new()
	var body_font := get_body_font()
	if body_font != null:
		t.default_font = body_font
	t.default_font_size = 16

	# Tooltip
	t.set_stylebox("panel", "TooltipPanel", make_pixel_box("tooltip_box.png", 6, 10, 6))
	t.set_color("font_color", "TooltipLabel", PAPER)
	t.set_font_size("font_size", "TooltipLabel", 16)

	# OptionButton PopupMenu
	t.set_stylebox("panel", "PopupMenu", make_pixel_box("panel_lacquer.png", 14, 10, 10))
	t.set_stylebox("hover", "PopupMenu", make_pixel_box("btn_active.png", 8, 10, 6))
	t.set_color("font_color", "PopupMenu", PAPER)
	t.set_color("font_hover_color", "PopupMenu", Color.WHITE)

	# HSlider
	t.set_stylebox("slider", "HSlider", make_pixel_box("slider_track.png", 4, 0, 5))
	t.set_stylebox("grabber_area", "HSlider", make_pixel_box("slider_fill.png", 4, 0, 5))
	t.set_stylebox("grabber_area_highlight", "HSlider", make_pixel_box("slider_fill_hl.png", 4, 0, 5))
	var grab := get_pixel_texture("slider_grabber.png")
	var grab_hl := get_pixel_texture("slider_grabber_hl.png")
	if grab != null:
		t.set_icon("grabber", "HSlider", grab)
	if grab_hl != null:
		t.set_icon("grabber_highlight", "HSlider", grab_hl)

	# VScrollBar
	t.set_stylebox("scroll", "VScrollBar", make_pixel_box("scroll_track.png", 4, 4, 4))
	t.set_stylebox("grabber", "VScrollBar", make_pixel_box("scroll_grabber.png", 4, 4, 4))
	t.set_stylebox("grabber_highlight", "VScrollBar", make_pixel_box("scroll_grabber_hl.png", 4, 4, 4))
	t.set_stylebox("grabber_pressed", "VScrollBar", make_pixel_box("scroll_grabber_hl.png", 4, 4, 4))

	return t


static func style_button(btn: Button, accent: bool = false, active: bool = false) -> void:
	btn.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var normal_tex := "btn_accent.png" if accent else ("btn_active.png" if active else "btn_normal.png")
	var hover_tex := "btn_accent_hover.png" if accent else ("btn_active_hover.png" if active else "btn_hover.png")
	var focus_tex := "btn_accent_focus.png" if accent else ("btn_active_focus.png" if active else "btn_focus.png")
	var pressed_tex := "btn_accent_hover.png" if accent else "btn_active.png"

	btn.add_theme_stylebox_override("normal", make_pixel_box(normal_tex, 8, 14, 7))
	btn.add_theme_stylebox_override("hover", make_pixel_box(hover_tex, 8, 14, 7))
	btn.add_theme_stylebox_override("pressed", make_pixel_box(pressed_tex, 8, 14, 7))
	btn.add_theme_stylebox_override("hover_pressed", make_pixel_box(hover_tex, 8, 14, 7))
	btn.add_theme_stylebox_override("focus", make_pixel_box(focus_tex, 8, 14, 7))
	btn.add_theme_stylebox_override("disabled", make_pixel_box("btn_disabled.png", 8, 14, 7))

	btn.add_theme_color_override("font_color", Color.WHITE if (accent or active) else PAPER)
	btn.add_theme_color_override("font_hover_color", Color.WHITE)
	btn.add_theme_color_override("font_pressed_color", Color.WHITE)
	btn.add_theme_color_override("font_hover_pressed_color", Color.WHITE)
	btn.add_theme_color_override("font_focus_color", GOLD)
	btn.add_theme_color_override("font_disabled_color", Color(0.46, 0.50, 0.56, 0.9))
	btn.add_theme_color_override("font_outline_color", Color(0.03, 0.04, 0.07, 0.95))
	btn.add_theme_constant_override("outline_size", 2)


static func style_frameless_menu_button(btn: Button, primary: bool = false) -> void:
	## Frameless ink-wash menu item (no rectangle box when idle; organic dry-brush sweep on hover/focus).
	btn.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	btn.alignment = HORIZONTAL_ALIGNMENT_LEFT

	var empty := StyleBoxEmpty.new()
	empty.content_margin_left = 20
	empty.content_margin_right = 18
	empty.content_margin_top = 8
	empty.content_margin_bottom = 8

	var wash_tex := get_gufeng_texture("brush_wash_accent.png" if primary else "brush_wash.png")
	var hover_sb := StyleBoxTexture.new()
	if wash_tex != null:
		hover_sb.texture = wash_tex
		hover_sb.texture_margin_left = 18
		hover_sb.texture_margin_right = 32
		hover_sb.texture_margin_top = 6
		hover_sb.texture_margin_bottom = 6
	hover_sb.content_margin_left = 24
	hover_sb.content_margin_right = 18
	hover_sb.content_margin_top = 8
	hover_sb.content_margin_bottom = 8

	btn.add_theme_stylebox_override("normal", empty)
	btn.add_theme_stylebox_override("hover", hover_sb)
	btn.add_theme_stylebox_override("focus", hover_sb)
	btn.add_theme_stylebox_override("pressed", hover_sb)
	btn.add_theme_stylebox_override("hover_pressed", hover_sb)

	btn.add_theme_color_override("font_color", GOLD if primary else Color(0.89, 0.85, 0.78, 0.94))
	btn.add_theme_color_override("font_hover_color", Color.WHITE)
	btn.add_theme_color_override("font_focus_color", GOLD if primary else Color.WHITE)
	btn.add_theme_color_override("font_pressed_color", GOLD)
	btn.add_theme_color_override("font_outline_color", Color(0.03, 0.04, 0.06, 0.96))
	btn.add_theme_constant_override("outline_size", 4)


static func style_bookmark_button(btn: Button, active: bool = false) -> void:
	btn.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var normal_tex := "bookmark_active.png" if active else "bookmark_idle.png"
	var hover_tex := "bookmark_active.png" if active else "bookmark_hover.png"

	var sb_n := _make_tex_box(get_gufeng_texture(normal_tex), 10, 14, 6, Color.WHITE)
	var sb_h := _make_tex_box(get_gufeng_texture(hover_tex), 10, 16, 6, Color.WHITE)

	btn.add_theme_stylebox_override("normal", sb_n)
	btn.add_theme_stylebox_override("hover", sb_h)
	btn.add_theme_stylebox_override("focus", sb_h)
	btn.add_theme_stylebox_override("pressed", sb_h)
	btn.add_theme_stylebox_override("hover_pressed", sb_h)

	btn.add_theme_color_override("font_color", Color(0.98, 0.94, 0.85, 1.0) if active else BOOK_INK)
	btn.add_theme_color_override("font_hover_color", Color.WHITE if active else BOOK_VERMILION)
	btn.add_theme_color_override("font_focus_color", Color(0.99, 0.92, 0.72, 1.0) if active else BOOK_VERMILION)
	btn.add_theme_color_override("font_pressed_color", Color.WHITE)
	btn.add_theme_constant_override("outline_size", 0)


static func style_paper_button(btn: Button, accent: bool = false) -> void:
	btn.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var n_file := "paper_btn_active.png" if accent else "paper_btn_idle.png"
	var h_file := "paper_btn_active.png" if accent else "paper_btn_hover.png"

	btn.add_theme_stylebox_override("normal", make_gufeng_box(n_file, 6, 12, 6))
	btn.add_theme_stylebox_override("hover", make_gufeng_box(h_file, 6, 12, 6))
	btn.add_theme_stylebox_override("focus", make_gufeng_box(h_file, 6, 12, 6))
	btn.add_theme_stylebox_override("pressed", make_gufeng_box("paper_btn_active.png", 6, 12, 6))
	btn.add_theme_stylebox_override("disabled", make_gufeng_box("paper_btn_disabled.png", 6, 12, 6))

	btn.add_theme_color_override("font_color", Color(0.98, 0.94, 0.86, 1.0) if accent else BOOK_INK)
	btn.add_theme_color_override("font_hover_color", Color.WHITE if accent else BOOK_VERMILION)
	btn.add_theme_color_override("font_focus_color", Color(1.0, 0.93, 0.72, 1.0) if accent else BOOK_VERMILION)
	btn.add_theme_color_override("font_pressed_color", Color.WHITE)
	btn.add_theme_color_override("font_disabled_color", Color(0.62, 0.56, 0.48, 0.9))
	btn.add_theme_constant_override("outline_size", 0)


static func style_bamboo_slip(btn: Button, active: bool = false) -> void:
	btn.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var n_file := "bamboo_slip_active.png" if active else "bamboo_slip_idle.png"
	btn.add_theme_stylebox_override("normal", make_gufeng_box(n_file, 8, 18, 8))
	btn.add_theme_stylebox_override("hover", make_gufeng_box("bamboo_slip_active.png", 8, 18, 8))
	btn.add_theme_stylebox_override("focus", make_gufeng_box("bamboo_slip_active.png", 8, 18, 8))
	btn.add_theme_stylebox_override("pressed", make_gufeng_box("bamboo_slip_active.png", 8, 18, 8))

	btn.add_theme_color_override("font_color", GOLD if active else Color(0.82, 0.80, 0.76, 0.9))
	btn.add_theme_color_override("font_hover_color", Color.WHITE)
	btn.add_theme_color_override("font_focus_color", GOLD)
	btn.add_theme_color_override("font_outline_color", Color(0.03, 0.04, 0.06, 0.95))
	btn.add_theme_constant_override("outline_size", 2)
