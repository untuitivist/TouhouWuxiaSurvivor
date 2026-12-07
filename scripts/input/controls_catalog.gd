class_name ControlsCatalog
extends RefCounted

## Unified bindings catalog for Keyboard + Mouse and Gamepad.
## Each KB/M binding slot is either null or {"type":"key","code":int} / {"type":"mouse","button":int}.
## Each Gamepad binding is either null or {"type":"joy_btn","button":int} / {"type":"joy_axis","axis":int,"sign":int}.

const ACTION_UP := "move_up"
const ACTION_DOWN := "move_down"
const ACTION_LEFT := "move_left"
const ACTION_RIGHT := "move_right"
const ACTION_FOCUS := "focus"
const ACTION_DASH := "dash"
const ACTION_SPELL := "spell_card"
const ACTION_PAUSE := "pause"
const ACTION_INSPECT := "inspect_build"
const ACTION_FULLSCREEN := "fullscreen"
const ACTION_DEBUG := "debug_overlay"
const ACTION_CHOICE_1 := "choice_1"
const ACTION_CHOICE_2 := "choice_2"
const ACTION_CHOICE_3 := "choice_3"

const ACTIONS: Array[Dictionary] = [
	{"id": ACTION_UP, "label": "向上移动", "kbm": [{"type": "key", "code": KEY_W}, {"type": "key", "code": KEY_UP}], "pad": {"type": "joy_btn", "button": JOY_BUTTON_DPAD_UP}},
	{"id": ACTION_DOWN, "label": "向下移动", "kbm": [{"type": "key", "code": KEY_S}, {"type": "key", "code": KEY_DOWN}], "pad": {"type": "joy_btn", "button": JOY_BUTTON_DPAD_DOWN}},
	{"id": ACTION_LEFT, "label": "向左移动", "kbm": [{"type": "key", "code": KEY_A}, {"type": "key", "code": KEY_LEFT}], "pad": {"type": "joy_btn", "button": JOY_BUTTON_DPAD_LEFT}},
	{"id": ACTION_RIGHT, "label": "向右移动", "kbm": [{"type": "key", "code": KEY_D}, {"type": "key", "code": KEY_RIGHT}], "pad": {"type": "joy_btn", "button": JOY_BUTTON_DPAD_RIGHT}},
	{"id": ACTION_FOCUS, "label": "凝神慢移 / 判定点", "kbm": [{"type": "key", "code": KEY_SHIFT}, null], "pad": {"type": "joy_btn", "button": JOY_BUTTON_LEFT_SHOULDER}},
	{"id": ACTION_DASH, "label": "轻功闪身", "kbm": [{"type": "key", "code": KEY_SPACE}, {"type": "mouse", "button": MOUSE_BUTTON_RIGHT}], "pad": {"type": "joy_btn", "button": JOY_BUTTON_A}},
	{"id": ACTION_SPELL, "label": "发动绝学符卡", "kbm": [{"type": "key", "code": KEY_X}, {"type": "key", "code": KEY_J}], "pad": {"type": "joy_btn", "button": JOY_BUTTON_X}},
	{"id": ACTION_PAUSE, "label": "暂停 / 返回", "kbm": [{"type": "key", "code": KEY_ESCAPE}, {"type": "key", "code": KEY_P}], "pad": {"type": "joy_btn", "button": JOY_BUTTON_START}},
	{"id": ACTION_INSPECT, "label": "属性与构筑", "kbm": [{"type": "key", "code": KEY_E}, null], "pad": {"type": "joy_btn", "button": JOY_BUTTON_Y}},
	{"id": ACTION_FULLSCREEN, "label": "切换全屏", "kbm": [{"type": "key", "code": KEY_F11}, null], "pad": null},
	{"id": ACTION_DEBUG, "label": "诊断信息", "kbm": [{"type": "key", "code": KEY_F3}, null], "pad": {"type": "joy_btn", "button": JOY_BUTTON_BACK}},
	{"id": ACTION_CHOICE_1, "label": "三选一 · 第一项", "kbm": [{"type": "key", "code": KEY_1}, {"type": "key", "code": KEY_KP_1}], "pad": {"type": "joy_btn", "button": JOY_BUTTON_DPAD_LEFT}},
	{"id": ACTION_CHOICE_2, "label": "三选一 · 第二项", "kbm": [{"type": "key", "code": KEY_2}, {"type": "key", "code": KEY_KP_2}], "pad": {"type": "joy_btn", "button": JOY_BUTTON_DPAD_UP}},
	{"id": ACTION_CHOICE_3, "label": "三选一 · 第三项", "kbm": [{"type": "key", "code": KEY_3}, {"type": "key", "code": KEY_KP_3}], "pad": {"type": "joy_btn", "button": JOY_BUTTON_DPAD_RIGHT}},
]

