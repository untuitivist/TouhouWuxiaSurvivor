extends Node

## Persistent settings coordinator (Autoload: Settings).
## Delegates disk I/O to ProfileSerializer and OS windowing to VideoApplier.

signal settings_changed
signal bindings_changed
signal video_confirm_updated(seconds_left: float, active: bool)

const DEFAULT_PROFILE_PATH := "user://profile.json"
const VIDEO_CONFIRM_TIMEOUT := 15.0

# Exposed option lists (forwarded from helpers so callers only touch Settings)
const RESOLUTIONS: Array[Vector2i] = VideoApplier.RESOLUTIONS
const FRAME_LIMITS: Array[int] = VideoApplier.FRAME_LIMITS
const TOUCH_SCALES: Array[float] = ProfileSerializer.TOUCH_SCALES
const SHAKE_LEVELS: Array[float] = ProfileSerializer.SHAKE_LEVELS

# Gameplay & Readability
var player_vfx_opacity: float = 0.85
var always_show_hitbox: bool = false
var show_damage_numbers: bool = true
var focus_toggle_mode: bool = false
var auto_spell_card: bool = false
var screen_shake: float = 1.0
var pause_on_focus_loss: bool = true

# Audio
var master_volume: float = 1.0
var music_volume: float = 0.85
var sfx_volume: float = 1.0
var music_enabled: bool = true
var sfx_enabled: bool = true
var mute_on_focus_loss: bool = true

# Video
var monitor_index: int = 0
var window_mode: int = 0 # 0=windowed, 1=borderless maximized, 2=fullscreen
var resolution: Vector2i = Vector2i(1280, 720)
var vsync: bool = true
var max_fps: int = 60
var show_fps: bool = false
var reduced_motion: bool = false

# Controls: KB/M + Gamepad
var kbm_bindings: Dictionary = ControlsCatalog.default_kbm_bindings()
var gamepad_bindings: Dictionary = ControlsCatalog.default_gamepad_bindings()
var gamepad_deadzone: float = 0.22
var gamepad_vibration: bool = true

# Screen / Touch HUD
var touch_mode: int = 0 # 0=auto, 1=always show, 2=hide
var touch_floating_stick: bool = true
var touch_swap_sides: bool = false
var touch_scale: float = 1.0
var touch_opacity: float = 0.85

# Misc
var language: String = "zh"
var load_warning: String = ""

var _profile_path: String = DEFAULT_PROFILE_PATH
var _pending_video_rollback: Dictionary = {}
var _video_confirm_remaining: float = 0.0
var _focus_muted: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	load_profile()
	apply_all()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED:
		if mute_on_focus_loss:
			_focus_muted = true
			apply_audio()
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN or what == NOTIFICATION_APPLICATION_RESUMED:
		if _focus_muted:
			_focus_muted = false
			apply_audio()


func _process(delta: float) -> void:
	if _video_confirm_remaining <= 0.0:
		return
	_video_confirm_remaining -= delta
	if _video_confirm_remaining <= 0.0:
		revert_pending_video()
	else:
		video_confirm_updated.emit(_video_confirm_remaining, true)


func has_pending_video_confirm() -> bool:
	return _video_confirm_remaining > 0.0


func load_profile(custom_path: String = "") -> void:
	if custom_path != "":
		_profile_path = custom_path
	load_warning = ProfileSerializer.load_into(self, _profile_path)


func save_profile() -> bool:
	if load_warning != "":
		return false
	return ProfileSerializer.save_from(self, _profile_path)


func apply_all() -> void:
	apply_audio()
	apply_video()
	ControlsCatalog.apply_to_input_map(kbm_bindings, gamepad_bindings, gamepad_deadzone)
	settings_changed.emit()
	bindings_changed.emit()


func apply_audio() -> void:
	_set_bus("Master", master_volume, _focus_muted)
	_set_bus("BGM", music_volume, _focus_muted or not music_enabled)
	_set_bus("SFX", sfx_volume, _focus_muted or not sfx_enabled)


func apply_video() -> void:
	monitor_index = VideoApplier.apply(self, window_mode, resolution, vsync, max_fps, monitor_index)


func apply_video_with_confirm(new_mode: int, new_res: Vector2i, new_vsync: bool, new_fps: int, new_monitor: int = -1) -> void:
	if _pending_video_rollback.is_empty():
		_pending_video_rollback = {
			"monitor_index": monitor_index,
			"window_mode": window_mode,
			"resolution": resolution,
			"vsync": vsync,
			"max_fps": max_fps,
		}
	if new_monitor >= 0:
		monitor_index = VideoApplier.normalize_monitor(new_monitor)
	window_mode = clampi(new_mode, 0, 2)
	resolution = VideoApplier.normalize_resolution(new_res)
	vsync = new_vsync
	max_fps = VideoApplier.normalize_fps(new_fps)
	apply_video()
	if PlatformInfo.can_resize_window():
		_video_confirm_remaining = VIDEO_CONFIRM_TIMEOUT
		video_confirm_updated.emit(_video_confirm_remaining, true)
	else:
		_pending_video_rollback.clear()
		save_profile()
	settings_changed.emit()


func toggle_fullscreen_with_confirm() -> void:
	if PlatformInfo.is_web():
		var cur := DisplayServer.window_get_mode()
		DisplayServer.window_set_mode(
			DisplayServer.WINDOW_MODE_WINDOWED if cur == DisplayServer.WINDOW_MODE_FULLSCREEN else DisplayServer.WINDOW_MODE_FULLSCREEN
		)
		return
	if not PlatformInfo.can_resize_window():
		return
	apply_video_with_confirm(0 if window_mode == 2 else 2, resolution, vsync, max_fps)


