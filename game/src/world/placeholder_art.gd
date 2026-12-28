class_name PlaceholderArt
extends RefCounted
## Placeholder textures drawn at runtime. Real art replaces every one of them in the slice.

const GROUND: Dictionary[String, Color] = {
	"earth": Color("4a4a48"), "stone": Color("565861"), "boards": Color("5c4d41"),
}

## Painting a room takes over a second, so each one is painted once, on a worker thread.
static var _tasks: Dictionary[String, int] = {}
static var _images: Dictionary[String, Image] = {}
static var _waiting: Dictionary[String, bool] = {}


static func light(side: int) -> GradientTexture2D:
	var ramp: Gradient = Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.3, 0.65, 1.0])
	ramp.colors = PackedColorArray([Color.WHITE, Color(0.72, 0.64, 0.56), Color(0.24, 0.17, 0.13), Color.BLACK])
	var texture: GradientTexture2D = GradientTexture2D.new()
	texture.gradient = ramp
	texture.width = side
	texture.height = side
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)
	return texture


## Starts painting ahead of time. Calling it again is free.
static func prepare(id: String, rows: Array, ground: String) -> void:
	if _tasks.has(id):
		return
	var image: Image = Image.create_empty((rows[0] as String).length() * RoomMap.TILE, rows.size() * RoomMap.TILE, false, Image.FORMAT_RGBA8)
	_images[id] = image
	_tasks[id] = WorkerThreadPool.add_task(_paint.bind(image, RoomMap.new(rows), ground, hash(id)))
	_waiting[id] = true


## Waits only when she gets there before the paint is dry.
static func room(id: String, rows: Array, ground: String) -> ImageTexture:
	prepare(id, rows, ground)
	_finish(id)
	return ImageTexture.create_from_image(_images[id])


## The engine must not shut down while a worker is still painting.
static func finish_all() -> void:
	for id: String in _waiting.keys():
		_finish(id)


static func _finish(id: String) -> void:
	if _waiting.erase(id):
		WorkerThreadPool.wait_for_task_completion(_tasks[id])


static func _paint(image: Image, map: RoomMap, ground: String, art_seed: int) -> void:
	var grain: FastNoiseLite = _noise(art_seed, 0.045)
	var cells: FastNoiseLite = _noise(art_seed + 1, 0.03)
	cells.noise_type = FastNoiseLite.TYPE_CELLULAR
	cells.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB
	for y: int in image.get_height():
		for x: int in image.get_width():
			image.set_pixel(x, y, _pixel(map, ground, x, y, grain, cells))


static func _noise(noise_seed: int, frequency: float) -> FastNoiseLite:
	var noise: FastNoiseLite = FastNoiseLite.new()
	noise.seed = noise_seed
	noise.frequency = frequency
	return noise


static func _pixel(map: RoomMap, ground: String, x: int, y: int, grain: FastNoiseLite, cells: FastNoiseLite) -> Color:
	var cell: Vector2i = Vector2i(x / RoomMap.TILE, y / RoomMap.TILE)
	var inside: Vector2i = Vector2i(x % RoomMap.TILE, y % RoomMap.TILE)
	var rough: float = grain.get_noise_2d(x, y) * 0.35
	var base: Color = GROUND[ground]
	match map.tile(cell):
		"#":
			if map.tile(cell + Vector2i.DOWN) == "#" or cell.y == map.size.y - 1:
				return Color("14151b").lightened(maxf(0.0, rough) * 0.12)
			var plank: float = -0.35 if x % 11 == 0 else 0.0
			return Color("6b6660").darkened(clampf(0.25 + inside.y * 0.012 - rough - plank, 0.0, 0.9))
		"o":
			var off: float = Vector2(inside.x - 15.5, (inside.y - 16.0) * 0.85).length()
			if off < 12.0:
				return Color("34302f").lightened(clampf(0.35 - off * 0.03 + rough * 0.4, 0.0, 0.6))
		"x":
			if inside.x > 1 and inside.x < 30 and inside.y > 4 and inside.y < 28:
				return Color("7a6047").darkened(clampf(0.15 - rough + (0.3 if inside.y % 7 == 0 else 0.0), 0.0, 0.9))
	if ground == "boards":
		var gap: bool = y % 9 == 0 or (x + (y / 9) * 37) % 71 == 0
		return base.darkened(clampf(0.2 - rough + (0.35 if gap else 0.0), 0.0, 0.9))
	var crack: bool = ground == "stone" and cells.get_noise_2d(x, y) < -0.93
	return base.darkened(clampf(0.22 - rough + (0.35 if crack else 0.0), 0.0, 0.9))


