class_name TechYoumuHakurou
extends TechniqueBase

## Youmu exclusive: straight piercing iai cut leaving a delayed ink-burst slash line.
## Lv3: dashing shaves 40% off cooldown. Lv5: reverse cut upon burst.

const CUT_COLOR := Color(0.75, 0.96, 0.90, 0.95)

var _pending_bursts: Array[Dictionary] = []
var _bound_bus: CombatBus = null


func on_equip(world: Object) -> void:
	_bound_bus = world.bus
	if _bound_bus != null and not _bound_bus.dash_started.is_connected(_on_dash_started):
		_bound_bus.dash_started.connect(_on_dash_started)


func _on_dash_started(_origin: Vector2, _dir: Vector2) -> void:
	if level >= 3:
		_cooldown_left = maxf(0.05, _cooldown_left * 0.60)


func on_tick(world: Object, dt: float) -> void:
	# Resolve pending ink-line detonations
	var keep: Array[Dictionary] = []
	for b in _pending_bursts:
		var rem: float = float(b["timer"]) - dt
		if rem <= 0.0:
			var s: Vector2 = b["start"]
			var e: Vector2 = b["end"]
			var hw: float = float(b["half_w"])
			var bdmg: float = float(b["dmg"])
			world.enemies.damage_enemies_in_line(s, e, hw * 1.25, bdmg, id + "_burst", world.bus)
			world.bullets.clear_bullets_in_line(s, e, hw * 1.25, id + "_burst", "slash", world.bus)
			world.bus.line_slash_vfx.emit(s, e, hw * 2.4, Color(0.92, 0.98, 0.95, 1.0))
			if level >= 5 and not bool(b["is_reverse"]):
				world.enemies.damage_enemies_in_line(e, s, hw * 1.1, bdmg * 0.85, id + "_rev", world.bus)
		else:
			b["timer"] = rem
			keep.append(b)
	_pending_bursts = keep

	_cooldown_left -= dt
	if _cooldown_left > 0.0:
		return
	_cooldown_left = effective_cooldown(world)

	var dir: Vector2 = world.get_aim_direction(360.0)
	var length := float(params.get("length", 270.0)) * float(world.stats.get_value("area_mult", 1.0))
	var half_w := float(params.get("width", 44.0)) * (0.65 if level >= 3 else 0.5)
	var start_pos: Vector2 = world.player_pos - dir * 18.0
	var end_pos: Vector2 = world.player_pos + dir * length
	var dmg := effective_damage(world, "damage")

	world.enemies.damage_enemies_in_line(start_pos, end_pos, half_w, dmg, id, world.bus)
	world.bullets.clear_bullets_in_line(start_pos, end_pos, half_w, id, "slash", world.bus)
	world.bus.line_slash_vfx.emit(start_pos, end_pos, half_w * 2.0, CUT_COLOR)

	_pending_bursts.append({
		"start": start_pos,
		"end": end_pos,
		"half_w": half_w,
		"dmg": effective_damage(world, "burst_damage"),
		"timer": float(params.get("burst_delay", 0.45)),
		"is_reverse": false,
	})


func get_render_objects() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for b in _pending_bursts:
		out.append({
			"kind": "ink_line",
			"start": b["start"],
			"end": b["end"],
			"width": float(b["half_w"]) * 1.2,
			"color": Color(0.62, 0.92, 0.84, 0.55),
		})
	return out
