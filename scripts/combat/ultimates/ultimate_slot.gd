class_name UltimateSlot
extends RefCounted

## Universal decoupled ultimate trigger & effect runner.
## Decouples ultimates from the Qi bar: supports 5 independent trigger conditions
## (qi_full, clear_count, perfect_graze, focus_charge, crisis_or_timer) driven by CombatBus.
## Adding a new hero's ultimate needs only JSON + optional custom effect handler in BehaviorRegistry.

var id: String = ""
var def: Dictionary = {}
var params: Dictionary = {}
var trigger_kind: String = "qi_full"
var threshold: float = 100.0
var cooldown: float = 3.0
var cooldown_left: float = 0.0
var progress: float = 0.0
var trigger_count: int = 0
var _world_ref: WeakRef = null


func setup(p_def: Dictionary) -> void:
	def = p_def.duplicate(true)
	id = str(def.get("id", ""))
	params = (def.get("params", {}) as Dictionary).duplicate(true)
	trigger_kind = str(def.get("trigger_kind", "qi_full"))
	threshold = maxf(0.1, float(def.get("threshold", 100.0)))
	cooldown = maxf(0.5, float(def.get("cooldown", 3.0)))
	cooldown_left = 0.0
	progress = 0.0


func bind_world(world: Object) -> void:
	_world_ref = weakref(world)
	match trigger_kind:
		"clear_count":
			world.bus.bullet_cleared.connect(_on_bullet_cleared)
		"perfect_graze":
			world.bus.bullet_grazed.connect(_on_bullet_grazed)
		"focus_charge":
			world.bus.focus_tick.connect(_on_focus_tick)
		"crisis_or_timer":
			world.bus.player_damaged.connect(_on_player_damaged)


func tick(world: Object, dt: float) -> void:
	if cooldown_left > 0.0:
		cooldown_left = maxf(0.0, cooldown_left - dt)
		return
	if trigger_kind == "qi_full":
		var max_qi := maxf(1.0, float(world.stats.get_value("max_qi", 100.0)))
		progress = world.qi
		threshold = max_qi
		if world.qi >= max_qi:
			world.qi = 0.0
			_fire(world)
	elif trigger_kind == "crisis_or_timer":
		progress += dt
		if progress >= threshold:
			progress = 0.0
			_fire(world)


func _on_bullet_cleared(_pos: Vector2, source_tag: String, _clear_type: String) -> void:
	var w: Object = _world_ref.get_ref() if _world_ref != null else null
	if w == null or cooldown_left > 0.0 or source_tag.begins_with("ult_"):
		return
	progress += 1.0
	if progress >= threshold:
		progress = 0.0
		_fire(w)


func _on_bullet_grazed(_pos: Vector2, is_perfect_dash: bool) -> void:
	var w: Object = _world_ref.get_ref() if _world_ref != null else null
	if w == null or cooldown_left > 0.0 or not is_perfect_dash:
		return
	progress += 1.0
	if progress >= threshold:
		progress = 0.0
		_fire(w)


func _on_focus_tick(dt: float, _held_sec: float) -> void:
	var w: Object = _world_ref.get_ref() if _world_ref != null else null
	if w == null or cooldown_left > 0.0:
		return
	progress += dt
	if progress >= threshold:
		progress = 0.0
		_fire(w)


func _on_player_damaged(_dmg: float, _hp_after: float, _max_hp: float, _pos: Vector2) -> void:
	var w: Object = _world_ref.get_ref() if _world_ref != null else null
	if w == null or cooldown_left > 0.0:
		return
	progress = 0.0
	_fire(w)


func _fire(world: Object) -> void:
	cooldown_left = cooldown
	trigger_count += 1
	var invuln := float(params.get("invuln_duration", 0.45))
	world.grant_invuln(invuln)

	var accent_hex := str(def.get("accent", "#E8C35A"))
	var accent := Color.html(accent_hex) if Color.html_is_valid(accent_hex) else Color(0.92, 0.76, 0.40)
	var radius := float(params.get("radius", 240.0)) * float(world.stats.get_value("area_mult", 1.0))
	var dmg := float(params.get("damage", 80.0)) * float(world.stats.get_value("damage_mult", 1.0))

	if not BehaviorRegistry.execute_ultimate_effect(id, world, self, radius, dmg, accent):
		# Clean generic fallback for data-only ultimates
		world.enemies.damage_enemies_in_circle(world.player_pos, radius, dmg, id, world.bus, 120.0)
		world.bullets.clear_bullets_in_circle(world.player_pos, radius, id, "ultimate", world.bus)
		world.bus.shockwave_vfx.emit(world.player_pos, radius, accent)

	world.bus.ultimate_triggered.emit(
		id,
		str(def.get("name", id)),
		str(def.get("crack_true_name", "")),
		accent
	)


func get_progress_ratio() -> float:
	if threshold <= 0.0:
		return 0.0
	return clampf(progress / threshold, 0.0, 1.0)
