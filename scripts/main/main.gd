extends Control

## Formal Title Screen entry (Stage 1.0: Ink-wash Wuxia Title Menu).
## Hosts InkTitleBackdrop, asymmetric ink-seal menu, CharacterSelectOverlay,
## LoreCodexOverlay, SettingsOverlay, global FPS/F3 diagnostics, and F11 confirm bar.

var _backdrop: InkTitleBackdrop
var _settings_overlay: SettingsOverlay
var _codex_overlay: LoreCodexOverlay
var _select_overlay: CharacterSelectOverlay
var _fps_label: Label
var _debug_label: Label
var _bottom_hint_label: Label
var _global_confirm_bar: PanelContainer
var _global_confirm_label: Label
var _start_btn: Button

var _show_debug: bool = false


func _ready() -> void:
	theme = InkTheme.build_theme()
	_build_ui()
	Settings.settings_changed.connect(_refresh_hud)
	Settings.video_confirm_updated.connect(_on_video_confirm_updated)
	InputRig.device_changed.connect(func(_d: String) -> void: _refresh_hud())
	InputRig.debug_toggled.connect(func() -> void:
		_show_debug = not _show_debug
		_debug_label.visible = _show_debug
	)
	InputRig.pause_requested.connect(_on_pause_requested)
	_refresh_hud()
	_start_btn.call_deferred("grab_focus")


func _process(_delta: float) -> void:
	if _fps_label.visible:
		_fps_label.text = "%d FPS" % Engine.get_frames_per_second()
	if _debug_label.visible:
		var vp := get_viewport_rect().size
		_debug_label.text = "F3 诊断 | %d FPS | %s | 视口 %.0f×%.0f | 设备: %s" % [
			Engine.get_frames_per_second(),
			ProjectSettings.get_setting("rendering/renderer/rendering_method", "gl_compatibility"),
			vp.x,
			vp.y,
			InputRig.active_device.to_upper(),
		]


