class_name HeroBody
extends RefCounted
## Blood, stamina and wounds of the heroine. Outlives a single fight.

enum Wound { NONE, LIGHT, HEAVY, LOST }

const PARTS: Array[StringName] = [&"head", &"torso", &"left_arm", &"right_arm", &"left_leg", &"right_leg"]
const LIMBS: Array[StringName] = [&"left_arm", &"right_arm", &"left_leg", &"right_leg"]
const BLOOD_MAX: int = 100

var blood: int = BLOOD_MAX
var stamina: int = CombatRules.STAMINA_MAX
var wounds: Dictionary[StringName, Wound] = {}
var statuses: Dictionary[StringName, int] = {}
var scars: Dictionary[StringName, bool] = {}


func _init() -> void:
	for part: StringName in PARTS:
		wounds[part] = Wound.NONE


func is_dead() -> bool:
	return blood <= 0


func lose_blood(amount: int) -> void:
	blood = clampi(blood - amount, 0, BLOOD_MAX)


func spend(cost: int) -> bool:
	if stamina < cost:
		return false
	stamina -= cost
	return true


## Only a warned maiming blow on a heavily wounded limb takes it off.
func wound_from(part: StringName, damage: int, maims: bool) -> Wound:
	var before: Wound = wounds[part]
	if maims and before == Wound.HEAVY and part in LIMBS and damage >= CombatRules.LIGHT_WOUND_FROM:
		wounds[part] = Wound.LOST
	elif damage >= CombatRules.HEAVY_WOUND_FROM:
		wounds[part] = maxi(before, Wound.HEAVY) as Wound
	elif damage >= CombatRules.LIGHT_WOUND_FROM:
		wounds[part] = maxi(before, mini(before + 1, Wound.HEAVY)) as Wound
	return wounds[part]


func strike_penalty() -> float:
	return [0.0, 0.05, 0.12, 0.20][wounds[&"right_arm"]] + (0.03 if scars.has(&"right_arm") else 0.0)


func crippled_legs() -> int:
	return int(wounds[&"left_leg"] >= Wound.HEAVY) + int(wounds[&"right_leg"] >= Wound.HEAVY)
