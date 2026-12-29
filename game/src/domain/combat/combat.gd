class_name Combat
extends RefCounted
## Turn-based fight. Takes commands, returns ordered events, knows no scenes.
## A round: read() -> optional minor action -> one main action, which resolves the round.

enum Outcome { RUNNING, WON, SPARED, FLED, DEAD }
enum Reading { SOUND, KIND, EXACT }

const MODES: Dictionary[Lantern.State, String] = {
	Lantern.State.SHUTTERED: "shuttered", Lantern.State.LOW: "low", Lantern.State.OPEN: "open",
}

var hero: HeroBody
var lantern: Lantern
var enemies: Array[EnemyState] = []
var known: Array[String] = []
var supplies: Dictionary[String, int] = {}
var weapon_damage: float = 11.0
## The companion at her side. He never strikes: he stands where the blow lands.
var ally: String = ""
## Names from the Book she may give away, and the one she gave.
var names: Array[String] = []
var given_name: String = ""
var ally_strength: int = 0
var round_number: int = 1
var outcome: Outcome = Outcome.RUNNING

var _random: RandomStreams
var _events: Array[CombatEvent] = []
var _minor_left: int = 1
var _stepped_back: bool = false
var _flare_used: bool = false
var _guarded: StringName = &""
var _braced: bool = false
var _ally_covers: bool = false
var _ally_asked: bool = false
var _ally_stepped_in: bool = false


func _init(hero_body: HeroBody, hero_lantern: Lantern, foes: Array[EnemyState], random: RandomStreams) -> void:
	hero = hero_body
	lantern = hero_lantern
	enemies = foes
	_random = random
	_plan()


## She struck first: one more minor action in the first round.
func open_with_ambush() -> void:
	_minor_left = 2


## They reached her from behind and act first. The first blow of a pattern never maims.
func open_caught() -> Array[CombatEvent]:
	for i: int in enemies.size():
		_resolve_enemy(i)
	_check_finish()
	if outcome == Outcome.RUNNING:
		_plan()
	return take_events()


# --- What the player may know ---


## One entry per fighting enemy. Only what the light really shows.
func read() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for i: int in enemies.size():
		var foe: EnemyState = enemies[i]
		if not foe.active():
			continue
		var level: Reading = _reading()
		var view: Dictionary = {"enemy": i, "level": level, "warning": false}
		if lantern.state != Lantern.State.SHUTTERED:
			view["maiming_now"] = _maims(foe, foe.intent)
			view["warning"] = _maims(foe, foe.next_intent)
		if level >= Reading.KIND:
			view["action"] = foe.intent["action"]
		if level == Reading.EXACT:
			view["target"] = foe.intent["target"]
			view["damage"] = _action(foe, foe.intent).get("damage", 0)
		out.append(view)
	return out


## The number on screen is the number that is rolled against.
func strike_chance(enemy: int, part: StringName) -> float:
	var foe: EnemyState = enemies[enemy]
	var raw: float = CombatRules.BASE_HIT * float(foe.part_data(part)["exposure"])
	raw += CombatRules.HERO_HIT_LIGHT[lantern.state] - hero.strike_penalty()
	if _stepped_back:
		raw += CombatRules.STEP_BACK_HIT
	return CombatRules.hit_chance(raw)


## Blood that running away will cost, or -1 when it is impossible. No dice.
func flee_cost() -> int:
	if hero.crippled_legs() == 2 or hero.stamina < CombatRules.COST_FLEE:
		return -1
	var cost: float = 0.0
	for foe: EnemyState in enemies:
		if foe.active() and foe.stunned == 0:
			cost += float(foe.definition["pursuit"])
	return roundi(cost * (1.0 + 0.6 * hero.crippled_legs()))


func can_minor() -> bool:
	return outcome == Outcome.RUNNING and _minor_left > 0


# --- Minor actions, one per round. False means refused and nothing spent ---


func set_light(state: Lantern.State) -> bool:
	if not can_minor() or state == lantern.state or not lantern.set_state(state):
		return false
	_minor_left -= 1
	_emit(CombatEvent.Kind.LIGHT_CHANGED, CombatEvent.HERO, &"", state)
	return true


func step_back() -> bool:
	if not can_minor() or not hero.spend(CombatRules.COST_STEP_BACK):
		return false
	_minor_left -= 1
	_stepped_back = true
	return true


