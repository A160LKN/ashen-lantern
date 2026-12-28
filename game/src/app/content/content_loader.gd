class_name ContentLoader
extends RefCounted
## Reads content shipped with the game and hands plain data to the domain.

const DIALOGUE_DIR: String = "res://content/dialogue"


static func read_json(path: String) -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if parsed is Dictionary:
		return parsed
	push_error("Broken content file: " + path)
	return {}


static func enemies() -> EnemyCatalog:
	return EnemyCatalog.new(read_json("res://content/enemies/enemies.json"))


static func quests() -> Dictionary:
	return read_json("res://content/quests/quests.json")


static func items() -> Dictionary:
	return read_json("res://content/items/items.json")


static func recipes() -> Dictionary:
	return read_json("res://content/items/recipes.json")


static func rooms() -> Dictionary:
	return read_json("res://content/rooms/rooms.json")


static func names() -> Dictionary:
	return read_json("res://content/world/names.json")


## Declared facts plus the ones that names and quests always bring.
static func new_facts() -> WorldFacts:
	var facts: WorldFacts = WorldFacts.new()
	var problems: PackedStringArray = facts.declare_all(read_json("res://content/world/facts.json"))
	problems.append_array(facts.declare_all(AshRegister.fact_declarations(names().keys())))
	problems.append_array(facts.declare_all(QuestLog.fact_declarations(quests())))
	problems.append_array(facts.declare_all(Exploration.fact_declarations(rooms())))
	for problem: String in problems:
		push_error("Facts: " + problem)
	return facts


static func dialogue_ids() -> PackedStringArray:
	var out: PackedStringArray = []
	for file: String in DirAccess.get_files_at(DIALOGUE_DIR):
		if file.ends_with(".dlg"):
			out.append(file.trim_suffix(".dlg"))
	return out


static func dialogue(id: String) -> DialogueGraph:
	return DialogueGraph.parse(FileAccess.get_file_as_string("%s/%s.dlg" % [DIALOGUE_DIR, id]))
