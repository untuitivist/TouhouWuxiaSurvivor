extends Control

## Direction-C Frameless Sumi-e Title Screen:
## - Full-bleed hand-painted ink-wash key art (assets/title/title_bg.png)
## - Calligraphy brush title (MaShanZheng) + vermilion seal stamp
## - Frameless dry-brush menu items (zero rectangular web buttons)
## - Hosts Stage CharacterSelectOverlay, Antiquarian Book LoreCodexOverlay, and SettingsOverlay.

var _title_layer: MarginContainer
var _backdrop: InkTitleBackdrop
var _settings_overlay: SettingsOverlay
var _codex_overlay: LoreCodexOverlay
var _select_overlay: CharacterSelectOverlay
var _difficulty_overlay: DifficultyCurveOverlay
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
	# 1. Full-bleed ink-wash backdrop (loads assets/title/title_bg.png automatically)
	_backdrop = InkTitleBackdrop.new()
	add_child(_backdrop)

	# 1b. Optional foreground key-art illustration slot on the right half
	var hero_art_path := "res://assets/title/title_hero.png"
	if ResourceLoader.exists(hero_art_path):
		var hero_rect := TextureRect.new()
		hero_rect.anchor_left = 0.44
		hero_rect.anchor_right = 1.0
		hero_rect.anchor_top = 0.05
		hero_rect.anchor_bottom = 1.0
		hero_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hero_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		hero_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		hero_rect.texture = load(hero_art_path) as Texture2D
		add_child(hero_rect)

	# 2. Safe-margined foreground layout (asymmetric left calligraphy lockup & frameless menu)
	_title_layer = MarginContainer.new()
	_title_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_title_layer.add_theme_constant_override("margin_left", 98)
	_title_layer.add_theme_constant_override("margin_right", 48)
	_title_layer.add_theme_constant_override("margin_top", 44)
	_title_layer.add_theme_constant_override("margin_bottom", 28)
	add_child(_title_layer)

	var frame_vbox := VBoxContainer.new()
	_title_layer.add_child(frame_vbox)

	var top_spacer := Control.new()
	top_spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	top_spacer.size_flags_stretch_ratio = 0.82
	frame_vbox.add_child(top_spacer)

	var menu_column := VBoxContainer.new()
	menu_column.custom_minimum_size = Vector2(420, 0)
	menu_column.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	menu_column.add_theme_constant_override("separation", 20)
	frame_vbox.add_child(menu_column)

	# Title lockup: MaShanZheng calligraphy + vermilion seal stamp
	var logo_path := "res://assets/title/title_logo.png"
	if ResourceLoader.exists(logo_path):
		var logo_rect := TextureRect.new()
		logo_rect.custom_minimum_size = Vector2(380, 128)
		logo_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		logo_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		logo_rect.texture = load(logo_path) as Texture2D
		menu_column.add_child(logo_rect)
	else:
		var title_row := HBoxContainer.new()
		title_row.add_theme_constant_override("separation", 18)
		title_row.alignment = BoxContainer.ALIGNMENT_BEGIN
		menu_column.add_child(title_row)

		var title_lbl := Label.new()
		title_lbl.text = "幻想武林"
		InkTheme.apply_title_font(title_lbl, 76)
		title_lbl.add_theme_color_override("font_color", Color(0.95, 0.91, 0.83, 1.0))
		title_lbl.add_theme_color_override("font_outline_color", Color(0.03, 0.04, 0.06, 1.0))
		title_lbl.add_theme_constant_override("outline_size", 6)
		title_lbl.add_theme_color_override("font_shadow_color", Color(0.02, 0.02, 0.03, 0.85))
		title_lbl.add_theme_constant_override("shadow_offset_x", 3)
		title_lbl.add_theme_constant_override("shadow_offset_y", 5)
		title_row.add_child(title_lbl)

		# Vertical-style compact vermilion chop seal ("残卷异闻")
		var seal := PanelContainer.new()
		seal.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		seal.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		seal.add_theme_stylebox_override("panel", InkTheme.make_seal_panel())
		title_row.add_child(seal)

		var seal_lbl := Label.new()
		seal_lbl.text = "残卷\n异闻"
		seal_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		InkTheme.apply_pixel_font(seal_lbl, 16)
		seal_lbl.add_theme_color_override("font_color", Color(0.98, 0.94, 0.86, 1.0))
		seal_lbl.add_theme_color_override("font_outline_color", Color(0.24, 0.05, 0.06, 0.95))
		seal_lbl.add_theme_constant_override("outline_size", 1)
		seal.add_child(seal_lbl)

	# Delicate thin cinnabar-gold ink line (zero chunky chrome)
	var ink_line := ColorRect.new()
	ink_line.custom_minimum_size = Vector2(240, 2)
	ink_line.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	ink_line.color = Color(0.76, 0.56, 0.28, 0.72)
	menu_column.add_child(ink_line)

	# Frameless floating brush-stroke menu
	var btn_stack := VBoxContainer.new()
	btn_stack.custom_minimum_size = Vector2(268, 0)
	btn_stack.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	btn_stack.add_theme_constant_override("separation", 8)
	menu_column.add_child(btn_stack)

	_start_btn = _make_frameless_button("入阵试剑", true)
	_start_btn.pressed.connect(func() -> void:
		_title_layer.visible = false
		_select_overlay.open_select()
	)
	btn_stack.add_child(_start_btn)

	var codex_btn := _make_frameless_button("残卷录", false)
	codex_btn.pressed.connect(func() -> void:
		_title_layer.visible = false
		_codex_overlay.open_codex(0)
	)
	btn_stack.add_child(codex_btn)

	var settings_btn := _make_frameless_button("游戏设置", false)
	settings_btn.pressed.connect(func() -> void:
		_title_layer.visible = false
		_settings_overlay.open_settings(0)
	)
	btn_stack.add_child(settings_btn)

	if PlatformInfo.is_desktop():
		var quit_btn := _make_frameless_button("退出江湖", false)
		quit_btn.pressed.connect(func() -> void: get_tree().quit())
		btn_stack.add_child(quit_btn)

	var bottom_spacer := Control.new()
	bottom_spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	bottom_spacer.size_flags_stretch_ratio = 1.18
	frame_vbox.add_child(bottom_spacer)

	# Footer bar
	var footer := HBoxContainer.new()
	frame_vbox.add_child(footer)

	_bottom_hint_label = Label.new()
	_bottom_hint_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	InkTheme.apply_pixel_font(_bottom_hint_label, 12)
	_bottom_hint_label.add_theme_color_override("font_color", InkTheme.GOLD)
	footer.add_child(_bottom_hint_label)

	var ver_lbl := Label.new()
	ver_lbl.text = "v%s" % str(ProjectSettings.get_setting("application/config/version", "0.1.0"))
	InkTheme.apply_pixel_font(ver_lbl, 12)
	ver_lbl.add_theme_color_override("font_color", Color(0.72, 0.69, 0.64, 0.72))
	footer.add_child(ver_lbl)

	# 3. Top-left FPS / F3 diagnostic labels
	var top_left := VBoxContainer.new()
	top_left.position = Vector2(18, 14)
	add_child(top_left)

	_fps_label = Label.new()
	InkTheme.apply_pixel_font(_fps_label, 16)
	_fps_label.add_theme_color_override("font_color", InkTheme.GOLD)
	top_left.add_child(_fps_label)

	_debug_label = Label.new()
	_debug_label.visible = false
	InkTheme.apply_pixel_font(_debug_label, 12)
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
	_select_overlay.start_requested.connect(_on_character_chosen)
	add_child(_select_overlay)

	_difficulty_overlay = DifficultyCurveOverlay.new()
	_difficulty_overlay.back_requested.connect(func() -> void: _select_overlay.open_select())
	_difficulty_overlay.launch_requested.connect(_on_launch_battle_requested)
	add_child(_difficulty_overlay)

	_codex_overlay = LoreCodexOverlay.new()
	_codex_overlay.closed.connect(_restore_title_focus)
	add_child(_codex_overlay)

	_settings_overlay = SettingsOverlay.new()
	_settings_overlay.closed.connect(_restore_title_focus)
	add_child(_settings_overlay)


