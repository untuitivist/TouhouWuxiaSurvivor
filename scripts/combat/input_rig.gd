extends Node

## Unified three-platform combat input hub (Autoload: InputRig).
## Merges Keyboard/Mouse, Gamepad (left stick + D-pad + buttons), and Touch HUD.
## Includes short action input buffers (0.12s) for crisp wuxia dash/spell responsiveness.

signal device_changed(device: String) # "kbm" | "gamepad" | "touch"
signal pause_requested
signal focus_lost_pause_requested
signal inspect_requested
signal debug_toggled

const BUFFER_WINDOW := 0.12

var active_device: String = "kbm"
var is_capturing_binding: bool = false
var seen_touch_input: bool = false

# Touch state fed by TouchOverlay
var touch_move_vec: Vector2 = Vector2.ZERO
var touch_focus_held: bool = false

var _focus_toggled: bool = false
var _dash_buffer: float = 0.0
var _spell_buffer: float = 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if PlatformInfo.has_touchscreen():
		active_device = "touch"


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED:
		clear_transient_state()
		if Settings.pause_on_focus_loss:
			focus_lost_pause_requested.emit()


func _input(event: InputEvent) -> void:
	if is_capturing_binding:
		return

	if event is InputEventScreenTouch or event is InputEventScreenDrag:
		seen_touch_input = true
		_set_device("touch")
		return

	if event is InputEventJoypadButton:
		if event.pressed:
			_set_device("gamepad")
	elif event is InputEventJoypadMotion:
		if absf(event.axis_value) > maxf(Settings.gamepad_deadzone, 0.25):
			_set_device("gamepad")
	elif event is InputEventKey:
		if event.pressed and not event.echo:
			_set_device("kbm")
	elif event is InputEventMouseButton:
		if event.pressed:
			_set_device("kbm")

	if event.is_action_pressed(ControlsCatalog.ACTION_FULLSCREEN, false):
		Settings.toggle_fullscreen_with_confirm()
		get_viewport().set_input_as_handled()
		return

	if event.is_action_pressed(ControlsCatalog.ACTION_DEBUG, false):
		debug_toggled.emit()
		get_viewport().set_input_as_handled()
		return

	if event.is_action_pressed(ControlsCatalog.ACTION_PAUSE, false):
		pause_requested.emit()
		return

	if event.is_action_pressed(ControlsCatalog.ACTION_INSPECT, false):
		inspect_requested.emit()
		return

	if Settings.focus_toggle_mode and event.is_action_pressed(ControlsCatalog.ACTION_FOCUS, false):
		_focus_toggled = not _focus_toggled

	if event.is_action_pressed(ControlsCatalog.ACTION_DASH, false):
		_dash_buffer = BUFFER_WINDOW
	if event.is_action_pressed(ControlsCatalog.ACTION_SPELL, false):
		_spell_buffer = BUFFER_WINDOW


func _process(delta: float) -> void:
	if _dash_buffer > 0.0:
		_dash_buffer = maxf(0.0, _dash_buffer - delta)
	if _spell_buffer > 0.0:
		_spell_buffer = maxf(0.0, _spell_buffer - delta)


func push_touch_dash() -> void:
	seen_touch_input = true
	_set_device("touch")
	_dash_buffer = BUFFER_WINDOW


func push_touch_spell() -> void:
	seen_touch_input = true
	_set_device("touch")
	_spell_buffer = BUFFER_WINDOW


func push_touch_pause() -> void:
	seen_touch_input = true
	_set_device("touch")
	pause_requested.emit()


func push_touch_inspect() -> void:
	seen_touch_input = true
	_set_device("touch")
	inspect_requested.emit()


func get_move_vector() -> Vector2:
	if is_capturing_binding:
		return Vector2.ZERO
	if touch_move_vec.length_squared() > 0.001:
		return touch_move_vec.limit_length(1.0)

	# Analog left stick on active gamepad
	var pads := Input.get_connected_joypads()
	if not pads.is_empty():
		var stick := Vector2(
			Input.get_joy_axis(pads[0], JOY_AXIS_LEFT_X),
			Input.get_joy_axis(pads[0], JOY_AXIS_LEFT_Y)
		)
		var dz := Settings.gamepad_deadzone
		var mag := stick.length()
		if mag > dz:
			var scaled := clampf((mag - dz) / (1.0 - dz), 0.0, 1.0)
			return stick.normalized() * scaled

	var digital := Input.get_vector(
		ControlsCatalog.ACTION_LEFT,
		ControlsCatalog.ACTION_RIGHT,
		ControlsCatalog.ACTION_UP,
		ControlsCatalog.ACTION_DOWN
	)
	return digital.limit_length(1.0)


func toggle_touch_focus() -> void:
	seen_touch_input = true
	_set_device("touch")
	_focus_toggled = not _focus_toggled


func is_focusing() -> bool:
	if is_capturing_binding:
		return false
	if Settings.focus_toggle_mode:
		return _focus_toggled
	if touch_focus_held:
		return true
	if Input.is_action_pressed(ControlsCatalog.ACTION_FOCUS):
		return true
	# Left trigger analog focus shortcut on gamepad when not rebound away
	var pads := Input.get_connected_joypads()
	if not pads.is_empty() and Input.get_joy_axis(pads[0], JOY_AXIS_TRIGGER_LEFT) > 0.45:
		return true
	return false


func consume_dash_pressed() -> bool:
	if is_capturing_binding or _dash_buffer <= 0.0:
		return false
	_dash_buffer = 0.0
	return true


func consume_spell_pressed() -> bool:
	if is_capturing_binding or _spell_buffer <= 0.0:
		return false
	_spell_buffer = 0.0
	return true


func clear_transient_state() -> void:
	touch_move_vec = Vector2.ZERO
	touch_focus_held = false
	_focus_toggled = false
	_dash_buffer = 0.0
	_spell_buffer = 0.0


func should_show_touch_hud() -> bool:
	if Settings.touch_mode == 2:
		return false
	if Settings.touch_mode == 1:
		return true
	return seen_touch_input or PlatformInfo.has_touchscreen()


func get_action_hint(action_id: String) -> String:
	if active_device == "touch":
		match action_id:
			ControlsCatalog.ACTION_DASH: return "闪身键"
			ControlsCatalog.ACTION_FOCUS: return "凝神键"
			ControlsCatalog.ACTION_SPELL: return "绝学键"
			ControlsCatalog.ACTION_PAUSE: return "暂停"
			ControlsCatalog.ACTION_INSPECT: return "构筑"
			_: return "摇杆"
	return ControlsCatalog.get_hint(action_id, active_device, false)


func _set_device(next: String) -> void:
	if active_device == next:
		return
	active_device = next
	device_changed.emit(next)
