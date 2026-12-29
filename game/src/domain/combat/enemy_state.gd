class_name EnemyState
extends RefCounted
## One enemy in a fight: parts left, plan and mood. Built from content/enemies.

enum Mood { FIGHTING, DOWN, SPARED }

var id: String
var definition: Dictionary
var integrity: Dictionary[StringName, float] = {}
var mood: Mood = Mood.FIGHTING
var stunned: int = 0
var intent: Dictionary = {}
var next_intent: Dictionary = {}
var _step: int = 0


func _init(enemy_id: String, data: Dictionary) -> void:
	id = enemy_id
	definition = data
	for part: String in data["parts"]:
		integrity[StringName(part)] = float(data["parts"][part]["integrity"])


func active() -> bool:
	return mood == Mood.FIGHTING


func part_data(part: StringName) -> Dictionary:
	return definition["parts"][String(part)]


func has_part(part: StringName) -> bool:
	return integrity.get(part, 0.0) > 0.0


func open_parts() -> Array[StringName]:
	var out: Array[StringName] = []
	for part: StringName in integrity:
		if integrity[part] > 0.0:
			out.append(part)
	return out


func light_value(mode: String, key: String) -> float:
	return float(definition["light"][mode].get(key, 1.0 if key == "damage" else 0.0))


func action_available(action: String) -> bool:
	for part: String in definition["parts"]:
		if action in definition["parts"][part].get("disables", []) and not has_part(StringName(part)):
			return false
	return true


## Every blow is planned one full round before it lands, so it can be warned about.
func plan(first_roll: float, second_roll: float) -> void:
	if intent.is_empty():
		intent = _pick(first_roll)
	else:
		intent = next_intent
	next_intent = _pick(second_roll)


func _pick(roll: float) -> Dictionary:
	var pattern: Array = definition["pattern"]
	for i: int in pattern.size():
		var action: String = pattern[(_step + i) % pattern.size()]
		if action_available(action):
			_step += i + 1
			var targets: Array = definition["actions"][action]["targets"]
			var target: String = targets[mini(int(roll * targets.size()), targets.size() - 1)]
			return {"action": action, "target": StringName(target)}
	return {"action": "", "target": &""}


func damage_part(part: StringName, amount: float) -> bool:
	integrity[part] = maxf(0.0, integrity[part] - amount)
	if integrity[part] > 0.0:
		return false
	if part_data(part).get("vital", false):
		mood = Mood.DOWN
	return true
