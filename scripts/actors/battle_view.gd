class_name BattleView
extends Node2D

## High-performance Hybrid DOD + GPU-Instanced Battle Renderer.
## Enforces 3-layer readability while scaling to 2400+ bullets + 400 enemies @ 60 FPS on Web/Mobile:
##   1) Ground & technique zones (lightweight 2D canvas, ~20 lines)
##   2) MultiMeshInstance2D GPU batches (1 draw call each, flat buffer upload):
##        - Orbs batch (z=2)
##        - Enemies batch (z=5) + tiny damaged-only HP bars
##        - Player projectiles batch (z=19)
##        - Enemy danmaku batch (z=20, top-most, custom white-core outlined shader!)
##   3) Hero sprite / silhouette + crisp Focus double-ring (z=10).

var world: BattleWorld = null
var _hero_accent: Color = Color(0.45, 0.78, 0.68, 1.0)
var _hero_tex: Texture2D = null

var _orb_mmi: MultiMeshInstance2D
var _orb_buf: PackedFloat32Array = PackedFloat32Array()

var _enemy_mmi: MultiMeshInstance2D
var _enemy_buf: PackedFloat32Array = PackedFloat32Array()

var _pb_mmi: MultiMeshInstance2D
var _pb_buf: PackedFloat32Array = PackedFloat32Array()

var _eb_mmi: MultiMeshInstance2D
var _eb_buf: PackedFloat32Array = PackedFloat32Array()

var _overlay_node: _MidOverlayCanvas


func bind_world(p_world: BattleWorld) -> void:
	world = p_world
	var accent_hex := str(world.hero_def.get("accent", "#73C2AB"))
	_hero_accent = Color.html(accent_hex) if Color.html_is_valid(accent_hex) else Color(0.45, 0.78, 0.68)
	var art: Dictionary = world.hero_def.get("art", {})
	_hero_tex = ArtResolver.load_texture(str(art.get("sprite_sheet", "")))
	_ensure_batches()


func _ensure_batches() -> void:
	if _eb_mmi != null:
		return

	var bullet_tex := _build_bullet_mask_texture(32)
	var disc_tex := _build_outlined_disc_texture(32)
	var bullet_mat := ShaderMaterial.new()
	bullet_mat.shader = load("res://shaders/bullet_instanced.gdshader") as Shader

	# 1. Orbs MultiMesh (z = 2)
	_orb_mmi = _make_batch(OrbPool.MAX_ORBS, bullet_tex, bullet_mat, 2)
	_orb_buf = _init_multimesh_buf(OrbPool.MAX_ORBS, 0.95)
	add_child(_orb_mmi)

	# 2. Enemies MultiMesh (z = 5)
	_enemy_mmi = _make_batch(EnemyPool.MAX_ENEMIES, disc_tex, null, 5)
	_enemy_buf = _init_multimesh_buf(EnemyPool.MAX_ENEMIES, 1.0)
	add_child(_enemy_mmi)

	# 3. Hero + Technique objects + Damaged enemy HP bars (z = 10)
	_overlay_node = _MidOverlayCanvas.new()
	_overlay_node.z_index = 10
	_overlay_node.owner_view = self
	add_child(_overlay_node)

	# 4. Player Projectiles MultiMesh (z = 19)
	_pb_mmi = _make_batch(BulletPool.MAX_PLAYER_BULLETS, bullet_tex, bullet_mat, 19)
	_pb_buf = _init_multimesh_buf(BulletPool.MAX_PLAYER_BULLETS, 0.92)
	add_child(_pb_mmi)

	# 5. Enemy Danmaku MultiMesh — STRICTLY TOP-MOST (z = 20)
	_eb_mmi = _make_batch(BulletPool.MAX_ENEMY_BULLETS, bullet_tex, bullet_mat, 20)
	_eb_buf = _init_multimesh_buf(BulletPool.MAX_ENEMY_BULLETS, 1.0)
	add_child(_eb_mmi)


var _interp_dt: float = 0.0


func refresh_view(interp_fraction: float = 1.0) -> void:
	if world == null:
		return
	# Exact linear interpolation from previous 60Hz tick (pos - vel*dt) to current tick (pos)
	_interp_dt = (clampf(interp_fraction, 0.0, 1.0) - 1.0) * (1.0 / 60.0)
	_upload_orbs_batch()
	_upload_enemies_batch()
	_upload_player_bullets_batch()
	_upload_enemy_bullets_batch()
	queue_redraw()
	if _overlay_node != null:
		_overlay_node.queue_redraw()


