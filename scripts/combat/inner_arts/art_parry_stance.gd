class_name ArtParryStance
extends InnerArtBase

## 破招势: Every cleared enemy bullet builds stacks of attack speed & area via StatBlock;
## reaching max stacks unleashes an automatic ink counter-wave.

const WAVE_COLOR := Color(0.48, 0.84, 0.74, 0.92)

var stacks: int = 0
var _decay_timer: float = 0.0


func on_equip(world: Object) -> void:
	super.on_equip(world)
	world.bus.bullet_cleared.connect(_on_bullet_cleared)


func _on_bullet_cleared(_pos: Vector2, source_tag: String, _clear_type: String) -> void:
	var w := _get_world()
	if w == null or source_tag == id:
		return
	var max_s := maxi(3, int(params.get("max_stacks", 8)))
	stacks = mini(max_s, stacks + 1)
	_decay_timer = float(params.get("stack_duration", 4.0))
	var lvl_mult := 1.0 + 0.30 * float(level - 1)
	w.stats.set_mod("attack_speed", id, "pct", float(stacks) * float(params.get("attack_speed_per_stack", 0.04)) * lvl_mult, _decay_timer)
	w.stats.set_mod("area_mult", id, "pct", float(stacks) * float(params.get("area_per_stack", 0.03)) * lvl_mult, _decay_timer)

	if stacks >= max_s:
		stacks = 0
		var r := float(params.get("wave_radius", 118.0)) * float(w.stats.get_value("area_mult", 1.0))
		var dmg := float(params.get("wave_damage", 30.0)) * lvl_mult * float(w.stats.get_value("damage_mult", 1.0))
		w.enemies.damage_enemies_in_circle(w.player_pos, r, dmg, id, w.bus, 110.0)
		w.bus.shockwave_vfx.emit(w.player_pos, r, WAVE_COLOR)


func on_tick(_world_ref: Object, dt: float) -> void:
	if stacks > 0:
		_decay_timer -= dt
		if _decay_timer <= 0.0:
			stacks = 0
