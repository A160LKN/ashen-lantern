class_name SpikeArt
extends RefCounted
## Placeholder textures drawn at runtime for the spike only.


static func light(side: int) -> GradientTexture2D:
	var ramp: Gradient = Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.25, 0.6, 1.0])
	ramp.colors = PackedColorArray([Color.WHITE, Color(0.7, 0.6, 0.5), Color(0.2, 0.13, 0.09), Color.BLACK])
	var texture: GradientTexture2D = GradientTexture2D.new()
	texture.gradient = ramp
	texture.width = side
	texture.height = side
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)
	return texture


static func stone_floor(area: Vector2i) -> ImageTexture:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 11
	var noise: FastNoiseLite = FastNoiseLite.new()
	noise.seed = 4
	noise.frequency = 0.035
	var image: Image = Image.create_empty(area.x, area.y, false, Image.FORMAT_RGBA8)
	image.fill(Color("1b1c22"))
	var y: int = 0
	while y < area.y:
		var height: int = rng.randi_range(18, 30)
		var x: int = -rng.randi_range(0, 30)
		while x < area.x:
			var width: int = rng.randi_range(26, 58)
			_slab(image, Rect2i(x, y, width, height), rng, noise)
			x += width
		y += height
	return ImageTexture.create_from_image(image)


static func _slab(image: Image, slab: Rect2i, rng: RandomNumberGenerator, noise: FastNoiseLite) -> void:
	var tone: float = rng.randf_range(0.36, 0.52)
	for py: int in range(slab.position.y + 1, mini(slab.end.y, image.get_height())):
		for px: int in range(maxi(slab.position.x + 1, 0), mini(slab.end.x, image.get_width())):
			var value: float = tone + noise.get_noise_2d(px, py) * 0.16
			if (px + py * 2) % 5 == 0 and noise.get_noise_2d(px * 3.0, py * 3.0) > 0.05:
				value -= 0.09
			if py == slab.position.y + 1 or px == slab.position.x + 1:
				value += 0.07
			if py == slab.end.y - 1:
				value -= 0.1
			image.set_pixel(px, py, Color(value * 0.96, value * 0.95, value))


static func pillar() -> ImageTexture:
	var image: Image = Image.create_empty(28, 60, false, Image.FORMAT_RGBA8)
	for y: int in 60:
		for x: int in 28:
			var side: float = absf(x - 13.5) / 14.0
			var value: float = 0.6 - side * side * 0.42
			if y % 14 == 0 or (y < 6 or y > 53) and y % 3 == 0:
				value -= 0.16
			if (x * 2 + y) % 6 == 0 and side > 0.35:
				value -= 0.1
			image.set_pixel(x, y, Color(value, value * 0.98, value * 1.02))
	return ImageTexture.create_from_image(image)


static func hero() -> ImageTexture:
	var image: Image = Image.create_empty(28, 52, false, Image.FORMAT_RGBA8)
	for y: int in 52:
		for x: int in 28:
			var dx: float = x - 14.0
			var head: bool = Vector2(dx / 5.0, (y - 8.0) / 6.0).length() < 1.0
			var hair: bool = y > 1 and y < 24 and absf(dx) < 6.5 - absf(y - 12.0) * 0.12 and (y < 7 or absf(dx) > 3.4)
			var coat: bool = y >= 14 and y < 48 and absf(dx) < 5.0 + (y - 14) * 0.13
			if hair:
				image.set_pixel(x, y, Color("d9dce6") if (x + y) % 4 else Color("a9adbb"))
			elif head:
				image.set_pixel(x, y, Color("7d7f92"))
			elif coat:
				var strip: bool = y > 24 and (x == 9 or x == 19) and y % 5 < 3
				image.set_pixel(x, y, Color("b9b1a0") if strip else Color("3a3b48") if (x + y) % 3 else Color("2b2c37"))
	for y: int in range(28, 36):
		for x: int in range(2, 7):
			image.set_pixel(x, y, Color("ffe2a8") if y > 29 else Color("5a4a35"))
	return ImageTexture.create_from_image(image)