func _upload_orbs_batch() -> void:
	var orbs := world.orbs
	var n := orbs.o_count
	var mm := _orb_mmi.multimesh
	mm.visible_instance_count = n
	if n == 0:
		return
	var pos_arr := orbs.o_pos
	var kind_arr := orbs.o_kind
	var buf := _orb_buf
	for i in n:
		var o := i * 12
		var p := pos_arr[i]
		buf[o] = 6.0
		buf[o + 3] = p.x
		buf[o + 5] = 6.0
		buf[o + 7] = p.y
		if kind_arr[i] == OrbPool.KIND_QI:
			buf[o + 8] = 0.95
			buf[o + 9] = 0.78
			buf[o + 10] = 0.36
		else:
			buf[o + 8] = 0.45
			buf[o + 9] = 0.88
			buf[o + 10] = 0.72
	mm.buffer = buf


func _upload_enemies_batch() -> void:
	var ep := world.enemies
	var total := ep.e_count
	var pos_arr := ep.e_pos
	var vel_arr := ep.e_vel
	var rad_arr := ep.e_radius
	var col_arr := ep.e_color
	var flash_arr := ep.e_hit_flash
	var flag_arr := ep.e_flags
	var buf := _enemy_buf
	var idt := _interp_dt
	var vis := 0
	for i in total:
		if (flag_arr[i] & EnemyPool.FLAG_ALIVE) == 0:
			continue
		var o := vis * 12
		var p := pos_arr[i] + vel_arr[i] * idt
		var r := rad_arr[i]
		buf[o] = r
		buf[o + 3] = p.x
		buf[o + 5] = r
		buf[o + 7] = p.y
		if flash_arr[i] > 0.0:
			buf[o + 8] = 0.99
			buf[o + 9] = 0.97
			buf[o + 10] = 0.94
		else:
			var c := col_arr[i]
			buf[o + 8] = c.r
			buf[o + 9] = c.g
			buf[o + 10] = c.b
		vis += 1
	var mm := _enemy_mmi.multimesh
	mm.visible_instance_count = vis
	if vis > 0:
		mm.buffer = buf


func _upload_player_bullets_batch() -> void:
	var bp := world.bullets
	var n := bp.pb_count
	var mm := _pb_mmi.multimesh
	mm.visible_instance_count = n
	if n == 0:
		return
	var pos_arr := bp.pb_pos
	var vel_arr := bp.pb_vel
	var rad_arr := bp.pb_radius
	var col_arr := bp.pb_color
	var buf := _pb_buf
	var idt := _interp_dt
	for i in n:
		var o := i * 12
		var p := pos_arr[i] + vel_arr[i] * idt
		var r := rad_arr[i]
		var c := col_arr[i]
		buf[o] = r
		buf[o + 3] = p.x
		buf[o + 5] = r
		buf[o + 7] = p.y
		buf[o + 8] = c.r
		buf[o + 9] = c.g
		buf[o + 10] = c.b
	mm.buffer = buf


func _upload_enemy_bullets_batch() -> void:
	var bp := world.bullets
	var total := bp.eb_count
	var pos_arr := bp.eb_pos
	var vel_arr := bp.eb_vel
	var rad_arr := bp.eb_radius
	var col_arr := bp.eb_color
	var flag_arr := bp.eb_flags
	var buf := _eb_buf
	var idt := _interp_dt
	var vis := 0
	for i in total:
		if (flag_arr[i] & BulletPool.FLAG_ALIVE) == 0:
			continue
		var o := vis * 12
		var p := pos_arr[i] + vel_arr[i] * idt
		var r := rad_arr[i] + 1.5
		var c := col_arr[i]
		buf[o] = r
		buf[o + 3] = p.x
		buf[o + 5] = r
		buf[o + 7] = p.y
		buf[o + 8] = c.r
		buf[o + 9] = c.g
		buf[o + 10] = c.b
		vis += 1
	var mm := _eb_mmi.multimesh
	mm.visible_instance_count = vis
	if vis > 0:
		mm.buffer = buf


static func _init_multimesh_buf(capacity: int, default_alpha: float) -> PackedFloat32Array:
	var buf := PackedFloat32Array()
	buf.resize(capacity * 12)
	for i in capacity:
		var o := i * 12
		buf[o + 1] = 0.0
		buf[o + 2] = 0.0
		buf[o + 4] = 0.0
		buf[o + 6] = 0.0
		buf[o + 11] = default_alpha
	return buf


