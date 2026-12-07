class_name InkTitleBackdrop
extends Control

## Layered procedural ink-wash night landscape for the Title Screen:
## Shader sky/moon/mist + distant ink mountains + Hakurei mountain gate silhouette +
## gently swaying bamboo silhouettes + drifting leaves & warm fireflies.

const SHADER_PATH := "res://shaders/ink_mist_bg.gdshader"
const BG_ART_PATH := "res://assets/title/title_bg.png"

var _bg_texture_rect: TextureRect
var _using_art_bg: bool = false
var _shader_rect: ColorRect
var _shader_mat: ShaderMaterial
var _elapsed: float = 0.0
var _glitch_cooldown: float = 14.0
var _glitch_timer: float = 0.0

var _leaves: Array[Dictionary] = []
var _fireflies: Array[Dictionary] = []
var _bamboo_stalks: Array[Dictionary] = []
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rng.seed = 20260727

	if ResourceLoader.exists(BG_ART_PATH):
		_using_art_bg = true
		_bg_texture_rect = TextureRect.new()
		_bg_texture_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_bg_texture_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_bg_texture_rect.show_behind_parent = true
		_bg_texture_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_bg_texture_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		_bg_texture_rect.texture = load(BG_ART_PATH) as Texture2D
		add_child(_bg_texture_rect)
	else:
		_shader_rect = ColorRect.new()
		_shader_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_shader_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_shader_rect.show_behind_parent = true
		if ResourceLoader.exists(SHADER_PATH):
			_shader_mat = ShaderMaterial.new()
			_shader_mat.shader = load(SHADER_PATH) as Shader
			_shader_rect.material = _shader_mat
		else:
			_shader_rect.color = Color(0.05, 0.07, 0.09, 1.0)
		add_child(_shader_rect)

	_init_elements()


func _init_elements() -> void:
	_bamboo_stalks = [
		{"x_ratio": 0.04, "width": 10.0, "tilt": 0.03, "alpha": 0.85, "nodes": 7},
		{"x_ratio": 0.085, "width": 7.0, "tilt": -0.02, "alpha": 0.62, "nodes": 8},
		{"x_ratio": 0.13, "width": 5.5, "tilt": 0.04, "alpha": 0.42, "nodes": 7},
		{"x_ratio": 0.86, "width": 6.0, "tilt": -0.03, "alpha": 0.45, "nodes": 7},
		{"x_ratio": 0.915, "width": 9.5, "tilt": -0.04, "alpha": 0.78, "nodes": 7},
		{"x_ratio": 0.96, "width": 12.0, "tilt": -0.02, "alpha": 0.92, "nodes": 6},
	]
	for _i in 22:
		_leaves.append({
			"x": _rng.randf(),
			"y": _rng.randf(),
			"vx": -_rng.randf_range(0.018, 0.042),
			"vy": _rng.randf_range(0.020, 0.048),
			"size": _rng.randf_range(5.0, 10.5),
			"phase": _rng.randf_range(0.0, TAU),
			"alpha": _rng.randf_range(0.22, 0.55),
		})
	for _i in 16:
		_fireflies.append({
			"x": _rng.randf_range(0.28, 0.92),
			"y": _rng.randf_range(0.45, 0.92),
			"phase": _rng.randf_range(0.0, TAU),
			"speed": _rng.randf_range(0.7, 1.5),
			"radius": _rng.randf_range(1.8, 3.2),
		})


