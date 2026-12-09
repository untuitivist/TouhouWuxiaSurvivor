class_name OrbPool
extends RefCounted

## Data-Oriented Struct-of-Arrays (SoA) Spirit Orb Pool with swap-and-pop compaction.

const MAX_ORBS := 480

const KIND_XP := 0
const KIND_QI := 1
const KIND_HEAL := 2

var o_pos: PackedVector2Array = PackedVector2Array()
var o_amount: PackedFloat32Array = PackedFloat32Array()
var o_life: PackedFloat32Array = PackedFloat32Array()
var o_kind: PackedByteArray = PackedByteArray()
var o_magnet: PackedByteArray = PackedByteArray()
var o_count: int = 0
var active_count: int = 0


func _init() -> void:
	o_pos.resize(MAX_ORBS)
	o_amount.resize(MAX_ORBS)
	o_life.resize(MAX_ORBS)
	o_kind.resize(MAX_ORBS)
	o_magnet.resize(MAX_ORBS)


func spawn_orb(pos: Vector2, kind_str: String, amount: float) -> int:
	if o_count >= MAX_ORBS:
		return -1
	var idx := o_count
	o_count += 1
	active_count = o_count
	o_pos[idx] = pos
	o_amount[idx] = amount
	o_life[idx] = 35.0
	o_kind[idx] = KIND_QI if kind_str == "qi" else (KIND_HEAL if kind_str == "heal" else KIND_XP)
	o_magnet[idx] = 0
	return idx


func step(dt: float, player_pos: Vector2, pickup_radius: float, bus: CombatBus) -> Dictionary:
	var gained_xp := 0.0
	var gained_qi := 0.0
	var gained_heal := 0.0
	var magnet_r2 := pickup_radius * pickup_radius
	var collect_r2 := 400.0
	var pull_step := 440.0 * dt

	var i := 0
	while i < o_count:
		var life := o_life[i] - dt
		if life <= 0.0:
			_swap_pop(i)
			continue
		o_life[i] = life

		var pos := o_pos[i]
		var offset := player_pos - pos
		var d2 := offset.length_squared()
		if d2 <= magnet_r2:
			o_magnet[i] = 1
		if o_magnet[i] != 0:
			var dist := sqrt(maxf(0.001, d2))
			pos += (offset / dist) * pull_step
			o_pos[i] = pos
			d2 = player_pos.distance_squared_to(pos)

		if d2 <= collect_r2:
			var k := o_kind[i]
			var amt := o_amount[i]
			if k == KIND_QI:
				gained_qi += amt
			elif k == KIND_HEAL:
				gained_heal += amt
			else:
				gained_xp += amt
			_swap_pop(i)
			if bus != null:
				bus.orb_collected.emit("qi" if k == KIND_QI else ("heal" if k == KIND_HEAL else "xp"), amt, pos)
			continue
		i += 1
	return {"xp": gained_xp, "qi": gained_qi, "heal": gained_heal}


func _swap_pop(idx: int) -> void:
	var last := o_count - 1
	o_count = last
	active_count = last
	if idx != last:
		o_pos[idx] = o_pos[last]
		o_amount[idx] = o_amount[last]
		o_life[idx] = o_life[last]
		o_kind[idx] = o_kind[last]
		o_magnet[idx] = o_magnet[last]
