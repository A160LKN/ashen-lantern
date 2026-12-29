class_name AshRegister
extends RefCounted
## The Register: who was found, carried, buried or burned. Burning is irreversible.

enum Fate { UNKNOWN, CARRIED, BURIED, BURNED, GIVEN }

const CARRY_LIMIT: int = 4

var _facts: WorldFacts


func _init(facts: WorldFacts) -> void:
	_facts = facts


func fate(id: String) -> Fate:
	var value: Variant = _facts.read(_fate_fact(id))
	return Fate.UNKNOWN if value == null else (value as int) as Fate


func carried(ids: Array[String]) -> int:
	return ids.filter(func(id: String) -> bool: return fate(id) == Fate.CARRIED).size()


## A full pouch refuses openly; the ash stays where it was.
func take(id: String, all_ids: Array[String]) -> bool:
	if fate(id) != Fate.UNKNOWN or carried(all_ids) >= CARRY_LIMIT:
		return false
	return _facts.write(_fate_fact(id), Fate.CARRIED, "found " + id)


func bury(id: String) -> bool:
	if fate(id) != Fate.CARRIED:
		return false
	return _facts.write(_fate_fact(id), Fate.BURIED, "buried " + id)


## Someone else answers to this name now. The person is not forgotten, but nobody can bury or burn them.
func give(id: String) -> bool:
	if fate(id) != Fate.CARRIED:
		return false
	return _facts.write(_fate_fact(id), Fate.GIVEN, "gave away " + id)


func burn(id: String) -> bool:
	if fate(id) != Fate.CARRIED:
		return false
	return _facts.write(_fate_fact(id), Fate.BURNED, "burned " + id) \
		and _facts.write(StringName("forgotten." + id), true, "burned " + id)


static func _fate_fact(id: String) -> StringName:
	return StringName("ash.%s.fate" % id)


static func fact_declarations(ids: Array) -> Dictionary:
	var out: Dictionary = {}
	for id: String in ids:
		out[String(_fate_fact(id))] = {"type": "int", "default": Fate.UNKNOWN}
		out["forgotten." + id] = {"type": "bool", "default": false}
	return out
