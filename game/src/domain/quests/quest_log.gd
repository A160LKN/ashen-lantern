class_name QuestLog
extends RefCounted
## Quests as state machines over world facts. Scenes hold no quest logic.
## Progress lives in the facts `quest.<id>.stage` and `quest.<id>.outcome`.

signal advanced(quest: String, journal_key: String)

const LOOP_LIMIT: int = 32

var _quests: Dictionary
var _facts: WorldFacts


func _init(quests: Dictionary, facts: WorldFacts) -> void:
	_quests = quests
	_facts = facts


## Facts every quest needs. Call before creating the log.
static func fact_declarations(quests: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for id: String in quests:
		out["quest.%s.stage" % id] = {"type": "text", "default": ""}
		out["quest.%s.outcome" % id] = {"type": "text", "default": ""}
	return out


func stage(id: String) -> String:
	return _facts.read(StringName("quest.%s.stage" % id))


func outcome(id: String) -> String:
	return _facts.read(StringName("quest.%s.outcome" % id))


## Call after facts change. One outcome may move another quest, so it repeats until calm.
func refresh() -> bool:
	for i: int in LOOP_LIMIT:
		var moved: bool = false
		for id: String in _quests:
			moved = _refresh_one(id, _quests[id]) or moved
		if not moved:
			return true
	return false


func _refresh_one(id: String, quest: Dictionary) -> bool:
	if outcome(id) != "":
		return false
	for result: Dictionary in quest["outcomes"]:
		if Condition.holds(result["when"], _facts):
			_facts.write(StringName("quest.%s.outcome" % id), result["id"], "quest " + id)
			for fact: String in result.get("sets", {}):
				_facts.write(StringName(fact), result["sets"][fact], "quest %s: %s" % [id, result["id"]])
			advanced.emit(id, result["journal"])
			return true
	return _move_stage(id, quest["stages"])


## The furthest stage whose condition holds wins, so events may come out of order.
func _move_stage(id: String, stages: Array) -> bool:
	var names: Array = stages.map(func(entry: Dictionary) -> String: return entry["id"])
	var current: int = names.find(stage(id))
	for i: int in range(stages.size() - 1, current, -1):
		if Condition.holds(stages[i]["when"], _facts):
			_facts.write(StringName("quest.%s.stage" % id), names[i], "quest " + id)
			advanced.emit(id, stages[i]["journal"])
			return true
	return false


static func check(quests: Dictionary, facts: WorldFacts, has_text: Callable) -> PackedStringArray:
	var out: PackedStringArray = []
	for id: String in quests:
		var quest: Dictionary = quests[id]
		if quest["outcomes"].size() < 2:
			out.append(id + ": needs at least two outcomes")
		if not quest["outcomes"].any(func(entry: Dictionary) -> bool: return entry.get("ignored", false)):
			out.append(id + ": says nothing about being ignored")
		for entry: Dictionary in quest["stages"] + quest["outcomes"]:
			for problem: String in Condition.problems(entry["when"], facts):
				out.append("%s.%s: %s" % [id, entry["id"], problem])
			if not has_text.call(entry["journal"]):
				out.append("%s.%s: no journal text" % [id, entry["id"]])
			for fact: String in entry.get("sets", {}):
				if facts.read(StringName(fact)) == null:
					out.append("%s.%s: sets undeclared fact '%s'" % [id, entry["id"], fact])
	return out
