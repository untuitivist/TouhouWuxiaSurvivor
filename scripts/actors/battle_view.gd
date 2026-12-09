class_name BattleView
extends Node2D

## Read-only layered battle renderer adhering to docs/GAME_PILLARS.md & docs/ART_SLOTS.md.
## Enforces 3-layer readability:
##   1) Low-contrast dark-indigo night bamboo ground (never competes with bullets)
##   2) Mid-layer: shadows, orbs, technique objects, enemies, hero + double-ring Focus indicators
##   3) Top-layer child (z_index = 20): high-contrast white-core danmaku bullets strictly on top!

var world: BattleWorld = null
var _bullet_canvas: _TopBulletCanvas = null
var _hero_accent: Color = Color(0.45, 0.78, 0.68, 1.0)
var _hero_tex: Texture2D = null


func bind_world(p_world: BattleWorld) -> void:
	world = p_world
	var accent_hex := str(world.hero_def.get("accent", "#73C2AB"))
	_hero_accent = Color.html(accent_hex) if Color.html_is_valid(accent_hex) else Color(0.45, 0.78, 0.68)
	var art: Dictionary = world.hero_def.get("art", {})
	_hero_tex = ArtResolver.load_texture(str(art.get("sprite_sheet", "")))

	if _bullet_canvas == null:
		_bullet_canvas = _TopBulletCanvas.new()
		_bullet_canvas.z_index = 20
		add_child(_bullet_canvas)
	_bullet_canvas.world = world


func refresh_view() -> void:
	queue_redraw()
	if _bullet_canvas != null:
		_bullet_canvas.queue_redraw()


func _draw() -> void:
	if world == null:
		return
	_draw_ground()
	_draw_orbs()
	_draw_technique_objects()
	_draw_enemies()
	_draw_player()


func _draw_ground() -> void:
	var half := world.arena_half_size
	var cam := world.player_pos
	# Low-contrast dark ink night ground (#0E151D)
	draw_rect(Rect2(cam - Vector2(960.0, 620.0), Vector2(1920.0, 1240.0)), Color(0.055, 0.082, 0.114, 1.0), true)

	# Subtle 128px stone/bamboo tile grid lines around camera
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

	# Arena boundary vermilion-ink seal border
	draw_rect(Rect2(Vector2(-half, -half), Vector2(half * 2.0, half * 2.0)), Color(0.55, 0.22, 0.20, 0.65), false, 4.0)


func _draw_orbs() -> void:
	for o in world.orbs.orbs:
		if not o["active"]:
			continue
		var pos: Vector2 = o["pos"]
		var kind := str(o["kind"])
		var col := Color(0.45, 0.88, 0.72, 0.92) if kind == "xp" else Color(0.95, 0.78, 0.36, 0.92)
		draw_circle(pos, 5.5, col)
		draw_circle(pos, 2.5, Color(0.98, 0.98, 0.96, 1.0))


func _draw_technique_objects() -> void:
	for obj in world.get_render_objects():
		var kind := str(obj.get("kind", ""))
		var col: Color = obj.get("color", Color.WHITE)
		if kind == "barrier":
			var pos: Vector2 = obj["pos"]
			var r: float = float(obj["radius"])
			var ratio: float = float(obj.get("ratio", 1.0))
			draw_circle(pos, r, Color(col.r, col.g, col.b, 0.12 * ratio))
			draw_arc(pos, r, 0.0, TAU, 40, Color(col.r, col.g, col.b, 0.78 * ratio), 2.5)
			var sq := r * 0.707
			draw_rect(Rect2(pos - Vector2(sq, sq), Vector2(sq * 2.0, sq * 2.0)), Color(col.r, col.g, col.b, 0.42 * ratio), false, 1.5)
		elif kind == "yinyang":
			var pos: Vector2 = obj["pos"]
			var r: float = float(obj["radius"])
			draw_circle(pos, r, Color(0.96, 0.94, 0.90, 0.95))
			draw_arc(pos, r, 0.0, PI, 16, col, r * 0.45)
			draw_arc(pos, r, 0.0, TAU, 20, Color(0.22, 0.08, 0.08, 0.95), 2.0)
		elif kind == "myon":
			var pos: Vector2 = obj["pos"]
			var r: float = float(obj["radius"])
			draw_circle(pos, r * 1.15, Color(col.r, col.g, col.b, 0.32))
			draw_circle(pos, r * 0.75, Color(0.96, 0.99, 0.98, 0.96))
		elif kind == "ink_line":
			draw_line(obj["start"] as Vector2, obj["end"] as Vector2, col, float(obj.get("width", 12.0)))
		elif kind == "afterimage_bomb":
			var pos: Vector2 = obj["pos"]
			draw_circle(pos, 18.0, Color(col.r, col.g, col.b, 0.35))
			draw_arc(pos, 22.0, 0.0, TAU, 20, col, 2.0)


