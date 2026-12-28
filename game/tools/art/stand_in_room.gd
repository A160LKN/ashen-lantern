class_name StandInRoom
extends RefCounted
## The plain look of a room that has no real art yet.

const GROUND: Dictionary[String, Color] = {
	"earth": Color("4a4a48"), "stone": Color("565861"), "boards": Color("5c4d41"),
}


static func paint(image: Image, map: RoomMap, ground: String, art_seed: int) -> void:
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