func _make_frameless_button(label_text: String, primary: bool) -> Button:
	var btn := Button.new()
	btn.text = label_text
	btn.custom_minimum_size = Vector2(260, 44)
	InkTheme.apply_pixel_font(btn, 24)
	InkTheme.style_frameless_menu_button(btn, primary)
	return btn


func _refresh_hud() -> void:
	_fps_label.visible = Settings.show_fps
	if InputRig.active_device == "gamepad":
		_bottom_hint_label.text = "[摇杆/十字键] 选择  ·  [A] 确认"
	else:
		_bottom_hint_label.text = ""


func _restore_title_focus() -> void:
	if is_instance_valid(_title_layer):
		_title_layer.visible = true
	if is_instance_valid(_start_btn):
		_start_btn.call_deferred("grab_focus")


func _on_character_chosen(character_id: String) -> void:
	_select_overlay.visible = false
	_difficulty_overlay.open_for_hero(character_id)


func _on_launch_battle_requested(hero_id: String, difficulty_id: String, stage_override: Dictionary) -> void:
	RunSession.configure_run(hero_id, difficulty_id, "stage_01_bamboo", stage_override)
	var battle_scene := "res://scenes/battle/Battle.tscn"
	if ResourceLoader.exists(battle_scene):
		get_tree().change_scene_to_file(battle_scene)
		return
	var who := "魂魄妖梦" if hero_id == "hero_youmu" else "博丽灵梦"
	_select_overlay.show_stage_notice("已选定 %s · 战境场景尚未就绪。" % who)


func _on_pause_requested() -> void:
	if _settings_overlay.visible or _codex_overlay.visible or _select_overlay.visible or _difficulty_overlay.visible:
		return
	_title_layer.visible = false
	_settings_overlay.open_settings(0)


func _on_video_confirm_updated(seconds_left: float, active: bool) -> void:
	_global_confirm_bar.visible = active and not _settings_overlay.visible
	if active:
		_global_confirm_label.text = "画面已切换，%d 秒后自动恢复。" % int(ceil(seconds_left))