func confirm_pending_video() -> void:
	_pending_video_rollback.clear()
	_video_confirm_remaining = 0.0
	save_profile()
	video_confirm_updated.emit(0.0, false)
	settings_changed.emit()


func revert_pending_video() -> void:
	if not _pending_video_rollback.is_empty():
		monitor_index = int(_pending_video_rollback.get("monitor_index", 0))
		window_mode = int(_pending_video_rollback["window_mode"])
		resolution = _pending_video_rollback["resolution"]
		vsync = bool(_pending_video_rollback["vsync"])
		max_fps = int(_pending_video_rollback["max_fps"])
		_pending_video_rollback.clear()
		apply_video()
	_video_confirm_remaining = 0.0
	video_confirm_updated.emit(0.0, false)
	settings_changed.emit()


func rebind_kbm(action_id: String, slot: int, entry: Variant) -> String:
	var err := ControlsCatalog.set_kbm_binding(kbm_bindings, action_id, slot, entry)
	if err == "":
		_commit_bindings()
	return err


func reset_kbm_action(action_id: String) -> String:
	var err := ControlsCatalog.reset_kbm_action_primary_only(kbm_bindings, action_id)
	if err == "":
		_commit_bindings()
	return err


func rebind_gamepad(action_id: String, entry: Variant) -> String:
	var err := ControlsCatalog.set_gamepad_binding(gamepad_bindings, action_id, entry)
	if err == "":
		_commit_bindings()
	return err


func reset_gamepad_action(action_id: String) -> String:
	var err := ControlsCatalog.reset_gamepad_action_default(gamepad_bindings, action_id)
	if err == "":
		_commit_bindings()
	return err


func set_gamepad_deadzone(value: float) -> void:
	gamepad_deadzone = clampf(value, 0.1, 0.45)
	_commit_bindings()


func trigger_rumble(weak: float = 0.35, strong: float = 0.2, duration: float = 0.12) -> void:
	if reduced_motion or not gamepad_vibration:
		return
	var pads := Input.get_connected_joypads()
	if not pads.is_empty():
		Input.start_joy_vibration(pads[0], clampf(weak, 0.0, 1.0), clampf(strong, 0.0, 1.0), duration)


func reset_gameplay_defaults() -> void:
	player_vfx_opacity = 0.85
	always_show_hitbox = false
	show_damage_numbers = true
	focus_toggle_mode = false
	auto_spell_card = false
	screen_shake = 1.0
	reduced_motion = false
	pause_on_focus_loss = true
	language = "zh"
	save_profile()
	settings_changed.emit()


func reset_audio_defaults() -> void:
	master_volume = 1.0
	music_volume = 0.85
	sfx_volume = 1.0
	music_enabled = true
	sfx_enabled = true
	mute_on_focus_loss = true
	apply_audio()
	save_profile()
	settings_changed.emit()


func reset_video_defaults() -> void:
	reduced_motion = false
	show_fps = false
	apply_video_with_confirm(0, Vector2i(1280, 720), true, 60, 0)


func reset_kbm_defaults() -> void:
	kbm_bindings = ControlsCatalog.default_kbm_bindings()
	_commit_bindings()


func reset_gamepad_defaults() -> void:
	gamepad_bindings = ControlsCatalog.default_gamepad_bindings()
	gamepad_deadzone = 0.22
	gamepad_vibration = true
	_commit_bindings()


func reset_touch_defaults() -> void:
	touch_mode = 0
	touch_floating_stick = true
	touch_swap_sides = false
	touch_scale = 1.0
	touch_opacity = 0.85
	save_profile()
	settings_changed.emit()


func reset_all_defaults() -> void:
	player_vfx_opacity = 0.85
	always_show_hitbox = false
	show_damage_numbers = true
	focus_toggle_mode = false
	auto_spell_card = false
	screen_shake = 1.0
	reduced_motion = false
	pause_on_focus_loss = true
	language = "zh"
	master_volume = 1.0
	music_volume = 0.85
	sfx_volume = 1.0
	music_enabled = true
	sfx_enabled = true
	mute_on_focus_loss = true
	monitor_index = 0
	window_mode = 0
	resolution = Vector2i(1280, 720)
	vsync = true
	max_fps = 60
	show_fps = false
	kbm_bindings = ControlsCatalog.default_kbm_bindings()
	gamepad_bindings = ControlsCatalog.default_gamepad_bindings()
	gamepad_deadzone = 0.22
	gamepad_vibration = true
	touch_mode = 0
	touch_floating_stick = true
	touch_swap_sides = false
	touch_scale = 1.0
	touch_opacity = 0.85
	_pending_video_rollback.clear()
	_video_confirm_remaining = 0.0
	apply_all()
	save_profile()
	video_confirm_updated.emit(0.0, false)


func _commit_bindings() -> void:
	ControlsCatalog.apply_to_input_map(kbm_bindings, gamepad_bindings, gamepad_deadzone)
	save_profile()
	bindings_changed.emit()
	settings_changed.emit()


func _set_bus(bus_name: String, linear_vol: float, muted: bool) -> void:
	var idx := AudioServer.get_bus_index(bus_name)
	if idx < 0:
		return
	var clamped := clampf(linear_vol, 0.0, 1.0)
	AudioServer.set_bus_mute(idx, muted or clamped <= 0.001)
	AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(clamped, 0.001)))
