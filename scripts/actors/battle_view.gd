class_name BattleView
extends Node2D

## High-performance Hybrid DOD + GPU-Instanced Battle Renderer (240Hz interpolated + Frustum Culled).
## Uses unpacked Touhou TH10.5/TH12.3/TH07 sprite strips & etama bullets via ART_SLOTS hot-swap paths,
## falling back cleanly to procedural silhouettes if any asset is absent.
## Layering:
##   - Ground grid (z = 0)
##   - Orbs MultiMesh (z = 2)
##   - Animated Enemy MultiMesh per def_id (z = 5, GPU strip animation!)
##   - Hero animated TH10.5 sprite + Focus rings + technique zones + damaged HP bars (z = 10)
##   - Player Projectiles MultiMesh rotated along velocity (z = 19)
##   - Enemy Danmaku MultiMesh — STRICTLY TOP-MOST (z = 20, single GPU draw call!).

const ENEMIES_META_PATH := "res://assets/sprites/enemies/enemies_meta.json"

var world: BattleWorld = null
var _hero_accent: Color = Color(0.45, 0.78, 0.68, 1.0)
var _hero_anims: Dictionary = {} # "idle"|"walk"|"dash" -> {tex, frames, fw, fh}
var _hero_anim_time: float = 0.0
var _hero_facing_x: float = 1.0

var _orb_mmi: MultiMeshInstance2D
var _orb_buf: PackedFloat32Array = PackedFloat32Array()

# Per-enemy-type animated MultiMesh batches (plus fallback disc batch for unmapped enemies)
var _enemy_batches: Dictionary = {} # def_id -> {mmi, buf, scale_x, scale_y, count}
var _enemy_fallback_mmi: MultiMeshInstance2D
var _enemy_fallback_buf: PackedFloat32Array = PackedFloat32Array()

var _pb_mmi: MultiMeshInstance2D
var _pb_buf: PackedFloat32Array = PackedFloat32Array()
var _pb_full_color: bool = false

var _yinyang_tex: Texture2D = null
var _barrier_tex: Texture2D = null
var _myon_tex: Texture2D = null

var _eb_mmi: MultiMeshInstance2D
var _eb_buf: PackedFloat32Array = PackedFloat32Array()

var _overlay_node: _MidOverlayCanvas
var _interp_dt: float = 0.0
var _cull_half: Vector2 = Vector2(760.0, 460.0)


func bind_world(p_world: BattleWorld) -> void:
	world = p_world
	var accent_hex := str(world.hero_def.get("accent", "#73C2AB"))
	_hero_accent = Color.html(accent_hex) if Color.html_is_valid(accent_hex) else Color(0.45, 0.78, 0.68)
	_load_hero_animations(str(world.hero_def.get("short_id", "youmu")))
	_ensure_batches()


func _load_hero_animations(short_id: String) -> void:
	_hero_anims.clear()
	var meta_path := "res://assets/sprites/heroes/%s_meta.json" % short_id
	var meta := _read_json(meta_path)
	for state_name in ["idle", "walk", "dash", "hit"]:
		var strip_path := "res://assets/sprites/heroes/%s_%s.png" % [short_id, state_name]
		var tex := ArtResolver.load_texture(strip_path)
		if tex == null:
			continue
		var info: Dictionary = meta.get(state_name, {}) as Dictionary
		_hero_anims[state_name] = {
			"tex": tex,
			"frames": maxi(1, int(info.get("frames", 1))),
			"fw": maxi(1, int(info.get("frame_w", tex.get_width()))),
			"fh": maxi(1, int(info.get("frame_h", tex.get_height()))),
			"pivot_x": float(info.get("pivot_x", float(info.get("frame_w", tex.get_width())) * 0.5)),
			"pivot_y": float(info.get("pivot_y", float(info.get("frame_h", tex.get_height())) * 0.56)),
		}


