class_name SpatialHash
extends RefCounted

## Lightweight 2D uniform spatial hash grid (96px cells) for Web/Mobile 60 FPS queries.
## Uses pass-by-reference Arrays per cell (never PackedInt32Array, which is copy-on-write in Godot 4).

var cell_size: float = 96.0
var _inv_cell: float = 1.0 / 96.0
var _cells: Dictionary = {}


func _init(p_cell_size: float = 96.0) -> void:
	cell_size = maxf(16.0, p_cell_size)
	_inv_cell = 1.0 / cell_size


func clear() -> void:
	_cells.clear()


func insert(index: int, pos: Vector2) -> void:
	var key := _cell_key(int(floorf(pos.x * _inv_cell)), int(floorf(pos.y * _inv_cell)))
	var bucket: Variant = _cells.get(key)
	if bucket == null:
		_cells[key] = [index]
	else:
		(bucket as Array).append(index)


func query_circle(center: Vector2, radius: float) -> Array[int]:
	var out: Array[int] = []
	var min_x := int(floorf((center.x - radius) * _inv_cell))
	var max_x := int(floorf((center.x + radius) * _inv_cell))
	var min_y := int(floorf((center.y - radius) * _inv_cell))
	var max_y := int(floorf((center.y + radius) * _inv_cell))
	for cx in range(min_x, max_x + 1):
		for cy in range(min_y, max_y + 1):
			var bucket: Variant = _cells.get(_cell_key(cx, cy))
			if bucket != null:
				for item in (bucket as Array):
					out.append(int(item))
	return out


static func _cell_key(cx: int, cy: int) -> int:
	return (cx << 20) ^ (cy & 0xFFFFF)
