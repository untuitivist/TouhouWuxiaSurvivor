class_name InkTheme
extends RefCounted

## Shared ink-and-paper UI palette & reusable StyleBox builders.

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


static func style_button(btn: Button, accent: bool = false, active: bool = false) -> void:
	var normal_bg := Color(0.42, 0.14, 0.13, 0.95) if accent else (Color(0.17, 0.29, 0.27, 0.95) if active else CARD_INK)
	var border_col := VERMILION if accent else (JADE if active else BORDER_MUTED)
	var normal := make_panel(normal_bg, border_col, 4, 14, 8)
	var hover := make_panel(normal_bg.lightened(0.12), PAPER, 4, 14, 8)
	var focus := make_panel(normal_bg.lightened(0.14), GOLD, 4, 14, 8)
	focus.set_border_width_all(2)
	var pressed := make_panel(normal_bg.darkened(0.12), GOLD, 4, 14, 8)
	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_stylebox_override("focus", focus)
	btn.add_theme_color_override("font_color", PAPER)
	btn.add_theme_color_override("font_hover_color", Color.WHITE)
	btn.add_theme_color_override("font_focus_color", GOLD)
	btn.add_theme_color_override("font_pressed_color", GOLD)