static func hero() -> ImageTexture:
	var image: Image = Image.create_empty(30, 46, false, Image.FORMAT_RGBA8)
	for y: int in 46:
		for x: int in 30:
			var dx: float = absf(x - 15.0)
			if y >= 13 and y < 44 and dx < 5.5 + (y - 13) * 0.2:
				image.set_pixel(x, y, Color("cfc4ad") if y > 22 and y % 5 < 2 and (x == 10 or x == 20) else Color("555769").darkened(0.35 if (x + y) % 3 == 0 else 0.0))
			if y < 20 and dx < 7.0 and Vector2(dx / 7.0, (y - 8.0) / 8.0).length() < 1.0 or (y >= 8 and y < 24 and dx < 7.5 and dx > 3.8):
				image.set_pixel(x, y, Color("dfe2ee") if (x + y) % 5 else Color("a9adbb"))
			if y > 5 and y < 14 and dx < 4.0:
				image.set_pixel(x, y, Color("96684a"))
	image.fill_rect(Rect2i(2, 26, 5, 7), Color("ffe2a8"))
	image.fill_rect(Rect2i(2, 25, 5, 1), Color("6a5a45"))
	return ImageTexture.create_from_image(image)


## A simple figure per kind of thing: one shape, one colour.
static func thing(type: String) -> ImageTexture:
	var image: Image = Image.create_empty(28, 40, false, Image.FORMAT_RGBA8)
	match type:
		"foe":
			for y: int in range(14, 38):
				for x: int in 28:
					if Vector2((x - 14.0) / 13.0, (y - 26.0) / 9.0).length() < 1.0 or (y > 30 and x % 8 < 3 and x > 2 and x < 26):
						image.set_pixel(x, y, Color("5b3a34") if (x + y) % 4 else Color("a8492f"))
		"npc":
			for y: int in range(6, 38):
				for x: int in 28:
					if absf(x - 14.0) < (6.0 if y < 16 else 5.0 + (y - 16) * 0.25):
						image.set_pixel(x, y, Color("a8937d") if y < 16 else Color("77635a").darkened(0.3 if (x + y) % 3 == 0 else 0.0))
		"refuge":
			image.fill_rect(Rect2i(1, 10, 26, 28), Color("6d6761"))
			image.fill_rect(Rect2i(7, 20, 14, 12), Color("ffae4f"))
			image.fill_rect(Rect2i(10, 23, 8, 9), Color("fff0c4"))
		"grave":
			image.fill_rect(Rect2i(6, 12, 16, 26), Color("8b8c94"))
			image.fill_rect(Rect2i(9, 18, 10, 2), Color("4b4c55"))
			image.fill_rect(Rect2i(9, 23, 10, 2), Color("4b4c55"))
		"sign":
			image.fill_rect(Rect2i(4, 30, 20, 6), Color("5a5d68"))
			for x: int in range(6, 22, 4):
				image.fill_rect(Rect2i(x, 27, 2, 9), Color("8b8c94"))
		"way":
			for x: int in [8, 18]:
				image.fill_rect(Rect2i(x, 6, 2, 32), Color("9a8a66"))
			for y: int in range(9, 36, 6):
				image.fill_rect(Rect2i(8, y, 12, 2), Color("c9b98f"))
		"ash":
			image.fill_rect(Rect2i(9, 24, 10, 13), Color("b8a88e"))
			image.fill_rect(Rect2i(8, 22, 12, 3), Color("e4d8c0"))
		_:
			image.fill_rect(Rect2i(8, 28, 12, 8), Color("9a8a66"))
			image.fill_rect(Rect2i(10, 26, 8, 2), Color("c9b98f"))
	return ImageTexture.create_from_image(image)
