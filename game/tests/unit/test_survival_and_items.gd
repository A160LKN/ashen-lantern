extends GutTest

var session: Session


func before_each() -> void:
	session = Session.new_journey(3)


func test_darkness_costs_mind_and_light_does_not() -> void:
	session.survival.advance(600.0, true, false)
	assert_almost_eq(session.survival.mind, 100.0, 0.01)
	session.survival.advance(600.0, false, false)
	assert_almost_eq(session.survival.mind, 90.0, 0.01)
	assert_almost_eq(session.survival.hunger, 80.0, 0.01)


func test_fear_passes_but_shaken_mind_stays() -> void:
	session.survival.mind = 50.0
	session.survival.fear = 40.0
	assert_eq(session.survival.perception(), Survival.Perception.LOST)
	session.survival.advance(30.0, true, false)
	assert_eq(session.survival.perception(), Survival.Perception.SOUNDS)


func test_vigour_cap_falls_without_sleep_and_returns() -> void:
	for i: int in 3:
		session.end_sortie()
	assert_almost_eq(session.survival.vigour_cap(), 70.0, 0.01)
	session.survival.sleep()
	assert_almost_eq(session.survival.vigour, 100.0, 0.01)


func test_neglected_heavy_wound_infects_then_scars() -> void:
	session.body.wounds[&"left_leg"] = HeroBody.Wound.HEAVY
	assert_eq(session.end_sortie().size(), 0)
	assert_true(session.survival.infected)
	assert_eq(session.end_sortie(), [&"left_leg"] as Array[StringName])
	assert_true(session.body.scars.has(&"left_leg"))


func test_infection_alone_never_kills() -> void:
	session.survival.infected = true
	session.body.blood = 4
	session.end_sortie()
	assert_eq(session.body.blood, 1)


func test_splint_treats_and_useless_items_are_not_spent() -> void:
	session.bag.add("splint")
	assert_false(session.use_item("splint", &"left_arm"))
	assert_eq(session.bag.count("splint"), 1)
	session.body.wounds[&"left_arm"] = HeroBody.Wound.HEAVY
	assert_true(session.use_item("splint", &"left_arm"))
	assert_eq(session.bag.count("splint"), 0)
	assert_false(session.use_item("scribe_knife"))


func test_full_bag_returns_what_did_not_fit() -> void:
	var bag: Inventory = Inventory.new(ContentLoader.items())
	assert_eq(bag.add("stew", 20), 4)
	assert_eq(bag.count("stew"), 16)
	assert_eq(bag.add("no_such_item", 2), 2)
	assert_eq(bag.load_level(), Inventory.Load.OVERLOADED)


func test_crafting_known_unknown_and_forgotten() -> void:
	session.bag.add("resin", 4)
	session.bag.add("charcoal", 4)
	assert_eq(session.crafting.craft({"resin": 1, "charcoal": 2}, session.bag), "tar")
	assert_eq(session.crafting.craft({"resin": 1, "charcoal": 1}, session.bag), "strange_paste")
	session.facts.write(&"forgotten.marta_fell", true, "test")
	assert_ne(session.crafting.result_of({"resin": 1, "charcoal": 2}), "tar")
	assert_eq(session.crafting.craft({"moss": 2}, session.bag), "")


func test_essentials_never_depend_on_a_person() -> void:
	for id: String in ["bandage", "oil_flask", "stew"]:
		assert_false(ContentLoader.recipes()[id].has("when"), id)


func test_items_used_in_a_fight_leave_the_bag() -> void:
	session.survival.vigour = 60.0
	var fight: Combat = session.begin_fight(ContentLoader.enemies().spawn("hushed"))
	assert_eq(session.body.stamina, 6)
	fight.use_item("bandage")
	session.end_fight(fight)
	assert_eq(session.bag.count("bandage"), 1)
	assert_eq(session.bag.count("oil_flask"), 1)
