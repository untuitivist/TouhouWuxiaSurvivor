class_name SpatialHash
extends RefCounted

## Zero-allocation flat intrusive linked-list spatial hash (DOD).
## Replaces Dictionary + per-cell Array allocations with two flat PackedInt32Arrays:
##   _head[4096]: head entity index per hash bucket (-1 = empty)
##   _next[cap]:  next entity index in the same bucket (-1 = end)
## clear() is a single C++ fill(-1); query_circle_into() writes into a caller-reused
## PackedInt32Array with zero per-frame heap allocations.

const BUCKET_COUNT := 4096
const BUCKET_MASK := 4095

var cell_size: float = 96.0
var _inv_cell: float = 1.0 / 96.0
var _head: PackedInt32Array = PackedInt32Array()
var _next: PackedInt32Array = PackedInt32Array()
var _query_scratch: PackedInt32Array = PackedInt32Array()


func _init(p_cell_size: float = 96.0, capacity: int = 2560) -> void:
	cell_size = maxf(16.0, p_cell_size)
	_inv_cell = 1.0 / cell_size
	_head.resize(BUCKET_COUNT)
	_head.fill(-1)
	_next.resize(maxi(64, capacity))
	_next.fill(-1)
	_query_scratch.resize(capacity)


func ensure_capacity(cap: int) -> void:
	if _next.size() < cap:
		_next.resize(cap)
		_query_scratch.resize(cap)


func clear() -> void:
	_head.fill(-1)


func insert(index: int, pos: Vector2) -> void:
	var cx := int(floorf(pos.x * _inv_cell))
	var cy := int(floorf(pos.y * _inv_cell))
	var h := ((cx * 73856093) ^ (cy * 19349663)) & BUCKET_MASK
	_next[index] = _head[h]
	_head[h] = index


func query_circle_scratch(center: Vector2, radius: float) -> int:
	## Populates _query_scratch[0 .. count-1] with candidate indices and returns count.
	## Zero allocations; iterate with `for k in count: var idx := hash._query_scratch[k]`.
	var min_x := int(floorf((center.x - radius) * _inv_cell))
	var max_x := int(floorf((center.x + radius) * _inv_cell))
	var min_y := int(floorf((center.y - radius) * _inv_cell))
	var max_y := int(floorf((center.y + radius) * _inv_cell))
	var count := 0
	var max_out := _query_scratch.size()
	for cx in range(min_x, max_x + 1):
		var hx := cx * 73856093
		for cy in range(min_y, max_y + 1):
			var h := (hx ^ (cy * 19349663)) & BUCKET_MASK
			var idx := _head[h]
			while idx != -1:
				if count < max_out:
					_query_scratch[count] = idx
					count += 1
				idx = _next[idx]
	return count


func get_scratch() -> PackedInt32Array:
	return _query_scratch
