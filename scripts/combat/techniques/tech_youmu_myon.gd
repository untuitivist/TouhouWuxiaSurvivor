class_name TechYoumuMyon
extends TechniqueBase

## Youmu exclusive: floating phantom Myon orbits player, tightens during Focus,
## performs synchronized phantom slashes and intercepts close bullets at Lv5.

const MYON_COLOR := Color(0.86, 0.96, 0.94, 0.92)

var _angle: float = 0.0
var _myon_pos: Vector2 = Vector2.ZERO


func on_equip(world: Object) -> void:
	_myon_pos = world.player_pos + Vector2(56.0, -20.0)


func on_tick(world: Object, dt: float) -> void:
	_angle += dt * (3.6 if world.is_focusing else 2.2)
	var orbit_r := float(params.get("focus_orbit_radius", 34.0)) if world.is_focusing else float(params.get("orbit_radius", 64.0))
	var target_pos: Vector2 = world.player_pos + Vector2.from_angle(_angle) * orbit_r
	_myon_pos = _myon_pos.lerp(target_pos, clampf(dt * 12.0, 0.0, 1.0))

	if level >= 5 and world.is_focusing:
		world.bullets.clear_bullets_in_circle(_myon_pos, 26.0, id + "_guard", "slash", world.bus)

	_cooldown_left -= dt
	if _cooldown_left > 0.0:
		return
	var cd := effective_cooldown(world) * (0.72 if level >= 5 else 1.0)
	_cooldown_left = cd

	var slash_r := effective_area(world, "slash_radius")
	var dmg := effective_damage(world, "damage")
	var near_idx: int = world.enemies.query_nearest_enemy(_myon_pos, 240.0)
	var hit_center := _myon_pos
	if near_idx >= 0:
		hit_center = _myon_pos.lerp(world.enemies.enemies[near_idx]["pos"] as Vector2, 0.35)

	world.enemies.damage_enemies_in_circle(hit_center, slash_r, dmg, id, world.bus, 35.0 if level >= 3 else 0.0)
	world.bullets.clear_bullets_in_circle(hit_center, slash_r * 0.85, id, "slash", world.bus)
	world.bus.shockwave_vfx.emit(hit_center, slash_r, MYON_COLOR)


func get_render_objects() -> Array[Dictionary]:
	return [{
		"kind": "myon",
		"pos": _myon_pos,
		"radius": 14.0,
		"color": MYON_COLOR,
	}]
