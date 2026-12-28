extends GutTest
## "Whose Well": every outcome, the light rule at the bottom, and no dead ends.

const FOLDER: String = "user://test_well"

var game: Game
var session: Session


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


func _learn_about_lars() -> void:
	_enter("well_yard")
	_talk("pim", ["dlg.pim.ask_quiet", "dlg.pim.ashes"])
	_talk("bram", ["dlg.bram.quiet_one", "dlg.bram.think"])
	assert_eq(session.quests.stage("whose_well"), "brother")


func test_a_rope_and_a_look_are_enough_to_go_down_and_up() -> void:
	_enter("well_yard")
	assert_false(game.world.things().has("descent"))
	_use("grate")
	assert_eq(game.mode, Game.Mode.PANEL)
	game._close_panel()
	assert_false(game.world.things().has("descent"), "five fathoms need a rope")
	_enter("forest")
	_use("rope")
	_enter("well_yard")
	var vigour: float = session.survival.vigour
	_use("descent")
	assert_eq(session.place, "well_bottom")
	assert_lt(session.survival.vigour, vigour)
	_use("climb")
	assert_eq(session.place, "well_yard")


func test_marta_remembers_a_ladder() -> void:
	session.register.take("marta_fell", ["marta_fell"] as Array[String])
	_enter("well_yard")
	assert_false(game.world.things().has("ladder"))
	session.burn_name("marta_fell")
	_use("ladder")
	assert_eq(session.place, "well_bottom")


func test_light_makes_him_an_enemy_and_darkness_lets_him_speak() -> void:
	_enter("well_bottom")
	await _shutter(false)
	assert_eq(game.world.foes.size(), 1)
	assert_false(game.world.things().has("lars"))
	assert_false(game.world.things().has("scratches"))
	await _shutter(true)
	assert_eq(game.world.foes.size(), 0)
	assert_true(game.world.things().has("scratches"))
	_talk("lars", ["dlg.lars.wait"])
	assert_true(session.facts.read(&"lars.met"))


func test_going_down_together_brings_him_home() -> void:
	_learn_about_lars()
	_talk("bram", ["dlg.bram.go_together"])
	assert_eq(session.quests.stage("whose_well"), "descent")
	assert_false(game.world.things().has("bram"))
	_use("descent")
	await _shutter(false)
	assert_eq(game.world.foes.size(), 0, "beside his brother he does not attack")
	await _shutter(true)
	_talk("bram_below")
	_talk("lars")
	assert_eq(session.quests.outcome("whose_well"), "together")
	_use("climb")
	_talk("lars_home")
	_talk("bram")


func test_telling_everyone_empties_the_well() -> void:
	_learn_about_lars()
	_talk("bram", ["dlg.bram.tell_all", "dlg.bram.tell_anyway"])
	assert_eq(session.quests.outcome("whose_well"), "exposed")
	assert_false(game.world.things().has("bram"))
	_enter("well_bottom")
	await _shutter(true)
	assert_false(game.world.things().has("lars"))


func test_silence_is_paid_for_in_oil() -> void:
	_learn_about_lars()
	_talk("bram", ["dlg.bram.say_nothing"])
	assert_eq(session.quests.outcome("whose_well"), "silent")
	var oil: int = session.bag.count("oil_flask")
	_use("thanks")
	assert_eq(session.bag.count("oil_flask"), oil + 2)


func test_killing_him_is_remembered_by_his_brother() -> void:
	_enter("well_bottom")
	await _shutter(false)
	game._start_fight(game.world.foes[0], true)
	game.fight.outcome = Combat.Outcome.WON
	game._end_fight()
	assert_eq(session.quests.outcome("whose_well"), "killed")
	await _shutter(true)
	assert_false(game.world.things().has("lars"))
	_enter("well_yard")
	_talk("bram", ["dlg.bram.confess"])
	_talk("bram")


func test_left_alone_the_grate_is_lifted_from_inside() -> void:
	session.facts.write(&"clock", 7, "test")
	session.quests.refresh()
	assert_eq(session.quests.outcome("whose_well"), "ignored")
	_enter("well_yard")
	assert_false(game.world.things().has("bram"))
	assert_eq(game.world.foes.size(), 1)
	assert_true(game.world.things().has("descent"))