## Once per fight. Creatures that fear the flare lose the round.
func flare() -> bool:
	if not can_minor() or _flare_used or not lantern.flare():
		return false
	_minor_left -= 1
	_flare_used = true
	lantern.set_state(Lantern.State.OPEN)
	_emit(CombatEvent.Kind.FLARE)
	for i: int in enemies.size():
		if enemies[i].active() and enemies[i].light_value("flare", "stun") > 0.0:
			enemies[i].stunned = 1
			_emit(CombatEvent.Kind.STATUS, i, &"", 1, "stunned")
	return true


func join(companion: String, strength: int) -> void:
	ally = companion
	ally_strength = strength


func can_call_ally() -> bool:
	return can_minor() and ally_strength > 0 and not _ally_asked


## Once a fight: the next blow that lands this round lands on him.
func call_ally() -> bool:
	if not can_call_ally():
		return false
	_minor_left -= 1
	_ally_covers = true
	_ally_asked = true
	_emit(CombatEvent.Kind.ALLY_READY)
	return true


func can_flare() -> bool:
	return can_minor() and not _flare_used and lantern.fuel >= Lantern.FLARE_COST


func can_name(enemy: int) -> bool:
	var naming: Dictionary = enemies[enemy].definition.get("naming", {})
	return can_minor() and enemies[enemy].active() and naming.get("needs", "") in known


## Naming needs knowledge gained outside the fight.
func say_name(enemy: int) -> bool:
	if not can_name(enemy):
		return false
	var naming: Dictionary = enemies[enemy].definition["naming"]
	_minor_left -= 1
	if naming.has("after_losing") and enemies[enemy].has_part(StringName(naming["after_losing"])):
		_emit(CombatEvent.Kind.NAME_IGNORED, enemy)
		return true
	_emit(CombatEvent.Kind.NAMED, enemy)
	enemies[enemy].mood = EnemyState.Mood.SPARED
	_emit(CombatEvent.Kind.ENEMY_SPARED, enemy)
	_check_finish()
	return true


# --- Main actions. An empty list means refused ---


func strike(enemy: int, part: StringName, heavy: bool = false) -> Array[CombatEvent]:
	if outcome != Outcome.RUNNING or not enemies[enemy].active() or not enemies[enemy].has_part(part):
		return []
	if not hero.spend(CombatRules.COST_HEAVY if heavy else CombatRules.COST_STRIKE):
		return []
	_resolve_strike(enemy, part, heavy)
	return _finish_round()


func guard(part: StringName) -> Array[CombatEvent]:
	if outcome != Outcome.RUNNING or part not in HeroBody.PARTS:
		return []
	_guarded = part
	hero.spend(CombatRules.COST_DEFEND)
	return _finish_round()


func brace() -> Array[CombatEvent]:
	if outcome != Outcome.RUNNING:
		return []
	_braced = true
	hero.spend(CombatRules.COST_DEFEND)
	return _finish_round()


func use_item(item: String) -> Array[CombatEvent]:
	if outcome != Outcome.RUNNING or supplies.get(item, 0) <= 0:
		return []
	match item:
		"bandage":
			hero.statuses.erase(&"bleeding")
			hero.lose_blood(-CombatRules.BANDAGE_BLOOD)
		"oil_flask":
			lantern.add_fuel(30.0)
		_:
			return []
	supplies[item] -= 1
	_emit(CombatEvent.Kind.ITEM_USED, CombatEvent.HERO, &"", 1, item)
	return _finish_round()


func can_give_name(enemy: int) -> bool:
	return outcome == Outcome.RUNNING and enemies[enemy].active() and enemies[enemy].definition.get("nameless", false) \
		and names.size() > 0 and given_name == "" and hero.stamina >= CombatRules.COST_RITE


## The rite "Name the Nameless": someone else's name, and the creature is a person again. The name stays with it.
func give_name(enemy: int, id: String) -> Array[CombatEvent]:
	if not can_give_name(enemy) or id not in names or not hero.spend(CombatRules.COST_RITE):
		return []
	given_name = id
	names.erase(id)
	enemies[enemy].mood = EnemyState.Mood.SPARED
	_emit(CombatEvent.Kind.NAME_GIVEN, enemy, &"", 0, id)
	_emit(CombatEvent.Kind.ENEMY_SPARED, enemy)
	return _finish_round()


