class_name CodexArtFrame
extends PanelContainer

## Clipped fixed-size artwork mount for "残卷录" antiquarian rice-paper book.
## Enforces strict clipping so raw texture sizes never expand parent layouts.
## Supports real TH10.5 portraits/pixel cards, woodblock ink-rubbing fallback, and vermilion "未遇" seals.

var _frame_size: Vector2 = Vector2(48, 48)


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

	# Warm antique paper mounting frame with crisp vermilion or dark-ink hairline border
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.95, 0.90, 0.80, 1.0) if discovered else Color(0.84, 0.78, 0.67, 1.0)
	if cracked and discovered:
		sb.bg_color = Color(0.94, 0.84, 0.79, 1.0)
		sb.border_color = InkTheme.BOOK_VERMILION
		sb.set_border_width_all(2)
	else:
		sb.border_color = Color(0.56, 0.25, 0.20, 0.78) if is_detail else Color(0.48, 0.38, 0.28, 0.72)
		sb.set_border_width_all(2 if is_detail else 1)
	sb.content_margin_left = 3 if is_detail else 2
	sb.content_margin_right = 3 if is_detail else 2
	sb.content_margin_top = 3 if is_detail else 2
	sb.content_margin_bottom = 3 if is_detail else 2
	add_theme_stylebox_override("panel", sb)

	var inner := Control.new()
	inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inner.clip_contents = true
	inner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inner.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(inner)

	if not discovered:
		_build_unseen_rubbing(inner, is_detail)
		return

	var tex := CodexCatalog.get_preview_texture(entry)
	if tex != null:
		var tr := TextureRect.new()
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tr.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		tr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST if tex.get_width() < 160 else CanvasItem.TEXTURE_FILTER_LINEAR
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		# Use KEEP_ASPECT_CENTERED for detail cards/portraits so full artwork stays cleanly framed;
		# KEEP_ASPECT_COVERED for small thumbnails so they fill cleanly without ugly gaps.
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED if is_detail else TextureRect.STRETCH_KEEP_ASPECT_COVERED
		tr.texture = tex
		inner.add_child(tr)
		return

	_build_woodblock_seal(inner, entry, cracked, is_detail)


func _build_unseen_rubbing(inner: Control, is_detail: bool) -> void:
	var bg := ColorRect.new()
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.79, 0.73, 0.62, 1.0)
	inner.add_child(bg)

	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	inner.add_child(center)

	var v := VBoxContainer.new()
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 6 if is_detail else 0)
	center.add_child(v)

	if is_detail:
		var q := Label.new()
		q.mouse_filter = Control.MOUSE_FILTER_IGNORE
		q.text = "？"
		q.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		InkTheme.apply_title_font(q, 52)
		q.add_theme_color_override("font_color", Color(0.32, 0.26, 0.20, 0.65))
		v.add_child(q)

	var seal := PanelContainer.new()
	seal.mouse_filter = Control.MOUSE_FILTER_IGNORE
	seal.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	seal.add_theme_stylebox_override("panel", InkTheme.make_pixel_box("seal_vermilion.png", 6, 10 if is_detail else 4, 4 if is_detail else 2))
	v.add_child(seal)

	var sl := Label.new()
	sl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sl.text = "未 遇" if is_detail else "未遇"
	InkTheme.apply_pixel_font(sl, 16 if is_detail else 12)
	sl.add_theme_color_override("font_color", Color(0.98, 0.94, 0.86, 1.0))
	seal.add_child(sl)


func _build_woodblock_seal(inner: Control, entry: Dictionary, cracked: bool, is_detail: bool) -> void:
	var bg := ColorRect.new()
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.91, 0.80, 0.75, 1.0) if cracked else Color(0.89, 0.84, 0.73, 1.0)
	inner.add_child(bg)

	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	inner.add_child(center)

	var v := VBoxContainer.new()
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 6 if is_detail else 0)
	center.add_child(v)

	var mono := Label.new()
	mono.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mono.text = str(entry.get("monogram", "卷"))
	mono.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	InkTheme.apply_title_font(mono, 54 if is_detail else 26)
	mono.add_theme_color_override("font_color", InkTheme.BOOK_VERMILION if cracked else InkTheme.BOOK_INK)
	v.add_child(mono)

	if is_detail:
		var cat_lbl := Label.new()
		cat_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cat_lbl.text = "%s · 残拓" % CodexCatalog.get_category_label(str(entry.get("category", "")))
		cat_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		InkTheme.apply_pixel_font(cat_lbl, 12)
		cat_lbl.add_theme_color_override("font_color", InkTheme.BOOK_MUTED)
		v.add_child(cat_lbl)