func _process(delta: float) -> void:
	if Settings.reduced_motion:
		if _shader_mat != null:
			_shader_mat.set_shader_parameter("u_glitch", 0.0)
		return

	_elapsed += delta
	if _shader_mat != null:
		_shader_mat.set_shader_parameter("u_time", _elapsed)

	# Rare, subtle souls-like boundary fissure pulse (~every 18-24s, lasts 0.22s)
	if _glitch_timer > 0.0:
		_glitch_timer = maxf(0.0, _glitch_timer - delta)
		var intensity := sin((_glitch_timer / 0.22) * PI) * 0.45
		if _shader_mat != null:
			_shader_mat.set_shader_parameter("u_glitch", intensity)
	else:
		_glitch_cooldown -= delta
		if _glitch_cooldown <= 0.0:
			_glitch_timer = 0.22
			_glitch_cooldown = _rng.randf_range(18.0, 25.0)
		elif _shader_mat != null:
			_shader_mat.set_shader_parameter("u_glitch", 0.0)

	for leaf in _leaves:
		leaf["x"] += leaf["vx"] * delta
		leaf["y"] += leaf["vy"] * delta
		leaf["phase"] += delta * 2.1
		if leaf["y"] > 1.06 or leaf["x"] < -0.05:
			leaf["x"] = _rng.randf_range(0.25, 1.08)
			leaf["y"] = _rng.randf_range(-0.08, 0.15)
	queue_redraw()


func _draw() -> void:
	var vp := size
	if vp.x <= 0.0 or vp.y <= 0.0:
		return

	# Procedural landscape acts as style/composition reference until assets/title/title_bg.png is supplied.
	if not _using_art_bg:
		_draw_mountain_ridge(vp, 0.66, 0.12, 2.2, 0.5, Color(0.056, 0.088, 0.108, 0.78))
		_draw_mountain_ridge(vp, 0.76, 0.085, 3.4, 1.8, Color(0.032, 0.050, 0.066, 0.90))
		_draw_torii_silhouette(Vector2(vp.x * 0.74, vp.y * 0.72), vp.y * 0.17)
		_draw_mountain_ridge(vp, 0.87, 0.045, 4.9, 3.1, Color(0.020, 0.030, 0.042, 0.96))
		for stalk in _bamboo_stalks:
			_draw_bamboo_stalk(vp, stalk)
	else:
		# Subtle dark ink gradient on the left edge so menu buttons stay readable over any key art.
		draw_rect(Rect2(0.0, 0.0, vp.x * 0.38, vp.y), Color(0.03, 0.045, 0.06, 0.36), true)

	# Ambient leaves & fireflies stay active over both reference backdrop and final key art.
	for leaf in _leaves:
		var pos := Vector2(leaf["x"] * vp.x, leaf["y"] * vp.y)
		var ang := sin(leaf["phase"]) * 0.6 + 0.55
		var s: float = leaf["size"]
		var tip := Vector2(cos(ang), sin(ang)) * s
		var side := Vector2(-sin(ang), cos(ang)) * (s * 0.28)
		var pts := PackedVector2Array([pos - tip, pos + side, pos + tip, pos - side])
		draw_colored_polygon(pts, Color(0.07, 0.11, 0.13, leaf["alpha"]))

	# Layer 6: Warm subtle fireflies near lower bamboo grove
	for f in _fireflies:
		var glow := 0.35 + 0.65 * (0.5 + 0.5 * sin(_elapsed * f["speed"] + f["phase"]))
		var fx: float = f["x"] * vp.x + sin(_elapsed * 0.5 + f["phase"]) * 12.0
		var fy: float = f["y"] * vp.y + cos(_elapsed * 0.7 + f["phase"]) * 8.0
		var r: float = f["radius"]
		draw_circle(Vector2(fx, fy), r * 2.8, Color(0.92, 0.78, 0.44, 0.11 * glow))
		draw_circle(Vector2(fx, fy), r, Color(0.96, 0.88, 0.64, 0.65 * glow))


func _draw_mountain_ridge(vp: Vector2, base_y: float, amp: float, freq: float, offset: float, col: Color) -> void:
	var steps := 36
	var pts := PackedVector2Array()
	pts.append(Vector2(0.0, vp.y))
	for i in range(steps + 1):
		var t := float(i) / float(steps)
		var h := sin(t * TAU * freq * 0.35 + offset) * 0.55 + sin(t * TAU * freq * 0.82 + offset * 1.7) * 0.30 + cos(t * TAU * freq * 1.45) * 0.15
		pts.append(Vector2(t * vp.x, (base_y - h * amp) * vp.y))
	pts.append(Vector2(vp.x, vp.y))
	draw_colored_polygon(pts, col)


