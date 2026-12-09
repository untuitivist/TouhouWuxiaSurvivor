class_name TechniqueBase
extends RefCounted

## Base contract for pluggable active martial techniques.
## Adding a new weapon/skill requires ONLY:
##   1) 1 entry in data/abilities/techniques.json
##   2) 1 subclass of TechniqueBase registered in BehaviorRegistry.

var id: String = ""
var def: Dictionary = {}
var params: Dictionary = {}
var level: int = 1
var max_level: int = 5
var _cooldown_left: float = 0.0


func setup(p_def: Dictionary) -> void:
	def = p_def.duplicate(true)
	id = str(def.get("id", ""))
	params = (def.get("params", {}) as Dictionary).duplicate(true)
	max_level = maxi(1, int(def.get("max_level", 5)))
	level = 1


func on_equip(_world: Object) -> void:
	pass


func on_upgrade(_world: Object) -> void:
	level = mini(max_level, level + 1)


func on_tick(_world: Object, _dt: float) -> void:
	pass


func get_render_objects() -> Array[Dictionary]:
	# Optional persistent visual objects (orbiting Yin-Yang orbs, Myon phantom, ground barriers).
	return []


func effective_damage(world: Object, base_key: String = "damage") -> float:
	var base := float(params.get(base_key, 15.0))
	var lvl_scale := 1.0 + 0.18 * float(level - 1)
	return base * lvl_scale * float(world.stats.get_value("damage_mult", 1.0))


func effective_cooldown(world: Object, base_key: String = "cooldown") -> float:
	var base := float(params.get(base_key, 1.0))
	var lvl_mult := maxf(0.58, 1.0 - 0.06 * float(level - 1))
	var spd := maxf(0.25, float(world.stats.get_value("attack_speed", 1.0)))
	return maxf(0.14, (base * lvl_mult) / spd)


func effective_area(world: Object, base_key: String = "radius") -> float:
	var base := float(params.get(base_key, 100.0))
	return base * float(world.stats.get_value("area_mult", 1.0))
