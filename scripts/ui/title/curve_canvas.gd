class_name CurveCanvas
extends Control

## Photoshop RGBA-style interactive multi-channel curve canvas.
## Renders:
##   - Pressure heat zones (Threat/Power > 1.35 crimson tint, < 0.55 cool tint)
##   - Visible editable channels (enemy spawn curves + global hp/danmaku/qi/xp channels)
##   - Read-only derived overlays (Total Threat, Hero Power low/mid/high envelope, Expected Level, Qi Flow)
##   - Interactive control points on the active channel:
##       Left-drag point -> move
##       Left-click curve/blank -> insert new point
##       Right-click interior point -> remove point

signal curve_modified

const PAD_L := 54.0
const PAD_R := 20.0
const PAD_T := 22.0
const PAD_B := 34.0
const HANDLE_RADIUS := 7.0

var stage_def: Dictionary = {}
var diff_def: Dictionary = {}
var hero_def: Dictionary = {}
var analytics: Dictionary = {}

var active_channel_id: String = "enemy_lantern_spirit"
var visible_channels: Dictionary = {}
var solo_channel_id: String = ""
var overlay_flags: Dictionary = {
	"threat": true,
	"power": true,
	"level": true,
	"qi_flow": false,
	"heat": true,
}

var _dragging_idx: int = -1
var _hover_idx: int = -1
var _hover_pos: Vector2 = Vector2(-1.0, -1.0)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size = Vector2(560, 320)


func refresh_analytics() -> void:
	if stage_def.is_empty():
		return
	analytics = CurveModel.compute_analytics(stage_def, diff_def, hero_def, 61)
	queue_redraw()


func _get_plot_rect() -> Rect2:
	var s := size
	return Rect2(PAD_L, PAD_T, maxf(40.0, s.x - PAD_L - PAD_R), maxf(40.0, s.y - PAD_T - PAD_B))


func _find_channel_ref(ch_id: String) -> Dictionary:
	for arr_key in ["enemy_channels", "global_channels"]:
		var arr: Variant = stage_def.get(arr_key, [])
		if arr is Array:
			for item in arr:
				if item is Dictionary and str((item as Dictionary).get("id", "")) == ch_id:
					return item as Dictionary
	return {}


func _is_level_domain_active() -> bool:
	var ch := _find_channel_ref(active_channel_id)
	return str(ch.get("x_domain", "time")) == "level"


func _channel_visible(ch_id: String) -> bool:
	if solo_channel_id != "":
		return ch_id == solo_channel_id
	return bool(visible_channels.get(ch_id, true))


func _gui_input(event: InputEvent) -> void:
	var ch := _find_channel_ref(active_channel_id)
	if ch.is_empty():
		return
	var pts: Array = ch.get("points", []) as Array
	var plot := _get_plot_rect()
	var is_lv := str(ch.get("x_domain", "time")) == "level"
	var min_x := 1.0 if is_lv else 0.0
	var max_x := float(ch.get("max_x", 25.0 if is_lv else float(stage_def.get("duration_min", 15.0))))
	var max_y := maxf(0.1, float(ch.get("max_y", 2.0)))

	if event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		_hover_pos = mm.position
		if _dragging_idx >= 0 and _dragging_idx < pts.size():
			var nx := clampf((mm.position.x - plot.position.x) / plot.size.x, 0.0, 1.0)
			var ny := clampf(1.0 - (mm.position.y - plot.position.y) / plot.size.y, 0.0, 1.0)
			var vx := lerpf(min_x, max_x, nx)
			var vy := snappedf(ny * max_y, 0.01 if max_y < 10.0 else 1.0)
			if _dragging_idx == 0:
				vx = min_x
			elif _dragging_idx == pts.size() - 1:
				vx = max_x
			else:
				var prev_x := float((pts[_dragging_idx - 1] as Array)[0]) + (0.5 if is_lv else 0.15)
				var next_x := float((pts[_dragging_idx + 1] as Array)[0]) - (0.5 if is_lv else 0.15)
				vx = clampf(vx, prev_x, next_x)
				vx = snappedf(vx, 0.5 if is_lv else 0.1)
			pts[_dragging_idx] = [vx, maxf(0.0, vy)]
			refresh_analytics()
			curve_modified.emit()
		else:
			_hover_idx = _hit_test_point(pts, mm.position, plot, min_x, max_x, max_y)
			queue_redraw()
		return

	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				var hit := _hit_test_point(pts, mb.position, plot, min_x, max_x, max_y)
				if hit >= 0:
					_dragging_idx = hit
					accept_event()
				elif plot.has_point(mb.position) and pts.size() < 16:
					var nx := clampf((mb.position.x - plot.position.x) / plot.size.x, 0.02, 0.98)
					var ny := clampf(1.0 - (mb.position.y - plot.position.y) / plot.size.y, 0.0, 1.0)
					var vx := snappedf(lerpf(min_x, max_x, nx), 0.5 if is_lv else 0.1)
					var vy := snappedf(ny * max_y, 0.01 if max_y < 10.0 else 1.0)
					var ins_idx := pts.size()
					for i in pts.size():
						if vx < float((pts[i] as Array)[0]):
							ins_idx = i
							break
					pts.insert(ins_idx, [vx, maxf(0.0, vy)])
					_dragging_idx = ins_idx
					refresh_analytics()
					curve_modified.emit()
					accept_event()
			else:
				_dragging_idx = -1
		elif mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
			var hit := _hit_test_point(pts, mb.position, plot, min_x, max_x, max_y)
			if hit > 0 and hit < pts.size() - 1:
				pts.remove_at(hit)
				_hover_idx = -1
				refresh_analytics()
				curve_modified.emit()
				accept_event()


