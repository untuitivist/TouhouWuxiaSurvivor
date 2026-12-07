extends Node

## Persistent settings & profile manager (Autoload: Settings).
## Covers Audio, Video (with 15s confirmation rollback), KB/M + Gamepad bindings, Touch HUD, and Language.

signal settings_changed
signal bindings_changed
signal video_confirm_updated(seconds_left: float, active: bool)

const PROFILE_VERSION := 1
const DEFAULT_PROFILE_PATH := "user://profile.json"
const VIDEO_CONFIRM_TIMEOUT := 15.0

const RESOLUTIONS: Array[Vector2i] = [
	Vector2i(640, 360),
	Vector2i(960, 540),
	Vector2i(1280, 720),
	Vector2i(1600, 900),
	Vector2i(1920, 1080),
	Vector2i(2560, 1440),
	Vector2i(3840, 2160),
]
const FRAME_LIMITS: Array[int] = [30, 60, 120, 144, 0]
const TOUCH_SCALES: Array[float] = [0.85, 1.0, 1.2]
const SHAKE_LEVELS: Array[float] = [0.0, 0.5, 1.0]

# Gameplay & Readability
var player_vfx_opacity: float = 0.85
var always_show_hitbox: bool = false
var show_damage_numbers: bool = true
var focus_toggle_mode: bool = false # false=hold, true=toggle
var auto_spell_card: bool = false
var screen_shake: float = 1.0 # 0.0 | 0.5 | 1.0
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
	load_warning = ""
	if not FileAccess.file_exists(_profile_path):
		kbm_bindings = ControlsCatalog.default_kbm_bindings()
		gamepad_bindings = ControlsCatalog.default_gamepad_bindings()
		return
	var file := FileAccess.open(_profile_path, FileAccess.READ)
	if file == null:
		load_warning = "设置读取失败，本次使用默认配置；原文件保留。"
		return
	var raw_text := file.get_as_text()
	file.close()
	var json := JSON.new()
	if json.parse(raw_text) != OK or not (json.data is Dictionary) or int(json.data.get("version", -1)) != PROFILE_VERSION:
		load_warning = "设置文件格式异常，本次使用默认配置；原文件保留。"
		return
	var parsed: Dictionary = json.data

	player_vfx_opacity = clampf(float(parsed.get("player_vfx_opacity", 0.85)), 0.30, 1.0)
	always_show_hitbox = bool(parsed.get("always_show_hitbox", false))
	show_damage_numbers = bool(parsed.get("show_damage_numbers", true))
	focus_toggle_mode = bool(parsed.get("focus_toggle_mode", false))
	auto_spell_card = bool(parsed.get("auto_spell_card", false))
	var shake_val := float(parsed.get("screen_shake", 1.0))
	screen_shake = shake_val if shake_val in SHAKE_LEVELS else 1.0
	pause_on_focus_loss = bool(parsed.get("pause_on_focus_loss", true))

	master_volume = _clamp_unit(parsed.get("master_volume", 1.0))
	music_volume = _clamp_unit(parsed.get("music_volume", 0.85))
	sfx_volume = _clamp_unit(parsed.get("sfx_volume", 1.0))
	music_enabled = bool(parsed.get("music_enabled", true))
	sfx_enabled = bool(parsed.get("sfx_enabled", true))
	mute_on_focus_loss = bool(parsed.get("mute_on_focus_loss", true))

	var vid: Variant = parsed.get("video", {})
	if vid is Dictionary:
		monitor_index = _normalize_monitor(int(vid.get("monitor_index", 0)))
		window_mode = clampi(int(vid.get("window_mode", 0)), 0, 2)
		var res_cand := Vector2i(int(vid.get("width", 1280)), int(vid.get("height", 720)))
		resolution = res_cand if res_cand in RESOLUTIONS else Vector2i(1280, 720)
		vsync = bool(vid.get("vsync", true))
		max_fps = _normalize_fps(int(vid.get("max_fps", 60)))
		show_fps = bool(vid.get("show_fps", false))
	reduced_motion = bool(parsed.get("reduced_motion", false))

	kbm_bindings = ControlsCatalog.normalize_kbm_bindings(parsed.get("kbm_bindings", null))
	gamepad_bindings = ControlsCatalog.normalize_gamepad_bindings(parsed.get("gamepad_bindings", null))
	gamepad_deadzone = clampf(float(parsed.get("gamepad_deadzone", 0.22)), 0.1, 0.45)
	gamepad_vibration = bool(parsed.get("gamepad_vibration", true))

	touch_mode = clampi(int(parsed.get("touch_mode", 0)), 0, 2)
	touch_floating_stick = bool(parsed.get("touch_floating_stick", true))
	touch_swap_sides = bool(parsed.get("touch_swap_sides", false))
	var ts := float(parsed.get("touch_scale", 1.0))
	touch_scale = ts if ts in TOUCH_SCALES else 1.0
	touch_opacity = clampf(float(parsed.get("touch_opacity", 0.85)), 0.35, 1.0)
	language = "en" if str(parsed.get("language", "zh")) == "en" else "zh"


