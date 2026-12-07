class_name InkTheme
extends RefCounted

## Touhou Fantastic Danmaku x Wuxia Pixel 9-Slice UI Theme.
## Loads crisp 2x Nearest-filtered textures from res://assets/ui/pixel/ with safe flat fallback.

const PIXEL_DIR := "res://assets/ui/pixel/"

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

static var _tex_cache: Dictionary = {}


static func get_pixel_texture(filename: String) -> Texture2D:
	if _tex_cache.has(filename):
		return _tex_cache[filename]
	var path := PIXEL_DIR + filename
	if ResourceLoader.exists(path):
		var tex := load(path) as Texture2D
		_tex_cache[filename] = tex
		return tex
	return null


static func make_pixel_box(filename: String, margin_px: int = 8, pad_x: int = 16, pad_y: int = 10, modulate: Color = Color.WHITE) -> StyleBox:
	var tex := get_pixel_texture(filename)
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
	# Route large main lacquer frames to ornate gold-cornered panel; inner cards to riveted lacquer card.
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


static func build_theme() -> Theme:
	var t := Theme.new()

	# Tooltip
	t.set_stylebox("panel", "TooltipPanel", make_pixel_box("tooltip_box.png", 6, 10, 6))
	t.set_color("font_color", "TooltipLabel", PAPER)
	t.set_font_size("font_size", "TooltipLabel", 14)

	# OptionButton PopupMenu
	t.set_stylebox("panel", "PopupMenu", make_pixel_box("panel_lacquer.png", 14, 10, 10))
	t.set_stylebox("hover", "PopupMenu", make_pixel_box("btn_active.png", 8, 10, 6))
	t.set_color("font_color", "PopupMenu", PAPER)
	t.set_color("font_hover_color", "PopupMenu", Color.WHITE)

	# HSlider (pixel bar + diamond jade/gold grabber)
	t.set_stylebox("slider", "HSlider", make_pixel_box("slider_track.png", 4, 0, 5))
	t.set_stylebox("grabber_area", "HSlider", make_pixel_box("slider_fill.png", 4, 0, 5))
	t.set_stylebox("grabber_area_highlight", "HSlider", make_pixel_box("slider_fill_hl.png", 4, 0, 5))
	var grab := get_pixel_texture("slider_grabber.png")
	var grab_hl := get_pixel_texture("slider_grabber_hl.png")
	if grab != null:
		t.set_icon("grabber", "HSlider", grab)
	if grab_hl != null:
		t.set_icon("grabber_highlight", "HSlider", grab_hl)

	# VScrollBar (pixel track + gold-capped grabber)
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

	var normal := make_pixel_box(normal_tex, 8, 14, 7)
	var hover := make_pixel_box(hover_tex, 8, 14, 7)
	var focus := make_pixel_box(focus_tex, 8, 14, 7)
	var pressed := make_pixel_box(pressed_tex, 8, 14, 7)
	var disabled_box := make_pixel_box("btn_disabled.png", 8, 14, 7)

	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_stylebox_override("hover_pressed", hover)
	btn.add_theme_stylebox_override("focus", focus)
	btn.add_theme_stylebox_override("disabled", disabled_box)

	btn.add_theme_color_override("font_color", Color.WHITE if (accent or active) else PAPER)
	btn.add_theme_color_override("font_hover_color", Color.WHITE)
	btn.add_theme_color_override("font_pressed_color", Color.WHITE)
	btn.add_theme_color_override("font_hover_pressed_color", Color.WHITE)
	btn.add_theme_color_override("font_focus_color", GOLD)
	btn.add_theme_color_override("font_disabled_color", Color(0.46, 0.50, 0.56, 0.9))
	btn.add_theme_color_override("font_outline_color", Color(0.03, 0.04, 0.07, 0.95))
	btn.add_theme_constant_override("outline_size", 2)
