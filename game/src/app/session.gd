class_name Session
extends RefCounted
## One journey: everything that has to survive a save. No scene nodes in here.

const NAMED_ASH_FUEL: float = 30.0

var run_seed: int
var random: RandomStreams
var facts: WorldFacts = ContentLoader.new_facts()
var register: AshRegister = AshRegister.new(facts)
var quests: QuestLog = QuestLog.new(ContentLoader.quests(), facts)
var body: HeroBody = HeroBody.new()
var survival: Survival = Survival.new(body)
var lantern: Lantern = Lantern.new()
var bag: Inventory
var crafting: Crafting = Crafting.new(ContentLoader.recipes(), facts)
var place: String = "keeper_house"
var position: Vector2 = Vector2.ZERO
var play_seconds: float = 0.0
## The person whose light is burning now, and for how long it still shows their world.
var testimony: String = ""
var testimony_left: float = 0.0
var _items: Dictionary = ContentLoader.items()


func _init(journey_seed: int) -> void:
	run_seed = journey_seed
	random = RandomStreams.new(journey_seed)
	bag = Inventory.new(_items)


static func new_journey(journey_seed: int) -> Session:
	var session: Session = Session.new(journey_seed)
	session.bag.restore({"oil_flask": 1, "bandage": 2, "bread": 1, "scribe_knife": 1})
	return session


## Returns false when the item has no use right now. Then it is not spent.
func use_item(id: String, part: StringName = &"") -> bool:
	if bag.count(id) == 0 or not _apply_item(_items[id].get("use", {}), part):
		return false
	return bag.remove(id)


## Who walks with her now, or nobody.
func companion() -> String:
	return "hald" if facts.read(&"hald.follows") else ""


## He told her his one condition when he joined.
func _companion_leaves_over(id: String) -> void:
	if id != "captain_rott" or companion() != "hald":
		return
	facts.write(&"hald.follows", false, "his captain was burned")
	facts.write(&"hald.left", true, "his captain was burned")


## Irreversible: the person is forgotten, the light shows their world for a while.
func burn_name(id: String) -> bool:
	if not register.burn(id):
		return false
	_companion_leaves_over(id)
	testimony = id
	testimony_left = Exploration.TESTIMONY_SECONDS
	lantern.add_fuel(NAMED_ASH_FUEL)
	lantern.set_state(Lantern.State.LOW)
	quests.refresh()
	return true


func begin_fight(foes: Array[EnemyState]) -> Combat:
	survival.enter_fight()
	var fight: Combat = Combat.new(body, lantern, foes, random)
	if companion() != "" and not facts.read(&"hald.hurt"):
		fight.join(companion(), CombatRules.ALLY_STRENGTH)
	for id: String in ["bandage", "oil_flask"]:
		fight.supplies[id] = bag.count(id)
	return fight


## Takes what the fight used out of the bag.
func end_fight(fight: Combat) -> void:
	for id: String in fight.supplies:
		bag.remove(id, bag.count(id) - fight.supplies[id])
	if fight.ally != "" and fight.ally_strength == 0:
		facts.write(&"hald.hurt", true, "took the blows")
	survival.vigour = minf(survival.vigour_cap(), body.stamina * 10.0)


## Sleep in the refuge mends the companion as well.
func sleep() -> void:
	survival.sleep()
	facts.write(&"hald.hurt", false, "slept")


## He holds what is heavy: ropes and rubble cost her half.
func effort(vigour: float) -> float:
	return vigour * (0.5 if companion() != "" else 1.0)


func end_sortie() -> Array[StringName]:
	facts.write(&"clock", mini(24, facts.read(&"clock") + 1), "sortie")
	quests.refresh()
	return survival.end_sortie()


func snapshot() -> Dictionary:
	return {
		"seed": str(run_seed), "random": random.snapshot(), "facts": facts.snapshot(), "survival": survival.snapshot(),
		"lantern": {"fuel": lantern.fuel, "state": lantern.state}, "bag": bag.contents(),
		"place": place, "x": position.x, "y": position.y, "play_seconds": play_seconds,
		"testimony": testimony, "testimony_left": testimony_left,
	}


## Returns null when the data is not a journey. The caller then offers a backup.
static func from_snapshot(data: Dictionary) -> Session:
	if not _well_formed(data):
		return null
	var session: Session = Session.new((data["seed"] as String).to_int())
	session.random.restore(data["random"])
	session.facts.restore(data["facts"])
	session.survival.restore(data["survival"])
	session.lantern.fuel = clampf(data["lantern"]["fuel"], 0.0, Lantern.CAPACITY)
	session.lantern.set_state(clampi(int(data["lantern"]["state"]), 0, 2) as Lantern.State)
	session.bag.restore(data["bag"])
	session.place = data["place"]
	session.position = Vector2(data["x"], data["y"])
	session.play_seconds = data["play_seconds"]
	session.testimony = data["testimony"]
	session.testimony_left = data["testimony_left"]
	return session


## Compares the shape with a fresh journey, so a hand-edited file cannot crash the game.
static func _well_formed(data: Dictionary) -> bool:
	var pattern: Dictionary = JSON.parse_string(JSON.stringify(Session.new(0).snapshot()))
	if not _same_shape(pattern, data):
		return false
	for table: Dictionary in [data["bag"], data["survival"]["statuses"], data["survival"]["untreated"]]:
		if not table.values().all(func(value: Variant) -> bool: return value is float or value is int):
			return false
	return true


static func _same_shape(pattern: Dictionary, data: Dictionary) -> bool:
	for key: String in pattern:
		var value: Variant = data.get(key)
		if pattern[key] is Dictionary:
			if not value is Dictionary or not _same_shape(pattern[key], value):
				return false
		elif pattern[key] is float:
			if not (value is float or value is int):
				return false
		elif typeof(value) != typeof(pattern[key]):
			return false
	return true


func _apply_item(use: Dictionary, part: StringName) -> bool:
	var helped: bool = false
	if use.has("fuel") and lantern.fuel < Lantern.CAPACITY:
		lantern.add_fuel(use["fuel"])
		helped = true
	if use.get("stops_bleeding", false) and (body.statuses.has(&"bleeding") or body.blood < HeroBody.BLOOD_MAX):
		body.statuses.erase(&"bleeding")
		body.lose_blood(-int(use["blood"]))
		helped = true
	if use.get("treats_wound", false) and part in HeroBody.PARTS:
		helped = survival.treat(part)
	if use.get("cures_infection", false) and survival.infected:
		survival.infected = false
		helped = true
	if use.has("hunger") and survival.hunger < Survival.FULL:
		survival.hunger = minf(Survival.FULL, survival.hunger + use["hunger"])
		survival.shake_mind(-float(use.get("mind", 0)))
		helped = true
	return helped