func save_profile() -> bool:
	if load_warning != "":
		return false
	var payload := {
		"version": PROFILE_VERSION,
		"language": language,
		"player_vfx_opacity": player_vfx_opacity,
		"always_show_hitbox": always_show_hitbox,
		"show_damage_numbers": show_damage_numbers,
		"focus_toggle_mode": focus_toggle_mode,
		"auto_spell_card": auto_spell_card,
		"screen_shake": screen_shake,
		"pause_on_focus_loss": pause_on_focus_loss,
		"master_volume": master_volume,
		"music_volume": music_volume,
		"sfx_volume": sfx_volume,
		"music_enabled": music_enabled,
		"sfx_enabled": sfx_enabled,
		"mute_on_focus_loss": mute_on_focus_loss,
		"reduced_motion": reduced_motion,
		"video": {
			"monitor_index": monitor_index,
			"window_mode": window_mode,
			"width": resolution.x,
			"height": resolution.y,
			"vsync": vsync,
			"max_fps": max_fps,
			"show_fps": show_fps,
		},
		"kbm_bindings": kbm_bindings,
		"gamepad_bindings": gamepad_bindings,
		"gamepad_deadzone": gamepad_deadzone,
		"gamepad_vibration": gamepad_vibration,
		"touch_mode": touch_mode,
		"touch_floating_stick": touch_floating_stick,
		"touch_swap_sides": touch_swap_sides,
		"touch_scale": touch_scale,
		"touch_opacity": touch_opacity,
	}
	var file := FileAccess.open(_profile_path, FileAccess.WRITE)
	if file == null:
		push_warning("Settings save failed: %s" % error_string(FileAccess.get_open_error()))
		return false
	file.store_string(JSON.stringify(payload, "  "))
	file.close()
	return true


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
	Engine.max_fps = max_fps
	if not PlatformInfo.can_resize_window():
		return
	DisplayServer.window_set_vsync_mode(
		DisplayServer.VSYNC_ENABLED if vsync else DisplayServer.VSYNC_DISABLED
	)
	if not is_inside_tree() or DisplayServer.get_name() == "headless":
		return
	var root := get_tree().root
	if root == null:
		return
	var screen := _normalize_monitor(monitor_index)
	monitor_index = screen
	root.mode = Window.MODE_WINDOWED
	root.borderless = (window_mode == 1)
	root.min_size = Vector2i(640, 360)
	if root.current_screen != screen:
		root.current_screen = screen
	if window_mode == 2:
		root.mode = Window.MODE_FULLSCREEN
		return
	var usable := DisplayServer.screen_get_usable_rect(screen)
	if window_mode == 1:
		root.size = usable.size
		root.position = usable.position
		root.mode = Window.MODE_MAXIMIZED
		return

	# Windowed mode: reserve room for OS titlebar & frame so the titlebar is never pushed off-screen.
	var deco := root.get_size_with_decorations() - root.size
	var border_w := maxi(deco.x, 16)
	var titlebar_h := maxi(deco.y, 38)
	var max_client := Vector2i(
		maxi(640, usable.size.x - border_w),
		maxi(360, usable.size.y - titlebar_h)
	)
	var target_size := Vector2i(
		mini(resolution.x, max_client.x),
		mini(resolution.y, max_client.y)
	)
	root.size = target_size
	var centered := usable.position + (usable.size - target_size) / 2
	centered.y = maxi(centered.y, usable.position.y + titlebar_h)
	centered.x = maxi(centered.x, usable.position.x + border_w / 2)
	root.position = centered


