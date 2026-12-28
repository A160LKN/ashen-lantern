class_name WorldFacts
extends RefCounted
## The one declared store that dialogue, quests, rooms and endings share.
## Undeclared facts and wrong types are refused, and every change keeps its cause.

signal changed(id: StringName, value: Variant)

const LOG_LIMIT: int = 500

var _types: Dictionary[StringName, int] = {}
var _defaults: Dictionary[StringName, Variant] = {}
var _values: Dictionary[StringName, Variant] = {}
var _log: Array[Dictionary] = []


## Declarations look like {"met.oska": {"type": "bool", "default": false, ...}}.
func declare_all(declarations: Dictionary) -> PackedStringArray:
	var problems: PackedStringArray = []
	for id: String in declarations:
		var entry: Dictionary = declarations[id]
		var type: int = _type_from_name(entry.get("type", ""))
		var value: Variant = _coerce(entry.get("default"), type)
		if type == TYPE_NIL or value == null:
			problems.append("%s: bad type or default" % id)
			continue
		_types[StringName(id)] = type
		_defaults[StringName(id)] = value
	return problems


func has_fact(id: StringName) -> bool:
	return _types.has(id)


## Returns null for an undeclared fact.
func read(id: StringName) -> Variant:
	return _values.get(id, _defaults.get(id))


## Returns false and changes nothing when the fact or the type is wrong.
func write(id: StringName, value: Variant, cause: String) -> bool:
	if not has_fact(id):
		return false
	var typed: Variant = _coerce(value, _types[id])
	if typed == null:
		return false
	if read(id) == typed:
		return true
	_log.append({"id": id, "from": read(id), "to": typed, "cause": cause})
	if _log.size() > LOG_LIMIT:
		_log.pop_front()
	_values[id] = typed
	changed.emit(id, typed)
	return true


func history(id: StringName) -> Array[Dictionary]:
	return _log.filter(func(entry: Dictionary) -> bool: return entry["id"] == id)


## Only values that differ from their defaults, ready for JSON.
func snapshot() -> Dictionary:
	var out: Dictionary = {}
	for id: StringName in _values:
		if _values[id] != _defaults[id]:
			out[String(id)] = _values[id]
	return out


## Unknown facts from another version are skipped and reported.
func restore(values: Dictionary) -> PackedStringArray:
	_values.clear()
	_log.clear()
	var skipped: PackedStringArray = []
	for id: String in values:
		var typed: Variant = _coerce(values[id], _types.get(StringName(id), TYPE_NIL))
		if typed == null:
			skipped.append(id)
		else:
			_values[StringName(id)] = typed
	return skipped


static func _type_from_name(type_name: String) -> int:
	match type_name:
		"bool":
			return TYPE_BOOL
		"int":
			return TYPE_INT
		"text":
			return TYPE_STRING
	return TYPE_NIL


## JSON has only floating numbers, so whole floats are accepted as integers.
static func _coerce(value: Variant, type: int) -> Variant:
	if typeof(value) == type and type != TYPE_NIL:
		return value
	if type == TYPE_INT and value is float and value == floorf(value):
		return int(value)
	return null


func declared() -> Array[StringName]:
	return _types.keys()
