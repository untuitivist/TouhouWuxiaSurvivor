class_name CurveModel
extends RefCounted

## Pure math evaluator for PS-RGBA-style multi-channel difficulty & progression curves.
## Shared identically by BattleWorld (runtime wave director) and DifficultyCurveOverlay (dev studio).
## Adding a new curve channel in stage_*.json requires zero changes here.


static func sample_points(points: Array, x: float, smooth: bool = true) -> float:
	if points.is_empty():
		return 0.0
	if points.size() == 1:
		return _pt_y(points[0])

	var first_x := _pt_x(points[0])
	if x <= first_x:
		return _pt_y(points[0])
	var last_idx := points.size() - 1
	var last_x := _pt_x(points[last_idx])
	if x >= last_x:
		return _pt_y(points[last_idx])

	var seg := 0
	for i in range(last_idx):
		if x >= _pt_x(points[i]) and x <= _pt_x(points[i + 1]):
			seg = i
			break

	var x1 := _pt_x(points[seg])
	var y1 := _pt_y(points[seg])
	var x2 := _pt_x(points[seg + 1])
	var y2 := _pt_y(points[seg + 1])
	var span := x2 - x1
	if span <= 0.00001:
		return y1
	var t := clampf((x - x1) / span, 0.0, 1.0)
	if not smooth:
		return lerpf(y1, y2, t)

	# Smooth Hermite (Catmull-Rom with Fritsch-Carlson overshoot clamp so curves never dip negative)
	var m1 := _tangent(points, seg)
	var m2 := _tangent(points, seg + 1)
	var t2 := t * t
	var t3 := t2 * t
	var h00 := 2.0 * t3 - 3.0 * t2 + 1.0
	var h10 := t3 - 2.0 * t2 + t
	var h01 := -2.0 * t3 + 3.0 * t2
	var h11 := t3 - t2
	var val := h00 * y1 + h10 * span * m1 + h01 * y2 + h11 * span * m2
	return maxf(0.0, val)


static func get_difficulty(stage_def: Dictionary, diff_id: String) -> Dictionary:
	var diffs: Variant = stage_def.get("difficulties", [])
	if diffs is Array:
		for d in diffs:
			if d is Dictionary and str((d as Dictionary).get("id", "")) == diff_id:
				return (d as Dictionary).duplicate(true)
		if not (diffs as Array).is_empty():
			return ((diffs as Array)[0] as Dictionary).duplicate(true)
	return {
		"id": "normal",
		"name": "寻常夜境",
		"spawn_mult": 1.0,
		"hp_mult": 1.0,
		"danmaku_mult": 1.0,
		"xp_mult": 1.0,
		"qi_mult": 1.0,
	}


static func get_global_channel(stage_def: Dictionary, channel_id: String) -> Dictionary:
	var globals: Variant = stage_def.get("global_channels", [])
	if globals is Array:
		for g in globals:
			if g is Dictionary and str((g as Dictionary).get("id", "")) == channel_id:
				return g as Dictionary
	return {}


static func sample_global(stage_def: Dictionary, channel_id: String, x: float, fallback: float = 1.0) -> float:
	var ch := get_global_channel(stage_def, channel_id)
	if ch.is_empty():
		return fallback
	var smooth := str(stage_def.get("curve_interpolation", "smooth")) == "smooth"
	return sample_points(ch.get("points", []) as Array, x, smooth)


static func xp_required_for_level(stage_def: Dictionary, level: int) -> float:
	var ch := get_global_channel(stage_def, "xp_req")
	if ch.is_empty():
		return round(35.0 * pow(1.26, float(maxi(0, level - 1))))
	var pts: Array = ch.get("points", [])
	if pts.is_empty():
		return 35.0
	var last_lv := _pt_x(pts[pts.size() - 1])
	var last_xp := _pt_y(pts[pts.size() - 1])
	if float(level) > last_lv:
		return round(last_xp + (float(level) - last_lv) * 32.0)
	var smooth := str(stage_def.get("curve_interpolation", "smooth")) == "smooth"
	return maxf(10.0, round(sample_points(pts, float(level), smooth)))


