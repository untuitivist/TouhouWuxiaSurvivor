class_name CodexArtFrame
extends PanelContainer

## Clipped fixed-size artwork frame for "残卷录" cards (80x80) and detail view (240x216).
## Never lets raw texture dimensions expand parent layouts.
## Supports hot-swap PNG art slots, clean calligraphic seal fallback, and undiscovered silhouettes.

var _frame_size: Vector2 = Vector2(80, 80)


static func create(entry: Dictionary, discovered: bool, cracked: bool, frame_size: Vector2, is_detail: bool = false) -> CodexArtFrame:
	var frame := CodexArtFrame.new()
	frame._frame_size = frame_size
	frame.setup(entry, discovered, cracked, is_detail)
	return frame


func setup(entry: Dictionary, discovered: bool, cracked: bool, is_detail: bool = false) -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	custom_minimum_size = _frame_size
	size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	size_flags_vertical = Control.SIZE_SHRINK_CENTER

	for child in get_children():
		child.queue_free()

	var box_file := "confirm_banner.png" if (cracked and discovered) else "card_lacquer.png"
	add_theme_stylebox_override("panel", InkTheme.make_pixel_box(box_file, 8, 4, 4))

	var inner := Control.new()
	inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inner.clip_contents = true
	inner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inner.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(inner)

	var accent := CodexCatalog.get_accent_color(entry)

	if not discovered:
		_build_silhouette(inner, is_detail)
		return

	var tex := CodexCatalog.get_preview_texture(entry)
	if tex != null:
		var tr := TextureRect.new()
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tr.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		tr.texture = tex
		inner.add_child(tr)
		return

	_build_calligraphy_placeholder(inner, entry, accent, cracked, is_detail)


func _build_silhouette(inner: Control, is_detail: bool) -> void:
	var bg := ColorRect.new()
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.035, 0.045, 0.070, 0.96)
	inner.add_child(bg)

	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	inner.add_child(center)

	var v := VBoxContainer.new()
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 6 if is_detail else 2)
	center.add_child(v)

	var q := Label.new()
	q.mouse_filter = Control.MOUSE_FILTER_IGNORE
	q.text = "？"
	q.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	q.add_theme_font_size_override("font_size", 46 if is_detail else 20)
	q.add_theme_color_override("font_color", Color(0.32, 0.37, 0.46, 0.85))
	v.add_child(q)

	var seal := PanelContainer.new()
	seal.mouse_filter = Control.MOUSE_FILTER_IGNORE
	seal.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	seal.add_theme_stylebox_override("panel", InkTheme.make_pixel_box("seal_vermilion.png", 6, 10 if is_detail else 7, 4 if is_detail else 3))
	v.add_child(seal)

	var sl := Label.new()
	sl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sl.text = "未 遇" if is_detail else "未遇"
	sl.add_theme_font_size_override("font_size", 13 if is_detail else 10)
	sl.add_theme_color_override("font_color", Color(0.98, 0.94, 0.86, 1.0))
	seal.add_child(sl)


func _build_calligraphy_placeholder(inner: Control, entry: Dictionary, accent: Color, cracked: bool, is_detail: bool) -> void:
	var bg := ColorRect.new()
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(accent.r * 0.14 + 0.04, accent.g * 0.14 + 0.05, accent.b * 0.14 + 0.08, 0.95)
	if cracked:
		bg.color = Color(0.18, 0.06, 0.07, 0.96)
	inner.add_child(bg)

	# Subtle inner accent rim
	var rim := Panel.new()
	rim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	rim.offset_left = 4
	rim.offset_top = 4
	rim.offset_right = -4
	rim.offset_bottom = -4
	var rim_sb := StyleBoxFlat.new()
	rim_sb.bg_color = Color(0, 0, 0, 0)
	rim_sb.border_color = Color(InkTheme.VERMILION, 0.72) if cracked else Color(accent, 0.55)
	rim_sb.set_border_width_all(1)
	rim.add_theme_stylebox_override("panel", rim_sb)
	inner.add_child(rim)

	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	inner.add_child(center)

	var v := VBoxContainer.new()
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 8 if is_detail else 2)
	center.add_child(v)

	var mono := Label.new()
	mono.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mono.text = str(entry.get("monogram", "卷"))
	mono.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mono.add_theme_font_size_override("font_size", 56 if is_detail else 30)
	mono.add_theme_color_override("font_color", InkTheme.GOLD if cracked else Color(accent.r * 0.45 + 0.55, accent.g * 0.45 + 0.55, accent.b * 0.45 + 0.55, 0.96))
	mono.add_theme_color_override("font_outline_color", Color(0.03, 0.04, 0.07, 0.95))
	mono.add_theme_constant_override("outline_size", 3 if is_detail else 2)
	v.add_child(mono)

	if is_detail:
		var cat_lbl := Label.new()
		cat_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cat_lbl.text = "%s · 插图占位" % CodexCatalog.get_category_label(str(entry.get("category", "")))
		cat_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cat_lbl.add_theme_font_size_override("font_size", 12)
		cat_lbl.add_theme_color_override("font_color", InkTheme.MUTED)
		v.add_child(cat_lbl)