func _ensure_batches() -> void:
	if _eb_mmi != null:
		return

	var bullet_mask_tex := _build_bullet_mask_texture(32)
	var disc_tex := _build_outlined_disc_texture(32)
	var bullet_mat := ShaderMaterial.new()
	bullet_mat.shader = load("res://shaders/bullet_instanced.gdshader") as Shader

	var strip_shader := load("res://shaders/sprite_strip_instanced.gdshader") as Shader

	# 1. Orbs MultiMesh (z = 2)
	_orb_mmi = _make_batch(OrbPool.MAX_ORBS, bullet_mask_tex, bullet_mat, 2)
	_orb_buf = _init_multimesh_buf(OrbPool.MAX_ORBS, 0.95)
	add_child(_orb_mmi)

	# 2. Per-enemy-type animated GPU MultiMesh batches (z = 5)
	var enemies_meta := _read_json(ENEMIES_META_PATH)
	for eid in enemies_meta.keys():
		var info := enemies_meta[eid] as Dictionary
		var tex := ArtResolver.load_texture(str(info.get("strip", "")))
		if tex == null:
			continue
		var mat := ShaderMaterial.new()
		mat.shader = strip_shader
		mat.set_shader_parameter("frame_count", maxi(1, int(info.get("frames", 4))))
		mat.set_shader_parameter("anim_fps", 9.0)
		var mmi := _make_batch(EnemyPool.MAX_ENEMIES, tex, mat, 5)
		add_child(mmi)
		var sc := float(info.get("scale", 1.0))
		_enemy_batches[str(eid)] = {
			"mmi": mmi,
			"buf": _init_multimesh_buf(EnemyPool.MAX_ENEMIES, 1.0),
			"half_w": float(info.get("frame_w", 32)) * 0.5 * sc,
			"half_h": float(info.get("frame_h", 32)) * 0.5 * sc,
			"count": 0,
		}

	# Fallback disc batch for any enemy without a strip yet
	_enemy_fallback_mmi = _make_batch(EnemyPool.MAX_ENEMIES, disc_tex, null, 5)
	_enemy_fallback_buf = _init_multimesh_buf(EnemyPool.MAX_ENEMIES, 1.0)
	add_child(_enemy_fallback_mmi)

	# 3. Hero + Technique objects + Damaged enemy HP bars (z = 10)
	_overlay_node = _MidOverlayCanvas.new()
	_overlay_node.z_index = 10
	_overlay_node.owner_view = self
	add_child(_overlay_node)

	# 4. Player Projectiles MultiMesh (z = 19) — per-hero signature projectile from characters.json
	var etama_mat := ShaderMaterial.new()
	etama_mat.shader = load("res://shaders/etama_tint.gdshader") as Shader
	var art_dict: Dictionary = world.hero_def.get("art", {}) as Dictionary if world != null else {}
	var pb_path := str(art_dict.get("projectile_sprite", "res://assets/sprites/bullet_blade_white.png"))
	_pb_full_color = bool(art_dict.get("projectile_full_color", false))
	var pb_tex := ArtResolver.load_texture(pb_path)
	if pb_tex != null:
		_pb_mmi = _make_batch(BulletPool.MAX_PLAYER_BULLETS, pb_tex, null if _pb_full_color else etama_mat, 19)
	else:
		_pb_mmi = _make_batch(BulletPool.MAX_PLAYER_BULLETS, bullet_mask_tex, bullet_mat, 19)
	_pb_buf = _init_multimesh_buf(BulletPool.MAX_PLAYER_BULLETS, 0.95)
	add_child(_pb_mmi)

	_yinyang_tex = ArtResolver.load_texture("res://assets/sprites/heroes/reimu_yinyang.png")
	_barrier_tex = ArtResolver.load_texture("res://assets/sprites/heroes/reimu_barrier.png")
	_myon_tex = ArtResolver.load_texture("res://assets/sprites/heroes/youmu_myon.png")

	# 5. Enemy Danmaku MultiMesh — STRICTLY TOP-MOST (z = 20)
	var etama_orb := ArtResolver.load_texture("res://assets/sprites/bullet_orb_white.png")
	if etama_orb != null:
		_eb_mmi = _make_batch(BulletPool.MAX_ENEMY_BULLETS, etama_orb, etama_mat, 20)
	else:
		_eb_mmi = _make_batch(BulletPool.MAX_ENEMY_BULLETS, bullet_mask_tex, bullet_mat, 20)
	_eb_buf = _init_multimesh_buf(BulletPool.MAX_ENEMY_BULLETS, 1.0)
	add_child(_eb_mmi)