func _build_ui() -> void:
	# 1. Animated ink-wash backdrop (auto-swaps to assets/title/title_bg.png when provided)
	_backdrop = InkTitleBackdrop.new()
	add_child(_backdrop)

	# 1b. Optional foreground key-art character illustration slot on the right half
	var hero_art_path := "res://assets/title/title_hero.png"
	if ResourceLoader.exists(hero_art_path):
		var hero_rect := TextureRect.new()
		hero_rect.anchor_left = 0.42
		hero_rect.anchor_right = 1.0
		hero_rect.anchor_top = 0.04
		hero_rect.anchor_bottom = 1.0
		hero_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hero_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		hero_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		hero_rect.texture = load(hero_art_path) as Texture2D
		add_child(hero_rect)

	# 2. Safe-margined foreground layout (asymmetric left menu, right open for moon & torii)
	var outer := MarginContainer.new()
	outer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	outer.add_theme_constant_override("margin_left", 96)
	outer.add_theme_constant_override("margin_right", 56)
	outer.add_theme_constant_override("margin_top", 48)
	outer.add_theme_constant_override("margin_bottom", 34)
	add_child(outer)

	var frame_vbox := VBoxContainer.new()
	outer.add_child(frame_vbox)

	var top_spacer := Control.new()
	top_spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	top_spacer.size_flags_stretch_ratio = 0.85
	frame_vbox.add_child(top_spacer)

	# Left-aligned title lockup & menu stack
	var menu_column := VBoxContainer.new()
	menu_column.custom_minimum_size = Vector2(380, 0)
	menu_column.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	menu_column.add_theme_constant_override("separation", 24)
	frame_vbox.add_child(menu_column)

	# Title lockup: auto-loads assets/title/title_logo.png when provided; falls back to ink typography + seal
	var logo_path := "res://assets/title/title_logo.png"
	if ResourceLoader.exists(logo_path):
		var logo_rect := TextureRect.new()
		logo_rect.custom_minimum_size = Vector2(360, 120)
		logo_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		logo_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		logo_rect.texture = load(logo_path) as Texture2D
		menu_column.add_child(logo_rect)
	else:
		var title_row := HBoxContainer.new()
		title_row.add_theme_constant_override("separation", 16)
		title_row.alignment = BoxContainer.ALIGNMENT_BEGIN
		menu_column.add_child(title_row)

		var title_lbl := Label.new()
		title_lbl.text = "幻想武林"
		title_lbl.add_theme_font_size_override("font_size", 56)
		title_lbl.add_theme_color_override("font_color", InkTheme.PAPER)
		title_lbl.add_theme_color_override("font_shadow_color", Color(0.01, 0.02, 0.03, 0.85))
		title_lbl.add_theme_constant_override("shadow_offset_x", 2)
		title_lbl.add_theme_constant_override("shadow_offset_y", 3)
		title_row.add_child(title_lbl)

		var seal := PanelContainer.new()
		seal.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var seal_style := StyleBoxFlat.new()
		seal_style.bg_color = Color(0.68, 0.17, 0.16, 0.94)
		seal_style.border_color = Color(0.92, 0.84, 0.72, 0.72)
		seal_style.set_border_width_all(1)
		seal_style.set_corner_radius_all(3)
		seal_style.content_margin_left = 10
		seal_style.content_margin_right = 10
		seal_style.content_margin_top = 6
		seal_style.content_margin_bottom = 6
		seal.add_theme_stylebox_override("panel", seal_style)
		title_row.add_child(seal)

		var seal_lbl := Label.new()
		seal_lbl.text = "残卷异闻"
		seal_lbl.add_theme_font_size_override("font_size", 18)
		seal_lbl.add_theme_color_override("font_color", Color(0.96, 0.93, 0.88, 1.0))
		seal.add_child(seal_lbl)

	# Subtle brush divider
	var rule := ColorRect.new()
	rule.custom_minimum_size = Vector2(260, 1)
	rule.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	rule.color = Color(0.76, 0.72, 0.65, 0.35)
	menu_column.add_child(rule)

	# Menu buttons
	var btn_stack := VBoxContainer.new()
	btn_stack.custom_minimum_size = Vector2(248, 0)
	btn_stack.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	btn_stack.add_theme_constant_override("separation", 12)
	menu_column.add_child(btn_stack)

	_start_btn = _make_menu_button("入阵试剑", true)
	_start_btn.pressed.connect(func() -> void: _select_overlay.open_select())
	btn_stack.add_child(_start_btn)

	var codex_btn := _make_menu_button("残卷录", false)
	codex_btn.pressed.connect(func() -> void: _codex_overlay.open_codex(0))
	btn_stack.add_child(codex_btn)

	var settings_btn := _make_menu_button("游戏设置", false)
	settings_btn.pressed.connect(func() -> void: _settings_overlay.open_settings(0))
	btn_stack.add_child(settings_btn)

	if PlatformInfo.is_desktop():
		var quit_btn := _make_menu_button("退出江湖", false)
		quit_btn.pressed.connect(func() -> void: get_tree().quit())
		btn_stack.add_child(quit_btn)

	var bottom_spacer := Control.new()
	bottom_spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	bottom_spacer.size_flags_stretch_ratio = 1.15
	frame_vbox.add_child(bottom_spacer)

	# Footer bar
	var footer := HBoxContainer.new()
	frame_vbox.add_child(footer)

	_bottom_hint_label = Label.new()
	_bottom_hint_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bottom_hint_label.add_theme_font_size_override("font_size", 14)
	_bottom_hint_label.add_theme_color_override("font_color", InkTheme.GOLD)
	footer.add_child(_bottom_hint_label)

	var ver_lbl := Label.new()
	ver_lbl.text = "v%s" % str(ProjectSettings.get_setting("application/config/version", "0.1.0"))
	ver_lbl.add_theme_font_size_override("font_size", 13)
	ver_lbl.add_theme_color_override("font_color", Color(0.68, 0.72, 0.76, 0.78))
	footer.add_child(ver_lbl)

	# 3. Top-left FPS / F3 diagnostic labels
	var top_left := VBoxContainer.new()
	top_left.position = Vector2(18, 14)
	add_child(top_left)

	_fps_label = Label.new()
	_fps_label.add_theme_font_size_override("font_size", 15)
	_fps_label.add_theme_color_override("font_color", InkTheme.GOLD)
	top_left.add_child(_fps_label)

	_debug_label = Label.new()
	_debug_label.visible = false
	_debug_label.add_theme_font_size_override("font_size", 14)
	_debug_label.add_theme_color_override("font_color", InkTheme.PAPER)
	top_left.add_child(_debug_label)

	# 4. Global F11 fullscreen confirm banner
	_global_confirm_bar = PanelContainer.new()
	_global_confirm_bar.visible = false
	_global_confirm_bar.anchor_left = 0.25
	_global_confirm_bar.anchor_right = 0.75
	_global_confirm_bar.offset_top = 14
	_global_confirm_bar.offset_bottom = 68
	_global_confirm_bar.add_theme_stylebox_override("panel", InkTheme.make_panel(Color(0.28, 0.13, 0.11, 0.96), InkTheme.GOLD, 6, 14, 8))
	add_child(_global_confirm_bar)

	var gc_row := HBoxContainer.new()
	gc_row.add_theme_constant_override("separation", 10)
	_global_confirm_bar.add_child(gc_row)

	_global_confirm_label = Label.new()
	_global_confirm_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_global_confirm_label.add_theme_color_override("font_color", InkTheme.PAPER)
	gc_row.add_child(_global_confirm_label)

	var g_keep := Button.new()
	g_keep.text = "保留"
	InkTheme.style_button(g_keep, false, true)
	g_keep.pressed.connect(Settings.confirm_pending_video)
	gc_row.add_child(g_keep)

	var g_revert := Button.new()
	g_revert.text = "恢复"
	InkTheme.style_button(g_revert, true)
	g_revert.pressed.connect(Settings.revert_pending_video)
	gc_row.add_child(g_revert)

	# 5. Modal overlays
	_select_overlay = CharacterSelectOverlay.new()
	_select_overlay.closed.connect(_restore_title_focus)
	_select_overlay.start_requested.connect(_on_start_run_requested)
	add_child(_select_overlay)

	_codex_overlay = LoreCodexOverlay.new()
	_codex_overlay.closed.connect(_restore_title_focus)
	add_child(_codex_overlay)

	_settings_overlay = SettingsOverlay.new()
	_settings_overlay.closed.connect(_restore_title_focus)
	add_child(_settings_overlay)


