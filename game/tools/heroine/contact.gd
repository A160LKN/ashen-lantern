extends SceneTree
## Joins images side by side for a quick look: -- out.png columns a.png b.png ...


func _init() -> void:
	var arguments: PackedStringArray = OS.get_cmdline_user_args()
	var columns: int = arguments[1].to_int()
	var images: Array[Image] = []
	for path: String in arguments.slice(2):
		images.append(Image.load_from_file(path))
	var cell: Vector2i = images[0].get_size()
	var sheet: Image = Image.create_empty(cell.x * columns, cell.y * ceili(float(images.size()) / columns), false, images[0].get_format())
	for i: int in images.size():
		sheet.blit_rect(images[i], Rect2i(Vector2i.ZERO, cell), Vector2i(i % columns, i / columns) * cell)
	sheet.save_png(arguments[0])
	quit()
