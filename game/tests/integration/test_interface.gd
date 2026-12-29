extends GutTest
## What the owner asked for after looking at the screens: readable text, the name next to its speaker, a real needle.


func _labels(node: Node, out: Array[Control]) -> Array[Control]:
	if node is Label or node is Button:
		out.append(node)
	for child: Node in node.get_children():
		_labels(child, out)
	return out


func test_no_text_is_smaller_than_the_brief_allows() -> void:
	assert_gte(UiKit.MIN_TEXT, 24)
	var panel: PanelView = PanelView.new()
	add_child_autofree(panel)
	panel.display("a", "b", [{"id": "x", "text": "x"}] as Array[Dictionary])
	for text: Control in _labels(panel, []):
		assert_gte(text.get_theme_font_size("font_size"), 24, text.get_class())


func test_the_needle_stays_loaded_between_frames() -> void:
	var list: MenuList = MenuList.new()
	add_child_autofree(list)
	assert_eq(list._needle.get_size(), Vector2(36, 12))
	assert_gt(list._needle.get_reference_count(), 0)


func test_the_fight_is_readable_too() -> void:
	var catalog: EnemyCatalog = ContentLoader.enemies()
	var fight: Combat = Combat.new(HeroBody.new(), Lantern.new(), catalog.spawn("ember_dog"), RandomStreams.new(5))
	var view: CombatView = CombatView.new(fight, [] as Array[CombatEvent])
	add_child_autofree(view)
	for text: Control in _labels(view, []):
		assert_gte(text.get_theme_font_size("font_size"), 24, text.get_class())


func test_the_name_stands_on_the_side_of_the_speaker() -> void:
	var facts: WorldFacts = Session.new(1).facts
	var view: DialogueView = DialogueView.new(DialogueRunner.new(ContentLoader.dialogue("vedan"), facts, "test"), "vedan", 0.0)
	add_child_autofree(view)
	view._light_speaker("vedan")
	assert_eq(view._name_plate.anchor_left, 1.0)
	view._light_speaker("ishtra")
	assert_eq(view._name_plate.anchor_left, 0.0)


## A mood that has no picture would silently show the calm one.
func test_every_mood_in_the_talks_has_its_silhouette() -> void:
	var pattern: RegEx = RegEx.create_from_string("(?m)^\\s*(\\w+) \\[(\\w+)\\]")
	for file: String in DirAccess.get_files_at("res://content/dialogue"):
		for found: RegExMatch in pattern.search_all(FileAccess.get_file_as_string("res://content/dialogue/" + file)):
			var path: String = "res://art/portraits/%s_%s.png" % [found.get_string(1), found.get_string(2)]
			assert_true(ResourceLoader.exists(path), path)


func test_the_painted_dog_shows_every_part_it_can_lose() -> void:
	for id: String in FightStage.FOES:
		var foe: EnemyState = ContentLoader.enemies().spawn(id)[0]
		for part: StringName in foe.integrity:
			assert_has(FightStage.FOES[id]["parts"], part)
			assert_eq(FightStage.state_of(foe, part), 0)
			foe.integrity[part] *= 0.6
			assert_eq(FightStage.state_of(foe, part), 1)
			foe.integrity[part] *= 0.5
			assert_eq(FightStage.state_of(foe, part), 2)
			foe.integrity[part] = 0.0
			assert_eq(FightStage.state_of(foe, part), 3)
		assert_true(ResourceLoader.exists(FightStage.FOLDER + id + "_m.png"))


func test_every_room_and_everything_in_it_is_painted() -> void:
	var rooms: Dictionary = ContentLoader.rooms()
	for id: String in rooms:
		assert_true(RoomArt.is_finished(rooms[id].get("picture", id)), id)
		for thing_id: String in rooms[id]["things"]:
			var thing: Dictionary = rooms[id]["things"][thing_id]
			if thing["type"] == "npc":
				assert_true(Figure.exists(thing.get("figure", thing["dialogue"])), thing_id)
			elif thing["type"] != "foe":
				assert_true(ResourceLoader.exists(RoomArt.PROPS + str(thing.get("look", "?")) + "_n.png"), id + "/" + thing_id)
