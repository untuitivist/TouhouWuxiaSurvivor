class_name TouchOverlay
extends Control

## Adaptive multi-touch HUD for Mobile & Web touchscreens.
## Supports floating or fixed left stick + right-side Dash / Focus / Spell buttons + Pause / Build shortcuts.

const COLOR_PAPER := Color(0.902, 0.875, 0.827, 1.0)
const COLOR_INK := Color(0.067, 0.086, 0.11, 0.72)
const COLOR_JADE := Color(0.455, 0.753, 0.678, 1.0)
const COLOR_VERMILION := Color(0.808, 0.255, 0.224, 1.0)
const COLOR_GOLD := Color(0.878, 0.718, 0.376, 1.0)

var combat_active: bool = false
var force_preview: bool = false
var spell_ready: bool = true

var _move_pointer: int = -1
var _focus_pointer: int = -1
var _dash_pointer: int = -1
var _spell_pointer: int = -1
var _stick_origin: Vector2 = Vector2.ZERO
var _stick_vec: Vector2 = Vector2.ZERO

# Computed dynamically from viewport & safe area
var _default_stick_center: Vector2 = Vector2(165.0, 540.0)
var _dash_center: Vector2 = Vector2(1130.0, 560.0)
var _focus_center: Vector2 = Vector2(990.0, 610.0)
var _spell_center: Vector2 = Vector2(1070.0, 420.0)
var _pause_rect: Rect2 = Rect2(1180.0, 20.0, 80.0, 44.0)
var _inspect_rect: Rect2 = Rect2(1088.0, 20.0, 80.0, 44.0)
var _stick_radius: float = 78.0
var _btn_radius: float = 52.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	Settings.settings_changed.connect(_refresh_visibility)
	InputRig.device_changed.connect(func(_d: String) -> void: _refresh_visibility())
	get_viewport().size_changed.connect(_recompute_layout)
	_recompute_layout()
	_refresh_visibility()


func set_combat_active(active: bool) -> void:
	combat_active = active
	if not active:
		reset_pointers()
	_refresh_visibility()


func reset_pointers() -> void:
	_move_pointer = -1
	_focus_pointer = -1
	_dash_pointer = -1
	_spell_pointer = -1
	_stick_vec = Vector2.ZERO
	_stick_origin = _default_stick_center
	InputRig.touch_move_vec = Vector2.ZERO
	InputRig.touch_focus_held = false
	queue_redraw()


func set_force_preview(preview: bool) -> void:
	force_preview = preview
	if not preview and not combat_active:
		reset_pointers()
	_refresh_visibility()


func _refresh_visibility() -> void:
	_recompute_layout()
	var show_now := force_preview or (combat_active and InputRig.should_show_touch_hud())
	if not show_now:
		reset_pointers()
	visible = show_now
	queue_redraw()


func _recompute_layout() -> void:
	var vp := get_viewport_rect().size
	if vp.x <= 0.0 or vp.y <= 0.0:
		return
	var safe := PlatformInfo.get_safe_margins(vp)
	var sc := Settings.touch_scale
	_stick_radius = 78.0 * sc
	_btn_radius = 52.0 * sc

	if Settings.touch_swap_sides:
		_default_stick_center = Vector2(
			safe.end.x - 110.0 - _stick_radius * 0.7,
			safe.end.y - 88.0 - _stick_radius * 0.65
		)
		_dash_center = Vector2(safe.position.x + 98.0 * sc, safe.end.y - 118.0 * sc)
		_focus_center = Vector2(safe.position.x + 224.0 * sc, safe.end.y - 78.0 * sc)
		_spell_center = Vector2(safe.position.x + 168.0 * sc, safe.end.y - 234.0 * sc)
	else:
		_default_stick_center = Vector2(
			safe.position.x + 110.0 + _stick_radius * 0.7,
			safe.end.y - 88.0 - _stick_radius * 0.65
		)
		_dash_center = Vector2(safe.end.x - 98.0 * sc, safe.end.y - 118.0 * sc)
		_focus_center = Vector2(safe.end.x - 224.0 * sc, safe.end.y - 78.0 * sc)
		_spell_center = Vector2(safe.end.x - 168.0 * sc, safe.end.y - 234.0 * sc)
	if _move_pointer < 0:
		_stick_origin = _default_stick_center

	var top_y := safe.position.y + 18.0
	var btn_w := 82.0 * clampf(sc, 0.9, 1.15)
	var btn_h := 42.0 * clampf(sc, 0.9, 1.15)
	_pause_rect = Rect2(safe.end.x - btn_w - 18.0, top_y, btn_w, btn_h)
	_inspect_rect = Rect2(_pause_rect.position.x - btn_w - 12.0, top_y, btn_w, btn_h)