static func compute_analytics(stage_def: Dictionary, diff_def: Dictionary, hero_def: Dictionary, samples: int = 61) -> Dictionary:
	var dur_min := maxf(1.0, float(stage_def.get("duration_min", 15.0)))
	var smooth := str(stage_def.get("curve_interpolation", "smooth")) == "smooth"
	var spawn_mult := float(diff_def.get("spawn_mult", 1.0))
	var hp_mult := float(diff_def.get("hp_mult", 1.0))
	var dm_mult := float(diff_def.get("danmaku_mult", 1.0))
	var xp_mult := float(diff_def.get("xp_mult", 1.0))
	var qi_mult := float(diff_def.get("qi_mult", 1.0))

	var enemy_channels: Array = stage_def.get("enemy_channels", []) as Array
	var power_cfg: Dictionary = stage_def.get("hero_power_model", {}) as Dictionary
	var base_stats: Dictionary = hero_def.get("base_stats", {}) as Dictionary
	var hero_factor := float(base_stats.get("damage_mult", 1.0)) * float(base_stats.get("attack_speed", 1.0)) * (0.95 + 0.05 * float(base_stats.get("qi_gain_mult", 1.0)))

	var times: Array[float] = []
	var threat_curve: Array[float] = []
	var level_curve: Array[float] = []
	var power_low: Array[float] = []
	var power_mid: Array[float] = []
	var power_high: Array[float] = []
	var qi_flow_curve: Array[float] = []
	var pressure_curve: Array[float] = []
	var enemy_rates: Dictionary = {}

	for ec in enemy_channels:
		enemy_rates[str((ec as Dictionary).get("id", ""))] = []

	var dt_min := dur_min / float(maxi(1, samples - 1))
	var dt_sec := dt_min * 60.0
	var cur_level := 1
	var cur_xp := 0.0
	var total_spawns := 0.0
	var peak_threat := 0.0
	var peak_threat_min := 0.0
	var peak_pressure := 0.0
	var max_threat_or_power := 100.0

	for i in samples:
		var t_min := dt_min * float(i)
		times.append(t_min)
		var hp_s := sample_global(stage_def, "hp_scale", t_min, 1.0) * hp_mult
		var dm_s := sample_global(stage_def, "danmaku_rate", t_min, 1.0) * dm_mult
		var qi_s := sample_global(stage_def, "qi_drop_mult", t_min, 1.0) * qi_mult

		var total_threat := 0.0
		var xp_rate_sec := 0.0
		var qi_rate_sec := 0.0

		for ec in enemy_channels:
			var ecd := ec as Dictionary
			var eid := str(ecd.get("id", ""))
			var rate := sample_points(ecd.get("points", []) as Array, t_min, smooth) * spawn_mult
			(enemy_rates[eid] as Array).append(rate)
			var edef := GameData.get_enemy(eid)
			var ehp := float(edef.get("max_hp", 32.0))
			var exp_val := float(edef.get("xp_value", 10.0))
			var eqi_val := float(edef.get("qi_value", 4.0))
			var tw := float(ecd.get("threat_weight", 1.0))

			# Normalize threat units onto the same scale as hero power (~40 at start, ~400+ late game)
			total_threat += rate * (ehp / 28.0) * hp_s * tw * (0.65 + 0.35 * dm_s) * 26.0
			xp_rate_sec += rate * exp_val * xp_mult
			qi_rate_sec += rate * eqi_val * qi_s

		# Integrate XP supply -> expected player level (assuming ~82% pickup/kill realization)
		if i > 0:
			total_spawns += _sum_rates_at(enemy_rates, i) * dt_sec
			cur_xp += xp_rate_sec * dt_sec * 0.82
			var guard := 0
			while guard < 12:
				var req := xp_required_for_level(stage_def, cur_level)
				if cur_xp >= req:
					cur_xp -= req
					cur_level += 1
					guard += 1
				else:
					break
		var req_now := xp_required_for_level(stage_def, cur_level)
		var frac_level := float(cur_level) + clampf(cur_xp / maxf(1.0, req_now), 0.0, 0.999)

		var lvl_delta := maxf(0.0, frac_level - 1.0)
		var base_p := float(power_cfg.get("base_power", 38.0))
		var lin_p := float(power_cfg.get("per_level_linear", 22.0))
		var quad_p := float(power_cfg.get("per_level_quad", 1.35))
		var p_mid := (base_p + lin_p * lvl_delta + quad_p * lvl_delta * lvl_delta) * hero_factor
		var p_low := p_mid * float(power_cfg.get("low_band_mult", 0.76))
		var p_high := p_mid * float(power_cfg.get("high_band_mult", 1.34))
		var pressure := total_threat / maxf(1.0, p_mid)
		# Qi flow per minute including baseline graze contribution scaled by danmaku density
		var qi_per_min := (qi_rate_sec * 0.85 + dm_s * 1.45 * qi_s) * 60.0

		threat_curve.append(total_threat)
		level_curve.append(frac_level)
		power_low.append(p_low)
		power_mid.append(p_mid)
		power_high.append(p_high)
		qi_flow_curve.append(qi_per_min)
		pressure_curve.append(pressure)

		if total_threat > peak_threat:
			peak_threat = total_threat
			peak_threat_min = t_min
		peak_pressure = maxf(peak_pressure, pressure)
		max_threat_or_power = maxf(max_threat_or_power, maxf(total_threat, p_high))

	return {
		"times": times,
		"enemy_rates": enemy_rates,
		"threat": threat_curve,
		"expected_level": level_curve,
		"power_low": power_low,
		"power_mid": power_mid,
		"power_high": power_high,
		"qi_flow": qi_flow_curve,
		"pressure": pressure_curve,
		"max_scale": max_threat_or_power * 1.12,
		"summary": {
			"lv_3m": _sample_series(level_curve, 3.0 / dur_min),
			"lv_7m": _sample_series(level_curve, 7.0 / dur_min),
			"lv_11m": _sample_series(level_curve, 11.0 / dur_min),
			"lv_15m": _sample_series(level_curve, 1.0),
			"peak_threat_min": peak_threat_min,
			"peak_pressure": peak_pressure,
			"est_total_spawns": int(round(total_spawns)),
		},
	}


