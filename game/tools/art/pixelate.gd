extends SceneTree
## Turns large renders into pixel sheets with a normal map next to each:
##   godot --headless --path game -s tools/art/pixelate.gd -- sheets.json
## A sheet: {"out", "frame": [w, h], "rows": [[{"color", "normal"}]]}, optional "opaque".
## A cell with a "mask" also gives <out>_m.png: red is the part of the body, green is its own glow.


func _init() -> void:
	Palette.prepare()
	for sheet: Dictionary in JSON.parse_string(FileAccess.get_file_as_string(OS.get_cmdline_user_args()[0])):
		_sheet(sheet)
	quit()


func _sheet(sheet: Dictionary) -> void:
	var frame: Vector2i = Vector2i(int(sheet["frame"][0]), int(sheet["frame"][1]))
	var rows: Array = sheet["rows"]
	var size: Vector2i = Vector2i(frame.x * (rows[0] as Array).size(), frame.y * rows.size())
	var color: Image = Image.create_empty(size.x, size.y, false, Image.FORMAT_RGBA8)
	var normal: Image = Image.create_empty(size.x, size.y, false, Image.FORMAT_RGBA8)
	normal.fill(Color(0.5, 0.5, 1.0))
	var masked: bool = rows[0][0].has("mask")
	var mask: Image = color.duplicate()
	var columns: int = (rows[0] as Array).size()
	var parts: Array[Array] = []
	parts.resize(rows.size() * columns)
	var work: Callable = func(i: int) -> void: parts[i] = _frame(rows[i / columns][i % columns], frame, sheet.get("opaque", false))
	WorkerThreadPool.wait_for_group_task_completion(WorkerThreadPool.add_group_task(work, parts.size()))
	for i: int in parts.size():
		var corner: Vector2i = Vector2i(i % columns, i / columns) * frame
		color.blit_rect(parts[i][0], Rect2i(Vector2i.ZERO, frame), corner)
		normal.blit_rect(parts[i][1], Rect2i(Vector2i.ZERO, frame), corner)
		if masked:
			mask.blit_rect(parts[i][2], Rect2i(Vector2i.ZERO, frame), corner)
	var path: String = ProjectSettings.globalize_path("res://" + str(sheet["out"]))
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	color.save_png(path + ".png")
	normal.save_png(path + "_n.png")
	if masked:
		mask.save_png(path + "_m.png")
	print(sheet["out"], " ", size)


## A pixel belongs to the figure when half of its area does. Colours are averaged, then snapped to the palette.
func _frame(files: Dictionary, frame: Vector2i, opaque: bool) -> Array[Image]:
	var color: Image = Image.create_empty(frame.x, frame.y, false, Image.FORMAT_RGBA8)
	var normal: Image = color.duplicate()
	normal.fill(Color(0.5, 0.5, 1.0))
	var mask: Image = color.duplicate()
	var marks: Image = Image.load_from_file(files["mask"]) if files.has("mask") else null
	var big: Image = Image.load_from_file(files["color"])
	var bumps: Image = Image.load_from_file(files["normal"])
	var factor: int = big.get_width() / frame.x
	# Every second pixel is enough: sixteen samples from a block of eight by eight.
	var stride: int = maxi(1, factor / 4)
	var samples: int = (factor / stride) * (factor / stride)
	for y: int in frame.y:
		for x: int in frame.x:
			var sum: Vector3 = Vector3.ZERO
			var slope: Vector3 = Vector3.ZERO
			var covered: int = 0
			var votes: PackedInt32Array = [0, 0, 0, 0, 0]
			var glow: float = 0.0
			for by: int in range(0, factor, stride):
				for bx: int in range(0, factor, stride):
					var at: Vector2i = Vector2i(x, y) * factor + Vector2i(bx, by)
					var bump: Color = bumps.get_pixelv(at)
					if not opaque and bump.r + bump.g + bump.b < 0.1:
						continue
					var shade: Color = big.get_pixelv(at)
					sum += Vector3(shade.r, shade.g, shade.b)
					slope += Vector3(bump.r, bump.g, bump.b) * 2.0 - Vector3.ONE
					covered += 1
					if marks != null:
						var mark: Color = marks.get_pixelv(at)
						votes[roundi(mark.r * 4.0)] += 1
						glow += mark.g
			if covered * 2 < samples:
				continue
			sum /= covered
			slope = slope.normalized() * 0.5 + Vector3.ONE * 0.5
			color.set_pixel(x, y, Palette.snap(Color(sum.x, sum.y, sum.z), Vector2i(x, y)))
			normal.set_pixel(x, y, Color(slope.x, slope.y, slope.z))
			if marks != null:
				var part: int = 0
				for i: int in votes.size():
					part = i if votes[i] > votes[part] else part
				mask.set_pixel(x, y, Color(part / 4.0, glow / covered, 0.0))
	return [color, normal, mask]
