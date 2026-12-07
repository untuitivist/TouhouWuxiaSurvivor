class_name InkTheme
extends RefCounted

## Shared ink-and-paper UI palette, unified Theme builder, and StyleBox helpers.

const BG_INK := Color(0.055, 0.071, 0.094, 0.96)
const PANEL_INK := Color(0.094, 0.118, 0.149, 0.96)
const CARD_INK := Color(0.125, 0.153, 0.192, 0.95)
const BORDER_MUTED := Color(0.32, 0.36, 0.41, 0.85)
const BORDER_PAPER := Color(0.76, 0.72, 0.65, 0.8)
const PAPER := Color(0.91, 0.882, 0.835, 1.0)
const MUTED := Color(0.62, 0.66, 0.71, 1.0)
const VERMILION := Color(0.81, 0.25, 0.22, 1.0)
const JADE := Color(0.45, 0.76, 0.67, 1.0)
const GOLD := Color(0.88, 0.72, 0.38, 1.0)


static func make_panel(bg: Color = PANEL_INK, border: Color = BORDER_PAPER, radius: int = 6, pad_x: int = 18, pad_y: int = 14) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = pad_x
	sb.content_margin_right = pad_x
	sb.content_margin_top = pad_y
	sb.content_margin_bottom = pad_y
	return sb


static func build_theme() -> Theme:
	var t := Theme.new()

	# Tooltip
	var tip_panel := make_panel(Color(0.07, 0.09, 0.12, 0.98), GOLD, 4, 10, 6)
	t.set_stylebox("panel", "TooltipPanel", tip_panel)
	t.set_color("font_color", "TooltipLabel", PAPER)
	t.set_font_size("font_size", "TooltipLabel", 14)

	# OptionButton PopupMenu
	var pop_panel := make_panel(Color(0.08, 0.10, 0.13, 0.98), BORDER_PAPER, 5, 8, 8)
	var pop_hover := make_panel(Color(0.18, 0.30, 0.28, 0.95), JADE, 4, 8, 5)
	t.set_stylebox("panel", "PopupMenu", pop_panel)
	t.set_stylebox("hover", "PopupMenu", pop_hover)
	t.set_color("font_color", "PopupMenu", PAPER)
	t.set_color("font_hover_color", "PopupMenu", Color.WHITE)

	# HSlider
	var slider_bg := StyleBoxFlat.new()
	slider_bg.bg_color = Color(0.16, 0.19, 0.24, 1.0)
	slider_bg.set_corner_radius_all(4)
	slider_bg.content_margin_top = 4
	slider_bg.content_margin_bottom = 4
	var slider_fill := StyleBoxFlat.new()
	slider_fill.bg_color = JADE
	slider_fill.set_corner_radius_all(4)
	var slider_fill_hl := StyleBoxFlat.new()
	slider_fill_hl.bg_color = GOLD
	slider_fill_hl.set_corner_radius_all(4)
	t.set_stylebox("slider", "HSlider", slider_bg)
	t.set_stylebox("grabber_area", "HSlider", slider_fill)
	t.set_stylebox("grabber_area_highlight", "HSlider", slider_fill_hl)

	# VScrollBar
	var sb_track := StyleBoxFlat.new()
	sb_track.bg_color = Color(0.08, 0.10, 0.13, 0.7)
	sb_track.set_corner_radius_all(4)
	sb_track.content_margin_left = 4
	sb_track.content_margin_right = 4
	var sb_grab := StyleBoxFlat.new()
	sb_grab.bg_color = Color(0.36, 0.42, 0.48, 0.9)
	sb_grab.set_corner_radius_all(4)
	var sb_grab_hl := StyleBoxFlat.new()
	sb_grab_hl.bg_color = JADE
	sb_grab_hl.set_corner_radius_all(4)
	t.set_stylebox("scroll", "VScrollBar", sb_track)
	t.set_stylebox("grabber", "VScrollBar", sb_grab)
	t.set_stylebox("grabber_highlight", "VScrollBar", sb_grab_hl)
	t.set_stylebox("grabber_pressed", "VScrollBar", sb_grab_hl)

	return t


static func style_button(btn: Button, accent: bool = false, active: bool = false) -> void:
	var normal_bg := Color(0.42, 0.14, 0.13, 0.95) if accent else (Color(0.16, 0.31, 0.28, 0.96) if active else CARD_INK)
	var border_col := VERMILION if accent else (JADE if active else BORDER_MUTED)
	var normal := make_panel(normal_bg, border_col, 4, 14, 6)
	var hover := make_panel(normal_bg.lightened(0.12), PAPER, 4, 14, 6)
	var focus := make_panel(normal_bg.lightened(0.14), GOLD, 4, 14, 6)
	focus.set_border_width_all(2)
	var pressed := make_panel(Color(0.18, 0.35, 0.31, 0.98) if not accent else Color(0.50, 0.16, 0.14, 0.98), JADE if not accent else VERMILION, 4, 14, 6)
	var disabled_box := make_panel(Color(0.09, 0.11, 0.14, 0.72), Color(0.24, 0.27, 0.31, 0.65), 4, 14, 6)
	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_stylebox_override("hover_pressed", hover)
	btn.add_theme_stylebox_override("focus", focus)
	btn.add_theme_stylebox_override("disabled", disabled_box)
	btn.add_theme_color_override("font_color", Color.WHITE if active else PAPER)
	btn.add_theme_color_override("font_hover_color", Color.WHITE)
	btn.add_theme_color_override("font_pressed_color", Color.WHITE)
	btn.add_theme_color_override("font_hover_pressed_color", Color.WHITE)
	btn.add_theme_color_override("font_focus_color", GOLD)
	btn.add_theme_color_override("font_disabled_color", Color(0.46, 0.50, 0.55, 0.9))
