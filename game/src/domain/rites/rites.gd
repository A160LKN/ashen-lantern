class_name Rites
extends RefCounted
## Ash, words and a price that comes later. Design source: GAME_DESIGN_DOCUMENT.md, section 9.
## What she has learned lives in the facts `rite.<id>`; here is only what lasts for a while.

const UNSEEN_SECONDS: float = 60.0
const WATCHED_SECONDS: float = 60.0
## The room looks back: every step is heard twice as far.
const WATCHED_NOISE: float = 2.0
const ATTENTION_MAX: int = 10
## From here on something whispers when the lantern is shut.
const WHISPERS_FROM: int = 3

var unseen_left: float = 0.0
var watched_left: float = 0.0


func close_eyes() -> void:
	unseen_left = UNSEEN_SECONDS
	watched_left = 0.0


## Light opens the eyes at once. Returns true at the moment the room begins to look back.
func advance(seconds: float, lit: bool) -> bool:
	if unseen_left > 0.0:
		unseen_left = 0.0 if lit else maxf(0.0, unseen_left - seconds)
		if unseen_left == 0.0:
			watched_left = WATCHED_SECONDS
			return true
	else:
		watched_left = maxf(0.0, watched_left - seconds)
	return false


func noise_factor() -> float:
	return WATCHED_NOISE if watched_left > 0.0 else 1.0


func snapshot() -> Dictionary:
	return {"unseen": unseen_left, "watched": watched_left}


func restore(data: Dictionary) -> void:
	unseen_left = clampf(data["unseen"], 0.0, UNSEEN_SECONDS)
	watched_left = clampf(data["watched"], 0.0, WATCHED_SECONDS)