# Gamepad actions that are allowed to share D-pad with choice_1..3 because upgrade overlay pauses combat.
const CHOICE_ACTIONS: Array[String] = [ACTION_CHOICE_1, ACTION_CHOICE_2, ACTION_CHOICE_3]

static var _kbm_hints: Dictionary = {}
static var _pad_hints: Dictionary = {}


static func default_kbm_bindings() -> Dictionary:
	var result := {}
	for def in ACTIONS:
		var slots: Array = []
		for item in def["kbm"]:
			slots.append(item.duplicate(true) if item is Dictionary else null)
		result[def["id"]] = slots
	return result


static func default_gamepad_bindings() -> Dictionary:
	var result := {}
	for def in ACTIONS:
		var item: Variant = def["pad"]
		result[def["id"]] = item.duplicate(true) if item is Dictionary else null
	return result


static func action_label(action_id: String) -> String:
	for def in ACTIONS:
		if def["id"] == action_id:
			return def["label"]
	return action_id


static func is_valid_kbm_entry(entry: Variant) -> bool:
	if entry == null:
		return true
	if not (entry is Dictionary):
		return false
	var t := str(entry.get("type", ""))
	if t == "key":
		var code := int(entry.get("code", KEY_NONE))
		if code in [KEY_NONE, KEY_UNKNOWN, KEY_TAB, KEY_DELETE]:
			return false
		return code >= 32
	if t == "mouse":
		var btn := int(entry.get("button", 0))
		# Reserve Left Click for UI interaction; allow Right / Middle / Side buttons.
		return btn in [MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE, MOUSE_BUTTON_XBUTTON1, MOUSE_BUTTON_XBUTTON2]
	return false


static func is_valid_gamepad_entry(entry: Variant) -> bool:
	if entry == null:
		return true
	if not (entry is Dictionary):
		return false
	var t := str(entry.get("type", ""))
	if t == "joy_btn":
		var btn := int(entry.get("button", -1))
		return btn >= 0 and btn <= JOY_BUTTON_MAX
	if t == "joy_axis":
		var axis := int(entry.get("axis", -1))
		var sign_val := int(entry.get("sign", 1))
		return axis in [JOY_AXIS_TRIGGER_LEFT, JOY_AXIS_TRIGGER_RIGHT] and sign_val in [-1, 1]
	return false


static func entry_signature(entry: Variant) -> String:
	if not (entry is Dictionary):
		return ""
	var t := str(entry.get("type", ""))
	if t == "key":
		return "key:%d" % int(entry.get("code", 0))
	if t == "mouse":
		return "mouse:%d" % int(entry.get("button", 0))
	if t == "joy_btn":
		return "jbtn:%d" % int(entry.get("button", -1))
	if t == "joy_axis":
		return "jaxis:%d:%d" % [int(entry.get("axis", -1)), int(entry.get("sign", 1))]
	return ""