func _draw() -> void:
	if world == null:
		return
	var half := world.arena_half_size
	var cam := world.player_pos
	draw_rect(Rect2(cam - Vector2(960.0, 620.0), Vector2(1920.0, 1240.0)), Color(0.055, 0.082, 0.114, 1.0), true)

	var tile: float = 128.0
	var start_x: float = floorf((cam.x - 820.0) / tile) * tile
	var end_x: float = cam.x + 820.0
	var start_y: float = floorf((cam.y - 520.0) / tile) * tile
	var end_y: float = cam.y + 520.0
	var line_col := Color(0.11, 0.16, 0.21, 0.55)
	var x: float = start_x
	while x <= end_x:
		if absf(x) <= half:
			draw_line(Vector2(x, maxf(-half, start_y)), Vector2(x, minf(half, end_y)), line_col, 1.0)
		x += tile
	var y: float = start_y
	while y <= end_y:
		if absf(y) <= half:
			draw_line(Vector2(maxf(-half, start_x), y), Vector2(minf(half, end_x), y), line_col, 1.0)
		y += tile

	draw_rect(Rect2(Vector2(-half, -half), Vector2(half * 2.0, half * 2.0)), Color(0.55, 0.22, 0.20, 0.65), false, 4.0)


func _draw_mid_overlay(canvas: CanvasItem) -> void:
	if world == null:
		return
	# Technique persistent objects (usually 0..6 items)
	for obj in world.get_render_objects():
		var kind := str(obj.get("kind", ""))
		var col: Color = obj.get("color", Color.WHITE)
		if kind == "barrier":
			var pos: Vector2 = obj["pos"]
			var r: float = float(obj["radius"])
			var ratio: float = float(obj.get("ratio", 1.0))
			canvas.draw_circle(pos, r, Color(col.r, col.g, col.b, 0.12 * ratio))
			canvas.draw_arc(pos, r, 0.0, TAU, 36, Color(col.r, col.g, col.b, 0.78 * ratio), 2.5)
			var sq := r * 0.707
			canvas.draw_rect(Rect2(pos - Vector2(sq, sq), Vector2(sq * 2.0, sq * 2.0)), Color(col.r, col.g, col.b, 0.42 * ratio), false, 1.5)
		elif kind == "yinyang":
			var pos: Vector2 = obj["pos"]
			var r: float = float(obj["radius"])
			canvas.draw_circle(pos, r, Color(0.96, 0.94, 0.90, 0.95))
			canvas.draw_arc(pos, r, 0.0, PI, 14, col, r * 0.45)
			canvas.draw_arc(pos, r, 0.0, TAU, 16, Color(0.22, 0.08, 0.08, 0.95), 2.0)
		elif kind == "myon":
			var pos: Vector2 = obj["pos"]
			var r: float = float(obj["radius"])
			canvas.draw_circle(pos, r * 1.15, Color(col.r, col.g, col.b, 0.32))
			canvas.draw_circle(pos, r * 0.75, Color(0.96, 0.99, 0.98, 0.96))
		elif kind == "ink_line":
			canvas.draw_line(obj["start"] as Vector2, obj["end"] as Vector2, col, float(obj.get("width", 12.0)))
		elif kind == "afterimage_bomb":
			var pos: Vector2 = obj["pos"]
			canvas.draw_circle(pos, 18.0, Color(col.r, col.g, col.b, 0.35))
			canvas.draw_arc(pos, 22.0, 0.0, TAU, 18, col, 2.0)

	# Compact HP bars ONLY for damaged enemies
	var ep := world.enemies
	for i in ep.e_count:
		if (ep.e_flags[i] & EnemyPool.FLAG_ALIVE) == 0:
			continue
		var hp := ep.e_hp[i]
		var mhp := ep.e_max_hp[i]
		if hp >= mhp * 0.999:
			continue
		var pos := ep.e_pos[i]
		var r := ep.e_radius[i]
		var bw := maxf(26.0, r * 2.0)
		var bp := pos + Vector2(-bw * 0.5, -r - 10.0)
		canvas.draw_rect(Rect2(bp, Vector2(bw, 4.0)), Color(0.05, 0.06, 0.08, 0.85), true)
		canvas.draw_rect(Rect2(bp, Vector2(bw * clampf(hp / maxf(1.0, mhp), 0.0, 1.0), 4.0)), Color(0.86, 0.30, 0.26, 0.95), true)

	# Player hero + double-ring hitbox/graze indicator (240Hz interpolated!)
	var p := world.player_pos + world.player_vel * _interp_dt
	var invuln_blink := world.invuln_timer > 0.0 and int(floorf(world.elapsed_sec * 24.0)) % 2 == 0
	canvas.draw_circle(p + Vector2(0.0, 16.0), 16.0, Color(0.02, 0.03, 0.04, 0.55))

	var graze_r := world.stats.get_value("graze_radius", 40.0)
	canvas.draw_arc(p, graze_r, 0.0, TAU, 32, Color(_hero_accent.r, _hero_accent.g, _hero_accent.b, 0.58 if world.is_focusing else 0.22), 1.8 if world.is_focusing else 1.2)

	var alpha := 0.48 if invuln_blink else 1.0
	if _hero_tex != null:
		canvas.draw_texture_rect(_hero_tex, Rect2(p - Vector2(32.0, 48.0), Vector2(64.0, 64.0)), false, Color(1.0, 1.0, 1.0, alpha))
	else:
		canvas.draw_circle(p, 16.0, Color(_hero_accent.r, _hero_accent.g, _hero_accent.b, alpha))
		canvas.draw_arc(p, 16.0, 0.0, TAU, 22, Color(0.95, 0.92, 0.85, alpha), 2.2)
		canvas.draw_line(p, p + world.facing_dir * 20.0, Color(0.98, 0.94, 0.84, alpha), 3.0)

	var hit_r := world.stats.get_value("hitbox_radius", 5.5)
	if world.is_focusing:
		canvas.draw_circle(p, hit_r + 1.5, Color(0.92, 0.22, 0.22, 0.95))
		canvas.draw_circle(p, hit_r * 0.72, Color(1.0, 0.98, 0.95, 1.0))
	else:
		canvas.draw_circle(p, hit_r * 0.6, Color(1.0, 0.96, 0.92, 0.55))


