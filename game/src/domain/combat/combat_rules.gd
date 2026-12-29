class_name CombatRules
extends RefCounted
## Numbers of the combat model. Design source: GAME_DESIGN_DOCUMENT.md, section 6.

const BASE_HIT: float = 0.85
const MIN_HIT: float = 0.10
const MAX_HIT: float = 0.95
const SPREAD: float = 0.15

const FUEL_PER_ROUND: Dictionary[Lantern.State, float] = {
	Lantern.State.SHUTTERED: 0.0, Lantern.State.LOW: 1.0, Lantern.State.OPEN: 5.0,
}
const HERO_HIT_LIGHT: Dictionary[Lantern.State, float] = {
	Lantern.State.SHUTTERED: -0.30, Lantern.State.LOW: 0.0, Lantern.State.OPEN: 0.10,
}
const ENEMY_HIT_LIGHT: Dictionary[Lantern.State, float] = {
	Lantern.State.SHUTTERED: -0.20, Lantern.State.LOW: -0.05, Lantern.State.OPEN: 0.10,
}
const WEAK_POINT_IN_OPEN_LIGHT: float = 1.35

## Damage kept after defending. The light matters because it tells what to defend.
const KEPT_RIGHT_PART: float = 0.25
const KEPT_WRONG_PART: float = 0.85
const KEPT_BRACED: float = 0.35
const KEPT_BRACED_BLIND: float = 0.85

const STAMINA_MAX: int = 10
const STAMINA_REGEN: int = 2
const COST_STRIKE: int = 2
const COST_HEAVY: int = 6
## What an armoured companion loses from a blow meant for her.
const ALLY_KEPT: float = 0.7
const ALLY_STRENGTH: int = 60
const COST_RITE: int = 4
const COST_DEFEND: int = 1
const COST_STEP_BACK: int = 1
const COST_FLEE: int = 3

const HEAVY_FACTOR: float = 1.8
const STUNNED_FACTOR: float = 1.5
const STEP_BACK_HIT: float = -0.15
const BLEED_PER_ROUND: int = 3
const BURN_PER_ROUND: int = 4
const BANDAGE_BLOOD: int = 12

## A hit this hard leaves a light or a heavy wound.
const LIGHT_WOUND_FROM: int = 10
const HEAVY_WOUND_FROM: int = 18


static func hit_chance(raw: float) -> float:
	return clampf(raw, MIN_HIT, MAX_HIT)


## roll is 0..1; the result never leaves the promised spread of 15%.
static func spread(roll: float) -> float:
	return 1.0 - SPREAD + roll * SPREAD * 2.0