func flee() -> Array[CombatEvent]:
	var cost: int = flee_cost()
	if outcome != Outcome.RUNNING or cost < 0:
		return []
	hero.spend(CombatRules.COST_FLEE)
	hero.lose_blood(cost)
	_emit(CombatEvent.Kind.FLED, CombatEvent.HERO, &"", cost)
	_end(Outcome.DEAD if hero.is_dead() else Outcome.FLED)
	return take_events()


# --- Resolution ---


func _resolve_strike(enemy: int, part: StringName, heavy: bool) -> void:
	var foe: EnemyState = enemies[enemy]
	var chance: float = strike_chance(enemy, part)
	if _roll() >= chance:
		_emit(CombatEvent.Kind.HERO_MISS, enemy, part, roundi(chance * 100.0))
		return
	var damage: float = weapon_damage * (CombatRules.HEAVY_FACTOR if heavy else 1.0)
	damage = maxf(1.0, damage - float(foe.part_data(part)["armor"])) * CombatRules.spread(_roll())
	if lantern.state == Lantern.State.OPEN and String(part) == foe.definition.get("weak_part", ""):
		damage *= CombatRules.WEAK_POINT_IN_OPEN_LIGHT
	if foe.stunned > 0:
		damage *= CombatRules.STUNNED_FACTOR
	var lost: bool = foe.damage_part(part, damage)
	_emit(CombatEvent.Kind.HERO_HIT, enemy, part, roundi(damage))
	if lost:
		_emit(CombatEvent.Kind.PART_LOST, enemy, part)
	if not foe.active():
		_emit(CombatEvent.Kind.ENEMY_DOWN, enemy)


func _finish_round() -> Array[CombatEvent]:
	for i: int in enemies.size():
		if enemies[i].active() and not hero.is_dead():
			_resolve_enemy(i)
	_apply_statuses()
	lantern.burn(CombatRules.FUEL_PER_ROUND[lantern.state])
	_check_finish()
	hero.stamina = mini(CombatRules.STAMINA_MAX, hero.stamina + CombatRules.STAMINA_REGEN)
	_minor_left = 1
	_stepped_back = false
	_guarded = &""
	_braced = false
	_ally_covers = false
	if outcome == Outcome.RUNNING:
		round_number += 1
		_plan()
	return take_events()


func _resolve_enemy(index: int) -> void:
	var foe: EnemyState = enemies[index]
	var action: Dictionary = _action(foe, foe.intent)
	if foe.stunned > 0:
		foe.stunned -= 1
		_emit(CombatEvent.Kind.ENEMY_IDLE, index, &"", 0, "stunned")
		return
	if action.is_empty() or not foe.action_available(foe.intent["action"]):
		_emit(CombatEvent.Kind.ENEMY_IDLE, index, &"", 0, "disarmed")
		return
	if action.get("steals_light", false):
		_steal_light(index)
	var mode: String = MODES[lantern.state]
	var target: StringName = foe.intent["target"]
	var chance: float = float(action["hit"]) + CombatRules.ENEMY_HIT_LIGHT[lantern.state] + foe.light_value(mode, "hit")
	if _stepped_back:
		chance += CombatRules.STEP_BACK_HIT
	if _roll() >= CombatRules.hit_chance(chance):
		_emit(CombatEvent.Kind.ENEMY_MISS, index, target)
		return
	var kept: float = _kept_after_defence(target)
	var blow: float = float(action["damage"]) * foe.light_value(mode, "damage") * CombatRules.spread(_roll())
	if _ally_takes(index, blow, action):
		return
	var damage: int = roundi(blow * kept)
	hero.lose_blood(damage)
	_emit(CombatEvent.Kind.ENEMY_HIT, index, target, damage, foe.intent["action"])
	_wound_hero(index, target, damage, action)


## Asked, he covers one blow, once a fight. Unasked, he steps in once a fight, before a blow that would maim her.
func _ally_takes(index: int, blow: float, action: Dictionary) -> bool:
	var unasked: bool = action.get("maims", false) and not _ally_stepped_in
	if ally_strength <= 0 or not (_ally_covers or unasked):
		return false
	if not _ally_covers:
		_ally_stepped_in = true
	_ally_covers = false
	var damage: int = roundi(blow * CombatRules.ALLY_KEPT)
	ally_strength = maxi(0, ally_strength - damage)
	_emit(CombatEvent.Kind.ALLY_HIT, index, &"", damage)
	if ally_strength == 0:
		_emit(CombatEvent.Kind.ALLY_DOWN, index)
	return true