func refresh_view(interp_fraction: float = 1.0, frame_dt: float = 0.016) -> void:
	if world == null:
		return
	_interp_dt = (clampf(interp_fraction, 0.0, 1.0) - 1.0) * (1.0 / 60.0)
	_hero_anim_time += frame_dt
	if absf(world.facing_dir.x) > 0.08:
		_hero_facing_x = -1.0 if world.facing_dir.x < 0.0 else 1.0

	if is_inside_tree():
		var vp := get_viewport_rect().size
		if vp.x > 10.0 and vp.y > 10.0:
			_cull_half = vp * 0.5 + Vector2(120.0, 120.0)

	var cam := world.player_pos + world.player_vel * _interp_dt
	_upload_orbs_batch(cam)
	_upload_enemies_batches(cam)
	_upload_player_bullets_batch(cam)
	_upload_enemy_bullets_batch(cam)
	queue_redraw()
	if _overlay_node != null:
		_overlay_node.queue_redraw()


func _upload_orbs_batch(cam: Vector2) -> void:
	var orbs := world.orbs
	var n := orbs.o_count
	var mm := _orb_mmi.multimesh
	if n == 0:
		mm.visible_instance_count = 0
		return
	var pos_arr := orbs.o_pos
	var kind_arr := orbs.o_kind
	var buf := _orb_buf
	var cx := cam.x
	var cy := cam.y
	var hx := _cull_half.x
	var hy := _cull_half.y
	var vis := 0
	for i in n:
		var p := pos_arr[i]
		if absf(p.x - cx) > hx or absf(p.y - cy) > hy:
			continue
		var o := vis * 12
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
		vis += 1
	mm.visible_instance_count = vis
	if vis > 0:
		mm.buffer = buf


func _upload_enemies_batches(cam: Vector2) -> void:
	for b in _enemy_batches.values():
		(b as Dictionary)["count"] = 0

	var ep := world.enemies
	var total := ep.e_count
	var pos_arr := ep.e_pos
	var vel_arr := ep.e_vel
	var rad_arr := ep.e_radius
	var col_arr := ep.e_color
	var flash_arr := ep.e_hit_flash
	var flag_arr := ep.e_flags
	var def_arr := ep.e_def_id
	var idt := _interp_dt
	var cx := cam.x
	var cy := cam.y
	var hx := _cull_half.x
	var hy := _cull_half.y

	var fb_buf := _enemy_fallback_buf
	var fb_vis := 0

	for i in total:
		if (flag_arr[i] & EnemyPool.FLAG_ALIVE) == 0:
			continue
		var p := pos_arr[i] + vel_arr[i] * idt
		if absf(p.x - cx) > hx or absf(p.y - cy) > hy:
			continue
		var did := def_arr[i]
		var batch: Variant = _enemy_batches.get(did)
		if batch != null:
			var bd := batch as Dictionary
			var cnt: int = int(bd["count"])
			var buf: PackedFloat32Array = bd["buf"]
			var o := cnt * 12
			var flip := -1.0 if vel_arr[i].x < -6.0 else 1.0
			buf[o] = float(bd["half_w"]) * flip
			buf[o + 3] = p.x
			buf[o + 5] = float(bd["half_h"])
			buf[o + 7] = p.y
			buf[o + 8] = 1.0
			buf[o + 9] = 1.0
			buf[o + 10] = 1.0
			buf[o + 11] = 2.0 if flash_arr[i] > 0.0 else 1.0
			bd["count"] = cnt + 1
		else:
			var o := fb_vis * 12
			var r := rad_arr[i]
			fb_buf[o] = r
			fb_buf[o + 3] = p.x
			fb_buf[o + 5] = r
			fb_buf[o + 7] = p.y
			if flash_arr[i] > 0.0:
				fb_buf[o + 8] = 0.99
				fb_buf[o + 9] = 0.97
				fb_buf[o + 10] = 0.94
			else:
				var c := col_arr[i]
				fb_buf[o + 8] = c.r
				fb_buf[o + 9] = c.g
				fb_buf[o + 10] = c.b
			fb_vis += 1

	for b in _enemy_batches.values():
		var bd := b as Dictionary
		var cnt: int = int(bd["count"])
		var mm: MultiMesh = (bd["mmi"] as MultiMeshInstance2D).multimesh
		mm.visible_instance_count = cnt
		if cnt > 0:
			mm.buffer = bd["buf"] as PackedFloat32Array

	var fb_mm := _enemy_fallback_mmi.multimesh
	fb_mm.visible_instance_count = fb_vis
	if fb_vis > 0:
		fb_mm.buffer = fb_buf