func _hit_test_point(pts: Array, mpos: Vector2, plot: Rect2, min_x: float, max_x: float, max_y: float) -> int:
	var best := -1
	var best_d := 14.0
	for i in pts.size():
		var p := _val_to_screen(float((pts[i] as Array)[0]), float((pts[i] as Array)[1]), plot, min_x, max_x, max_y)
		var d := p.distance_to(mpos)
		if d <= best_d:
			best_d = d
			best = i
	return best


func _val_to_screen(vx: float, vy: float, plot: Rect2, min_x: float, max_x: float, max_y: float) -> Vector2:
	var fx := clampf((vx - min_x) / maxf(0.001, max_x - min_x), 0.0, 1.0)
	var fy := clampf(vy / maxf(0.001, max_y), 0.0, 1.0)
	return Vector2(plot.position.x + fx * plot.size.x, plot.end.y - fy * plot.size.y)


func _draw() -> void:
	var plot := _get_plot_rect()
	var font := ThemeDB.fallback_font
	var smooth := str(stage_def.get("curve_interpolation", "smooth")) == "smooth"
	var dur_min := maxf(1.0, float(stage_def.get("duration_min", 15.0)))
	var level_mode := _is_level_domain_active()

	# Panel dark PS-style background
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.052, 0.064, 0.082, 0.96), true)
	draw_rect(plot, Color(0.032, 0.042, 0.056, 1.0), true)

	# 1. Pressure heat zones (when viewing time-domain curves)
	if not level_mode and bool(overlay_flags.get("heat", true)) and not analytics.is_empty():
		var pres: Array = analytics.get("pressure", []) as Array
		if pres.size() >= 2:
			var seg_w := plot.size.x / float(pres.size() - 1)
			for i in range(pres.size() - 1):
				var pval := float(pres[i])
				var rx := plot.position.x + float(i) * seg_w
				if pval > 1.35:
					var alpha := clampf((pval - 1.35) * 0.22, 0.06, 0.26)
					draw_rect(Rect2(rx, plot.position.y, seg_w + 0.5, plot.size.y), Color(0.85, 0.22, 0.22, alpha), true)
				elif pval < 0.55:
					var alpha := clampf((0.55 - pval) * 0.25, 0.04, 0.16)
					draw_rect(Rect2(rx, plot.position.y, seg_w + 0.5, plot.size.y), Color(0.24, 0.48, 0.80, alpha), true)

	# 2. Grid lines & axis ticks
	var grid_col := Color(0.20, 0.25, 0.32, 0.45)
	for gy in range(1, 5):
		var y := plot.end.y - (float(gy) / 4.0) * plot.size.y
		draw_line(Vector2(plot.position.x, y), Vector2(plot.end.x, y), grid_col, 1.0)

	var x_steps := 5
	for gx in range(x_steps + 1):
		var frac := float(gx) / float(x_steps)
		var x := plot.position.x + frac * plot.size.x
		draw_line(Vector2(x, plot.position.y), Vector2(x, plot.end.y), grid_col, 1.0)
		var lbl := ("Lv.%d" % int(round(lerpf(1.0, 25.0, frac)))) if level_mode else ("%dm" % int(round(dur_min * frac)))
		draw_string(font, Vector2(x - 14.0, plot.end.y + 18.0), lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.68, 0.72, 0.78, 0.9))

	# Boss & scheduled event vertical reference lines (time domain)
	if not level_mode:
		var boss_min := float(stage_def.get("boss_spawn_sec", 780.0)) / 60.0
		var bx := plot.position.x + clampf(boss_min / dur_min, 0.0, 1.0) * plot.size.x
		draw_line(Vector2(bx, plot.position.y), Vector2(bx, plot.end.y), Color(0.92, 0.32, 0.30, 0.75), 1.5)
		draw_string(font, Vector2(bx - 28.0, plot.position.y + 14.0), "关底名宿", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.96, 0.46, 0.42, 0.95))
		for ev in (stage_def.get("scheduled_events", []) as Array):
			var em := float((ev as Dictionary).get("time_sec", 0.0)) / 60.0
			var ex := plot.position.x + clampf(em / dur_min, 0.0, 1.0) * plot.size.x
			draw_line(Vector2(ex, plot.position.y), Vector2(ex, plot.end.y), Color(0.42, 0.78, 0.96, 0.55), 1.2)
			draw_string(font, Vector2(ex + 3.0, plot.position.y + 14.0), "头目", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.55, 0.86, 1.0, 0.9))

	# 3. Derived macro overlays (time domain only)
	if not level_mode and not analytics.is_empty():
		var max_sc := maxf(1.0, float(analytics.get("max_scale", 200.0)))
		if bool(overlay_flags.get("power", true)):
			_draw_envelope_band(plot, analytics.get("power_low", []) as Array, analytics.get("power_high", []) as Array, max_sc, Color(0.32, 0.82, 0.62, 0.16))
			_draw_series_polyline(plot, analytics.get("power_mid", []) as Array, max_sc, Color(0.38, 0.88, 0.68, 0.92), 2.2)
		if bool(overlay_flags.get("threat", true)):
			_draw_series_polyline(plot, analytics.get("threat", []) as Array, max_sc, Color(0.97, 0.95, 0.90, 0.98), 2.8)
		if bool(overlay_flags.get("level", true)):
			_draw_series_polyline(plot, analytics.get("expected_level", []) as Array, 25.0, Color(0.95, 0.80, 0.40, 0.88), 2.0)
		if bool(overlay_flags.get("qi_flow", false)):
			_draw_series_polyline(plot, analytics.get("qi_flow", []) as Array, 1200.0, Color(0.92, 0.66, 0.28, 0.82), 1.8)

	# 4. Draw all visible editable channels matching active domain
	for arr_key in ["enemy_channels", "global_channels"]:
		for raw in (stage_def.get(arr_key, []) as Array):
			var ch := raw as Dictionary
			var cid := str(ch.get("id", ""))
			var ch_is_lv := str(ch.get("x_domain", "time")) == "level"
			if ch_is_lv != level_mode:
				continue
			if not _channel_visible(cid):
				continue
			var is_active := cid == active_channel_id
			var col_hex := str(ch.get("color", "#FFFFFF"))
			var col := Color.html(col_hex) if Color.html_is_valid(col_hex) else Color.WHITE
			_draw_channel_curve(ch, plot, smooth, col, is_active)

	# 5. Active channel Y-axis labels & control points on top
	var active_ch := _find_channel_ref(active_channel_id)
	if not active_ch.is_empty():
		var max_y := maxf(0.1, float(active_ch.get("max_y", 2.0)))
		var unit := str(active_ch.get("unit", ""))
		for gy in range(0, 5):
			var frac := float(gy) / 4.0
			var y := plot.end.y - frac * plot.size.y
			var val := max_y * frac
			var fmt := ("%.0f" % val) if max_y >= 20.0 else ("%.2f" % val)
			draw_string(font, Vector2(4.0, y + 4.0), fmt, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.75, 0.78, 0.84, 0.9))
		draw_string(font, Vector2(plot.position.x + 6.0, plot.position.y - 6.0), "编辑通道：%s（%s）· 左键拖拽/加点 · 右键删点" % [str(active_ch.get("label", "")), unit], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.94, 0.86, 0.62, 0.95))

		var pts: Array = active_ch.get("points", []) as Array
		var min_x := 1.0 if level_mode else 0.0
		var max_x := float(active_ch.get("max_x", 25.0 if level_mode else dur_min))
		var col_hex := str(active_ch.get("color", "#FFFFFF"))
		var col := Color.html(col_hex) if Color.html_is_valid(col_hex) else Color.WHITE
		for i in pts.size():
			var p := _val_to_screen(float((pts[i] as Array)[0]), float((pts[i] as Array)[1]), plot, min_x, max_x, max_y)
			var is_hl := (i == _dragging_idx or i == _hover_idx)
			var hr := HANDLE_RADIUS + (2.0 if is_hl else 0.0)
			draw_circle(p, hr + 1.5, Color(0.02, 0.03, 0.04, 0.95))
			draw_circle(p, hr, Color(1.0, 0.97, 0.88, 1.0) if is_hl else col)

	# 6. Plot border & live crosshair readout
	draw_rect(plot, Color(0.45, 0.50, 0.58, 0.72), false, 1.5)
	if plot.has_point(_hover_pos):
		draw_line(Vector2(_hover_pos.x, plot.position.y), Vector2(_hover_pos.x, plot.end.y), Color(0.95, 0.92, 0.82, 0.28), 1.0)
		var frac_x := clampf((_hover_pos.x - plot.position.x) / plot.size.x, 0.0, 1.0)
		if not level_mode and not analytics.is_empty():
			var idx := clampi(int(round(frac_x * float((analytics["times"] as Array).size() - 1))), 0, (analytics["times"] as Array).size() - 1)
			var t_m := float((analytics["times"] as Array)[idx])
			var thr := float((analytics["threat"] as Array)[idx])
			var pwr := float((analytics["power_mid"] as Array)[idx])
			var lv := float((analytics["expected_level"] as Array)[idx])
			var pr := float((analytics["pressure"] as Array)[idx])
			var tip := "%.1fm | 威胁 %.0f / 强度 %.0f (%.2f×) | 预期 Lv.%.1f" % [t_m, thr, pwr, pr, lv]
			var tx := minf(_hover_pos.x + 10.0, plot.end.x - 320.0)
			draw_rect(Rect2(tx - 4.0, plot.end.y - 26.0, 322.0, 22.0), Color(0.03, 0.04, 0.06, 0.90), true)
			draw_string(font, Vector2(tx, plot.end.y - 10.0), tip, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.96, 0.92, 0.82, 0.98))


