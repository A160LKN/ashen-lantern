extends GutTest

var session: Session
var world: Exploration


func before_each() -> void:
	session = Session.new_journey(1)
	world = Exploration.new(session, ContentLoader.rooms())


## BUG-007 of the old game: loot inside walls. Also: every place can be walked to.
func test_rooms_have_no_walls_under_things_and_everything_is_reachable() -> void:
	var rooms: Dictionary = ContentLoader.rooms()
	for id: String in rooms:
		var map: RoomMap = RoomMap.new(rooms[id]["rows"])
		assert_eq(map.size, Vector2i(20, 11), id)
		for row: String in rooms[id]["rows"]:
			assert_eq(row.length(), 20, id)
		var start: Vector2i = Exploration._cell(rooms[id]["start"])
		var points: Array = [rooms[id]["start"]]
		for way: Dictionary in rooms[id]["exits"]:
			points.append(way["at"])
			var other: RoomMap = RoomMap.new(rooms[way["to"]]["rows"])
			assert_true(other.walkable(Exploration._cell(way["arrive"])), "%s to %s" % [id, way["to"]])
			assert_true(rooms[way["to"]]["exits"].any(func(back: Dictionary) -> bool: return back["to"] == id), "a way back from " + way["to"])
			assert_false(rooms[way["to"]]["exits"].any(func(back: Dictionary) -> bool: return back["at"] == way["arrive"]), "arrival is not an exit")
		for thing: String in rooms[id]["things"]:
			points.append(rooms[id]["things"][thing]["at"])
			points.append_array(rooms[id]["things"][thing].get("patrol", []))
			if rooms[id]["things"][thing]["type"] == "way":
				var target: Dictionary = rooms[rooms[id]["things"][thing]["to"]]
				assert_true(RoomMap.new(target["rows"]).walkable(Exploration._cell(rooms[id]["things"][thing]["arrive"])), thing)
				var open_way: Callable = func(back: Dictionary) -> bool: return back["type"] == "way" and not back.has("when") and not back.has("testimony") and not back.has("light")
				assert_true(target["exits"].size() > 0 or (target["things"] as Dictionary).values().any(open_way), "always a way out of the room behind " + thing)
			assert_eq(Condition.problems(rooms[id]["things"][thing].get("when", ""), session.facts).size(), 0, thing)
		for point: Array in points:
			var cell: Vector2i = Exploration._cell(point)
			assert_true(map.walkable(cell) and (cell == start or not map.path(start, cell).is_empty()), "%s %s" % [id, point])


func test_every_room_has_a_fresh_picture() -> void:
	var stamps: Dictionary = ContentLoader.read_json(RoomArt.STAMPS)
	var rooms: Dictionary = ContentLoader.rooms()
	for id: String in rooms:
		if rooms[id].has("picture"):
			assert_eq(rooms[id]["rows"], rooms[rooms[id]["picture"]]["rows"], id + " is drawn as another room")
			continue
		assert_not_null(RoomArt.color(id), id)
		assert_eq(stamps.get(id, ""), RoomArt.stamp(rooms[id]), id + ": run tools/art/paint_rooms.gd")


func test_low_frame_rate_does_not_pass_through_walls() -> void:
	var map: RoomMap = RoomMap.new(["#####", "#.#.#", "#####"])
	var at: Vector2 = map.slide(RoomMap.center(Vector2i(1, 1)), Vector2(300, 0))
	assert_lt(at.x, 64.0)


func test_senses_noise_light_and_walls() -> void:
	var map: RoomMap = RoomMap.new(["....................", "..........#.........", "...................."])
	var lantern: Lantern = Lantern.new()
	var eye: Vector2 = RoomMap.center(Vector2i(0, 0))
	var far: Vector2 = RoomMap.center(Vector2i(12, 0))
	lantern.set_state(Lantern.State.LOW)
	assert_false(EnemySenses.notices(map, eye, Vector2.RIGHT, far, lantern, 0.0))
	lantern.set_state(Lantern.State.OPEN)
	assert_true(EnemySenses.notices(map, eye, Vector2.LEFT, far, lantern, 0.0), "open light is seen even from behind")
	lantern.set_state(Lantern.State.SHUTTERED)
	var near: Vector2 = RoomMap.center(Vector2i(4, 0))
	assert_false(EnemySenses.notices(map, eye, Vector2.RIGHT, near, lantern, 1.0), "a shuttered sneak passes")
	assert_true(EnemySenses.notices(map, eye, Vector2.LEFT, near, lantern, 4.0), "steps are heard")
	var blocked: RoomMap = RoomMap.new(["..#.."])
	assert_false(EnemySenses.notices(blocked, RoomMap.center(Vector2i(0, 0)), Vector2.RIGHT, RoomMap.center(Vector2i(4, 0)), lantern, 4.0))


func test_senses_go_through_all_states_and_calm_down() -> void:
	var senses: EnemySenses = EnemySenses.new()
	senses.update(0.1, true, Vector2.ONE)
	assert_eq(senses.state, EnemySenses.State.ALERT)
	senses.update(1.6, true, Vector2.ONE)
	assert_eq(senses.state, EnemySenses.State.CHASE)
	senses.update(2.1, false, Vector2.ZERO)
	assert_eq(senses.state, EnemySenses.State.SEARCH)
	assert_eq(senses.last_known, Vector2.ONE)
	senses.update(20.1, false, Vector2.ZERO)
	assert_eq(senses.state, EnemySenses.State.CALM)


func test_a_loud_visitor_is_caught() -> void:
	world.enter("forest", RoomMap.center(Vector2i(2, 5)))
	session.lantern.set_state(Lantern.State.OPEN)
	var result: Exploration.Happening = Exploration.Happening.NONE
	for i: int in 1200:
		result = world.step(1.0 / 60.0, Vector2.ZERO, false, false)
		if result != Exploration.Happening.NONE:
			break
	assert_eq(result, Exploration.Happening.FIGHT)
	assert_eq(world.caught_by.enemy, "ember_dog")


func test_marta_shows_the_hatch_only_while_her_light_burns() -> void:
	world.enter("collier_hut", RoomMap.center(Vector2i(9, 6)))
	assert_false(world.things().has("hatch"))
	session.register.take("marta_fell", ["marta_fell"] as Array[String])
	assert_true(session.burn_name("marta_fell"))
	assert_true(world.things().has("hatch"))
	world.step(91.0, Vector2.ZERO, false, false)
	assert_false(world.things().has("hatch"))
	assert_false(world.things().has("marta"))


func test_enemy_leavings_wait_in_the_world_after_a_reload() -> void:
	session.facts.write(&"room.forest.dog", 1, "fight")
	var again: Exploration = Exploration.new(Session.from_snapshot(JSON.parse_string(JSON.stringify(session.snapshot(), "", true, true))), ContentLoader.rooms())
	again.enter("forest", RoomMap.center(Vector2i(2, 5)))
	assert_true(again.things().has("dog_fat"))
	assert_eq(again.foes.size(), 0)


func test_ambush_gives_a_second_minor_action_and_being_caught_costs_a_blow() -> void:
	var fight: Combat = session.begin_fight(ContentLoader.enemies().spawn("bone_guard"))
	fight.open_with_ambush()
	assert_true(fight.set_light(Lantern.State.OPEN))
	assert_true(fight.step_back())
	assert_false(fight.can_minor())
	var caught: Combat = session.begin_fight(ContentLoader.enemies().spawn("bone_guard"))
	assert_gt(caught.open_caught().size(), 0)
	assert_eq(caught.outcome, Combat.Outcome.RUNNING)
