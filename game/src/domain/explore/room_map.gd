class_name RoomMap
extends RefCounted
## Geometry of one room: walls, movement, sight and paths. One screen, 32 px tiles.
## '#' wall, 'o' pillar, 'x' furniture that blocks walking but not sight, '.' floor.

const TILE: int = 32
const HALF_BODY: Vector2 = Vector2(9, 7)
const LONGEST_STEP: float = 6.0

var size: Vector2i
var _rows: PackedStringArray


func _init(rows: Array) -> void:
	_rows = PackedStringArray(rows)
	size = Vector2i(_rows[0].length(), _rows.size())


static func center(cell: Vector2i) -> Vector2:
	return Vector2(cell * TILE) + Vector2(TILE, TILE) / 2.0


static func cell_at(point: Vector2) -> Vector2i:
	return Vector2i((point / TILE).floor())


func tile(cell: Vector2i) -> String:
	if cell.x < 0 or cell.y < 0 or cell.x >= size.x or cell.y >= size.y:
		return "#"
	return _rows[cell.y][cell.x]


func walkable(cell: Vector2i) -> bool:
	return tile(cell) == "."


func opaque(cell: Vector2i) -> bool:
	return tile(cell) in ["#", "o"]


## Moves along walls. Long steps are split, so low frame rates never pass through a wall.
func slide(from: Vector2, motion: Vector2) -> Vector2:
	var at: Vector2 = from
	var steps: int = maxi(1, ceili(motion.length() / LONGEST_STEP))
	for i: int in steps:
		for part: Vector2 in [Vector2(motion.x, 0.0), Vector2(0.0, motion.y)]:
			if _free(at + part / steps):
				at += part / steps
	return at


func sees(from: Vector2, to: Vector2) -> bool:
	var steps: int = maxi(1, ceili(from.distance_to(to) / 8.0))
	for i: int in steps + 1:
		if opaque(cell_at(from.lerp(to, float(i) / steps))):
			return false
	return true


## Shortest walk without the first cell. Empty when there is no way.
func path(from: Vector2i, to: Vector2i) -> Array[Vector2i]:
	var came: Dictionary[Vector2i, Vector2i] = {from: from}
	var queue: Array[Vector2i] = [from]
	while not queue.is_empty() and not came.has(to):
		var cell: Vector2i = queue.pop_front()
		for side: Vector2i in [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]:
			if walkable(cell + side) and not came.has(cell + side):
				came[cell + side] = cell
				queue.append(cell + side)
	var out: Array[Vector2i] = []
	if came.has(to):
		var step: Vector2i = to
		while step != from:
			out.push_front(step)
			step = came[step]
	return out


func _free(at: Vector2) -> bool:
	for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		if not walkable(cell_at(at + corner * HALF_BODY)):
			return false
	return true
