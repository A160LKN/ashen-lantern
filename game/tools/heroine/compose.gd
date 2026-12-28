extends SceneTree
## Lays the rendered views out on labelled sheets: -- <views folder> <output folder>

const PAPER: Color = Color("d2d1cd")
const INK: Color = Color("23262e")
const SOFT: Color = Color("5c5f68")
const WIDTH: int = 3840

var _views: String
var _out: String
var _page: Control


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	var arguments: PackedStringArray = OS.get_cmdline_user_args()
	_views = arguments[0]
	_out = arguments[1]
	await _turnaround()
	await _faces()
	await _details()
	quit()


func _turnaround() -> void:
	_start("ИШТРА · РАЗВОРОТ", "Одна модель, одна камера, один масштаб. Рост 178 см.")
	var names: Array = [["front", "СПЕРЕДИ"], ["front34", "3/4 СПЕРЕДИ"], ["left", "ЛЕВАЯ СТОРОНА"], ["back", "СЗАДИ"], ["back34", "3/4 СЗАДИ"], ["right", "ПРАВАЯ СТОРОНА"]]
	for i: int in names.size():
		_picture(names[i][0], Vector2(i * 640, 190), Vector2(640, 1440))
		_text(names[i][1], Vector2(i * 640, 1650), 34, INK, 640)
	# Ruler: 760 pixels per metre, the ground line is at y = 0 of the model.
	var ground: float = 190.0 + 720.0 + 0.9 * 760.0
	for step: int in 10:
		var y: float = ground - step * 0.2 * 760.0
		_line(Vector2(WIDTH - 60 - (26 if step % 5 == 0 else 14), y), Vector2(26 if step % 5 == 0 else 14, 3), SOFT)
		if step > 0:
			_text("%d" % (step * 20), Vector2(WIDTH - 180, y - 16), 22, SOFT, 80, HORIZONTAL_ALIGNMENT_RIGHT)
	_picture("top", Vector2(40, 1740), Vector2(640, 560))
	_text("СВЕРХУ", Vector2(40, 2310), 34, INK, 640)
	_picture("bottom", Vector2(720, 1740), Vector2(640, 560))
	_text("СНИЗУ", Vector2(720, 2310), 34, INK, 640)
	var colours: Array = [["96684a", "Кожа"], ["dcdde2", "Волосы"], ["e3a02c", "Глаза"], ["4d5060", "Плащ"], ["b9b1a0", "Полосы с именами"], ["5e2c3b", "Туника"], ["6b4336", "Ремни и сапоги"], ["8d4a3e", "Книга Имён"], ["ffc46b", "Свет фонаря"], ["c08f3e", "Золотая кайма"]]
	_text("ПАЛИТРА", Vector2(1480, 1750), 34, INK, 600, HORIZONTAL_ALIGNMENT_LEFT)
	for i: int in colours.size():
		var at: Vector2 = Vector2(1480 + (i % 3) * 400, 1820 + (i / 3) * 135)
		_line(at, Vector2(96, 96), Color(colours[i][0]))
		_text(colours[i][1], at + Vector2(112, 32), 27, INK, 290, HORIZONTAL_ALIGNMENT_LEFT)
	_text("ЧИТАЕМОСТЬ В ИГРЕ: 48 ПИКСЕЛЕЙ, УВЕЛИЧЕНО В 8 РАЗ", Vector2(2700, 1750), 30, INK, 1100, HORIZONTAL_ALIGNMENT_LEFT)
	_line(Vector2(2700, 1820), Vector2(960, 480), Color("0d0e12"))
	for i: int in 3:
		var image: Image = Image.load_from_file(_views.path_join(["front", "left", "back"][i] + ".png"))
		_cut_out(image)
		image.resize(roundi(640.0 * 48.0 / 1360.0), roundi(1440.0 * 48.0 / 1360.0), Image.INTERPOLATE_LANCZOS)
		var size: Vector2 = Vector2(image.get_size()) * 8.0
		_texture(image, Vector2(2700 + i * 300, 1830), size, true)
	await _save("ishtra_01_turnaround.png", 2390)


func _faces() -> void:
	_start("ИШТРА · ЛИЦО И ЭМОЦИИ", "Меняются только брови, веки, взгляд и рот. Черты лица везде одни.")
	var names: Array = [["face_front", "АНФАС"], ["face_34", "3/4 СЛЕВА"], ["face_left", "ПРОФИЛЬ СЛЕВА"], ["face_right34", "3/4 СПРАВА"], ["face_back", "ЗАТЫЛОК"], ["face_low", "СНИЗУ"], ["face_high", "СВЕРХУ"]]
	for i: int in names.size():
		var x: float = 14.0 + i * 545.0
		_picture(names[i][0], Vector2(x, 190), Vector2(535, 636))
		_text(names[i][1], Vector2(x, 840), 32, INK, 535)
	var moods: Array = [["neutral", "СПОКОЙСТВИЕ"], ["wary", "НАСТОРОЖЕННОСТЬ"], ["tired", "УСТАЛОСТЬ"], ["pain", "БОЛЬ"], ["fear", "СТРАХ"], ["grief", "ГОРЕ"], ["anger", "ГНЕВ"], ["contempt", "ПРЕЗРЕНИЕ"], ["amusement", "СУХАЯ УСМЕШКА"], ["tenderness", "НЕЖНОСТЬ"], ["dissociation", "ОТРЕШЁННОСТЬ"], ["resolve", "РЕШИМОСТЬ"]]
	for i: int in moods.size():
		var at: Vector2 = Vector2(20 + (i % 6) * 635, 940 + (i / 6) * 740)
		_picture("mood_" + moods[i][0], at, Vector2(620, 661))
		_text(moods[i][1], at + Vector2(0, 672), 32, INK, 620)
	await _save("ishtra_02_face.png", 2430)


