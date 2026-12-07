class_name ProfileSerializer
extends RefCounted

## Reads, validates, normalizes, and writes user://profile.json without overwriting corrupt profiles.

const PROFILE_VERSION := 1
const TOUCH_SCALES: Array[float] = [0.85, 1.0, 1.2]
const SHAKE_LEVELS: Array[float] = [0.0, 0.5, 1.0]


static func load_into(mgr: Node, path: String) -> String:
	if not FileAccess.file_exists(path):
		mgr.kbm_bindings = ControlsCatalog.default_kbm_bindings()
		mgr.gamepad_bindings = ControlsCatalog.default_gamepad_bindings()
		return ""
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return "设置读取失败，本次使用默认配置；原文件保留。"
	var raw_text := file.get_as_text()
	file.close()

	var json := JSON.new()
	if json.parse(raw_text) != OK or not (json.data is Dictionary) or int(json.data.get("version", -1)) != PROFILE_VERSION:
		return "设置文件格式异常，本次使用默认配置；原文件保留。"
	var parsed: Dictionary = json.data

	mgr.player_vfx_opacity = clampf(float(parsed.get("player_vfx_opacity", 0.85)), 0.30, 1.0)
	mgr.always_show_hitbox = bool(parsed.get("always_show_hitbox", false))
	mgr.show_damage_numbers = bool(parsed.get("show_damage_numbers", true))
	mgr.focus_toggle_mode = bool(parsed.get("focus_toggle_mode", false))
	mgr.auto_spell_card = bool(parsed.get("auto_spell_card", false))
	var shake_val := float(parsed.get("screen_shake", 1.0))
	mgr.screen_shake = shake_val if shake_val in SHAKE_LEVELS else 1.0
	mgr.pause_on_focus_loss = bool(parsed.get("pause_on_focus_loss", true))

	mgr.master_volume = _clamp_unit(parsed.get("master_volume", 1.0))
	mgr.music_volume = _clamp_unit(parsed.get("music_volume", 0.85))
	mgr.sfx_volume = _clamp_unit(parsed.get("sfx_volume", 1.0))
	mgr.music_enabled = bool(parsed.get("music_enabled", true))
	mgr.sfx_enabled = bool(parsed.get("sfx_enabled", true))
	mgr.mute_on_focus_loss = bool(parsed.get("mute_on_focus_loss", true))

	var vid: Variant = parsed.get("video", {})
	if vid is Dictionary:
		mgr.monitor_index = VideoApplier.normalize_monitor(int(vid.get("monitor_index", 0)))
		mgr.window_mode = clampi(int(vid.get("window_mode", 0)), 0, 2)
		mgr.resolution = VideoApplier.normalize_resolution(
			Vector2i(int(vid.get("width", 1280)), int(vid.get("height", 720)))
		)
		mgr.vsync = bool(vid.get("vsync", true))
		mgr.max_fps = VideoApplier.normalize_fps(int(vid.get("max_fps", 60)))
		mgr.show_fps = bool(vid.get("show_fps", false))
	mgr.reduced_motion = bool(parsed.get("reduced_motion", false))

	mgr.kbm_bindings = ControlsCatalog.normalize_kbm_bindings(parsed.get("kbm_bindings", null))
	mgr.gamepad_bindings = ControlsCatalog.normalize_gamepad_bindings(parsed.get("gamepad_bindings", null))
	mgr.gamepad_deadzone = clampf(float(parsed.get("gamepad_deadzone", 0.22)), 0.1, 0.45)
	mgr.gamepad_vibration = bool(parsed.get("gamepad_vibration", true))

	mgr.touch_mode = clampi(int(parsed.get("touch_mode", 0)), 0, 2)
	mgr.touch_floating_stick = bool(parsed.get("touch_floating_stick", true))
	mgr.touch_swap_sides = bool(parsed.get("touch_swap_sides", false))
	var ts := float(parsed.get("touch_scale", 1.0))
	mgr.touch_scale = ts if ts in TOUCH_SCALES else 1.0
	mgr.touch_opacity = clampf(float(parsed.get("touch_opacity", 0.85)), 0.35, 1.0)
	mgr.language = "en" if str(parsed.get("language", "zh")) == "en" else "zh"
	return ""


static func save_from(mgr: Node, path: String) -> bool:
	var payload := {
		"version": PROFILE_VERSION,
		"language": mgr.language,
		"player_vfx_opacity": mgr.player_vfx_opacity,
		"always_show_hitbox": mgr.always_show_hitbox,
		"show_damage_numbers": mgr.show_damage_numbers,
		"focus_toggle_mode": mgr.focus_toggle_mode,
		"auto_spell_card": mgr.auto_spell_card,
		"screen_shake": mgr.screen_shake,
		"pause_on_focus_loss": mgr.pause_on_focus_loss,
		"master_volume": mgr.master_volume,
		"music_volume": mgr.music_volume,
		"sfx_volume": mgr.sfx_volume,
		"music_enabled": mgr.music_enabled,
		"sfx_enabled": mgr.sfx_enabled,
		"mute_on_focus_loss": mgr.mute_on_focus_loss,
		"reduced_motion": mgr.reduced_motion,
		"video": {
			"monitor_index": mgr.monitor_index,
			"window_mode": mgr.window_mode,
			"width": mgr.resolution.x,
			"height": mgr.resolution.y,
			"vsync": mgr.vsync,
			"max_fps": mgr.max_fps,
			"show_fps": mgr.show_fps,
		},
		"kbm_bindings": mgr.kbm_bindings,
		"gamepad_bindings": mgr.gamepad_bindings,
		"gamepad_deadzone": mgr.gamepad_deadzone,
		"gamepad_vibration": mgr.gamepad_vibration,
		"touch_mode": mgr.touch_mode,
		"touch_floating_stick": mgr.touch_floating_stick,
		"touch_swap_sides": mgr.touch_swap_sides,
		"touch_scale": mgr.touch_scale,
		"touch_opacity": mgr.touch_opacity,
	}
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_warning("Settings save failed: %s" % error_string(FileAccess.get_open_error()))
		return false
	file.store_string(JSON.stringify(payload, "  "))
	file.close()
	return true


static func _clamp_unit(v: Variant) -> float:
	var f := float(v)
	return clampf(f, 0.0, 1.0) if not is_nan(f) and not is_inf(f) else 1.0