static func entry_text(entry: Variant, empty_label: String = "无") -> String:
	if not (entry is Dictionary):
		return empty_label
	var t := str(entry.get("type", ""))
	if t == "key":
		return OS.get_keycode_string(int(entry.get("code", KEY_NONE)))
	if t == "mouse":
		match int(entry.get("button", 0)):
			MOUSE_BUTTON_RIGHT:
				return "鼠标右键"
			MOUSE_BUTTON_MIDDLE:
				return "鼠标中键"
			MOUSE_BUTTON_XBUTTON1:
				return "鼠标侧键1"
			MOUSE_BUTTON_XBUTTON2:
				return "鼠标侧键2"
			_:
				return "鼠标%d" % int(entry.get("button", 0))
	if t == "joy_btn":
		match int(entry.get("button", -1)):
			JOY_BUTTON_A: return "手柄 A"
			JOY_BUTTON_B: return "手柄 B"
			JOY_BUTTON_X: return "手柄 X"
			JOY_BUTTON_Y: return "手柄 Y"
			JOY_BUTTON_LEFT_SHOULDER: return "手柄 LB"
			JOY_BUTTON_RIGHT_SHOULDER: return "手柄 RB"
			JOY_BUTTON_START: return "手柄 Start"
			JOY_BUTTON_BACK: return "手柄 Back"
			JOY_BUTTON_LEFT_STICK: return "左摇杆按下"
			JOY_BUTTON_RIGHT_STICK: return "右摇杆按下"
			JOY_BUTTON_DPAD_UP: return "十字键 ↑"
			JOY_BUTTON_DPAD_DOWN: return "十字键 ↓"
			JOY_BUTTON_DPAD_LEFT: return "十字键 ←"
			JOY_BUTTON_DPAD_RIGHT: return "十字键 →"
			_: return "手柄键%d" % int(entry.get("button", -1))
	if t == "joy_axis":
		match int(entry.get("axis", -1)):
			JOY_AXIS_TRIGGER_LEFT: return "手柄 LT"
			JOY_AXIS_TRIGGER_RIGHT: return "手柄 RT"
			_: return "摇杆轴%d" % int(entry.get("axis", -1))
	return "未绑定"


static func normalize_kbm_bindings(source: Variant) -> Dictionary:
	var result := {}
	var occupied: Dictionary = {}
	var src: Dictionary = source if source is Dictionary else {}
	var defaults := default_kbm_bindings()

	for def in ACTIONS:
		var aid: String = def["id"]
		var raw: Variant = src.get(aid, defaults[aid])
		var pair: Array = [null, null]
		if raw is Array and raw.size() == 2:
			pair = [
				raw[0].duplicate(true) if raw[0] is Dictionary else null,
				raw[1].duplicate(true) if raw[1] is Dictionary else null,
			]
		else:
			pair = defaults[aid]

		for slot in 2:
			var e: Variant = pair[slot]
			if not is_valid_kbm_entry(e):
				pair[slot] = null
				continue
			if e is Dictionary and str(e.get("type", "")) == "key" and int(e.get("code", 0)) == KEY_ESCAPE and aid != ACTION_PAUSE:
				pair[slot] = null
				continue
			var sig := entry_signature(e)
			if sig != "":
				if occupied.has(sig):
					pair[slot] = null
				else:
					occupied[sig] = true
		result[aid] = pair

	# Compact so primary (slot 0) is always populated before secondary (slot 1).
	for def in ACTIONS:
		var aid: String = def["id"]
		var pair: Array = result[aid]
		if pair[0] == null and pair[1] != null:
			pair[0] = pair[1]
			pair[1] = null
		if pair[0] != null:
			continue
		var candidates: Array = []
		for item in defaults[aid]:
			if item != null:
				candidates.append(item)
		for f_idx in range(KEY_F1, KEY_F12 + 1):
			candidates.append({"type": "key", "code": f_idx})
		for c in candidates:
			var sig := entry_signature(c)
			if sig != "" and not occupied.has(sig):
				pair[0] = c
				occupied[sig] = true
				break
	return result


static func normalize_gamepad_bindings(source: Variant) -> Dictionary:
	var result := {}
	var occupied_combat: Dictionary = {}
	var occupied_choice: Dictionary = {}
	var src: Dictionary = source if source is Dictionary else {}
	var defaults := default_gamepad_bindings()

	for def in ACTIONS:
		var aid: String = def["id"]
		var raw: Variant = src.get(aid, defaults[aid])
		var entry: Variant = raw.duplicate(true) if raw is Dictionary else null
		if not is_valid_gamepad_entry(entry):
			entry = null
		var sig := entry_signature(entry)
		if sig != "":
			var pool := occupied_choice if aid in CHOICE_ACTIONS else occupied_combat
			if pool.has(sig):
				entry = null
			else:
				pool[sig] = true
		result[aid] = entry
	return result