func _make_menu_button(label_text: String, accent: bool) -> Button:
	var btn := Button.new()
	btn.text = label_text
	btn.custom_minimum_size = Vector2(248, 46)
	btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	btn.add_theme_font_size_override("font_size", 18)
	InkTheme.style_button(btn, accent)
	return btn


func _refresh_hud() -> void:
	_fps_label.visible = Settings.show_fps
	if InputRig.active_device == "gamepad":
		_bottom_hint_label.text = "[摇杆/十字键] 选择  ·  [A] 确认"
	else:
		_bottom_hint_label.text = ""


func _restore_title_focus() -> void:
	if is_instance_valid(_start_btn):
		_start_btn.call_deferred("grab_focus")


func _on_start_run_requested(character_id: String) -> void:
	var battle_scene := "res://scenes/battle/Battle.tscn"
	if ResourceLoader.exists(battle_scene):
		get_tree().change_scene_to_file(battle_scene)
		return
	var who := "魂魄妖梦" if character_id == "youmu" else "博丽灵梦"
	_select_overlay.show_stage_notice("已选定 %s · Stage 1 战境原型接入就绪。" % who)


func _on_pause_requested() -> void:
	if _settings_overlay.visible or _codex_overlay.visible or _select_overlay.visible:
		return
	_settings_overlay.open_settings(0)


func _on_video_confirm_updated(seconds_left: float, active: bool) -> void:
	_global_confirm_bar.visible = active and not _settings_overlay.visible
	if active:
		_global_confirm_label.text = "画面已切换，%d 秒后自动恢复。" % int(ceil(seconds_left))
