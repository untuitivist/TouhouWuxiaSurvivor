class_name TechReimuYinyang
extends TechniqueBase

## Reimu exclusive: orbiting Yin-Yang orbs that damage enemies and dissolve enemy bullets.
## Accumulating dissolved bullets unleashes a Taiji shockwave.

const ORB_COLOR := Color(0.95, 0.36, 0.30, 0.96)

var _angle: float = 0.0
var _orb_positions: Array[Vector2] = []
var _dissolve_counter: int = 0
var _hit_cooldown: float = 0.0


func on_tick(world: Object, dt: float) -> void:
	var count := 3 if level >= 3 else int(params.get("orb_count", 2))
	var orbit_r := float(params.get("orbit_radius", 78.0)) * (0.68 if world.is_focusing else 1.0) * float(world.stats.get_value("area_mult", 1.0))
	var orb_r := float(params.get("orb_radius", 18.0))
	_angle += dt * float(params.get("orbit_speed", 3.1)) * float(world.stats.get_value("attack_speed", 1.0))

	_orb_positions.resize(count)
	var can_hit := false
	_hit_cooldown -= dt
	if _hit_cooldown <= 0.0:
		_hit_cooldown = 0.22
		can_hit = true

	var dmg := effective_damage(world, "damage")
	for i in count:
		var ang := _angle + TAU * float(i) / float(count)
		var pos: Vector2 = world.player_pos + Vector2.from_angle(ang) * orbit_r
		_orb_positions[i] = pos
		if can_hit:
			world.enemies.damage_enemies_in_circle(pos, orb_r, dmg, id, world.bus, 45.0)
		var cleared: int = world.bullets.clear_bullets_in_circle(pos, orb_r + 4.0, id, "dissolve", world.bus)
		if cleared > 0:
			_dissolve_counter += cleared
			world.add_qi(float(cleared) * 2.0)

	var threshold := 4 if level >= 3 else int(params.get("shockwave_threshold", 6))
	if _dissolve_counter >= threshold:
		_dissolve_counter -= threshold
		var wave_r := effective_area(world, "shockwave_radius") * (1.4 if level >= 5 else 1.0)
		var wave_dmg := effective_damage(world, "shockwave_damage")
		world.enemies.damage_enemies_in_circle(world.player_pos, wave_r, wave_dmg, id + "_nova", world.bus, 90.0)
		if level >= 5:
			world.bullets.clear_bullets_in_circle(world.player_pos, wave_r, id + "_nova", "dissolve", world.bus)
		world.bus.shockwave_vfx.emit(world.player_pos, wave_r, ORB_COLOR)


func get_render_objects() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var orb_r := float(params.get("orb_radius", 18.0))
	for p in _orb_positions:
		out.append({
			"kind": "yinyang",
			"pos": p,
			"radius": orb_r,
			"angle": _angle * 1.8,
			"color": ORB_COLOR,
		})
	return out