static func set_kbm_binding(bindings: Dictionary, action_id: String, slot: int, entry: Variant) -> String:
	if not bindings.has(action_id) or slot < 0 or slot > 1:
		return "无效的操作槽位。"
	if not is_valid_kbm_entry(entry):
		return "此按键保留给界面操作（左键/Tab/Delete 不可绑定），请改选其他键。"
	if entry is Dictionary and str(entry.get("type", "")) == "key" and int(entry.get("code", 0)) == KEY_ESCAPE and action_id != ACTION_PAUSE:
		return "Esc 永久保留为安全返回键。"
	var pair: Array = bindings[action_id]
	if entry == null:
		if slot == 0:
			if pair[1] == null:
				return "主键不可为空，每个操作至少保留一个按键。"
			# Promote secondary to primary when clearing primary.
			pair[0] = pair[1]
			pair[1] = null
			return ""
		pair[1] = null
		return ""
	var sig := entry_signature(entry)
	if sig != "":
		for def in ACTIONS:
			var other_id: String = def["id"]
			var other_pair: Array = bindings[other_id]
			for other_slot in 2:
				if other_id == action_id and other_slot == slot:
					continue
				if entry_signature(other_pair[other_slot]) == sig:
					return "%s 已用于「%s」，请先修改该绑定。" % [entry_text(entry), def["label"]]
	pair[slot] = entry.duplicate(true) if entry is Dictionary else null
	if pair[0] == null and pair[1] != null:
		pair[0] = pair[1]
		pair[1] = null
	return ""


static func reset_kbm_action_primary_only(bindings: Dictionary, action_id: String) -> String:
	if not bindings.has(action_id):
		return "无效的操作项。"
	var def_primary: Variant = null
	for def in ACTIONS:
		if def["id"] == action_id:
			def_primary = def["kbm"][0]
			break
	if def_primary == null:
		return "该操作没有默认主键。"
	var sig := entry_signature(def_primary)
	for def in ACTIONS:
		var other_id: String = def["id"]
		if other_id == action_id:
			continue
		var other_pair: Array = bindings[other_id]
		for other_slot in 2:
			if entry_signature(other_pair[other_slot]) == sig:
				return "%s 正被「%s」占用，无法直接恢复默认主键。" % [entry_text(def_primary), def["label"]]
	bindings[action_id] = [def_primary.duplicate(true), null]
	return ""


static func set_gamepad_binding(pad_bindings: Dictionary, action_id: String, entry: Variant) -> String:
	if not pad_bindings.has(action_id):
		return "无效的操作项。"
	if not is_valid_gamepad_entry(entry):
		return "不支持的手柄按键，请按普通按键或扳机键。"
	var sig := entry_signature(entry)
	var is_choice := action_id in CHOICE_ACTIONS
	if sig != "":
		for def in ACTIONS:
			var other_id: String = def["id"]
			if other_id == action_id:
				continue
			if (other_id in CHOICE_ACTIONS) != is_choice:
				continue
			if entry_signature(pad_bindings[other_id]) == sig:
				return "%s 已用于「%s」，请先修改该绑定。" % [entry_text(entry), def["label"]]
	pad_bindings[action_id] = entry.duplicate(true) if entry is Dictionary else null
	return ""


static func reset_gamepad_action_default(pad_bindings: Dictionary, action_id: String) -> String:
	if not pad_bindings.has(action_id):
		return "无效的操作项。"
	var def_entry: Variant = null
	for def in ACTIONS:
		if def["id"] == action_id:
			def_entry = def["pad"]
			break
	if def_entry == null:
		pad_bindings[action_id] = null
		return ""
	var sig := entry_signature(def_entry)
	var is_choice := action_id in CHOICE_ACTIONS
	for def in ACTIONS:
		var other_id: String = def["id"]
		if other_id == action_id or (other_id in CHOICE_ACTIONS) != is_choice:
			continue
		if entry_signature(pad_bindings[other_id]) == sig:
			return "%s 正被「%s」占用，无法直接恢复默认。" % [entry_text(def_entry), def["label"]]
	pad_bindings[action_id] = def_entry.duplicate(true)
	return ""


