class_name TechCommonTaijiWave
extends TechniqueBase

## Universal wuxia Pool-A technique: radial qi shockwave that knocks back enemies and clears close bullets.

const WAVE_COLOR := Color(0.88, 0.74, 0.44, 0.92)

var _echo_timer: float = -1.0


func on_tick(world: Object, dt: float) -> void:
	if _echo_timer >= 0.0:
		_echo_timer -= dt
		if _echo_timer <= 0.0:
			_echo_timer = -1.0
			_emit_wave(world, 1.25, 0.80)

	_cooldown_left -= dt
	if _cooldown_left > 0.0:
		return
	_cooldown_left = effective_cooldown(world)
	_emit_wave(world, 1.0, 1.0)
	if level >= 3:
		_echo_timer = 0.35


func _emit_wave(world: Object, r_mult: float, d_mult: float) -> void:
	var radius := effective_area(world, "radius") * r_mult
	var dmg := effective_damage(world, "damage") * d_mult
	var kb := float(params.get("knockback", 120.0))
	world.enemies.damage_enemies_in_circle(world.player_pos, radius, dmg, id, world.bus, kb)
	var cleared: int = world.bullets.clear_bullets_in_circle(world.player_pos, radius, id, "dissolve", world.bus)
	if level >= 5 and cleared > 0:
		world.add_qi(float(cleared) * 1.8)
		_cooldown_left = maxf(0.4, _cooldown_left - float(cleared) * 0.08)
	world.bus.shockwave_vfx.emit(world.player_pos, radius, WAVE_COLOR)