func apply_video_with_confirm(new_mode: int, new_res: Vector2i, new_vsync: bool, new_fps: int, new_monitor: int = -1) -> void:
	if _pending_video_rollback.is_empty():
		_pending_video_rollback = _snapshot_video()
	if new_monitor >= 0:
		monitor_index = _normalize_monitor(new_monitor)
	window_mode = clampi(new_mode, 0, 2)
	resolution = new_res if new_res in RESOLUTIONS else Vector2i(1280, 720)
	vsync = new_vsync
	max_fps = _normalize_fps(new_fps)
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
	var next_mode := 0 if window_mode == 2 else 2
	apply_video_with_confirm(next_mode, resolution, vsync, max_fps)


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
		ControlsCatalog.apply_to_input_map(kbm_bindings, gamepad_bindings, gamepad_deadzone)
		save_profile()
		bindings_changed.emit()
		settings_changed.emit()
	return err


func reset_kbm_action(action_id: String) -> String:
	var err := ControlsCatalog.reset_kbm_action_primary_only(kbm_bindings, action_id)
	if err == "":
		ControlsCatalog.apply_to_input_map(kbm_bindings, gamepad_bindings, gamepad_deadzone)
		save_profile()
		bindings_changed.emit()
		settings_changed.emit()
	return err


func rebind_gamepad(action_id: String, entry: Variant) -> String:
	var err := ControlsCatalog.set_gamepad_binding(gamepad_bindings, action_id, entry)
	if err == "":
		ControlsCatalog.apply_to_input_map(kbm_bindings, gamepad_bindings, gamepad_deadzone)
		save_profile()
		bindings_changed.emit()
		settings_changed.emit()
	return err


func reset_gamepad_action(action_id: String) -> String:
	var err := ControlsCatalog.reset_gamepad_action_default(gamepad_bindings, action_id)
	if err == "":
		ControlsCatalog.apply_to_input_map(kbm_bindings, gamepad_bindings, gamepad_deadzone)
		save_profile()
		bindings_changed.emit()
		settings_changed.emit()
	return err


func set_gamepad_deadzone(value: float) -> void:
	gamepad_deadzone = clampf(value, 0.1, 0.45)
	ControlsCatalog.apply_to_input_map(kbm_bindings, gamepad_bindings, gamepad_deadzone)
	save_profile()
	settings_changed.emit()


func trigger_rumble(weak: float = 0.35, strong: float = 0.2, duration: float = 0.12) -> void:
	if reduced_motion or not gamepad_vibration:
		return
	var pads := Input.get_connected_joypads()
	if pads.is_empty():
		return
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


func reset_kbm_defaults() -> void:
	kbm_bindings = ControlsCatalog.default_kbm_bindings()
	ControlsCatalog.apply_to_input_map(kbm_bindings, gamepad_bindings, gamepad_deadzone)
	save_profile()
	bindings_changed.emit()
	settings_changed.emit()


func reset_gamepad_defaults() -> void:
	gamepad_bindings = ControlsCatalog.default_gamepad_bindings()
	gamepad_deadzone = 0.22
	gamepad_vibration = true
	ControlsCatalog.apply_to_input_map(kbm_bindings, gamepad_bindings, gamepad_deadzone)
	save_profile()
	bindings_changed.emit()
	settings_changed.emit()


func reset_touch_defaults() -> void:
	touch_mode = 0
	touch_floating_stick = true
	touch_swap_sides = false
	touch_scale = 1.0
	touch_opacity = 0.85
	save_profile()
	settings_changed.emit()


func _snapshot_video() -> Dictionary:
	return {
		"monitor_index": monitor_index,
		"window_mode": window_mode,
		"resolution": resolution,
		"vsync": vsync,
		"max_fps": max_fps,
	}


func _normalize_monitor(idx: int) -> int:
	var count := DisplayServer.get_screen_count()
	if count <= 0:
		return 0
	return clampi(idx, 0, count - 1)


func _set_bus(bus_name: String, linear_vol: float, muted: bool) -> void:
	var idx := AudioServer.get_bus_index(bus_name)
	if idx < 0:
		return
	var clamped := clampf(linear_vol, 0.0, 1.0)
	AudioServer.set_bus_mute(idx, muted or clamped <= 0.001)
	AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(clamped, 0.001)))


func _clamp_unit(v: Variant) -> float:
	var f := float(v)
	return clampf(f, 0.0, 1.0) if not is_nan(f) and not is_inf(f) else 1.0


func _normalize_fps(val: int) -> int:
	if val in FRAME_LIMITS:
		return val
	var best := 60
	var best_dist := 999999
	for cand in FRAME_LIMITS:
		if cand == 0:
			continue
		var d := absi(cand - val)
		if d < best_dist:
			best_dist = d
			best = cand
	return best
