class_name ArtAfterimage
extends InnerArtBase

## 残影诀: Every dash leaves an ink afterimage that detonates after a short delay,
## clearing nearby bullets and damaging enemies.

const AFTERIMAGE_COLOR := Color(0.62, 0.78, 0.92, 0.90)

var _pending: Array[Dictionary] = []


func on_equip(world: Object) -> void:
	super.on_equip(world)
	world.bus.dash_started.connect(_on_dash_started)


func _on_dash_started(origin: Vector2, _dir: Vector2) -> void:
	_pending.append({
		"pos": origin,
		"timer": float(params.get("delay", 0.45)),
	})


func on_tick(world: Object, dt: float) -> void:
	if _pending.is_empty():
		return
	var kept: Array[Dictionary] = []
	var lvl_mult := 1.0 + 0.35 * float(level - 1)
	var radius := float(params.get("radius", 92.0)) * float(world.stats.get_value("area_mult", 1.0)) * (1.0 + 0.12 * float(level - 1))
	var dmg := float(params.get("damage", 28.0)) * lvl_mult * float(world.stats.get_value("damage_mult", 1.0))
	for item in _pending:
		var rem: float = float(item["timer"]) - dt
		if rem <= 0.0:
			var p: Vector2 = item["pos"]
			world.enemies.damage_enemies_in_circle(p, radius, dmg, id, world.bus, 60.0)
			if bool(params.get("can_clear_bullet", true)):
				world.bullets.clear_bullets_in_circle(p, radius, id, "afterimage", world.bus)
			world.bus.shockwave_vfx.emit(p, radius, AFTERIMAGE_COLOR)
		else:
			item["timer"] = rem
			kept.append(item)
	_pending = kept


func get_render_objects() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for item in _pending:
		out.append({
			"kind": "afterimage_bomb",
			"pos": item["pos"],
			"radius": 22.0,
			"color": AFTERIMAGE_COLOR,
		})
	return out