static func _make_batch(capacity: int, tex: Texture2D, mat: Material, z: int) -> MultiMeshInstance2D:
	var mmi := MultiMeshInstance2D.new()
	mmi.z_index = z
	mmi.texture = tex
	mmi.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if mat != null:
		mmi.material = mat
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_2D
	mm.use_colors = true
	var qm := QuadMesh.new()
	qm.size = Vector2(2.0, 2.0)
	mm.mesh = qm
	mm.instance_count = capacity
	mm.visible_instance_count = 0
	mmi.multimesh = mm
	return mmi


static func _build_bullet_mask_texture(sz: int) -> ImageTexture:
	# Encodes R=rim mask, G=white core mask, A=alpha (dark outline where A=1 & R=G=0).
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var half := float(sz) * 0.5
	for y in sz:
		for x in sz:
			var dx := (float(x) + 0.5 - half) / half
			var dy := (float(y) + 0.5 - half) / half
			var d := sqrt(dx * dx + dy * dy)
			if d > 1.0:
				img.set_pixel(x, y, Color(0.0, 0.0, 0.0, 0.0))
			elif d > 0.82:
				img.set_pixel(x, y, Color(0.0, 0.0, 0.0, 0.95))
			elif d > 0.48:
				img.set_pixel(x, y, Color(1.0, 0.0, 0.0, 1.0))
			else:
				img.set_pixel(x, y, Color(1.0, 1.0, 0.0, 1.0))
	return ImageTexture.create_from_image(img)


static func _build_outlined_disc_texture(sz: int) -> ImageTexture:
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var half := float(sz) * 0.5
	for y in sz:
		for x in sz:
			var dx := (float(x) + 0.5 - half) / half
			var dy := (float(y) + 0.5 - half) / half
			var d := sqrt(dx * dx + dy * dy)
			if d > 1.0:
				img.set_pixel(x, y, Color(0.0, 0.0, 0.0, 0.0))
			elif d > 0.86:
				img.set_pixel(x, y, Color(0.12, 0.11, 0.16, 0.98))
			else:
				img.set_pixel(x, y, Color(1.0, 1.0, 1.0, 1.0))
	return ImageTexture.create_from_image(img)


class _MidOverlayCanvas extends Node2D:
	var owner_view: BattleView = null

	func _draw() -> void:
		if owner_view != null:
			owner_view._draw_mid_overlay(self)