func _draw_channel_curve(ch: Dictionary, plot: Rect2, smooth: bool, col: Color, is_active: bool) -> void:
	var pts: Array = ch.get("points", []) as Array
	if pts.size() < 2:
		return
	var is_lv := str(ch.get("x_domain", "time")) == "level"
	var min_x := 1.0 if is_lv else 0.0
	var max_x := float(ch.get("max_x", 25.0 if is_lv else float(stage_def.get("duration_min", 15.0))))
	var max_y := maxf(0.1, float(ch.get("max_y", 2.0)))

	var poly := PackedVector2Array()
	var steps := 72
	for i in range(steps + 1):
		var vx := lerpf(min_x, max_x, float(i) / float(steps))
		var vy := CurveModel.sample_points(pts, vx, smooth)
		poly.append(_val_to_screen(vx, vy, plot, min_x, max_x, max_y))

	if is_active:
		var fill_pts := PackedVector2Array()
		fill_pts.append(Vector2(plot.position.x, plot.end.y))
		for pt in poly:
			fill_pts.append(pt)
		fill_pts.append(Vector2(plot.end.x, plot.end.y))
		draw_colored_polygon(fill_pts, Color(col.r, col.g, col.b, 0.14))

	var line_col := Color(col.r, col.g, col.b, 0.98 if is_active else 0.52)
	draw_polyline(poly, line_col, 2.8 if is_active else 1.5, true)


