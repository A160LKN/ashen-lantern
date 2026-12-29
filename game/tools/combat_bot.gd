class_name CombatBot
extends RefCounted
## Players for the balance report. They see only what Combat.read() shows a person.

enum Policy { RANDOM, ALWAYS_SHUT, ALWAYS_LOW, ALWAYS_OPEN, READER, EXPERT }

var policy: Policy
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _init(bot_policy: Policy, bot_seed: int) -> void:
	policy = bot_policy
	_rng.seed = bot_seed


func play_round(fight: Combat) -> void:
	if policy == Policy.RANDOM:
		_play_random(fight)
		return
	if policy == Policy.EXPERT and fight.can_minor():
		for i: int in fight.enemies.size():
			if fight.say_name(i) and fight.outcome != Combat.Outcome.RUNNING:
				return
	fight.call_ally()
	_choose_light(fight)
	var views: Array[Dictionary] = fight.read()
	if fight.hero.statuses.size() > 0 and fight.hero.blood < 60 and not fight.use_item("bandage").is_empty():
		return
	for view: Dictionary in views:
		if view.get("maiming_now", false):
			if view.has("target"):
				fight.guard(view["target"])
			else:
				fight.brace()
			return
	_attack(fight, views[0]["enemy"])


func _choose_light(fight: Combat) -> void:
	match policy:
		Policy.ALWAYS_SHUT:
			fight.set_light(Lantern.State.SHUTTERED)
		Policy.ALWAYS_LOW:
			fight.set_light(Lantern.State.LOW)
		Policy.ALWAYS_OPEN:
			fight.set_light(Lantern.State.OPEN)
		_:
			var danger: bool = fight.read().any(func(view: Dictionary) -> bool: return view.get("maiming_now", false))
			var wanted: Lantern.State = Lantern.State.OPEN if danger else Lantern.State.LOW
			if policy == Policy.EXPERT:
				wanted = _expert_light(fight, wanted)
			fight.set_light(wanted)


## Knows from notes which light an enemy hates.
func _expert_light(fight: Combat, fallback: Lantern.State) -> Lantern.State:
	for foe: EnemyState in fight.enemies:
		if foe.active():
			if foe.light_value("shuttered", "damage") < 0.8 and not _can_maim(foe):
				return Lantern.State.SHUTTERED
			if foe.light_value("open", "damage") < 1.0:
				return Lantern.State.OPEN
	return fallback


func _can_maim(foe: EnemyState) -> bool:
	return foe.definition["actions"].values().any(func(action: Dictionary) -> bool: return action.get("maims", false))


func _attack(fight: Combat, enemy: int) -> void:
	var foe: EnemyState = fight.enemies[enemy]
	var part: StringName = &"torso" if foe.has_part(&"torso") else foe.open_parts()[0]
	if policy == Policy.EXPERT:
		part = _expert_part(foe, part)
	elif policy == Policy.READER and fight.lantern.state == Lantern.State.OPEN and foe.definition["weak_part"] != "":
		part = _weak_part(foe, part)
	var heavy: bool = policy >= Policy.READER and fight.hero.stamina >= 9
	if fight.strike(enemy, part, heavy).is_empty():
		fight.brace()


func _expert_part(foe: EnemyState, fallback: StringName) -> StringName:
	for part: StringName in foe.open_parts():
		for action: String in foe.part_data(part).get("disables", []):
			if foe.definition["actions"][action].get("maims", false):
				return part
	return _weak_part(foe, fallback)


func _weak_part(foe: EnemyState, fallback: StringName) -> StringName:
	var weak: StringName = StringName(foe.definition["weak_part"])
	return weak if foe.has_part(weak) else fallback


func _play_random(fight: Combat) -> void:
	if _rng.randf() < 0.5:
		fight.set_light(_rng.randi_range(0, 2) as Lantern.State)
	var alive: Array[Dictionary] = fight.read()
	var enemy: int = alive[_rng.randi_range(0, alive.size() - 1)]["enemy"]
	var parts: Array[StringName] = fight.enemies[enemy].open_parts()
	var choice: float = _rng.randf()
	if choice < 0.6 and not fight.strike(enemy, parts[_rng.randi_range(0, parts.size() - 1)], _rng.randf() < 0.3).is_empty():
		return
	if choice < 0.8:
		fight.guard(HeroBody.PARTS[_rng.randi_range(0, 5)])
	else:
		fight.brace()
