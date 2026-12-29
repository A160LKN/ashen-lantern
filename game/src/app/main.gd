class_name Main
extends Node
## Boot, main menu and the switch between menu and journey.

const SETTLE_FRAMES: int = 20
const AUTOMATIC_SEED: int = 20261228

var game: Game
var menu: PanelView
var store: SaveStore
var settings: Settings
var options: LaunchOptions


func _ready() -> void:
	Controls.install()
	options = LaunchOptions.parse(OS.get_cmdline_user_args())
	var folder: String = "user://automatic" if options.automatic() else "user://"
	store = SaveStore.new(folder.path_join("saves"))
	settings = Settings.new(folder.path_join("settings.json"))
	if options.automatic():
		for slot: String in ["", "_suspend", "_recovery"]:
			store.remove(Game.SLOT + slot)
	if options.locale != "":
		settings.locale = options.locale
	settings.apply()
	AudioServer.set_bus_mute(0, options.automatic())
	get_tree().auto_accept_quit = false
	show_menu()
	if options.smoke or options.playthrough:
		add_child(PlaythroughBot.new(self, options.smoke))
	elif options.depths:
		add_child(DepthRoute.new(self))
	elif options.well != "":
		add_child(WellRoutes.new(self, options.well))
	elif options.measure:
		add_child(Measurement.new(self))
	elif options.shot_path != "":
		_take_shot()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		if game != null and not game.suspend():
			push_warning("The journey could not be saved on closing.")
		get_tree().quit()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"fullscreen"):
		_toggle_fullscreen()


func show_menu(message: String = "") -> void:
	if game != null:
		game.queue_free()
		game = null
	if menu == null:
		menu = PanelView.new()
		menu.chosen.connect(_on_menu_choice)
		add_child(menu)
	var items: Array[Dictionary] = []
	if _latest_slot() != "":
		items.append({"id": "continue", "text": tr("menu.continue")})
	items.append({"id": "start", "text": tr("menu.new_again") if _latest_slot() != "" else tr("menu.start")})
	items.append({"id": "language", "text": tr("menu.language")})
	items.append({"id": "speed", "text": tr("menu.speed_" + settings.text_speed)})
	items.append({"id": "volume", "text": tr("menu.volume").format({"volume": settings.volume})})
	items.append({"id": "listen", "text": tr("menu.listen")})
	items.append({"id": "fullscreen", "text": tr("menu.fullscreen_on" if settings.fullscreen else "menu.fullscreen_off")})
	items.append({"id": "quit", "text": tr("menu.quit")})
	menu.display(tr("menu.title"), message if message != "" else tr("menu.notice"), items)


func start_journey(journey_seed: int) -> void:
	for slot: String in ["_suspend", "_recovery"]:
		store.remove(Game.SLOT + slot)
	var session: Session = Session.new_journey(journey_seed)
	if store.write(Game.SLOT, session.snapshot()) != SaveStore.Result.OK:
		show_menu(tr("save.failed"))
		return
	_run(session)


func _run(session: Session) -> void:
	menu.queue_free()
	menu = null
	game = Game.new(session, store, settings)
	game.left.connect(show_menu)
	add_child(game)


## A suspended journey first, then the one a crash interrupted, then the true save.
func _latest_slot() -> String:
	for slot: String in ["_suspend", "_recovery", ""]:
		store.read(Game.SLOT + slot)
		if store.last_result != SaveStore.Result.MISSING:
			return Game.SLOT + slot
	return ""


func _continue() -> void:
	var slot: String = _latest_slot()
	var data: Dictionary = store.read(slot)
	var result: SaveStore.Result = store.last_result
	if result == SaveStore.Result.TOO_NEW:
		show_menu(tr("save.too_new"))
		return
	var session: Session = Session.from_snapshot(data)
	if session == null and slot != Game.SLOT:
		session = Session.from_snapshot(store.read(Game.SLOT))
		result = SaveStore.Result.FROM_BACKUP
	if session == null:
		show_menu(tr("save.damaged"))
		return
	_run(session)
	if slot.ends_with("_suspend"):
		store.consume_suspend(Game.SLOT, session.snapshot())
	if result == SaveStore.Result.FROM_BACKUP:
		game.view.toast(tr("save.backup"))


func _on_menu_choice(id: String) -> void:
	match id:
		"continue":
			_continue()
		"start":
			if _latest_slot() == "":
				start_journey(_new_seed())
			else:
				menu.display(tr("menu.new_again"), tr("menu.new_warning"), [
					{"id": "cancel", "text": tr("menu.back")}, {"id": "erase", "text": tr("menu.erase")},
				])
		"erase":
			start_journey(_new_seed())
		"language":
			settings.locale = "en" if settings.locale == "ru" else "ru"
			_settings_changed()
		"speed":
			var speeds: Array = Settings.TEXT_SPEEDS.keys()
			settings.text_speed = speeds[(speeds.find(settings.text_speed) + 1) % speeds.size()]
			_settings_changed()
		"volume":
			settings.volume = 0 if settings.volume >= 100 else settings.volume + 25
			_settings_changed()
		"listen":
			_listen()
		"fullscreen":
			_toggle_fullscreen()
		"quit":
			get_tree().quit()
		_:
			show_menu()


## The listening sheet in docs/AUDIO_LISTENING.md names the same entries in the same order.
func _listen() -> void:
	var room: ListeningRoom = ListeningRoom.new()
	add_child(room)
	menu.queue_free()
	menu = null
	room.left.connect(show_menu)


func _toggle_fullscreen() -> void:
	settings.fullscreen = not settings.fullscreen
	_settings_changed()


func _settings_changed() -> void:
	settings.apply()
	settings.save()
	if menu != null:
		show_menu()


func _new_seed() -> int:
	return AUTOMATIC_SEED if options.automatic() else hash([Time.get_unix_time_from_system(), Time.get_ticks_usec()])


func _take_shot() -> void:
	if options.scene != "menu":
		start_journey(AUTOMATIC_SEED)
		game.show_for_picture(options.scene)
	for i: int in SETTLE_FRAMES:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var error: Error = get_viewport().get_texture().get_image().save_png(options.shot_path)
	print("shot: ", error_string(error))
	get_tree().quit(0 if error == OK else 1)