func _draw_torii_silhouette(base_center: Vector2, h: float) -> void:
	var ink := Color(0.024, 0.036, 0.048, 0.94)
	var accent := Color(0.55, 0.17, 0.16, 0.42)
	var half_w := h * 0.42
	var pillar_w := maxf(4.0, h * 0.075)
	var top_y := base_center.y - h

	# Two slightly tapered pillars
	draw_line(Vector2(base_center.x - half_w * 0.62, base_center.y), Vector2(base_center.x - half_w * 0.55, top_y + h * 0.12), ink, pillar_w)
	draw_line(Vector2(base_center.x + half_w * 0.62, base_center.y), Vector2(base_center.x + half_w * 0.55, top_y + h * 0.12), ink, pillar_w)

	# Lower tie beam (nuki)
	draw_line(Vector2(base_center.x - half_w * 0.86, top_y + h * 0.26), Vector2(base_center.x + half_w * 0.86, top_y + h * 0.26), ink, pillar_w * 0.85)
	# Upper curved lintel (kasagi)
	var kasagi := PackedVector2Array([
		Vector2(base_center.x - half_w * 1.15, top_y + h * 0.02),
		Vector2(base_center.x - half_w * 0.55, top_y + h * 0.08),
		Vector2(base_center.x + half_w * 0.55, top_y + h * 0.08),
		Vector2(base_center.x + half_w * 1.15, top_y + h * 0.02),
		Vector2(base_center.x + half_w * 1.06, top_y + h * 0.14),
		Vector2(base_center.x - half_w * 1.06, top_y + h * 0.14),
	])
	draw_colored_polygon(kasagi, ink)
	# Subtle vermilion tablet glow in the center
	draw_rect(Rect2(base_center.x - pillar_w * 0.55, top_y + h * 0.12, pillar_w * 1.1, h * 0.15), accent, true)


func _draw_bamboo_stalk(vp: Vector2, stalk: Dictionary) -> void:
	var x_ratio: float = float(stalk["x_ratio"])
	var tilt: float = float(stalk["tilt"])
	var alpha: float = float(stalk["alpha"])
	var sway: float = sin(_elapsed * 0.9 + x_ratio * 9.0) * (0.0 if Settings.reduced_motion else 7.0)
	var x0: float = x_ratio * vp.x
	var w: float = float(stalk["width"])
	var nodes: int = int(stalk["nodes"])
	var col := Color(0.02, 0.032, 0.042, alpha)
	var prev := Vector2(x0, vp.y + 12.0)

	for n in range(1, nodes + 1):
		var t := float(n) / float(nodes)
		var nx: float = x0 + tilt * vp.y * t + sway * t * t
		var ny: float = vp.y * (1.0 - t * 1.04)
		var cur := Vector2(nx, ny)
		draw_line(prev, cur, col, w * (1.0 - t * 0.35))
		draw_line(cur - Vector2(w * 0.65, 0.0), cur + Vector2(w * 0.65, 0.0), Color(0.08, 0.12, 0.14, alpha * 0.8), 2.0)
		if n >= 3:
			var dir := 1.0 if (n % 2 == 0) else -1.0
			for k in 3:
				var ang := (0.28 + k * 0.24) if dir > 0.0 else (PI - 0.28 - k * 0.24)
				var len_l := (36.0 + k * 10.0) * (1.0 - t * 0.15)
				var leaf_w := 4.8 * (1.0 - k * 0.12)
				var fwd := Vector2(cos(ang), sin(ang))
				var side := Vector2(-fwd.y, fwd.x)
				var base := cur + fwd * 4.0
				var mid := base + fwd * (len_l * 0.42)
				var tip := base + fwd * len_l
				var leaf_pts := PackedVector2Array([base, mid + side * leaf_w, tip, mid - side * leaf_w])
				draw_colored_polygon(leaf_pts, col)
		prev = cur
