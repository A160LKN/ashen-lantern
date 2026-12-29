extends GutTest
## The real game node with real key events. Each test guards a mistake the web version made.

const FOLDER: String = "user://test_game"

var game: Game
var store: SaveStore
var settings: Settings


func before_all() -> void:
	Controls.install()


func before_each() -> void:
	store = SaveStore.new(FOLDER)
	_clear()
	settings = Settings.new(FOLDER.path_join("none.json"))
	settings.text_speed = "instant"
	game = await _start(Session.new_journey(7))


func after_each() -> void:
	if is_instance_valid(game):
		game.free()
	_clear()


func _clear() -> void:
	for slot: String in ["", "_suspend", "_recovery"]:
		store.remove(Game.SLOT + slot)


func _start(session: Session) -> Game:
	var made: Game = Game.new(session, store, settings)
	get_tree().root.add_child(made)
	await wait_process_frames(2)
	return made


func _key(code: Key, pressed: bool, echo: bool = false) -> void:
	var event: InputEventKey = InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.pressed = pressed
	event.echo = echo
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _press(code: Key) -> void:
	_key(code, true)
	_key(code, false)
	await wait_process_frames(2)


func _nodes() -> int:
	return get_tree().root.find_children("*", "", true, false).size()


func test_one_press_toggles_the_shutter_once_even_when_held_through_slow_frames() -> void:
	var before: Lantern.State = game.session.lantern.state
	_key(KEY_F, true)
	OS.delay_msec(150)
	await wait_process_frames(2)
	var after: Lantern.State = game.session.lantern.state
	assert_ne(after, before)
	for i: int in 5:
		_key(KEY_F, true, true)
		OS.delay_msec(60)
		await wait_process_frames(1)
	assert_eq(game.session.lantern.state, after, "key repeat must not toggle again")
	_key(KEY_F, false)
	await _press(KEY_F)
	assert_eq(game.session.lantern.state, before)


func test_the_status_key_opens_and_closes_the_panel() -> void:
	await _press(KEY_TAB)
	assert_eq(game.mode, Game.Mode.PANEL)
	await _press(KEY_TAB)
	assert_eq(game.mode, Game.Mode.EXPLORE)
	assert_null(game.panel)


func test_switching_windows_does_not_open_the_status_panel() -> void:
	var event: InputEventKey = InputEventKey.new()
	event.physical_keycode = KEY_TAB
	event.alt_pressed = true
	event.pressed = true
	Input.parse_input_event(event)
	await wait_process_frames(2)
	assert_eq(game.mode, Game.Mode.EXPLORE)
	_key(KEY_TAB, false)


func test_restarting_the_journey_leaves_no_nodes_behind() -> void:
	var before: int = _nodes()
	for i: int in 5:
		game.free()
		game = await _start(Session.new_journey(i))
	assert_eq(_nodes(), before)
	var state: Lantern.State = game.session.lantern.state
	await _press(KEY_F)
	assert_ne(game.session.lantern.state, state, "a second listener would toggle it back")


func test_returning_after_death_builds_one_world() -> void:
	store.write(Game.SLOT, game.session.snapshot())
	var before: int = _nodes()
	for i: int in 3:
		game._die()
		assert_eq(game.mode, Game.Mode.DEAD)
		game._on_death_choice("return")
		await wait_process_frames(2)
		assert_eq(game.mode, Game.Mode.EXPLORE)
	assert_eq(_nodes(), before)


func test_a_full_bag_leaves_the_item_in_the_world() -> void:
	while game.session.bag.add("bandage") == 0:
		pass
	var bag: Dictionary = game.session.bag.contents()
	var thing: Dictionary = {"type": "pickup", "item": "bandage", "amount": 2}
	game._take("nothing", thing)
	assert_eq(game.session.bag.contents(), bag)
	assert_false(game.session.facts.declared().has(&"room.keeper_house.nothing"), "nothing was marked as taken")


## Taking an item used to repaint the whole room: a freeze of more than a second.
func test_a_change_in_the_room_does_not_freeze_the_game() -> void:
	var started: int = Time.get_ticks_msec()
	for i: int in 5:
		game.view.rebuild()
	assert_lt((Time.get_ticks_msec() - started) / 5.0, 50.0, "milliseconds for one change")


func test_nothing_from_a_finished_fight_touches_her_later() -> void:
	game.world.enter("forest", Vector2.ZERO)
	game._enter_room()
	game._start_fight(game.world.foes[0], true)
	await wait_process_frames(2)
	assert_eq(game.mode, Game.Mode.FIGHT)
	var fight: Combat = game.fight
	fight.outcome = Combat.Outcome.FLED
	game._end_fight()
	await wait_process_frames(2)
	assert_eq(game.mode, Game.Mode.EXPLORE)
	assert_null(game.fight)
	assert_null(game.overlay)
	var blood: int = game.session.body.blood
	var bag: Dictionary = game.session.bag.contents()
	fight.brace()
	fight.use_item("bandage")
	await wait_physics_frames(20)
	assert_eq(game.session.body.blood, blood)
	assert_eq(game.session.bag.contents(), bag)


func test_leaving_in_the_middle_of_a_fight_returns_to_the_moment_before_it() -> void:
	game.world.enter("forest", Vector2.ZERO)
	game._enter_room()
	game._start_fight(game.world.foes[0], true)
	game.session.body.lose_blood(40)
	assert_true(game.suspend())
	var saved: Session = Session.from_snapshot(store.read(Game.SLOT + "_suspend"))
	assert_eq(saved.body.blood, HeroBody.BLOOD_MAX)
	assert_eq(saved.place, "forest")
