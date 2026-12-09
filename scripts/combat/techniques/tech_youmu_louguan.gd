class_name TechYoumuLouguan
extends TechniqueBase

## Youmu starter: sumi-e arc slash that cleaves ordinary enemy bullets.
## Lv3 breakthrough: cleared bullets emit ranged pursuit sword-waves.
## Lv5 breakthrough: immediate reverse crescent follow-up slash.

const SLASH_COLOR := Color(0.55, 0.90, 0.80, 0.95)


func on_tick(world: Object, dt: float) -> void:
	_cooldown_left -= dt
	if _cooldown_left > 0.0:
		return
	_cooldown_left = effective_cooldown(world)

	var dir: Vector2 = world.get_aim_direction(280.0)
	var radius := effective_area(world, "radius") * (1.18 if level >= 3 else 1.0)
	var half_angle := deg_to_rad(float(params.get("half_angle_deg", 62.0)) * (1.12 if level >= 5 else 1.0))
	var dmg := effective_damage(world, "damage")

	_perform_slash(world, dir, radius, half_angle, dmg)
	if level >= 5:
		_perform_slash(world, -dir, radius * 0.95, half_angle * 1.05, dmg * 0.85)


func _perform_slash(world: Object, dir: Vector2, radius: float, half_angle: float, dmg: float) -> void:
	world.enemies.damage_enemies_in_arc(world.player_pos, dir, radius, half_angle, dmg, id, world.bus)
	world.bus.slash_vfx.emit(world.player_pos, dir, radius, half_angle, SLASH_COLOR)

	if bool(params.get("can_clear_bullet", true)):
		var cleared: int = world.bullets.clear_bullets_in_arc(
			world.player_pos, dir, radius, half_angle, id, "slash", world.bus
		)
		if cleared > 0:
			world.add_qi(float(cleared) * float(params.get("clear_qi_bonus", 2.4)))
			if level >= 3:
				var wave_count := mini(3, cleared)
				var wave_spd := float(params.get("sword_wave_speed", 520.0))
				var wave_dmg := effective_damage(world, "sword_wave_damage")
				for i in wave_count:
					var offset_ang := (float(i) - float(wave_count - 1) * 0.5) * 0.22
					var wdir := dir.rotated(offset_ang)
					world.bullets.spawn_player_bullet(
						world.player_pos + wdir * 26.0,
						wdir * wave_spd,
						11.0,
						wave_dmg,
						SLASH_COLOR,
						2,
						2.8,
						1.4,
						id + "_wave",
						false
					)