func _kept_after_defence(target: StringName) -> float:
	if _guarded != &"":
		return CombatRules.KEPT_RIGHT_PART if _guarded == target else CombatRules.KEPT_WRONG_PART
	if _braced:
		return CombatRules.KEPT_BRACED_BLIND if lantern.state == Lantern.State.SHUTTERED else CombatRules.KEPT_BRACED
	return 1.0


func _wound_hero(index: int, target: StringName, damage: int, action: Dictionary) -> void:
	var before: HeroBody.Wound = hero.wounds[target]
	var after: HeroBody.Wound = hero.wound_from(target, damage, action.get("maims", false))
	if after != before:
		_emit(CombatEvent.Kind.LIMB_LOST if after == HeroBody.Wound.LOST else CombatEvent.Kind.WOUND, index, target, after)
		if target == &"left_arm" and after >= HeroBody.Wound.HEAVY and lantern.state != Lantern.State.SHUTTERED:
			lantern.set_state(Lantern.State.SHUTTERED)
			_emit(CombatEvent.Kind.LIGHT_CHANGED, index, &"", Lantern.State.SHUTTERED, "dropped")
	var status: StringName = StringName(action.get("inflicts", ""))
	if status != &"" and damage >= CombatRules.LIGHT_WOUND_FROM / 2:
		hero.statuses[status] = 3
		_emit(CombatEvent.Kind.STATUS, CombatEvent.HERO, target, 3, String(status))


func _steal_light(index: int) -> void:
	if lantern.state == Lantern.State.OPEN:
		lantern.burn(5.0)
		lantern.set_state(Lantern.State.LOW)
		_emit(CombatEvent.Kind.LIGHT_STOLEN, index)


func _apply_statuses() -> void:
	for status: StringName in hero.statuses.keys():
		var damage: int = CombatRules.BURN_PER_ROUND if status == &"burning" else CombatRules.BLEED_PER_ROUND
		hero.lose_blood(damage)
		_emit(CombatEvent.Kind.STATUS_DAMAGE, CombatEvent.HERO, &"", damage, String(status))
		hero.statuses[status] -= 1
		if hero.statuses[status] <= 0:
			hero.statuses.erase(status)


func _check_finish() -> void:
	if outcome != Outcome.RUNNING:
		return
	if hero.is_dead():
		_end(Outcome.DEAD)
	elif not enemies.any(func(foe: EnemyState) -> bool: return foe.active()):
		var spared: bool = enemies.any(func(foe: EnemyState) -> bool: return foe.mood == EnemyState.Mood.SPARED)
		_end(Outcome.SPARED if spared else Outcome.WON)


func _end(result: Outcome) -> void:
	outcome = result
	_emit(CombatEvent.Kind.FINISHED, CombatEvent.HERO, &"", result)


func _plan() -> void:
	for foe: EnemyState in enemies:
		if foe.active():
			foe.plan(_roll(), _roll())


func _reading() -> Reading:
	var level: int = Reading.SOUND
	if lantern.state == Lantern.State.LOW:
		level = Reading.KIND
	elif lantern.state == Lantern.State.OPEN:
		level = Reading.EXACT
	if hero.wounds[&"head"] >= HeroBody.Wound.HEAVY:
		level = maxi(Reading.SOUND, level - 1)
	return level as Reading


func _action(foe: EnemyState, planned: Dictionary) -> Dictionary:
	return foe.definition["actions"].get(planned.get("action", ""), {})


func _maims(foe: EnemyState, planned: Dictionary) -> bool:
	return _action(foe, planned).get("maims", false)


func _roll() -> float:
	return _random.roll(RandomStreams.Stream.COMBAT)


func _emit(kind: CombatEvent.Kind, enemy: int = CombatEvent.HERO, part: StringName = &"", amount: int = 0, detail: String = "") -> void:
	_events.append(CombatEvent.make(kind, enemy, part, amount, detail))



## Events of minor actions wait here until someone asks.
func take_events() -> Array[CombatEvent]:
	var out: Array[CombatEvent] = _events
	_events = []
	return out
