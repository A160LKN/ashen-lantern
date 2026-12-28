extends GutTest

const Kind = CombatEvent.Kind

var catalog: EnemyCatalog
var hero: HeroBody
var lantern: Lantern


func before_each() -> void:
	catalog = ContentLoader.enemies()
	hero = HeroBody.new()
	lantern = Lantern.new()


func _fight(id: String, run_seed: int = 1, count: int = 1) -> Combat:
	return Combat.new(hero, lantern, catalog.spawn(id, count), RandomStreams.new(run_seed))


func _kinds(events: Array[CombatEvent]) -> Array[CombatEvent.Kind]:
	var out: Array[CombatEvent.Kind] = []
	for event: CombatEvent in events:
		out.append(event.kind)
	return out


func test_same_seed_and_commands_give_the_same_fight() -> void:
	var logs: PackedStringArray = []
	for attempt: int in 2:
		before_each()
		var fight: Combat = _fight("bone_guard", 77)
		var text: String = ""
		while fight.outcome == Combat.Outcome.RUNNING:
			var events: Array[CombatEvent] = fight.strike(0, &"torso")
			for event: CombatEvent in events if not events.is_empty() else fight.brace():
				text += str(event) + "\n"
		logs.append(text)
	assert_eq(logs[0], logs[1])
	assert_true(logs[0].contains("FINISHED"))


func test_light_decides_how_much_is_known() -> void:
	var fight: Combat = _fight("bone_guard")
	lantern.set_state(Lantern.State.SHUTTERED)
	assert_false(fight.read()[0].has("action"))
	lantern.set_state(Lantern.State.LOW)
	assert_true(fight.read()[0].has("action"))
	assert_false(fight.read()[0].has("target"))
	lantern.set_state(Lantern.State.OPEN)
	assert_true(fight.read()[0].has("target"))


## Fairness contract, rule 1: a round of warning, readable in low light even with a head wound.
func test_every_maiming_blow_is_warned_a_round_before() -> void:
	for id: String in catalog.ids():
		for run_seed: int in 40:
			before_each()
			hero.wounds[&"head"] = HeroBody.Wound.HEAVY
			var fight: Combat = _fight(id, run_seed)
			var warned: bool = false
			while fight.outcome == Combat.Outcome.RUNNING and fight.round_number < 12:
				var view: Dictionary = fight.read()[0]
				if view["maiming_now"] and not warned:
					fail_test("%s seed %d: no warning" % [id, run_seed])
					return
				warned = view["warning"]
				hero.blood = 100
				lantern.fuel = 100.0
				if fight.strike(0, fight.enemies[0].open_parts()[0]).is_empty():
					fight.brace()
				if lantern.state != Lantern.State.LOW:
					lantern.set_state(Lantern.State.LOW)
	pass_test("all maiming blows were announced")


func test_shown_chance_matches_the_dice() -> void:
	var hits: int = 0
	var shown: float = 0.0
	var tries: int = 3000
	for run_seed: int in tries:
		var fight: Combat = Combat.new(HeroBody.new(), Lantern.new(), catalog.spawn("bone_guard"), RandomStreams.new(run_seed))
		shown = fight.strike_chance(0, &"head")
		hits += int(Kind.HERO_HIT in _kinds(fight.strike(0, &"head")))
	assert_almost_eq(float(hits) / tries, shown, 0.03)


func test_losing_the_sword_arm_removes_its_blows() -> void:
	var fight: Combat = _fight("bone_guard")
	fight.enemies[0].damage_part(&"sword_arm", 100.0)
	for i: int in 8:
		hero.blood = 100
		for event: CombatEvent in fight.brace():
			if event.kind == Kind.ENEMY_HIT:
				assert_eq(event.detail, "shove")


