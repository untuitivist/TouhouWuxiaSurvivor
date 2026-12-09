class_name ArtCounterBreath
extends InnerArtBase

## 逆息步: Perfect dash-graze refunds dash cooldown, grants bonus Qi,
## and applies a timed damage boost via StatBlock.


func on_equip(world: Object) -> void:
	super.on_equip(world)
	world.bus.bullet_grazed.connect(_on_bullet_grazed)


func _on_bullet_grazed(_pos: Vector2, is_perfect_dash: bool) -> void:
	var w := _get_world()
	if not is_perfect_dash or w == null:
		return
	var lvl_mult := 1.0 + 0.35 * float(level - 1)
	var refund := clampf(float(params.get("cooldown_refund_ratio", 0.45)) * lvl_mult, 0.1, 0.85)
	w.refund_dash_cooldown_ratio(refund)
	w.add_qi(float(params.get("qi_bonus", 10.0)) * lvl_mult)
	var dmg_pct := float(params.get("damage_buff_pct", 0.20)) * lvl_mult
	var dur := float(params.get("buff_duration", 2.2))
	w.stats.set_mod("damage_mult", id, "pct", dmg_pct, dur)