static func apply_to_input_map(kbm_bindings: Dictionary, pad_bindings: Dictionary, deadzone: float = 0.22) -> void:
	_kbm_hints.clear()
	_pad_hints.clear()
	var dz := clampf(deadzone, 0.08, 0.5)

	for def in ACTIONS:
		var aid: String = def["id"]
		if not InputMap.has_action(aid):
			InputMap.add_action(aid, dz)
		else:
			InputMap.action_set_deadzone(aid, dz)
		Input.action_release(aid)
		InputMap.action_erase_events(aid)

		var kbm_labels: Array[String] = []
		var pair: Array = kbm_bindings.get(aid, [null, null])
		for entry in pair:
			var ev := _entry_to_event(entry)
			if ev != null:
				InputMap.action_add_event(aid, ev)
				kbm_labels.append(entry_text(entry))
		_kbm_hints[aid] = {
			"primary": kbm_labels[0] if kbm_labels.size() > 0 else "未绑定",
			"both": " / ".join(kbm_labels) if kbm_labels.size() > 0 else "未绑定",
		}

		var pad_entry: Variant = pad_bindings.get(aid, null)
		var pad_ev := _entry_to_event(pad_entry)
		if pad_ev != null:
			InputMap.action_add_event(aid, pad_ev)
			_pad_hints[aid] = entry_text(pad_entry)
		else:
			_pad_hints[aid] = "未绑定"

	apply_ui_gamepad_navigation(dz)


static func apply_ui_gamepad_navigation(deadzone: float = 0.22) -> void:
	# Ensure standard console UI navigation (A=confirm, B=back, Left Stick + D-Pad=move cursor).
	var dz := clampf(deadzone, 0.15, 0.5)
	_ensure_ui_joy_button("ui_accept", JOY_BUTTON_A)
	_ensure_ui_joy_button("ui_cancel", JOY_BUTTON_B)
	_ensure_ui_joy_button("ui_up", JOY_BUTTON_DPAD_UP)
	_ensure_ui_joy_button("ui_down", JOY_BUTTON_DPAD_DOWN)
	_ensure_ui_joy_button("ui_left", JOY_BUTTON_DPAD_LEFT)
	_ensure_ui_joy_button("ui_right", JOY_BUTTON_DPAD_RIGHT)
	_ensure_ui_joy_axis("ui_up", JOY_AXIS_LEFT_Y, -1.0, dz)
	_ensure_ui_joy_axis("ui_down", JOY_AXIS_LEFT_Y, 1.0, dz)
	_ensure_ui_joy_axis("ui_left", JOY_AXIS_LEFT_X, -1.0, dz)
	_ensure_ui_joy_axis("ui_right", JOY_AXIS_LEFT_X, 1.0, dz)


static func _ensure_ui_joy_button(action_name: String, button: JoyButton) -> void:
	if not InputMap.has_action(action_name):
		return
	for ev in InputMap.action_get_events(action_name):
		if ev is InputEventJoypadButton and (ev as InputEventJoypadButton).button_index == button:
			return
	var jb := InputEventJoypadButton.new()
	jb.button_index = button
	InputMap.action_add_event(action_name, jb)


static func _ensure_ui_joy_axis(action_name: String, axis: JoyAxis, axis_sign: float, deadzone: float) -> void:
	if not InputMap.has_action(action_name):
		return
	InputMap.action_set_deadzone(action_name, maxf(deadzone, 0.35))
	for ev in InputMap.action_get_events(action_name):
		if ev is InputEventJoypadMotion:
			var jm := ev as InputEventJoypadMotion
			if jm.axis == axis and signf(jm.axis_value) == signf(axis_sign):
				return
	var motion := InputEventJoypadMotion.new()
	motion.axis = axis
	motion.axis_value = axis_sign
	InputMap.action_add_event(action_name, motion)


static func get_hint(action_id: String, device: String = "kbm", both: bool = false) -> String:
	if device == "gamepad":
		return str(_pad_hints.get(action_id, "未绑定"))
	if not _kbm_hints.has(action_id):
		return "未绑定"
	return _kbm_hints[action_id]["both" if both else "primary"]


static func _entry_to_event(entry: Variant) -> InputEvent:
	if not (entry is Dictionary):
		return null
	var t := str(entry.get("type", ""))
	if t == "key":
		var ev := InputEventKey.new()
		ev.physical_keycode = int(entry.get("code", KEY_NONE)) as Key
		return ev
	if t == "mouse":
		var ev := InputEventMouseButton.new()
		ev.button_index = int(entry.get("button", 0)) as MouseButton
		return ev
	if t == "joy_btn":
		var ev := InputEventJoypadButton.new()
		ev.button_index = int(entry.get("button", 0)) as JoyButton
		return ev
	if t == "joy_axis":
		var ev := InputEventJoypadMotion.new()
		ev.axis = int(entry.get("axis", 0)) as JoyAxis
		ev.axis_value = float(int(entry.get("sign", 1)))
		return ev
	return null
