class_name Survival
extends RefCounted
## Vigour, hunger and mind between fights. Design source: GAME_DESIGN_DOCUMENT.md, section 8.

enum Perception { STEADY, SOUNDS, FALSE_THINGS, LOST }

const FULL: float = 100.0
const RUN_PER_SECOND: float = 6.0
const RECOVER_PER_SECOND: float = 1.7
const HUNGER_PER_MINUTE: float = 1.0
const DARK_MIND_PER_MINUTE: float = 1.0
const FEAR_FADE_PER_SECOND: float = 2.0
const CAP_LOSS_PER_SORTIE: float = 10.0
const LOWEST_CAP: float = 40.0
const HUNGRY_BELOW: float = 30.0
const HUNGRY_CAP_LOSS: float = 15.0
const SORTIES_TO_SCAR: int = 2
const INFECTION_BLOOD: int = 10

var body: HeroBody
var vigour: float = FULL
var hunger: float = FULL
var mind: float = FULL
var fear: float = 0.0
var infected: bool = false
var sorties_awake: int = 0
var untreated: Dictionary[StringName, int] = {}


func _init(hero_body: HeroBody) -> void:
	body = hero_body


func vigour_cap() -> float:
	var cap: float = FULL - CAP_LOSS_PER_SORTIE * sorties_awake
	if hunger < HUNGRY_BELOW:
		cap -= HUNGRY_CAP_LOSS
	if body.wounds[&"torso"] >= HeroBody.Wound.HEAVY:
		cap -= HUNGRY_CAP_LOSS
	return maxf(LOWEST_CAP, cap)


## Exploration time. Returns false when she is too tired to keep running.
func advance(seconds: float, lit: bool, running: bool) -> bool:
	hunger = maxf(0.0, hunger - HUNGER_PER_MINUTE * seconds / 60.0)
	fear = maxf(0.0, fear - FEAR_FADE_PER_SECOND * seconds)
	if not lit:
		mind = maxf(0.0, mind - DARK_MIND_PER_MINUTE * seconds / 60.0)
	if running and vigour > 0.0:
		vigour = maxf(0.0, vigour - RUN_PER_SECOND * seconds)
		return vigour > 0.0
	vigour = minf(vigour_cap(), vigour + RECOVER_PER_SECOND * seconds)
	return false


func shake_mind(amount: float) -> void:
	mind = clampf(mind - amount, 0.0, FULL)


## Fear loads the mind only while its cause is near.
func perception() -> Perception:
	var steady: float = mind - fear
	if steady < 15.0:
		return Perception.LOST
	if steady < 35.0:
		return Perception.FALSE_THINGS
	return Perception.SOUNDS if steady < 60.0 else Perception.STEADY


func enter_fight() -> void:
	body.stamina = clampi(roundi(vigour / 10.0), 1, CombatRules.STAMINA_MAX)


## Returns the parts whose neglected wounds have just turned into scars.
func end_sortie() -> Array[StringName]:
	sorties_awake += 1
	if infected:
		body.lose_blood(mini(INFECTION_BLOOD, body.blood - 1))
	var scarred: Array[StringName] = []
	for part: StringName in HeroBody.PARTS:
		if body.wounds[part] != HeroBody.Wound.HEAVY:
			untreated.erase(part)
			continue
		untreated[part] = untreated.get(part, 0) + 1
		infected = true
		if untreated[part] >= SORTIES_TO_SCAR:
			body.wounds[part] = HeroBody.Wound.NONE
			body.scars[part] = true
			untreated.erase(part)
			scarred.append(part)
	vigour = minf(vigour, vigour_cap())
	return scarred


func sleep() -> void:
	sorties_awake = 0
	hunger = maxf(0.0, hunger - 10.0)
	body.lose_blood(-15 if hunger < HUNGRY_BELOW else -35)
	body.statuses.clear()
	mind = minf(FULL, mind + 15.0)
	fear = 0.0
	for part: StringName in HeroBody.PARTS:
		if body.wounds[part] == HeroBody.Wound.LIGHT:
			body.wounds[part] = HeroBody.Wound.NONE
	vigour = vigour_cap()


## A treated heavy wound becomes a light one. A lost limb stays lost.
func treat(part: StringName) -> bool:
	if body.wounds[part] != HeroBody.Wound.HEAVY:
		return false
	body.wounds[part] = HeroBody.Wound.LIGHT
	untreated.erase(part)
	return true


func snapshot() -> Dictionary:
	return {
		"vigour": vigour, "hunger": hunger, "mind": mind, "infected": infected, "awake": sorties_awake,
		"untreated": untreated.duplicate(), "blood": body.blood, "wounds": body.wounds.duplicate(),
		"scars": body.scars.keys(), "statuses": body.statuses.duplicate(),
	}


func restore(data: Dictionary) -> void:
	vigour = clampf(data["vigour"], 0.0, FULL)
	hunger = clampf(data["hunger"], 0.0, FULL)
	mind = clampf(data["mind"], 0.0, FULL)
	infected = data["infected"]
	sorties_awake = int(data["awake"])
	body.blood = clampi(int(data["blood"]), 1, HeroBody.BLOOD_MAX)
	untreated.clear()
	body.scars.clear()
	body.statuses.clear()
	for part: StringName in HeroBody.PARTS:
		body.wounds[part] = clampi(int(data["wounds"][String(part)]), 0, HeroBody.Wound.LOST) as HeroBody.Wound
		if data["untreated"].has(String(part)):
			untreated[part] = int(data["untreated"][String(part)])
		if String(part) in data["scars"]:
			body.scars[part] = true
	for status: String in data["statuses"]:
		body.statuses[StringName(status)] = int(data["statuses"][status])
