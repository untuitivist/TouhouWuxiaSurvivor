class_name BulletPatterns
extends RefCounted

## Parameterized enemy danmaku pattern registry.
## New enemy/boss patterns can be registered by ID without touching EnemyPool.

static var _custom: Dictionary = {}


static func register(pattern_id: String, fn: Callable) -> void:
	_custom[pattern_id] = fn


static func emit_pattern(pattern_id: String, origin: Vector2, target_pos: Vector2, params: Dictionary, phase_angle: float, bullets: BulletPool) -> void:
	if _custom.has(pattern_id):
		(_custom[pattern_id] as Callable).call(origin, target_pos, params, phase_angle, bullets)
		return

	var spd := float(params.get("speed", 180.0))
	var radius := float(params.get("radius", 6.5))
	var damage := float(params.get("damage", 12.0))
	var col_hex := str(params.get("color", "#F29D4B"))
	var col := Color.html(col_hex) if Color.html_is_valid(col_hex) else Color(0.95, 0.62, 0.30)
	var base_dir := (target_pos - origin)
	var aim_angle := base_dir.angle() if base_dir.length_squared() > 0.01 else 0.0

	match pattern_id:
		"aimed_single":
			bullets.spawn_enemy_bullet(origin, Vector2.from_angle(aim_angle) * spd, radius, damage, col)
		"fan_spread":
			var count := maxi(1, int(params.get("count", 3)))
			var spread := deg_to_rad(float(params.get("spread_deg", 36.0)))
			for i in count:
				var frac := 0.0 if count == 1 else (float(i) / float(count - 1) - 0.5)
				var ang := aim_angle + frac * spread
				bullets.spawn_enemy_bullet(origin, Vector2.from_angle(ang) * spd, radius, damage, col)
		"ring_burst":
			var count := maxi(4, int(params.get("count", 10)))
			for i in count:
				var ang := phase_angle + (TAU * float(i) / float(count))
				bullets.spawn_enemy_bullet(origin, Vector2.from_angle(ang) * spd, radius, damage, col)
		"spiral_stream":
			var arms := maxi(3, int(params.get("arms", 6)))
			for i in arms:
				var ang := phase_angle + (TAU * float(i) / float(arms))
				bullets.spawn_enemy_bullet(origin, Vector2.from_angle(ang) * spd, radius, damage, col)
		_:
			bullets.spawn_enemy_bullet(origin, Vector2.from_angle(aim_angle) * spd, radius, damage, col)
