class_name VfxLayer
extends Node2D

## Pure presentation VFX layer driven exclusively by CombatBus events.
## Handles sumi-e slash arcs, ink line cuts, shockwaves, dash afterimages,
## bullet-clear sparks, floating callouts, hitstop timer, and camera shake.

var hitstop_left: float = 0.0
var shake_strength: float = 0.0

var _slashes: Array[Dictionary] = []
var _lines: Array[Dictionary] = []
var _waves: Array[Dictionary] = []
var _sparks: Array[Dictionary] = []
var _afterimages: Array[Dictionary] = []
var _popups: Array[Dictionary] = []


func bind_to_bus(bus: CombatBus) -> void:
	if bus == null:
		return
	bus.slash_vfx.connect(_on_slash)
	bus.line_slash_vfx.connect(_on_line_slash)
	bus.shockwave_vfx.connect(_on_shockwave)
	bus.bullet_cleared.connect(_on_bullet_cleared)
	bus.bullet_grazed.connect(_on_bullet_grazed)
	bus.dash_started.connect(_on_dash_started)
	bus.enemy_damaged.connect(_on_enemy_damaged)
	bus.player_damaged.connect(_on_player_damaged)
	bus.ultimate_triggered.connect(_on_ultimate_triggered)


func tick_visuals(dt: float) -> void:
	if hitstop_left > 0.0:
		hitstop_left = maxf(0.0, hitstop_left - dt)
	if shake_strength > 0.0:
		shake_strength = maxf(0.0, shake_strength - dt * 28.0)

	_decay_list(_slashes, dt)
	_decay_list(_lines, dt)
	_decay_list(_waves, dt)
	_decay_list(_afterimages, dt)

	var kept_sparks: Array[Dictionary] = []
	for s in _sparks:
		var rem: float = float(s["t"]) - dt
		if rem > 0.0:
			s["t"] = rem
			s["pos"] = (s["pos"] as Vector2) + (s["vel"] as Vector2) * dt
			kept_sparks.append(s)
	_sparks = kept_sparks

	var kept_pop: Array[Dictionary] = []
	for p in _popups:
		var rem: float = float(p["t"]) - dt
		if rem > 0.0:
			p["t"] = rem
			p["pos"] = (p["pos"] as Vector2) + Vector2(0.0, -34.0 * dt)
			kept_pop.append(p)
	_popups = kept_pop
	queue_redraw()


func get_shake_offset() -> Vector2:
	if shake_strength <= 0.1:
		return Vector2.ZERO
	var scale_mult := Settings.screen_shake if Settings != null else 1.0
	var mag := shake_strength * scale_mult
	return Vector2(randf_range(-mag, mag), randf_range(-mag, mag))


func _draw() -> void:
	# Dash ink afterimages
	for a in _afterimages:
		var ratio := float(a["t"]) / float(a["max_t"])
		var pos: Vector2 = a["pos"]
		draw_circle(pos, 16.0, Color(0.14, 0.22, 0.26, 0.55 * ratio))
		draw_arc(pos, 20.0 * (1.2 - ratio * 0.2), 0.0, TAU, 20, Color(0.62, 0.88, 0.80, 0.65 * ratio), 2.0)

	# Expanding shockwaves
	for w in _waves:
		var ratio := 1.0 - float(w["t"]) / float(w["max_t"])
		var alpha := clampf(1.0 - ratio, 0.0, 1.0)
		var col: Color = w["color"]
		var cur_r := lerpf(float(w["radius"]) * 0.25, float(w["radius"]), ratio)
		draw_arc(w["pos"] as Vector2, cur_r, 0.0, TAU, 36, Color(col.r, col.g, col.b, alpha * 0.9), maxf(1.5, 5.0 * alpha))

	# Sumi-e slash arcs
	for s in _slashes:
		var ratio := float(s["t"]) / float(s["max_t"])
		var origin: Vector2 = s["origin"]
		var ang: float = (s["dir"] as Vector2).angle()
		var half_a: float = float(s["half_angle"])
		var r: float = float(s["radius"])
		var col: Color = s["color"]
		draw_arc(origin, r * 0.88, ang - half_a, ang + half_a, 24, Color(0.06, 0.09, 0.11, 0.85 * ratio), 14.0 * ratio)
		draw_arc(origin, r * 0.96, ang - half_a, ang + half_a, 24, Color(col.r, col.g, col.b, 0.95 * ratio), 6.0 * ratio)

	# Piercing iai ink lines
	for l in _lines:
		var ratio := float(l["t"]) / float(l["max_t"])
		var col: Color = l["color"]
		draw_line(l["start"] as Vector2, l["end"] as Vector2, Color(0.05, 0.07, 0.09, 0.85 * ratio), float(l["width"]) * 0.55 * ratio)
		draw_line(l["start"] as Vector2, l["end"] as Vector2, Color(col.r, col.g, col.b, 0.95 * ratio), maxf(2.0, float(l["width"]) * 0.22 * ratio))

	# Bullet-clear sparks (crisp pixel quads — 1 quad vs 32-gon circle!)
	for sp in _sparks:
		var ratio := float(sp["t"]) / float(sp["max_t"])
		var col: Color = sp["color"]
		var sz := maxf(2.0, 6.0 * ratio)
		var p: Vector2 = sp["pos"]
		draw_rect(Rect2(p.x - sz * 0.5, p.y - sz * 0.5, sz, sz), Color(col.r, col.g, col.b, ratio), true)

	# Floating damage / graze numbers
	var font := ThemeDB.fallback_font
	for p in _popups:
		var ratio := float(p["t"]) / float(p["max_t"])
		var col: Color = p["color"]
		var fs := int(p["size"])
		draw_string(font, p["pos"] as Vector2, str(p["text"]), HORIZONTAL_ALIGNMENT_CENTER, -1, fs, Color(col.r, col.g, col.b, ratio))


