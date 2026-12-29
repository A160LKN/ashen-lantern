class_name Condition
extends RefCounted
## Conditions shared by dialogue and quests: `met.oska and !forgotten.marta_fell or clock >= 8`.
## `and` binds tighter than `or`. There are no brackets on purpose.

const OPERATORS: PackedStringArray = [">=", "<=", "==", "!=", ">", "<"]


static func holds(text: String, facts: WorldFacts) -> bool:
	if text.strip_edges() == "":
		return true
	for branch: String in text.split(" or "):
		var all: bool = true
		for term: String in branch.split(" and "):
			all = all and _term_holds(term.strip_edges(), facts)
		if all:
			return true
	return false


## Problems found without running the game: undeclared facts and mismatched types.
static func problems(text: String, facts: WorldFacts) -> PackedStringArray:
	var out: PackedStringArray = []
	if text.strip_edges() == "":
		return out
	for branch: String in text.split(" or "):
		for raw: String in branch.split(" and "):
			var term: Dictionary = _parse(raw.strip_edges())
			var value: Variant = facts.read(StringName(term["fact"]))
			if value == null:
				out.append("undeclared fact '%s' in '%s'" % [term["fact"], text])
			elif term["operator"] == "" and not value is bool:
				out.append("'%s' is not yes or no in '%s'" % [term["fact"], text])
			elif term["operator"] != "" and typeof(term["value"]) != typeof(value):
				out.append("wrong type for '%s' in '%s'" % [term["fact"], text])
	return out


## Reads true, false, whole numbers and "text". Anything else is null.
static func literal(text: String) -> Variant:
	if text == "true" or text == "false":
		return text == "true"
	if text.is_valid_int():
		return text.to_int()
	if text.length() >= 2 and text.begins_with("\"") and text.ends_with("\""):
		return text.substr(1, text.length() - 2)
	return null


static func _parse(term: String) -> Dictionary:
	for operator: String in OPERATORS:
		var at: int = term.find(operator)
		if at > 0:
			return {"fact": term.left(at).strip_edges(), "operator": operator, "value": literal(term.substr(at + operator.length()).strip_edges())}
	return {"fact": term.trim_prefix("!").strip_edges(), "operator": "", "value": not term.begins_with("!")}


static func _term_holds(text: String, facts: WorldFacts) -> bool:
	var term: Dictionary = _parse(text)
	var value: Variant = facts.read(StringName(term["fact"]))
	var wanted: Variant = term["value"]
	if value == null or typeof(value) != typeof(wanted):
		return false
	match term["operator"]:
		"", "==":
			return value == wanted
		"!=":
			return value != wanted
		">=":
			return value >= wanted
		"<=":
			return value <= wanted
		">":
			return value > wanted
	return value < wanted
