class_name Figure
extends Sprite2D
## A person on the map: a sheet from art/figures, lit by the lantern through its normal map.
## Columns: two of rest, eight of walk. Rows for the heroine: down, left, right, up.

const FOLDER: String = "res://art/figures/"
const FRAME: Vector2i = Vector2i(64, 72)
const FEET: Vector2 = Vector2(0, -20)
const WALK_FRAMES: int = 8
## Pixels walked in one full cycle of eight frames.
const STRIDE: float = 46.0
## Where the lantern hangs, by row, measured from the feet.
const LANTERN_AT: Array[Vector2] = [Vector2(10, -15), Vector2(-3, -15), Vector2(4, -15), Vector2(-10, -15)]
## The flame itself, by row. Hidden behind her when she walks to the right.
const FLAME_AT: Array[Vector2] = [Vector2(10, -11), Vector2(-1, -10), Vector2(0, -11), Vector2(-10, -11)]

var row: int = 0

var _time: float = randf() * 3.0
var _walked: float = 0.0
var _last: Vector2 = Vector2.INF


static func exists(who: String) -> bool:
	return ResourceLoader.exists(FOLDER + who + ".png")


func _init(who: String) -> void:
	texture = RoomArt.lit(FOLDER + who)
	hframes = texture.get_width() / FRAME.x
	vframes = texture.get_height() / FRAME.y
	offset = FEET
	material = ShaderMaterial.new()
	(material as ShaderMaterial).shader = preload("res://src/world/figure.gdshader")


## Turns only when the new direction is clearly different, so diagonals do not flicker.
func face(direction: Vector2) -> void:
	var sideways: float = absf(direction.x) - absf(direction.y)
	var on_side: bool = row == 1 or row == 2
	if sideways > (-0.2 if on_side else 0.2):
		row = 1 if direction.x < 0.0 else 2
	else:
		row = 3 if direction.y < 0.0 else 0


func pose(delta: float, moving: bool) -> void:
	_time += delta
	_walked = _walked + position.distance_to(_last) if moving and _last != Vector2.INF else 0.0
	_last = position
	var column: int = 1 if fmod(_time, 3.4) > 1.8 else 0
	if moving:
		column = 2 + int(_walked / STRIDE * WALK_FRAMES) % WALK_FRAMES
	frame_coords = Vector2i(column, mini(row, vframes - 1))