func _draw_series_polyline(plot: Rect2, series: Array, max_val: float, col: Color, width: float) -> void:
	if series.size() < 2:
		return
	var poly := PackedVector2Array()
	var n := series.size() - 1
	for i in series.size():
		var fx := float(i) / float(n)
		var fy := clampf(float(series[i]) / maxf(0.001, max_val), 0.0, 1.0)
		poly.append(Vector2(plot.position.x + fx * plot.size.x, plot.end.y - fy * plot.size.y))
	draw_polyline(poly, col, width, true)


func _draw_envelope_band(plot: Rect2, low_arr: Array, high_arr: Array, max_val: float, col: Color) -> void:
	if low_arr.size() < 2 or low_arr.size() != high_arr.size():
		return
	var poly := PackedVector2Array()
	var n := low_arr.size() - 1
	for i in high_arr.size():
		var fx := float(i) / float(n)
		var fy := clampf(float(high_arr[i]) / maxf(0.001, max_val), 0.0, 1.0)
		poly.append(Vector2(plot.position.x + fx * plot.size.x, plot.end.y - fy * plot.size.y))
	for i in range(low_arr.size() - 1, -1, -1):
		var fx := float(i) / float(n)
		var fy := clampf(float(low_arr[i]) / maxf(0.001, max_val), 0.0, 1.0)
		poly.append(Vector2(plot.position.x + fx * plot.size.x, plot.end.y - fy * plot.size.y))
	draw_colored_polygon(poly, col)