func _upload_player_bullets_batch(cam: Vector2) -> void:
	var bp := world.bullets
	var n := bp.pb_count
	var mm := _pb_mmi.multimesh
	if n == 0:
		mm.visible_instance_count = 0
		return
	var pos_arr := bp.pb_pos
	var vel_arr := bp.pb_vel
	var rad_arr := bp.pb_radius
	var col_arr := bp.pb_color
	var buf := _pb_buf
	var idt := _interp_dt
	var cx := cam.x
	var cy := cam.y
	var hx := _cull_half.x
	var hy := _cull_half.y
	var vis := 0
	for i in n:
		var vel := vel_arr[i]
		var p := pos_arr[i] + vel * idt
		if absf(p.x - cx) > hx or absf(p.y - cy) > hy:
			continue
		var o := vis * 12
		var r := rad_arr[i] * (2.35 if _pb_full_color else 1.45)
		var spd := vel.length()
		var ca := 1.0
		var sa := 0.0
		if spd > 1.0:
			# Rotate projectile upright (+90 deg offset because sprite leading edge points UP)
			var nx := vel.x / spd
			var ny := vel.y / spd
			ca = -ny
			sa = nx
		buf[o] = ca * r
		buf[o + 1] = -sa * r
		buf[o + 3] = p.x
		buf[o + 4] = sa * r
		buf[o + 5] = ca * r
		buf[o + 7] = p.y
		if _pb_full_color:
			buf[o + 8] = 1.0
			buf[o + 9] = 1.0
			buf[o + 10] = 1.0
		else:
			var c := col_arr[i]
			buf[o + 8] = c.r
			buf[o + 9] = c.g
			buf[o + 10] = c.b
		vis += 1
	mm.visible_instance_count = vis
	if vis > 0:
		mm.buffer = buf


func _upload_enemy_bullets_batch(cam: Vector2) -> void:
	var bp := world.bullets
	var total := bp.eb_count
	var pos_arr := bp.eb_pos
	var vel_arr := bp.eb_vel
	var rad_arr := bp.eb_radius
	var col_arr := bp.eb_color
	var flag_arr := bp.eb_flags
	var buf := _eb_buf
	var idt := _interp_dt
	var cx := cam.x
	var cy := cam.y
	var hx := _cull_half.x
	var hy := _cull_half.y
	var vis := 0
	for i in total:
		if (flag_arr[i] & BulletPool.FLAG_ALIVE) == 0:
			continue
		var p := pos_arr[i] + vel_arr[i] * idt
		if absf(p.x - cx) > hx or absf(p.y - cy) > hy:
			continue
		var o := vis * 12
		var r := rad_arr[i] * 1.65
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


