class_name TechReimuOfuda
extends TechniqueBase

## Reimu starter: rapid homing vermilion ofuda talismans; narrows into focused piercing needle stream.
## Lv3 breakthrough: every graze fires 2 bonus homing talismans.
## Lv5 breakthrough: 4-talisman volley with extra pierce.

const OFUDA_COLOR := Color(0.94, 0.34, 0.28, 0.96)

var _world_ref: WeakRef = null


func on_equip(world: Object) -> void:
	_world_ref = weakref(world)
	if world.bus != null and not world.bus.bullet_grazed.is_connected(_on_grazed):
		world.bus.bullet_grazed.connect(_on_grazed)


func _on_grazed(_pos: Vector2, _perfect: bool) -> void:
	var w: Object = _world_ref.get_ref() if _world_ref != null else null
	if level < 3 or w == null:
		return
	var dir: Vector2 = w.get_aim_direction(420.0)
	var spd := float(params.get("speed", 600.0))
	var dmg := effective_damage(w, "damage") * 0.8
	for side in [-1.0, 1.0]:
		var v := dir.rotated(side * 0.26) * spd
		w.bullets.spawn_player_bullet(
			w.player_pos, v, 8.5, dmg, OFUDA_COLOR, 1, 6.2, 2.0, id + "_graze", false
		)


func on_tick(world: Object, dt: float) -> void:
	_cooldown_left -= dt
	if _cooldown_left > 0.0:
		return
	_cooldown_left = effective_cooldown(world)

	var dir: Vector2 = world.get_aim_direction(440.0)
	var base_count := int(params.get("count", 2))
	var count := 4 if level >= 5 else (base_count + (1 if level >= 2 else 0))
	var spread := 0.07 if world.is_focusing else 0.20
	var spd := float(params.get("speed", 600.0)) * (1.12 if world.is_focusing else 1.0)
	var pierce := int(params.get("pierce", 1)) + (1 if world.is_focusing else 0) + (1 if level >= 5 else 0)
	var homing := 1.8 if world.is_focusing else float(params.get("homing", 4.2))
	var dmg := effective_damage(world, "damage")

	for i in count:
		var offset := (float(i) - float(count - 1) * 0.5) * spread
		var v := dir.rotated(offset) * spd
		world.bullets.spawn_player_bullet(
			world.player_pos + dir * 14.0, v, 8.5, dmg, OFUDA_COLOR, pierce, homing, 2.2, id, false
		)
