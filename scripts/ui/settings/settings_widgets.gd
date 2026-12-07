class_name SettingsWidgets
extends RefCounted

## Reusable ink-style form row builders and procedural chime preview for settings tabs.

const LABEL_WIDTH := 220.0


static func add_slider_row(parent: Control, label_text: String, initial: float, min_v: float, max_v: float, step_v: float, on_change: Callable, label_w: float = LABEL_WIDTH) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	parent.add_child(row)

	var lbl := Label.new()
	lbl.text = label_text
	lbl.custom_minimum_size = Vector2(label_w, 0)
	lbl.add_theme_color_override("font_color", InkTheme.PAPER)
	row.add_child(lbl)

	var slider := HSlider.new()
	slider.min_value = min_v
	slider.max_value = max_v
	slider.step = step_v
	slider.value = initial
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(slider)

	var val_lbl := Label.new()
	val_lbl.custom_minimum_size = Vector2(64, 0)
	val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	val_lbl.text = "%d%%" % int(round(initial * 100.0))
	val_lbl.add_theme_color_override("font_color", InkTheme.JADE)
	row.add_child(val_lbl)

	slider.value_changed.connect(func(v: float) -> void:
		val_lbl.text = "%d%%" % int(round(v * 100.0))
		on_change.call(v)
	)


static func add_toggle_row(parent: Control, label_text: String, initial: bool, on_change: Callable, label_w: float = LABEL_WIDTH) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	parent.add_child(row)

	var lbl := Label.new()
	lbl.text = label_text
	lbl.custom_minimum_size = Vector2(label_w, 0)
	lbl.add_theme_color_override("font_color", InkTheme.PAPER)
	row.add_child(lbl)

	var btn := Button.new()
	btn.toggle_mode = true
	btn.button_pressed = initial
	btn.text = "开启" if initial else "关闭"
	InkTheme.style_button(btn, false, initial)
	btn.toggled.connect(func(on: bool) -> void:
		btn.text = "开启" if on else "关闭"
		InkTheme.style_button(btn, false, on)
		on_change.call(on)
	)
	row.add_child(btn)


static func add_choice_row(parent: Control, label_text: String, choices: Array[String], selected: int, on_change: Callable, label_w: float = LABEL_WIDTH) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	parent.add_child(row)

	var lbl := Label.new()
	lbl.text = label_text
	lbl.custom_minimum_size = Vector2(label_w, 0)
	lbl.add_theme_color_override("font_color", InkTheme.PAPER)
	row.add_child(lbl)

	var opt := OptionButton.new()
	opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for c in choices:
		opt.add_item(c)
	opt.selected = clampi(selected, 0, maxi(0, choices.size() - 1))
	InkTheme.style_button(opt)
	opt.item_selected.connect(on_change)
	row.add_child(opt)


static func add_reset_row(parent: Control, label_text: String, callback: Callable) -> void:
	var row := HBoxContainer.new()
	parent.add_child(row)
	var btn := Button.new()
	btn.text = label_text
	InkTheme.style_button(btn)
	btn.pressed.connect(callback)
	row.add_child(btn)


static func make_reset_icon_button(icon: Texture2D, tooltip: String, callback: Callable, width: float = 44.0) -> Button:
	var btn := Button.new()
	btn.custom_minimum_size = Vector2(width, 0)
	btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if icon != null:
		btn.icon = icon
	else:
		btn.text = "↺"
	btn.tooltip_text = tooltip
	InkTheme.style_button(btn)
	btn.pressed.connect(callback)
	return btn


static func create_sfx_chime_player(owner: Node) -> AudioStreamPlayer:
	# Tiny procedural jade-chime WAV (0.09s, 22050Hz 8-bit) so volume sliders give instant feedback with 0 external files.
	var player := AudioStreamPlayer.new()
	player.bus = &"SFX"
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_8_BITS
	wav.mix_rate = 22050
	wav.stereo = false
	var count := 1984
	var bytes := PackedByteArray()
	bytes.resize(count)
	for i in count:
		var t := float(i) / 22050.0
		var env := exp(-t * 34.0)
		var sample := (sin(TAU * 880.0 * t) * 0.65 + sin(TAU * 1320.0 * t) * 0.35) * env * 0.35
		bytes[i] = int(clampf(sample * 127.0, -127.0, 127.0)) & 0xFF
	wav.data = bytes
	player.stream = wav
	owner.add_child(player)
	return player
