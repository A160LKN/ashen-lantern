class_name Lantern
extends RefCounted
## Lantern rules: states, fuel and burn. No scene access; time is passed in.

enum State { SHUTTERED, LOW, OPEN }

const CAPACITY: float = 100.0
const FLARE_COST: float = 30.0
const BURN_PER_MINUTE: Dictionary[State, float] = {
	State.SHUTTERED: 0.0, State.LOW: 3.0, State.OPEN: 9.0,
}
const RADIUS_TILES: Dictionary[State, float] = {
	State.SHUTTERED: 1.5, State.LOW: 4.0, State.OPEN: 8.0,
}
const VISIBILITY: Dictionary[State, float] = {
	State.SHUTTERED: 0.3, State.LOW: 1.0, State.OPEN: 2.2,
}

var fuel: float = CAPACITY
var state: State = State.LOW
var _last_lit: State = State.LOW


func advance(seconds: float) -> void:
	fuel = maxf(0.0, fuel - BURN_PER_MINUTE[state] * maxf(0.0, seconds) / 60.0)
	if fuel <= 0.0:
		state = State.SHUTTERED


## Returns false when there is nothing left to burn.
func set_state(next: State) -> bool:
	if next != State.SHUTTERED and fuel <= 0.0:
		return false
	state = next
	if next != State.SHUTTERED:
		_last_lit = next
	return true


func toggle_shutter() -> bool:
	return set_state(_last_lit if state == State.SHUTTERED else State.SHUTTERED)


func flare() -> bool:
	if fuel < FLARE_COST:
		return false
	fuel -= FLARE_COST
	return true


## Combat burns fuel per round. Running dry closes the lantern.
func burn(amount: float) -> void:
	fuel = maxf(0.0, fuel - maxf(0.0, amount))
	if fuel <= 0.0:
		state = State.SHUTTERED


## Returns the amount that did not fit, so nothing is lost silently.
func add_fuel(amount: float) -> float:
	var room: float = CAPACITY - fuel
	var used: float = clampf(amount, 0.0, room)
	fuel += used
	return amount - used


func radius_tiles() -> float:
	return RADIUS_TILES[state]


func visibility() -> float:
	return VISIBILITY[state]
