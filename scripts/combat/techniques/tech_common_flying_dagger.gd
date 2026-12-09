class_name TechCommonFlyingDagger
extends TechniqueBase

## Universal wuxia Pool-A technique: crisp fan of silver throwing daggers.

const DAGGER_COLOR := Color(0.76, 0.88, 0.98, 0.96)


func on_tick(world: Object, dt: float) -> void:
	_cooldown_left -= dt
	if _cooldown_left > 0.0:
		return
	_cooldown_left = effective_cooldown(world)

	var dir: Vector2 = world.get_aim_direction(420.0)
	var count := 5 if level >= 3 else int(params.get("count", 3))
	var spread := deg_to_rad(float(params.get("spread_deg", 32.0)))
	var spd := float(params.get("speed", 560.0)) * (1.15 if level >= 3 else 1.0)
	var pierce := int(params.get("pierce", 1)) + (1 if level >= 3 else 0)
	var dmg := effective_damage(world, "damage")

	_fire_fan(world, dir, count, spread, spd, pierce, dmg)
	if level >= 5:
		_fire_fan(world, -dir, maxi(3, count - 1), spread, spd, pierce, dmg * 0.85)


func _fire_fan(world: Object, dir: Vector2, count: int, spread: float, spd: float, pierce: int, dmg: float) -> void:
	for i in count:
		var frac := 0.0 if count == 1 else (float(i) / float(count - 1) - 0.5)
		var v := dir.rotated(frac * spread) * spd
		world.bullets.spawn_player_bullet(world.player_pos, v, 6.5, dmg, DAGGER_COLOR, pierce, 0.0, 1.8, id, false)
