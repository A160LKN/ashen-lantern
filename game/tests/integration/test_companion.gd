extends "res://tests/integration/quest_bench.gd"
## Hald: joins on one condition, follows, stands in front of her, and leaves over his captain.


func _join() -> void:
	session.facts.write(&"room.crypt_threshold.guard", 1, "test")
	_enter("crypt_threshold")
	_talk("hald", ["dlg.hald.ask_count", "dlg.hald.ask_come", "dlg.hald.promise"])


func test_he_joins_follows_and_can_be_sent_back() -> void:
	_join()
	assert_eq(session.companion(), "hald")
	assert_false(game.world.things().has("hald"), "not in two places")
	for i: int in 60:
		game.world.step(0.05, Vector2.LEFT, false, false)
	assert_almost_eq(game.world.ally_at.distance_to(game.world.hero_at), Exploration.ALLY_BEHIND, 6.0)
	assert_true(game.world.map.walkable(RoomMap.cell_at(game.world.ally_at)))
	assert_eq(Session.from_snapshot(JSON.parse_string(JSON.stringify(session.snapshot()))).companion(), "hald", "saved")
	game._on_status_choice("talk:hald")
	var runner: DialogueRunner = (game.overlay as DialogueView).runner
	while runner.step == DialogueRunner.Step.LINE:
		runner.advance()
	var keys: Array = runner.choices.map(func(item: Dictionary) -> String: return item["key"])
	runner.choose(keys.find("dlg.hald.send_back"))
	game._end_dialogue()
	assert_eq(session.companion(), "")
	assert_true(game.world.things().has("hald"), "back at his post")


func test_he_leaves_when_his_captain_is_burned() -> void:
	_join()
	session.register.take("captain_rott", ["captain_rott"] as Array[String])
	game._on_status_choice("burn:captain_rott")
	game._on_status_choice("burn_now:captain_rott")
	assert_eq(session.companion(), "")
	assert_true(session.facts.read(&"hald.left"))
	assert_false(game.world.things().has("hald"), "gone for good")


func test_burning_a_stranger_does_not_drive_him_away() -> void:
	_join()
	session.register.take("garet_coal", ["garet_coal"] as Array[String])
	session.burn_name("garet_coal")
	assert_eq(session.companion(), "hald")


func test_he_takes_the_blow_he_is_asked_to_take() -> void:
	_join()
	var asked: int = 0
	for run: int in 20:
		session.random = RandomStreams.new(run)
		session.body.blood = HeroBody.BLOOD_MAX
		session.sleep()
		var fight: Combat = session.begin_fight(ContentLoader.enemies().spawn("ember_dog"))
		assert_eq(fight.ally_strength, CombatRules.ALLY_STRENGTH)
		assert_true(fight.call_ally())
		assert_false(fight.can_call_ally(), "asked already")
		var blood: int = fight.hero.blood
		var kinds: Array = fight.brace().map(func(event: CombatEvent) -> CombatEvent.Kind: return event.kind)
		if CombatEvent.Kind.ALLY_HIT in kinds:
			asked += 1
			assert_eq(fight.hero.blood, blood, "she loses nothing")
			assert_lt(fight.ally_strength, CombatRules.ALLY_STRENGTH)
		if fight.outcome == Combat.Outcome.RUNNING:
			assert_true(fight.can_minor())
			assert_false(fight.can_call_ally(), "once a fight")
	assert_gt(asked, 5)


func test_worn_out_he_rests_until_she_sleeps() -> void:
	_join()
	var fight: Combat = session.begin_fight(ContentLoader.enemies().spawn("ember_dog"))
	fight.ally_strength = 0
	assert_false(fight.can_call_ally())
	session.end_fight(fight)
	assert_eq(session.begin_fight(ContentLoader.enemies().spawn("ember_dog")).ally, "")
	session.sleep()
	assert_eq(session.begin_fight(ContentLoader.enemies().spawn("ember_dog")).ally, "hald")


func test_his_strength_carries_over_until_she_sleeps() -> void:
	_join()
	var fight: Combat = session.begin_fight(ContentLoader.enemies().spawn("ember_dog"))
	fight.ally_strength = 25
	session.end_fight(fight)
	var saved: Session = Session.from_snapshot(JSON.parse_string(JSON.stringify(session.snapshot())))
	assert_eq(saved.begin_fight(ContentLoader.enemies().spawn("ember_dog")).ally_strength, 25)
	session.sleep()
	assert_eq(session.begin_fight(ContentLoader.enemies().spawn("ember_dog")).ally_strength, CombatRules.ALLY_STRENGTH)


func test_heavy_work_costs_half_with_him() -> void:
	assert_eq(session.effort(40.0), 40.0)
	_join()
	assert_eq(session.effort(40.0), 20.0)
