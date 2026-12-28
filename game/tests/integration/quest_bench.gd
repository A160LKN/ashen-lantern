extends GutTest
## Shared steps for quest tests: enter a room, use a thing, talk, shut the lantern.

const FOLDER: String = "user://test_well"

var game: Game
var session: Session


func before_all() -> void:
	Controls.install()


func before_each() -> void:
	var settings: Settings = Settings.new(FOLDER.path_join("none.json"))
	settings.text_speed = "instant"
	session = Session.new_journey(3)
	game = Game.new(session, SaveStore.new(FOLDER), settings)
	get_tree().root.add_child(game)
	await wait_process_frames(2)


func after_each() -> void:
	game.free()


func _enter(room: String) -> void:
	game.world.enter(room, Vector2.ZERO)
	game._enter_room()


func _use(thing: String) -> void:
	assert_true(game.world.things().has(thing), thing + " is here")
	game.world.hero_at = RoomMap.center(Exploration._cell(game.world.things()[thing]["at"]))
	assert_eq(game.world.nearby(), thing)
	game._interact()


func _shutter(closed: bool) -> void:
	session.lantern.set_state(Lantern.State.SHUTTERED if closed else Lantern.State.LOW)
	await wait_physics_frames(3)


func _talk(thing: String, picks: Array[String] = []) -> void:
	_use(thing)
	assert_eq(game.mode, Game.Mode.DIALOGUE)
	var runner: DialogueRunner = (game.overlay as DialogueView).runner
	while runner.step != DialogueRunner.Step.END:
		if runner.step == DialogueRunner.Step.LINE:
			runner.advance()
			continue
		var keys: Array = runner.choices.map(func(item: Dictionary) -> String: return item["key"])
		var wanted: String = picks.pop_front() if picks.size() > 0 else ""
		assert_has(keys, wanted)
		if not wanted in keys:
			break
		runner.choose(keys.find(wanted))
	game._end_dialogue()