static func save_stage_json(stage_id: String, stage_def: Dictionary) -> bool:
	if not OS.is_debug_build():
		return false
	var path := GameData.WAVES_DIR + stage_id + ".json"
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(stage_def, "  ") + "\n")
	f.close()
	GameData.reload()
	return true


static func _pt_x(pt: Variant) -> float:
	if pt is Array and (pt as Array).size() >= 2:
		return float((pt as Array)[0])
	return 0.0


static func _pt_y(pt: Variant) -> float:
	if pt is Array and (pt as Array).size() >= 2:
		return float((pt as Array)[1])
	return 0.0


static func _tangent(points: Array, i: int) -> float:
	var n := points.size()
	if i == 0:
		var dx := _pt_x(points[1]) - _pt_x(points[0])
		return (_pt_y(points[1]) - _pt_y(points[0])) / maxf(0.0001, dx)
	if i == n - 1:
		var dx := _pt_x(points[n - 1]) - _pt_x(points[n - 2])
		return (_pt_y(points[n - 1]) - _pt_y(points[n - 2])) / maxf(0.0001, dx)
	var dx_l := _pt_x(points[i]) - _pt_x(points[i - 1])
	var dx_r := _pt_x(points[i + 1]) - _pt_x(points[i])
	var s_l := (_pt_y(points[i]) - _pt_y(points[i - 1])) / maxf(0.0001, dx_l)
	var s_r := (_pt_y(points[i + 1]) - _pt_y(points[i])) / maxf(0.0001, dx_r)
	# Monotone clamping: zero slope at local extrema prevents spline ringing
	if s_l * s_r <= 0.0:
		return 0.0
	return 0.5 * (s_l + s_r)


static func _sum_rates_at(enemy_rates: Dictionary, idx: int) -> float:
	var s := 0.0
	for arr in enemy_rates.values():
		var a := arr as Array
		if idx < a.size():
			s += float(a[idx])
	return s


static func _sample_series(series: Array[float], frac: float) -> float:
	if series.is_empty():
		return 0.0
	var idx := clampi(int(round(frac * float(series.size() - 1))), 0, series.size() - 1)
	return series[idx]