func _details() -> void:
	_start("ИШТРА · ОДЕЖДА, ОБУВЬ, ВЕЩИ", "Каждая вещь снята с той же модели.")
	var large: Array = [["coat_front", "ПЛАЩ ПИСЦА, СПЕРЕДИ"], ["coat_back", "ПЛАЩ ПИСЦА, СЗАДИ"], ["under", "ПОД ПЛАЩОМ"]]
	for i: int in large.size():
		_picture("item_" + large[i][0], Vector2(10 + i * 880, 190), Vector2(870, 1257))
		_text(large[i][1], Vector2(10 + i * 880, 1460), 32, INK, 870)
	_picture("item_names", Vector2(2700, 200), Vector2(1100, 1100))
	_text("ПОЛОСЫ С ИМЕНАМИ УМЕРШИХ", Vector2(2700, 1320), 32, INK, 1100)
	_text("Она касается их, когда думает. По ним её узнают издалека.", Vector2(2700, 1370), 27, SOFT, 1100)
	var small: Array = [["boots", "САПОГИ"], ["soles", "ПОДОШВЫ"], ["glove", "ПЕРЧАТКА И НАРУЧ"], ["lantern", "ФОНАРЬ, ЗАСЛОНКА ПРИКРЫТА"], ["belts", "РЕМЕНЬ И ПЕРЕВЯЗЬ"], ["book", "КНИГА ИМЁН"], ["knife", "НОЖ ПИСЦА"]]
	for i: int in small.size():
		var x: float = 10.0 + i * 547.0
		_picture("item_" + small[i][0], Vector2(x, 1560), Vector2(538, 538))
		_text(small[i][1], Vector2(x, 2115), 28, INK, 538)
	await _save("ishtra_03_details.png", 2200)


## Drops the paper so that the figure can stand on the dark ground of the game.
func _cut_out(image: Image) -> void:
	image.convert(Image.FORMAT_RGBA8)
	var paper: Color = image.get_pixel(0, 0)
	for y: int in image.get_height():
		for x: int in image.get_width():
			var pixel: Color = image.get_pixel(x, y)
			if absf(pixel.r - paper.r) + absf(pixel.g - paper.g) + absf(pixel.b - paper.b) < 0.012:
				image.set_pixel(x, y, Color(pixel, 0.0))
	image.fix_alpha_edges()


func _start(title: String, note: String) -> void:
	_page = Control.new()
	_text(title, Vector2(60, 40), 68, INK, 2200, HORIZONTAL_ALIGNMENT_LEFT)
	_text(note, Vector2(WIDTH - 1960, 72), 32, SOFT, 1900, HORIZONTAL_ALIGNMENT_RIGHT)
	_line(Vector2(60, 150), Vector2(WIDTH - 120, 3), SOFT)


func _line(at: Vector2, size: Vector2, colour: Color) -> void:
	var rect: ColorRect = ColorRect.new()
	rect.position = at
	rect.size = size
	rect.color = colour
	_page.add_child(rect)


func _text(value: String, at: Vector2, size: int, colour: Color, width: float, align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_CENTER) -> void:
	var label: Label = Label.new()
	label.text = value
	label.position = at
	label.size = Vector2(width, size * 1.4)
	label.horizontal_alignment = align
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", colour)
	_page.add_child(label)


func _picture(name: String, at: Vector2, size: Vector2) -> void:
	_texture(Image.load_from_file(_views.path_join(name + ".png")), at, size, false)


func _texture(image: Image, at: Vector2, size: Vector2, crisp: bool) -> void:
	if not crisp and image.get_size() != Vector2i(size):
		image.resize(int(size.x), int(size.y), Image.INTERPOLATE_LANCZOS)
	var rect: TextureRect = TextureRect.new()
	rect.texture = ImageTexture.create_from_image(image)
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	rect.position = at
	rect.size = size
	_page.add_child(rect)


func _save(file: String, height: int) -> void:
	var view: SubViewport = SubViewport.new()
	view.size = Vector2i(WIDTH, height)
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var paper: ColorRect = ColorRect.new()
	paper.size = view.size
	paper.color = PAPER
	view.add_child(paper)
	view.add_child(_page)
	root.add_child(view)
	for i: int in 3:
		await process_frame
	await RenderingServer.frame_post_draw
	var path: String = _out.path_join(file)
	print(file, " ", error_string(view.get_texture().get_image().save_png(path)))
	view.queue_free()
