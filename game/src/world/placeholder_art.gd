class_name PlaceholderArt
extends RefCounted
## Placeholder figures drawn at runtime. Rooms are painted ahead of time by tools/art.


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
