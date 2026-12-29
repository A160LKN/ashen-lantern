class_name Inventory
extends RefCounted
## The bag. It never drops or destroys anything silently: what does not fit is returned.

enum Load { LIGHT, BURDENED, OVERLOADED }

const SMALL_SLOTS: int = 16
const LARGE_SLOTS: int = 2
const LIGHT_UP_TO: int = 14
const BURDENED_UP_TO: int = 22

var _items: Dictionary
var _counts: Dictionary[String, int] = {}


func _init(item_definitions: Dictionary) -> void:
	_items = item_definitions


func count(id: String) -> int:
	return _counts.get(id, 0)


func contents() -> Dictionary[String, int]:
	return _counts.duplicate()


## Returns how many did not fit. They stay where they were.
func add(id: String, amount: int = 1) -> int:
	if not _items.has(id):
		return amount
	var left: int = amount
	while left > 0 and _fits_one(id):
		_counts[id] = count(id) + 1
		left -= 1
	return left


func remove(id: String, amount: int = 1) -> bool:
	if amount <= 0 or count(id) < amount:
		return false
	_counts[id] -= amount
	if _counts[id] == 0:
		_counts.erase(id)
	return true


func has_all(wanted: Dictionary) -> bool:
	return wanted.keys().all(func(id: String) -> bool: return count(id) >= int(wanted[id]))


func used_slots(size: String) -> int:
	var slots: int = 0
	for id: String in _counts:
		if _items[id]["size"] == size:
			slots += ceili(float(_counts[id]) / float(_items[id]["stack"]))
	return slots


func load_level() -> Load:
	var weight: int = 0
	for id: String in _counts:
		weight += _counts[id] * int(_items[id]["weight"])
	if weight <= LIGHT_UP_TO:
		return Load.LIGHT
	return Load.BURDENED if weight <= BURDENED_UP_TO else Load.OVERLOADED


func restore(saved: Dictionary) -> void:
	_counts.clear()
	for id: String in saved:
		if _items.has(id) and int(saved[id]) > 0:
			_counts[id] = int(saved[id])


func _fits_one(id: String) -> bool:
	if count(id) % int(_items[id]["stack"]) != 0:
		return true
	var size: String = _items[id]["size"]
	return used_slots(size) < (LARGE_SLOTS if size == "large" else SMALL_SLOTS)
