class_name ArtFocusSutra
extends InnerArtBase

## 凝神心经: Permanently enlarges graze radius via StatBlock and charges calm energy while
## holding Focus; releasing Focus after threshold emits a qi pulse wave.

const PULSE_COLOR := Color(0.92, 0.76, 0.42, 0.94)


func on_equip(world: Object) -> void:
	super.on_equip(world)
	_apply_passive(world)
	world.bus.focus_released.connect(_on_focus_released)


func on_upgrade(world: Object) -> void:
	super.on_upgrade(world)
	_apply_passive(world)


func _apply_passive(world: Object) -> void:
	var bonus := float(params.get("graze_radius_bonus", 14.0)) * (1.0 + 0.45 * float(level - 1))
	world.stats.set_mod("graze_radius", id, "flat", bonus, -1.0)


func _on_focus_released(held_sec: float, pos: Vector2) -> void:
	var w := _get_world()
	if w == null:
		return
	var threshold := float(params.get("charge_threshold", 1.2))
	if held_sec < threshold:
		return
	var lvl_mult := 1.0 + 0.35 * float(level - 1)
	var r := float(params.get("pulse_radius", 124.0)) * float(w.stats.get_value("area_mult", 1.0))
	var dmg := float(params.get("pulse_damage", 32.0)) * lvl_mult * float(w.stats.get_value("damage_mult", 1.0))
	w.enemies.damage_enemies_in_circle(pos, r, dmg, id, w.bus, 85.0)
	w.bullets.clear_bullets_in_circle(pos, r * 0.75, id, "dissolve", w.bus)
	w.add_qi(float(params.get("qi_bonus", 8.0)) * lvl_mult)
	w.bus.shockwave_vfx.emit(pos, r, PULSE_COLOR)
