extends "res://tests/integration/quest_bench.gd"
## Vedan, the mine and the threshold of the crypt: both ways through each of them.


func _finish_fight(outcome: Combat.Outcome) -> void:
	game.fight.outcome = outcome
	game._end_fight()


func _meet(thing: String) -> void:
	for foe: Exploration.Foe in game.world.foes:
		if foe.thing == thing:
			game._start_fight(foe, false)
			return
	fail_test("no " + thing)


func test_vedan_lies_about_the_bed_and_the_quest_begins() -> void:
	_enter("keeper_house")
	_talk("vedan", ["dlg.vedan.ask_lantern", "dlg.vedan.refuse", "dlg.vedan.ask_hands", "dlg.vedan.ask_before", "dlg.vedan.eat", "dlg.vedan.leave"])
	assert_true(session.facts.read(&"vedan.knows_refusal"))
	assert_eq(session.quests.stage("first_name"), "fuel")


func test_burning_garet_opens_the_real_entrance_and_wipes_his_kiln() -> void:
	_enter("kilns")
	assert_true(game.world.things().has("names"))
	assert_false(game.world.things().has("real_entrance"))
	_use("garet")
	session.burn_name("garet_coal")
	assert_true(game.world.things().has("real_entrance"))
	assert_true(game.world.things().has("no_names"), "his name is gone from the stone")
	session.quests.refresh()
	assert_eq(session.quests.outcome("first_name"), "burned")


func test_the_mine_opens_without_burning_anyone() -> void:
	_enter("kilns")
	_use("front")
	game._close_panel()
	var before: float = session.survival.vigour
	_use("dug")
	assert_eq(session.place, "mine_drift")
	assert_lt(session.survival.vigour, before)
	_use("out")
	assert_true(game.world.things().has("cleared"), "she digs only once")


func test_the_cradle_is_found_in_the_dark_and_ends_it_quietly() -> void:
	_enter("mine_drift")
	assert_false(game.world.things().has("cradle"))
	await _shutter(true)
	assert_true(game.world.foes.is_empty(), "blight comes to the light")
	_use("cradle")
	game._close_panel()
	_enter("mine_nest")
	_meet("mother")
	assert_has(game.fight.known, "secret.blight_mother_child")
	_finish_fight(Combat.Outcome.SPARED)
	assert_eq(session.quests.outcome("warm_shaft"), "quieted")


func test_the_mother_can_be_killed() -> void:
	_enter("mine_nest")
	_meet("mother")
	assert_does_not_have(game.fight.known, "secret.blight_mother_child")
	_finish_fight(Combat.Outcome.WON)
	assert_eq(session.quests.outcome("warm_shaft"), "killed")


func test_hald_comes_after_the_sentry() -> void:
	_enter("crypt_threshold")
	assert_false(game.world.things().has("hald"))
	assert_true(game.world.things().has("statues_lit"))
	await _shutter(true)
	assert_true(game.world.things().has("statues_dark"))
	_use("plate")
	game._close_panel()
	_meet("guard")
	assert_has(game.fight.known, "name.bone_guard")
	_finish_fight(Combat.Outcome.SPARED)
	_talk("hald", ["dlg.hald.ask_count", "dlg.hald.ask_door", "dlg.hald.leave"])
	assert_true(session.facts.read(&"hald.told_door"))
	assert_eq(session.quests.outcome("first_name"), "dark")
