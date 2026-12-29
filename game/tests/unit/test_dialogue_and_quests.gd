extends GutTest

const WALKS: int = 300

var facts: WorldFacts


func before_each() -> void:
	facts = ContentLoader.new_facts()




func _all_text(key: String) -> bool:
	for path: String in DirAccess.get_files_at("res://content/localization"):
		if path.ends_with(".csv") and FileAccess.get_file_as_string("res://content/localization/" + path).contains("\n" + key + ","):
			return true
	return false


func _talk(id: String, picks: Array[String]) -> PackedStringArray:
	var runner: DialogueRunner = DialogueRunner.new(ContentLoader.dialogue(id), facts, "test")
	var seen: PackedStringArray = []
	while runner.step != DialogueRunner.Step.END:
		if runner.step == DialogueRunner.Step.LINE:
			seen.append(runner.key)
			runner.advance()
			continue
		var wanted: String = picks.pop_front()
		var keys: Array = runner.choices.map(func(item: Dictionary) -> String: return item["key"])
		assert_has(keys, wanted)
		runner.choose(keys.find(wanted))
	return seen


func test_conditions() -> void:
	facts.write(&"clock", 9, "test")
	facts.write(&"oska.told", "truth", "test")
	assert_true(Condition.holds("", facts))
	assert_true(Condition.holds("clock >= 9 and !met.oska", facts))
	assert_false(Condition.holds("clock > 9 or met.oska", facts))
	assert_true(Condition.holds("met.oska or oska.told == \"truth\" and clock < 10", facts))
	assert_eq(Condition.problems("clock and nobody.here", facts).size(), 2)
	assert_eq(Condition.problems("clock == \"nine\"", facts).size(), 1)


func test_all_shipped_dialogues_are_valid() -> void:
	assert_gt(ContentLoader.dialogue_ids().size(), 0)
	for id: String in ContentLoader.dialogue_ids():
		var check: DialogueCheck = DialogueCheck.new(ContentLoader.dialogue(id), facts, _all_text)
		assert_eq(check.problems, PackedStringArray(), id)


func test_all_shipped_quests_are_valid() -> void:
	assert_eq(QuestLog.check(ContentLoader.quests(), facts, _all_text), PackedStringArray())


func test_checker_finds_broken_graphs() -> void:
	var broken: String = "~ start\noska: no.such.text\nset nobody.here = true\n- a -> nowhere\n- b if clock -> start\n~ orphan\noska: x\n"
	var text: String = "\n".join(DialogueCheck.new(DialogueGraph.parse(broken), facts, func(_key: String) -> bool: return false).problems)
	for part: String in ["no text for", "cannot set", "unknown node 'nowhere'", "not yes or no", "orphan: nothing leads here", "orphan: can run off", "never ends"]:
		assert_string_contains(text, part)
	assert_eq(DialogueGraph.parse("~ a\nwhat is this\n").errors.size(), 1)


## Random walks from random world states must always reach the end.
func test_every_conversation_can_be_left() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 5
	for id: String in ContentLoader.dialogue_ids():
		var graph: DialogueGraph = ContentLoader.dialogue(id)
		for walk: int in WALKS:
			facts = ContentLoader.new_facts()
			for fact: StringName in facts.declared():
				if facts.read(fact) is bool:
					facts.write(fact, rng.randf() < 0.5, "random")
			var runner: DialogueRunner = DialogueRunner.new(graph, facts, "walk")
			var steps: int = 0
			while runner.step != DialogueRunner.Step.END and steps < 200:
				steps += 1
				if runner.step == DialogueRunner.Step.CHOICES:
					runner.choose(rng.randi_range(0, runner.choices.size() - 1))
				else:
					runner.advance()
			if steps >= 200:
				fail_test("%s does not end" % id)
				return
	pass_test("all walks ended")


func test_burning_marta_changes_her_mother() -> void:
	var log: QuestLog = QuestLog.new(ContentLoader.quests(), facts)
	var register: AshRegister = AshRegister.new(facts)
	var ids: Array[String] = ["marta_fell"]
	register.take("marta_fell", ids)
	assert_has(_talk("oska", ["dlg.oska.ask_daughter"]), "dlg.oska.a_week")
	log.refresh()
	assert_eq(log.stage("two_plates"), "notice")
	register.burn("marta_fell")
	log.refresh()
	assert_eq(log.stage("two_plates"), "forgotten")
	var lines: PackedStringArray = _talk("oska", ["dlg.oska.her_name", "dlg.oska.someone_ate"])
	assert_has(lines, "dlg.oska.blank_1")
	assert_has(lines, "dlg.oska.truth_quarrel")
	log.refresh()
	assert_eq(log.outcome("two_plates"), "truth")
	assert_eq(_talk("oska", []), PackedStringArray(["dlg.oska.after_truth"]))


func test_ignored_quest_moves_on_and_first_outcome_stays() -> void:
	var log: QuestLog = QuestLog.new(ContentLoader.quests(), facts)
	facts.write(&"clock", 9, "test")
	assert_true(log.refresh())
	assert_eq(log.outcome("two_plates"), "ignored")
	assert_eq(facts.read(&"oska.gone"), true)
	facts.write(&"oska.told", "truth", "test")
	log.refresh()
	assert_eq(log.outcome("two_plates"), "ignored")
