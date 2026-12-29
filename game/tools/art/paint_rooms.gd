extends SceneTree
## Paints rooms into art/rooms/. Run it after changing a room plan, then import the project:
##   godot --headless --path game -s tools/art/paint_rooms.gd [-- room room]

var _rooms: Dictionary = ContentLoader.rooms()


func _init() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(RoomArt.FOLDER))
	var ids: Array[String] = []
	ids.assign(OS.get_cmdline_user_args() if OS.get_cmdline_user_args().size() > 0 else PackedStringArray(_rooms.keys()))
	# A room with real art is only stamped when named: its own tool paints it.
	if OS.get_cmdline_user_args().is_empty():
		ids.assign(ids.filter(func(id: String) -> bool: return not RoomArt.is_finished(_rooms[id].get("picture", id))))
	var task: int = WorkerThreadPool.add_group_task(func(i: int) -> void: _paint(ids[i]), ids.size())
	WorkerThreadPool.wait_for_group_task_completion(task)
	var stamps: Dictionary = {}
	if FileAccess.file_exists(RoomArt.STAMPS):
		stamps = ContentLoader.read_json(RoomArt.STAMPS)
	for id: String in ids:
		stamps[id] = RoomArt.stamp(_rooms[id])
	FileAccess.open(RoomArt.STAMPS, FileAccess.WRITE).store_string(JSON.stringify(stamps, "  ", true) + "\n")
	print("painted: ", ", ".join(ids))
	quit()


func _paint(id: String) -> void:
	if RoomArt.is_finished(id):
		return
	var map: RoomMap = RoomMap.new(_rooms[id]["rows"])
	var image: Image = Image.create_empty(map.size.x * RoomMap.TILE, map.size.y * RoomMap.TILE, false, Image.FORMAT_RGBA8)
	StandInRoom.paint(image, map, _rooms[id]["ground"], hash(id))
	image.save_png(RoomArt.FOLDER + id + ".png")
