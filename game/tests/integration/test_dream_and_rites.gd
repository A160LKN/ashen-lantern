extends "res://tests/integration/quest_bench.gd"
## The dream of the last supper and the three rites, through the same screens the player uses.


func _burn(id: String) -> void:
	session.register.take(id, [id] as Array[String])
	session.burn_name(id)


func _learn(rite: String) -> void:
	session.facts.write(StringName("rite." + rite), true, "test")


func _dream() -> void:
	_burn("marta_fell")
	game._open_refuge()
	game._on_refuge_choice("sleep")


func test_no_dream_while_she_is_remembered() -> void:
	game._open_refuge()
	game._on_refuge_choice("sleep")
	assert_eq(session.place, "keeper_house")


func test_the_dream_shows_the_truth_once_and_takes_its_price() -> void:
	_dream()
	assert_eq(session.place, "dream_supper")
	assert_eq(Session.from_snapshot(JSON.parse_string(JSON.stringify(session.snapshot()))).place, "dream_supper", "saved in the middle")
	_talk("mother", ["dlg.supper.ask"])
	var mind: float = session.survival.mind
	_use("door")
	assert_eq(session.place, "keeper_house")
	assert_almost_eq(session.survival.mind, mind - 10.0, 0.5)
	assert_eq(session.dream_waiting(), "", "only once")
	_enter("oska_house")
	_talk("oska", ["dlg.oska.someone_ate"])
	assert_eq(session.quests.outcome("two_plates"), "truth")


func test_staying_for_supper_comforts_and_slips_out_later() -> void:
	_dream()
	_talk("mother", ["dlg.supper.sit"])
	_use("door")
	assert_true(session.facts.read(&"dream.stayed"))
	assert_false(session.facts.read(&"dream.saw_quarrel"))
	session.facts.write(&"met.oska", true, "test")
	_enter("oska_house")
	_use("oska")
	var runner: DialogueRunner = (game.overlay as DialogueView).runner
	assert_eq(runner.key, "dlg.oska.slip")
	game._end_dialogue()


func test_the_companion_does_not_enter_the_dream() -> void:
	session.facts.write(&"hald.follows", true, "test")
	_dream()
	assert_eq(session.companion(), "")
	_use("door")
	assert_eq(session.companion(), "hald")


func test_rites_are_learned_from_people() -> void:
	session.facts.write(&"vedan.told_lantern", true, "test")
	session.register.take("garet_coal", ["garet_coal"] as Array[String])
	_talk("vedan", ["dlg.vedan.ask_trace", "dlg.vedan.ask_given", "dlg.vedan.leave"])
	session.facts.write(&"pim.quiet_one", true, "test")
	_enter("well_yard")
	_talk("pim", ["dlg.pim.ask_game"])
	for rite: String in Game.RITES:
		assert_true(session.knows_rite(rite), rite)


func test_reading_a_trace_spends_ash_and_draws_attention() -> void:
	_enter("collier_hut")
	session.bag.add("ash_handful", 2)
	assert_eq(session.read_trace(game.world.rooms["collier_hut"]), "", "not learned yet")
	_learn("read_trace")
	game._on_status_choice("rites")
	game._on_status_choice("rite:read_trace")
	assert_eq(game.mode, Game.Mode.PANEL)
	game._close_panel()
	assert_eq(session.bag.count("ash_handful"), 1)
	assert_eq(session.facts.read(&"below.attention"), 1)
	assert_true(session.facts.read(&"known.name.faceless_collier"))
	assert_eq(session.read_trace(game.world.rooms["collier_hut"]), "", "a place speaks once")
	assert_eq(session.bag.count("ash_handful"), 1, "and nothing is spent")


func test_closed_eyes_hide_her_until_light_or_a_minute() -> void:
	_learn("close_eyes")
	session.bag.add("salt", 2)
	_enter("forest")
	assert_false(session.close_eyes(true), "not in the light")
	session.lantern.set_state(Lantern.State.SHUTTERED)
	assert_true(session.close_eyes(game.world.is_lit()))
	var foe: Exploration.Foe = game.world.foes[0]
	game.world.hero_at = foe.at + Vector2(30, 0)
	for i: int in 40:
		assert_eq(game.world.step(0.1, Vector2.ZERO, false, false), Exploration.Happening.NONE)
	assert_eq(foe.senses.state, EnemySenses.State.CALM)
	game.world.foes.clear()
	session.lantern.set_state(Lantern.State.LOW)
	assert_eq(game.world.step(0.1, Vector2.ZERO, false, false), Exploration.Happening.EYES_OPEN)
	assert_eq(session.rites.noise_factor(), Rites.WATCHED_NOISE)
	for i: int in 61:
		session.rites.advance(1.0, true)
	assert_eq(session.rites.noise_factor(), 1.0)


func test_a_given_name_ends_the_fight_and_cannot_be_buried() -> void:
	session.register.take("garet_coal", ["garet_coal"] as Array[String])
	assert_eq(session.begin_fight(ContentLoader.enemies().spawn("faceless_collier")).names.size(), 0, "not learned yet")
	_learn("name_nameless")
	assert_false(session.begin_fight(ContentLoader.enemies().spawn("ember_dog")).can_give_name(0), "a dog is not a person")
	var fight: Combat = session.begin_fight(ContentLoader.enemies().spawn("faceless_collier"))
	assert_gt(fight.give_name(0, "garet_coal").size(), 0)
	assert_eq(fight.outcome, Combat.Outcome.SPARED)
	session.end_fight(fight)
	assert_eq(session.register.fate("garet_coal"), AshRegister.Fate.GIVEN)
	assert_false(session.register.bury("garet_coal"))
	assert_false(session.burn_name("garet_coal"))
	assert_false(session.facts.read(&"forgotten.garet_coal"), "given is not forgotten")


func test_a_save_from_before_the_rites_still_opens() -> void:
	var old: Dictionary = JSON.parse_string(JSON.stringify(session.snapshot()))
	old.erase("rites")
	assert_not_null(Session.from_snapshot(old))