func test_guarding_the_right_part_keeps_a_quarter() -> void:
	lantern.set_state(Lantern.State.OPEN)
	for run_seed: int in 60:
		var fight: Combat = _fight("bone_guard", run_seed)
		var view: Dictionary = fight.read()[0]
		for event: CombatEvent in fight.guard(view["target"]):
			if event.kind == Kind.ENEMY_HIT:
				assert_between(event.amount, floori(view["damage"] * 0.85 * 0.25), ceili(view["damage"] * 1.15 * 0.25))
				return
	fail_test("the guard never landed a blow")


func test_a_limb_is_lost_only_to_a_warned_blow_on_a_heavy_wound() -> void:
	assert_eq(hero.wound_from(&"left_leg", 90, true), HeroBody.Wound.HEAVY)
	assert_eq(hero.wound_from(&"left_leg", 90, false), HeroBody.Wound.HEAVY)
	assert_eq(hero.wound_from(&"left_leg", 20, true), HeroBody.Wound.LOST)
	hero.wounds[&"head"] = HeroBody.Wound.HEAVY
	assert_eq(hero.wound_from(&"head", 90, true), HeroBody.Wound.HEAVY)


func test_a_known_name_ends_the_fight_without_killing() -> void:
	var fight: Combat = _fight("bone_guard")
	assert_false(fight.say_name(0), "the name has to be learned first")
	assert_true(fight.can_minor(), "a refused action costs nothing")
	fight.known.append("name.bone_guard")
	assert_true(fight.say_name(0))
	assert_eq(fight.outcome, Combat.Outcome.SPARED)
	assert_true(fight.strike(0, &"torso").is_empty())


func test_flee_price_is_shown_and_exact() -> void:
	var fight: Combat = _fight("ember_dog")
	var cost: int = fight.flee_cost()
	fight.flee()
	assert_eq(hero.blood, 100 - cost)
	assert_eq(fight.outcome, Combat.Outcome.FLED)


func test_two_crippled_legs_forbid_fleeing() -> void:
	var fight: Combat = _fight("ember_dog")
	hero.wounds[&"left_leg"] = HeroBody.Wound.HEAVY
	hero.wounds[&"right_leg"] = HeroBody.Wound.HEAVY
	assert_eq(fight.flee_cost(), -1)
	assert_true(fight.flee().is_empty())
	assert_eq(fight.outcome, Combat.Outcome.RUNNING)


func test_only_one_minor_action_per_round() -> void:
	var fight: Combat = _fight("bone_guard")
	assert_true(fight.set_light(Lantern.State.OPEN))
	assert_false(fight.set_light(Lantern.State.LOW))
	fight.brace()
	assert_true(fight.set_light(Lantern.State.LOW))


func test_flare_costs_fuel_and_stuns_only_those_who_fear_it() -> void:
	var dog: Combat = _fight("ember_dog")
	assert_true(dog.flare())
	assert_almost_eq(lantern.fuel, 70.0, 0.01)
	assert_has(_kinds(dog.brace()), Kind.ENEMY_IDLE)
	assert_false(dog.flare(), "once per fight")
	lantern = Lantern.new()
	var guard: Combat = _fight("bone_guard")
	guard.flare()
	assert_does_not_have(_kinds(guard.brace()), Kind.ENEMY_IDLE)


func test_no_fuel_means_darkness_not_negative_fuel() -> void:
	lantern.fuel = 2.0
	lantern.set_state(Lantern.State.OPEN)
	_fight("bone_guard").brace()
	assert_eq(lantern.fuel, 0.0)
	assert_eq(lantern.state, Lantern.State.SHUTTERED)


func test_tired_heroine_cannot_strike_but_can_defend() -> void:
	var fight: Combat = _fight("bone_guard")
	hero.stamina = 0
	assert_true(fight.strike(0, &"torso").is_empty())
	assert_false(fight.brace().is_empty())


func test_dead_heroine_gets_no_more_events() -> void:
	hero.blood = 1
	var fight: Combat = _fight("hushed", 3, 3)
	while fight.outcome == Combat.Outcome.RUNNING:
		fight.brace()
	assert_eq(fight.outcome, Combat.Outcome.DEAD)
	assert_true(fight.brace().is_empty())
