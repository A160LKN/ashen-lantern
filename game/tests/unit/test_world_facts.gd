extends GutTest

const IDS: Array[String] = ["a", "b", "c", "d", "e"]

var facts: WorldFacts


func before_each() -> void:
	facts = WorldFacts.new()
	var declarations: Dictionary = {
		"met.oska": {"type": "bool", "default": false},
		"trust.oska": {"type": "int", "default": 0},
	}
	for id: String in IDS:
		declarations["ash.%s.fate" % id] = {"type": "int", "default": 0}
		declarations["forgotten." + id] = {"type": "bool", "default": false}
	assert_eq(facts.declare_all(declarations).size(), 0)


func test_undeclared_and_mistyped_writes_are_refused() -> void:
	assert_false(facts.write(&"met.nobody", true, "test"))
	assert_false(facts.write(&"met.oska", 1, "test"))
	assert_false(facts.write(&"trust.oska", 1.5, "test"))
	assert_eq(facts.read(&"met.oska"), false)
	assert_null(facts.read(&"met.nobody"))


func test_bad_declaration_is_reported() -> void:
	assert_eq(facts.declare_all({"x": {"type": "bool", "default": 3}}).size(), 1)
	assert_false(facts.has_fact(&"x"))


func test_history_names_the_cause() -> void:
	facts.write(&"trust.oska", 2, "told the truth")
	facts.write(&"trust.oska", 2, "no change")
	var entries: Array[Dictionary] = facts.history(&"trust.oska")
	assert_eq(entries.size(), 1)
	assert_eq(entries[0]["cause"], "told the truth")


func test_state_survives_json() -> void:
	facts.write(&"trust.oska", -3, "test")
	facts.write(&"met.oska", true, "test")
	var text: String = JSON.stringify(facts.snapshot())
	facts.write(&"trust.oska", 5, "test")
	assert_eq(facts.restore(JSON.parse_string(text)).size(), 0)
	assert_eq(facts.read(&"trust.oska"), -3)
	assert_eq(facts.read(&"met.oska"), true)


func test_facts_from_another_version_are_reported() -> void:
	assert_eq(facts.restore({"old.fact": true, "met.oska": true}), PackedStringArray(["old.fact"]))


func test_burning_is_irreversible_and_forgets_the_person() -> void:
	var register: AshRegister = AshRegister.new(facts)
	assert_false(register.burn("a"), "cannot burn what is not carried")
	assert_true(register.take("a", IDS))
	assert_true(register.burn("a"))
	assert_eq(facts.read(&"forgotten.a"), true)
	assert_false(register.bury("a"))
	assert_false(register.take("a", IDS))


func test_full_pouch_refuses_and_the_ash_stays() -> void:
	var register: AshRegister = AshRegister.new(facts)
	for id: String in ["a", "b", "c", "d"]:
		assert_true(register.take(id, IDS))
	assert_false(register.take("e", IDS))
	assert_eq(register.fate("e"), AshRegister.Fate.UNKNOWN)
	register.bury("a")
	assert_true(register.take("e", IDS))
