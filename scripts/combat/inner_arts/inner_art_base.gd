class_name InnerArtBase
extends RefCounted

## Base contract for pluggable event-driven Jianghu Inner Arts (江湖心法).
## Subscribes exclusively to CombatBus signals and mutates stats only via StatBlock.

var id: String = ""
var def: Dictionary = {}
var params: Dictionary = {}
var level: int = 1
var max_level: int = 3
var _world_ref: WeakRef = null


func setup(p_def: Dictionary) -> void:
	def = p_def.duplicate(true)
	id = str(def.get("id", ""))
	params = (def.get("params", {}) as Dictionary).duplicate(true)
	max_level = maxi(1, int(def.get("max_level", 3)))
	level = 1


func on_equip(world: Object) -> void:
	_world_ref = weakref(world)


func _get_world() -> Object:
	return _world_ref.get_ref() if _world_ref != null else null


func on_upgrade(_world: Object) -> void:
	level = mini(max_level, level + 1)


func on_tick(_world: Object, _dt: float) -> void:
	pass


func get_render_objects() -> Array[Dictionary]:
	return []