func _draw() -> void:
	if world == null:
		return
	var half := world.arena_half_size
	var cam := world.player_pos + world.player_vel * _interp_dt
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
	for obj in world.get_render_objects():
		var kind := str(obj.get("kind", ""))
		var col: Color = obj.get("color", Color.WHITE)
		if kind == "barrier":
			var pos: Vector2 = obj["pos"]
			var r: float = float(obj["radius"])
			var ratio: float = float(obj.get("ratio", 1.0))
			if _barrier_tex != null:
				canvas.draw_set_transform(pos, _hero_anim_time * 0.55, Vector2.ONE)
				canvas.draw_texture_rect(_barrier_tex, Rect2(-r, -r, r * 2.0, r * 2.0), false, Color(1.0, 1.0, 1.0, 0.42 * ratio))
				canvas.draw_set_transform(Vector2.ZERO)
			else:
				canvas.draw_circle(pos, r, Color(col.r, col.g, col.b, 0.12 * ratio))
			canvas.draw_arc(pos, r, 0.0, TAU, 36, Color(col.r, col.g, col.b, 0.78 * ratio), 2.2)
		elif kind == "yinyang":
			var pos: Vector2 = obj["pos"]
			var r: float = float(obj["radius"])
			if _yinyang_tex != null:
				canvas.draw_set_transform(pos, _hero_anim_time * 5.0, Vector2.ONE)
				var d := r * 1.25
				canvas.draw_texture_rect(_yinyang_tex, Rect2(-d, -d, d * 2.0, d * 2.0), false, Color.WHITE)
				canvas.draw_set_transform(Vector2.ZERO)
			else:
				canvas.draw_circle(pos, r, Color(0.96, 0.94, 0.90, 0.95))
				canvas.draw_arc(pos, r, 0.0, PI, 14, col, r * 0.45)
				canvas.draw_arc(pos, r, 0.0, TAU, 16, Color(0.22, 0.08, 0.08, 0.95), 2.0)
		elif kind == "myon":
			var pos: Vector2 = obj["pos"]
			var r: float = float(obj["radius"])
			if _myon_tex != null:
				var d := r * 1.6
				canvas.draw_texture_rect(_myon_tex, Rect2(pos - Vector2(d, d), Vector2(d * 2.0, d * 2.0)), false, Color(0.85, 1.0, 0.96, 0.95))
			else:
				canvas.draw_circle(pos, r * 1.15, Color(col.r, col.g, col.b, 0.32))
				canvas.draw_circle(pos, r * 0.75, Color(0.96, 0.99, 0.98, 0.96))
		elif kind == "ink_line":
			canvas.draw_line(obj["start"] as Vector2, obj["end"] as Vector2, col, float(obj.get("width", 12.0)))
		elif kind == "afterimage_bomb":
			var pos: Vector2 = obj["pos"]
			canvas.draw_circle(pos, 18.0, Color(col.r, col.g, col.b, 0.35))
			canvas.draw_arc(pos, 22.0, 0.0, TAU, 18, col, 2.0)

	# Compact HP bars ONLY for on-screen damaged enemies
	var ep := world.enemies
	var cam := world.player_pos + world.player_vel * _interp_dt
	for i in ep.e_count:
		if (ep.e_flags[i] & EnemyPool.FLAG_ALIVE) == 0:
			continue
		var hp := ep.e_hp[i]
		var mhp := ep.e_max_hp[i]
		if hp >= mhp * 0.999:
			continue
		var pos := ep.e_pos[i] + ep.e_vel[i] * _interp_dt
		if absf(pos.x - cam.x) > _cull_half.x or absf(pos.y - cam.y) > _cull_half.y:
			continue
		var r := ep.e_radius[i]
		var bw := maxf(26.0, r * 2.0)
		var bp := pos + Vector2(-bw * 0.5, -r - 14.0)
		canvas.draw_rect(Rect2(bp, Vector2(bw, 4.0)), Color(0.05, 0.06, 0.08, 0.85), true)
		canvas.draw_rect(Rect2(bp, Vector2(bw * clampf(hp / maxf(1.0, mhp), 0.0, 1.0), 4.0)), Color(0.86, 0.30, 0.26, 0.95), true)

	# Player hero (240Hz interpolated TH10.5 animated sprite + Touhou Focus rings!)
	var p := cam
	var invuln_blink := world.invuln_timer > 0.0 and int(floorf(world.elapsed_sec * 24.0)) % 2 == 0
	canvas.draw_circle(p + Vector2(0.0, 22.0), 18.0, Color(0.02, 0.03, 0.04, 0.55))

	var graze_r := world.stats.get_value("graze_radius", 40.0)
	canvas.draw_arc(p, graze_r, 0.0, TAU, 32, Color(_hero_accent.r, _hero_accent.g, _hero_accent.b, 0.58 if world.is_focusing else 0.22), 1.8 if world.is_focusing else 1.2)

	var alpha := 0.48 if invuln_blink else 1.0
	var anim_key := "hit" if (world.invuln_timer > 0.72 and _hero_anims.has("hit")) else ("dash" if world.dash_timer > 0.0 else ("walk" if world.player_vel.length_squared() > 25.0 else "idle"))
	var anim: Dictionary = _hero_anims.get(anim_key, _hero_anims.get("idle", {})) as Dictionary
	if not anim.is_empty():
		var tex: Texture2D = anim["tex"]
		var frames: int = int(anim["frames"])
		var fw: int = int(anim["fw"])
		var fh: int = int(anim["fh"])
		var piv_x: float = float(anim.get("pivot_x", float(fw) * 0.5))
		var piv_y: float = float(anim.get("pivot_y", float(fh) * 0.56))
		var fps := 14.0 if anim_key == "dash" else (11.0 if anim_key == "walk" else 8.0)
		var fidx := int(floorf(_hero_anim_time * fps)) % frames
		var src := Rect2(float(fidx * fw), 0.0, float(fw), float(fh))
		var sc := 0.72
		# Mirror cleanly around player center p using transform so body stays dead-center on hitbox!
		canvas.draw_set_transform(p, 0.0, Vector2(_hero_facing_x, 1.0))
		var dst := Rect2(-piv_x * sc, -piv_y * sc, float(fw) * sc, float(fh) * sc)
		canvas.draw_texture_rect_region(tex, dst, src, Color(1.0, 1.0, 1.0, alpha))
		canvas.draw_set_transform(Vector2.ZERO)
	else:
		canvas.draw_circle(p, 16.0, Color(_hero_accent.r, _hero_accent.g, _hero_accent.b, alpha))
		canvas.draw_arc(p, 16.0, 0.0, TAU, 22, Color(0.95, 0.92, 0.85, alpha), 2.2)

	# Touhou inner hitbox core (always crisp during Focus or always_show_hitbox)
	var hit_r := world.stats.get_value("hitbox_radius", 5.5)
	var settings_node := get_node_or_null("/root/Settings")
	var always_hb := bool(settings_node.get("always_show_hitbox")) if settings_node != null else false
	if world.is_focusing or always_hb:
		canvas.draw_circle(p, hit_r + 1.5, Color(0.92, 0.22, 0.22, 0.95))
		canvas.draw_circle(p, hit_r * 0.72, Color(1.0, 0.98, 0.95, 1.0))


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
	mm.mesh = _make_upright_2d_quad()
	# Lock an arena-wide custom_aabb so:
	# 1. Godot's 2D canvas culler never drops MultiMeshInstance2D when the camera moves away from (0, 0).
	# 2. Godot skips per-frame CPU AABB scans on every mm.buffer upload (faster at 240Hz!).
	mm.custom_aabb = AABB(Vector3(-32768.0, -32768.0, -10.0), Vector3(65536.0, 65536.0, 20.0))
	mm.instance_count = capacity
	mm.visible_instance_count = 0
	mmi.multimesh = mm
	return mmi