func _draw_enemies() -> void:
	for e in world.enemies.enemies:
		if not e["active"]:
			continue
		var pos: Vector2 = e["pos"]
		var r: float = float(e["radius"])
		var col: Color = e["color"]
		var flash := float(e["hit_flash"]) > 0.0

		# Ground ellipse shadow
		draw_circle(pos + Vector2(0.0, r * 0.65), r * 0.72, Color(0.02, 0.03, 0.04, 0.48))

		# Body silhouette (hot-swappable when sprites arrive in assets/sprites/enemies/)
		var body_col := Color(0.98, 0.96, 0.92, 1.0) if flash else col
		draw_circle(pos, r, body_col)
		draw_arc(pos, r, 0.0, TAU, 22, Color(0.08, 0.07, 0.10, 0.95), 2.2)

		# Compact HP bar when damaged
		var hp_ratio := clampf(float(e["hp"]) / maxf(1.0, float(e["max_hp"])), 0.0, 1.0)
		if hp_ratio < 0.999:
			var bw := maxf(26.0, r * 2.0)
			var bar_pos := pos + Vector2(-bw * 0.5, -r - 10.0)
			draw_rect(Rect2(bar_pos, Vector2(bw, 4.0)), Color(0.05, 0.06, 0.08, 0.85), true)
			draw_rect(Rect2(bar_pos, Vector2(bw * hp_ratio, 4.0)), Color(0.86, 0.30, 0.26, 0.95), true)


func _draw_player() -> void:
	var p := world.player_pos
	var invuln_blink := world.invuln_timer > 0.0 and int(floor(world.elapsed_sec * 24.0)) % 2 == 0

	# Ground ellipse shadow
	draw_circle(p + Vector2(0.0, 16.0), 16.0, Color(0.02, 0.03, 0.04, 0.55))

	# Outer graze ring (brighter when focusing)
	var graze_r := world.stats.get_value("graze_radius", 40.0)
	var graze_alpha := 0.58 if world.is_focusing else 0.22
	draw_arc(p, graze_r, 0.0, TAU, 36, Color(_hero_accent.r, _hero_accent.g, _hero_accent.b, graze_alpha), 1.8 if world.is_focusing else 1.2)

	# Hero body (hot-swaps to sprite sheet when assets/sprites/heroes/<id>_sheet.png arrives)
	var alpha := 0.48 if invuln_blink else 1.0
	if _hero_tex != null:
		var dst := Rect2(p - Vector2(32.0, 48.0), Vector2(64.0, 64.0))
		draw_texture_rect(_hero_tex, dst, false, Color(1.0, 1.0, 1.0, alpha))
	else:
		# Crisp wuxia silhouette placeholder with facing indicator
		draw_circle(p, 16.0, Color(_hero_accent.r, _hero_accent.g, _hero_accent.b, alpha))
		draw_arc(p, 16.0, 0.0, TAU, 24, Color(0.95, 0.92, 0.85, alpha), 2.2)
		var nose := p + world.facing_dir * 20.0
		draw_line(p, nose, Color(0.98, 0.94, 0.84, alpha), 3.0)

	# Touhou inner hitbox core (always crisp during Focus, subtle otherwise)
	var hit_r := world.stats.get_value("hitbox_radius", 5.5)
	if world.is_focusing:
		draw_circle(p, hit_r + 1.5, Color(0.92, 0.22, 0.22, 0.95))
		draw_circle(p, hit_r * 0.72, Color(1.0, 0.98, 0.95, 1.0))
	else:
		draw_circle(p, hit_r * 0.6, Color(1.0, 0.96, 0.92, 0.55))


class _TopBulletCanvas extends Node2D:
	var world: BattleWorld = null

	func _draw() -> void:
		if world == null:
			return
		# Player projectiles (drawn below enemy danmaku so danger stays supreme)
		for pb in world.bullets.player_bullets:
			if not pb["active"]:
				continue
			var pos: Vector2 = pb["pos"]
			var r: float = float(pb["radius"])
			var col: Color = pb["color"]
			draw_circle(pos, r, Color(col.r, col.g, col.b, 0.88))
			draw_circle(pos, r * 0.45, Color(1.0, 0.98, 0.94, 0.95))

		# Enemy danmaku — ALWAYS top-most with bright white core + saturated rim + 1px dark outline
		for eb in world.bullets.enemy_bullets:
			if not eb["active"]:
				continue
			var pos: Vector2 = eb["pos"]
			var r: float = float(eb["radius"])
			var col: Color = eb["color"]
			draw_circle(pos, r + 1.5, Color(0.04, 0.05, 0.07, 0.92))
			draw_circle(pos, r, col)
			draw_circle(pos, r * 0.52, Color(1.0, 0.99, 0.96, 1.0))
