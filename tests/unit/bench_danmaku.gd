extends SceneTree

## Real heavy danmaku stress benchmark + MultiMesh2D buffer layout assertion:
## 300 enemies + 1500 live enemy bullets + 100 player bullets + 300 orbs over 120 ticks.

func _init() -> void:
	# 1. Verify exact Godot 4.7 MultiMesh TRANSFORM_2D + use_colors buffer layout (requires real renderer)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_2D
	mm.use_colors = true
	mm.instance_count = 1
	mm.set_instance_transform_2d(0, Transform2D(0.0, Vector2(7.0, 9.0), 0.0, Vector2(123.0, 456.0)))
	mm.set_instance_color(0, Color(0.2, 0.4, 0.6, 0.8))
	var b := mm.buffer
	print("MULTIMESH_LAYOUT (display=%s): size=%d vals=%s" % [DisplayServer.get_name(), b.size(), str(b)])
	if DisplayServer.get_name() != "headless":
		if b.size() != 12 or not is_equal_approx(b[0], 7.0) or not is_equal_approx(b[3], 123.0) or not is_equal_approx(b[5], 9.0) or not is_equal_approx(b[7], 456.0):
			printerr("MULTIMESH_LAYOUT_MISMATCH!")
			quit(1)
			return

	# 2. Heavy bullet-hell simulation + MultiMesh upload benchmark
	GameData.reload()
	var w := BattleWorld.new()
	w.initialize("hero_youmu", "stage_01_bamboo", 2026, "lunatic")
	w.invuln_timer = 999.0 # Keep player alive without triggering hit micro-clear so all 1500 bullets stay active!

	var edef := GameData.get_enemy("enemy_lantern_spirit")
	for i in 300:
		var ang := TAU * float(i) / 300.0
		var r := 260.0 + float(i % 7) * 55.0
		w.enemies.spawn_enemy(edef, Vector2.from_angle(ang) * r, 8.0, null)

	for i in 1500:
		var ang := TAU * float(i) / 1500.0
		var r := 160.0 + float(i % 15) * 32.0
		w.bullets.spawn_enemy_bullet(Vector2.from_angle(ang) * r, Vector2.from_angle(ang + 1.57) * 85.0, 6.5, 10.0, Color.ORANGE, 20.0)

	for i in 100:
		var ang := TAU * float(i) / 100.0
		w.bullets.spawn_player_bullet(Vector2.from_angle(ang) * 60.0, Vector2.from_angle(ang) * 260.0, 7.0, 5.0, Color.CYAN, 3, 2.0, 10.0, "bench")

	for i in 300:
		var ang := TAU * float(i) / 300.0
		w.orbs.spawn_orb(Vector2.from_angle(ang) * (180.0 + float(i % 5) * 40.0), "xp", 1.0)

	var view := BattleView.new()
	root.add_child(view)
	view.bind_world(w)

	var sim_us := 0
	var upload_us := 0
	for tick in 120:
		var dir := Vector2.from_angle(float(tick) * 0.08)
		var t0 := Time.get_ticks_usec()
		w.step(1.0 / 60.0, {"move": dir, "focus": (tick % 40) < 15, "dash": false})
		var t1 := Time.get_ticks_usec()
		sim_us += (t1 - t0)
		# Simulate 4x 240Hz interpolated render frames per 60Hz physics tick
		for sub in 4:
			var tu0 := Time.get_ticks_usec()
			view.refresh_view(float(sub + 1) * 0.25)
			upload_us += (Time.get_ticks_usec() - tu0)

	view.queue_free()
	var sim_per_tick := float(sim_us) / 120000.0
	var upload_per_240 := float(upload_us) / 480000.0
	var avg_240_frame := sim_per_tick * 0.25 + upload_per_240
	print("BENCH_240HZ_1500: sim_60hz=%.3fms/tick | interp_upload=%.3fms/frame | avg_240hz=%.3fms/frame (budget=4.167ms) | active_e=%d | active_eb=%d | active_orb=%d" % [
		sim_per_tick,
		upload_per_240,
		avg_240_frame,
		w.enemies.active_count,
		w.bullets.enemy_active_count,
		w.orbs.active_count,
	])
	quit(0)