func _input(event: InputEvent) -> void:
	if not visible or InputRig.is_capturing_binding:
		return

	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if not touch.pressed:
			var owned := false
			if touch.index == _move_pointer:
				_move_pointer = -1
				_stick_vec = Vector2.ZERO
				_stick_origin = _default_stick_center
				InputRig.touch_move_vec = Vector2.ZERO
				owned = true
			if touch.index == _focus_pointer:
				_focus_pointer = -1
				InputRig.touch_focus_held = false
				owned = true
			if touch.index == _dash_pointer:
				_dash_pointer = -1
				owned = true
			if touch.index == _spell_pointer:
				_spell_pointer = -1
				owned = true
			if owned:
				queue_redraw()
				get_viewport().set_input_as_handled()
			return

		var pos := touch.position
		if _pause_rect.has_point(pos):
			InputRig.push_touch_pause()
			get_viewport().set_input_as_handled()
			return
		if _inspect_rect.has_point(pos):
			InputRig.push_touch_inspect()
			get_viewport().set_input_as_handled()
			return
		if pos.distance_to(_dash_center) <= _btn_radius * 1.18 and _dash_pointer < 0:
			_dash_pointer = touch.index
			InputRig.push_touch_dash()
			queue_redraw()
			get_viewport().set_input_as_handled()
			return
		if pos.distance_to(_focus_center) <= _btn_radius * 1.1 and _focus_pointer < 0:
			_focus_pointer = touch.index
			if Settings.focus_toggle_mode:
				InputRig.toggle_touch_focus()
			else:
				InputRig.touch_focus_held = true
			queue_redraw()
			get_viewport().set_input_as_handled()
			return
		if pos.distance_to(_spell_center) <= _btn_radius * 1.12 and _spell_pointer < 0:
			_spell_pointer = touch.index
			InputRig.push_touch_spell()
			queue_redraw()
			get_viewport().set_input_as_handled()
			return

		var vp := get_viewport_rect().size
		if _move_pointer < 0:
			var in_stick_half := (pos.x >= vp.x * 0.5) if Settings.touch_swap_sides else (pos.x <= vp.x * 0.5)
			if Settings.touch_floating_stick and in_stick_half and pos.y >= vp.y * 0.2:
				_move_pointer = touch.index
				_stick_origin = pos
				_update_stick(pos)
				get_viewport().set_input_as_handled()
				return
			elif not Settings.touch_floating_stick and pos.distance_to(_default_stick_center) <= _stick_radius * 1.45:
				_move_pointer = touch.index
				_stick_origin = _default_stick_center
				_update_stick(pos)
				get_viewport().set_input_as_handled()
				return

	elif event is InputEventScreenDrag:
		var drag := event as InputEventScreenDrag
		if drag.index == _move_pointer:
			_update_stick(drag.position)
			get_viewport().set_input_as_handled()


func _update_stick(pos: Vector2) -> void:
	var raw := (pos - _stick_origin) / _stick_radius
	if raw.length() < 0.14:
		_stick_vec = Vector2.ZERO
	else:
		_stick_vec = raw.limit_length(1.0)
	InputRig.touch_move_vec = _stick_vec
	queue_redraw()


func _draw() -> void:
	if not visible:
		return
	var alpha := Settings.touch_opacity
	var font := ThemeDB.fallback_font
	var font_size := int(round(18.0 * Settings.touch_scale))

	# Left virtual stick
	var stick_col := Color(COLOR_JADE, 0.85 * alpha)
	draw_circle(_stick_origin, _stick_radius, Color(COLOR_INK, 0.55 * alpha))
	draw_arc(_stick_origin, _stick_radius, 0.0, TAU, 40, stick_col, 2.5, true)
	var knob_pos := _stick_origin + _stick_vec * (_stick_radius * 0.65)
	draw_circle(knob_pos, _stick_radius * 0.34, Color(COLOR_PAPER, 0.82 * alpha))

	# Action buttons
	_draw_action_disc(_dash_center, _btn_radius, "闪身", COLOR_VERMILION if _dash_pointer >= 0 else COLOR_GOLD, alpha, font, font_size)
	_draw_action_disc(_focus_center, _btn_radius * 0.88, "凝神", COLOR_JADE if InputRig.is_focusing() else COLOR_PAPER, alpha, font, font_size - 1)
	var spell_col := COLOR_VERMILION if spell_ready else Color(0.55, 0.58, 0.62, 1.0)
	_draw_action_disc(_spell_center, _btn_radius * 0.92, "绝学", spell_col, alpha, font, font_size - 1)

	# Top-right shortcuts
	_draw_top_chip(_pause_rect, "暂停", alpha, font)
	_draw_top_chip(_inspect_rect, "构筑", alpha, font)


func _draw_action_disc(center: Vector2, radius: float, label: String, ring_color: Color, alpha: float, font: Font, font_size: int) -> void:
	draw_circle(center, radius, Color(COLOR_INK, 0.7 * alpha))
	draw_arc(center, radius, 0.0, TAU, 36, Color(ring_color, 0.92 * alpha), 3.0, true)
	var text_size := font.get_string_size(label, HORIZONTAL_ALIGNMENT_CENTER, -1, font_size)
	draw_string(font, center + Vector2(-text_size.x * 0.5, text_size.y * 0.32), label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color(COLOR_PAPER, 0.95 * alpha))


func _draw_top_chip(rect: Rect2, label: String, alpha: float, font: Font) -> void:
	draw_rect(rect, Color(COLOR_INK, 0.72 * alpha), true)
	draw_rect(rect, Color(COLOR_PAPER, 0.55 * alpha), false, 1.5)
	var fs := 16
	var ts := font.get_string_size(label, HORIZONTAL_ALIGNMENT_CENTER, -1, fs)
	draw_string(font, rect.get_center() + Vector2(-ts.x * 0.5, ts.y * 0.32), label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(COLOR_PAPER, 0.95 * alpha))
