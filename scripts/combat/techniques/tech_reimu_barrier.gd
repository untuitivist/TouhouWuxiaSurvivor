class_name TechReimuBarrier
extends TechniqueBase

## Reimu exclusive: drops a vermilion square/circle seal barrier that slows enemy bullets
## into a high-value graze pool and deals periodic spirit pressure.
## Lv3 breakthrough: collapsing barrier converts trapped bullets into Qi & orbs.

const BARRIER_COLOR := Color(0.90, 0.56, 0.34, 0.85)

var _zones: Array[Dictionary] = []


func on_tick(world: Object, dt: float) -> void:
	var kept: Array[Dictionary] = []
	for z in _zones:
		var pos: Vector2 = z["pos"]
		var r: float = float(z["radius"])
		var rem: float = float(z["remaining"]) - dt
		world.bullets.apply_slow_zone(pos, r, float(params.get("slow_factor", 0.36)))

		var tick_t: float = float(z["tick_timer"]) - dt
		if tick_t <= 0.0:
			tick_t = 0.55
			world.enemies.damage_enemies_in_circle(pos, r, effective_damage(world, "tick_damage"), id, world.bus)
		z["tick_timer"] = tick_t

		if rem <= 0.0:
			world.enemies.damage_enemies_in_circle(pos, r, effective_damage(world, "burst_damage"), id + "_collapse", world.bus)
			if level >= 3:
				var cleared: int = world.bullets.clear_bullets_in_circle(pos, r, id + "_collapse", "dissolve", world.bus)
				if cleared > 0:
					world.add_qi(float(cleared) * 2.6)
					world.orbs.spawn_orb(pos, "qi", float(cleared) * 2.0)
			world.bus.shockwave_vfx.emit(pos, r, BARRIER_COLOR)
		else:
			z["remaining"] = rem
			kept.append(z)
	_zones = kept

	_cooldown_left -= dt
	if _cooldown_left > 0.0:
		return
	_cooldown_left = effective_cooldown(world)

	var radius := effective_area(world, "radius") * (1.32 if level >= 5 else 1.0)
	var dur := float(params.get("duration", 3.8)) * (1.25 if level >= 5 else 1.0)
	_zones.append({
		"pos": world.player_pos,
		"radius": radius,
		"remaining": dur,
		"max_duration": dur,
		"tick_timer": 0.25,
	})


func get_render_objects() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for z in _zones:
		out.append({
			"kind": "barrier",
			"pos": z["pos"],
			"radius": z["radius"],
			"ratio": clampf(float(z["remaining"]) / maxf(0.1, float(z["max_duration"])), 0.0, 1.0),
			"color": BARRIER_COLOR,
		})
	return out