static func _make_upright_2d_quad() -> ArrayMesh:
	# Upright 2D unit quad [-1..1] with UV (0,0) at top-left (-1,-1) and (1,1) at bottom-right (+1,+1).
	# Fixes QuadMesh's 3D +Y-up UV inversion in Godot 2D MultiMeshInstance2D!
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_uv(Vector2(0.0, 0.0)); st.add_vertex(Vector3(-1.0, -1.0, 0.0))
	st.set_uv(Vector2(1.0, 0.0)); st.add_vertex(Vector3(1.0, -1.0, 0.0))
	st.set_uv(Vector2(1.0, 1.0)); st.add_vertex(Vector3(1.0, 1.0, 0.0))
	st.set_uv(Vector2(0.0, 0.0)); st.add_vertex(Vector3(-1.0, -1.0, 0.0))
	st.set_uv(Vector2(1.0, 1.0)); st.add_vertex(Vector3(1.0, 1.0, 0.0))
	st.set_uv(Vector2(0.0, 1.0)); st.add_vertex(Vector3(-1.0, 1.0, 0.0))
	return st.commit()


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


static func _read_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var txt := f.get_as_text()
	f.close()
	var j := JSON.new()
	if j.parse(txt) == OK and j.data is Dictionary:
		return j.data as Dictionary
	return {}


static func _build_bullet_mask_texture(sz: int) -> ImageTexture:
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
