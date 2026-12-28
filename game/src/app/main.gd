extends Node
## Boot and scene flow for the architecture spike.

const SETTLE_FRAMES: int = 20

var _options: LaunchOptions
var _room: LitRoom
var _menu: MainMenu
var _dialogue: DialogueView


func _ready() -> void:
	_options = LaunchOptions.parse(OS.get_cmdline_user_args())
	TranslationServer.set_locale(_options.locale if _options.locale else _system_locale())
	match _options.scene:
		"room":
			_start_room()
		"dialogue":
			_start_room()
			_start_dialogue()
		_:
			_show_menu()
	if _options.smoke:
		_run_smoke()
	elif _options.shot_path:
		_take_shot()


func _unhandled_key_input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if key == null or not key.pressed or key.echo or _room == null:
		return
	# Physical positions keep the controls working on a Russian layout.
	match key.physical_keycode:
		KEY_F:
			_room.toggle_lantern()
		KEY_E, KEY_SPACE:
			if _dialogue == null:
				_start_dialogue()
			elif not _dialogue.advance():
				_dialogue.queue_free()
				_dialogue = null
		KEY_ESCAPE:
			_leave_room()


func _system_locale() -> String:
	return "ru" if OS.get_locale_language() == "ru" else "en"


func _show_menu() -> void:
	_menu = MainMenu.new()
	_menu.start_requested.connect(_start_room)
	add_child(_menu)


func _start_room() -> void:
	if _menu != null:
		_menu.queue_free()
		_menu = null
	_room = LitRoom.new()
	add_child(_room)


func _leave_room() -> void:
	if _dialogue != null:
		_dialogue.queue_free()
		_dialogue = null
	_room.queue_free()
	_room = null
	_show_menu()


func _start_dialogue() -> void:
	_dialogue = DialogueView.new()
	add_child(_dialogue)


func _take_shot() -> void:
	for i: int in SETTLE_FRAMES:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var error: Error = get_viewport().get_texture().get_image().save_png(_options.shot_path)
	print("shot: ", error_string(error))
	get_tree().quit(0 if error == OK else 1)


## Walks menu -> room -> lantern -> dialogue -> menu and fails loudly.
func _run_smoke() -> void:
	await get_tree().process_frame
	_start_room()
	await get_tree().create_timer(0.3).timeout
	var before: Lantern.State = _room.lantern.state
	_room.toggle_lantern()
	var toggled: bool = _room.lantern.state != before
	_start_dialogue()
	var lines: int = 1
	while _dialogue.advance():
		lines += 1
		await get_tree().process_frame
	_leave_room()
	await get_tree().process_frame
	var passed: bool = toggled and lines == 5 and _menu != null
	print("smoke: ", "ok" if passed else "FAILED", " lines=", lines, " locale=", TranslationServer.get_locale())
	get_tree().quit(0 if passed else 1)