func _on_slash(origin: Vector2, dir: Vector2, radius: float, half_angle: float, color: Color) -> void:
	_slashes.append({"origin": origin, "dir": dir, "radius": radius, "half_angle": half_angle, "color": color, "t": 0.18, "max_t": 0.18})


func _on_line_slash(start_pos: Vector2, end_pos: Vector2, width: float, color: Color) -> void:
	_lines.append({"start": start_pos, "end": end_pos, "width": width, "color": color, "t": 0.22, "max_t": 0.22})
	shake_strength = maxf(shake_strength, 4.5)


func _on_shockwave(center: Vector2, radius: float, color: Color) -> void:
	_waves.append({"pos": center, "radius": radius, "color": color, "t": 0.28, "max_t": 0.28})


func _on_bullet_cleared(pos: Vector2, _source: String, clear_type: String) -> void:
	var col := Color(0.75, 0.96, 0.88) if clear_type == "slash" else Color(0.98, 0.82, 0.44)
	if _sparks.size() < 220:
		for i in 3:
			var ang := randf() * TAU
			_sparks.append({"pos": pos, "vel": Vector2.from_angle(ang) * randf_range(50.0, 140.0), "color": col, "t": 0.22, "max_t": 0.22})
	if clear_type == "slash":
		hitstop_left = maxf(hitstop_left, 0.016)


func _on_bullet_grazed(pos: Vector2, is_perfect_dash: bool) -> void:
	if is_perfect_dash:
		_popups.append({"pos": pos + Vector2(-18.0, -14.0), "text": "惊鸿!", "color": Color(0.98, 0.85, 0.42), "size": 16, "t": 0.55, "max_t": 0.55})
		hitstop_left = maxf(hitstop_left, 0.025)
		shake_strength = maxf(shake_strength, 3.0)
	elif _sparks.size() < 220:
		_sparks.append({"pos": pos, "vel": Vector2(0.0, -45.0), "color": Color(0.95, 0.90, 0.65), "t": 0.18, "max_t": 0.18})


func _on_dash_started(origin: Vector2, _dir: Vector2) -> void:
	_afterimages.append({"pos": origin, "t": 0.26, "max_t": 0.26})


func _on_enemy_damaged(_idx: int, damage: float, pos: Vector2, _source: String) -> void:
	if _popups.size() < 48:
		_popups.append({
			"pos": pos + Vector2(randf_range(-10.0, 10.0), -18.0),
			"text": str(int(round(damage))),
			"color": Color(0.95, 0.91, 0.82),
			"size": 14,
			"t": 0.42,
			"max_t": 0.42,
		})


func _on_player_damaged(_dmg: float, _hp_after: float, _max_hp: float, pos: Vector2) -> void:
	hitstop_left = maxf(hitstop_left, 0.06)
	shake_strength = maxf(shake_strength, 10.0)
	_popups.append({"pos": pos + Vector2(-14.0, -24.0), "text": "受创!", "color": Color(0.96, 0.32, 0.28), "size": 18, "t": 0.65, "max_t": 0.65})


func _on_ultimate_triggered(_ult_id: String, _surface: String, _crack: String, _accent: Color) -> void:
	hitstop_left = maxf(hitstop_left, 0.05)
	shake_strength = maxf(shake_strength, 8.5)


static func _decay_list(arr: Array[Dictionary], dt: float) -> void:
	var write_idx := 0
	for i in arr.size():
		var item := arr[i]
		var rem: float = float(item["t"]) - dt
		if rem > 0.0:
			item["t"] = rem
			arr[write_idx] = item
			write_idx += 1
	arr.resize(write_idx)
