class_name OrbPool
extends RefCounted

## Compact XP & Qi spirit orb pool with magnetic pull toward the player.

const MAX_ORBS := 420

var orbs: Array[Dictionary] = []
var _free: Array[int] = []
var active_count: int = 0


func _init() -> void:
	orbs.resize(MAX_ORBS)
	_free.resize(MAX_ORBS)
	for i in MAX_ORBS:
		orbs[i] = {"active": false, "pos": Vector2.ZERO, "kind": "xp", "amount": 0.0, "magnet": false, "life": 0.0}
		_free[i] = MAX_ORBS - 1 - i


func spawn_orb(pos: Vector2, kind: String, amount: float) -> int:
	if _free.is_empty():
		return -1
	var idx: int = _free.pop_back()
	var o := orbs[idx]
	o["active"] = true
	o["pos"] = pos
	o["kind"] = kind # "xp" | "qi" | "heal"
	o["amount"] = amount
	o["magnet"] = false
	o["life"] = 35.0
	active_count += 1
	return idx


func step(dt: float, player_pos: Vector2, pickup_radius: float, bus: CombatBus) -> Dictionary:
	var gained := {"xp": 0.0, "qi": 0.0, "heal": 0.0}
	var magnet_r2 := pickup_radius * pickup_radius
	var collect_r2 := 20.0 * 20.0

	for i in MAX_ORBS:
		var o := orbs[i]
		if not o["active"]:
			continue
		var life := float(o["life"]) - dt
		if life <= 0.0:
			_recycle(i)
			continue
		o["life"] = life

		var pos: Vector2 = o["pos"]
		var offset := player_pos - pos
		var d2 := offset.length_squared()
		if d2 <= magnet_r2:
			o["magnet"] = true
		if bool(o["magnet"]):
			var dist := sqrt(maxf(0.001, d2))
			pos += (offset / dist) * (440.0 * dt)
			o["pos"] = pos
			d2 = player_pos.distance_squared_to(pos)

		if d2 <= collect_r2:
			var kind := str(o["kind"])
			var amt := float(o["amount"])
			gained[kind] = float(gained.get(kind, 0.0)) + amt
			_recycle(i)
			if bus != null:
				bus.orb_collected.emit(kind, amt, pos)
	return gained


func _recycle(idx: int) -> void:
	orbs[idx]["active"] = false
	active_count = maxi(0, active_count - 1)
	_free.append(idx)
