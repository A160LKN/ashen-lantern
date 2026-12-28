class_name EnemySenses
extends RefCounted
## Calm -> alert -> chase -> search -> calm. Numbers: design document, section 11.1.

enum State { CALM, ALERT, CHASE, SEARCH }

const SIGHT_TILES: float = 7.0
const LIGHT_TILES: float = 14.0
const HALF_CONE: float = deg_to_rad(50.0)
const ALERT_SECONDS: float = 1.5
const CALM_DOWN_SECONDS: float = 3.0
const LOSE_SECONDS: float = 2.0
const SEARCH_SECONDS: float = 20.0

var state: State = State.CALM
var last_known: Vector2 = Vector2.ZERO
var _timer: float = 0.0


func update(delta: float, noticed: bool, hero_at: Vector2) -> State:
	if noticed:
		last_known = hero_at
	match state:
		State.CALM:
			if noticed:
				_to(State.ALERT)
		State.ALERT:
			_timer += delta if noticed else -delta * ALERT_SECONDS / CALM_DOWN_SECONDS
			if _timer >= ALERT_SECONDS:
				_to(State.CHASE)
			elif _timer < 0.0:
				_to(State.CALM)
		State.CHASE:
			_timer = 0.0 if noticed else _timer + delta
			if _timer >= LOSE_SECONDS:
				_to(State.SEARCH)
		State.SEARCH:
			_timer += delta
			if noticed:
				_to(State.CHASE)
			elif _timer >= SEARCH_SECONDS:
				_to(State.CALM)
	return state


static func notices(map: RoomMap, eye: Vector2, facing: Vector2, hero_at: Vector2, lantern: Lantern, noise_tiles: float) -> bool:
	var tiles: float = eye.distance_to(hero_at) / RoomMap.TILE
	var clear: bool = map.sees(eye, hero_at)
	if tiles <= (noise_tiles if clear else noise_tiles / 2.0):
		return true
	if not clear:
		return false
	if lantern.state == Lantern.State.OPEN and tiles <= LIGHT_TILES:
		return true
	var inside: bool = absf(facing.angle_to(hero_at - eye)) <= HALF_CONE
	return inside and tiles <= minf(LIGHT_TILES, SIGHT_TILES * lantern.visibility())


func _to(next: State) -> void:
	state = next
	_timer = 0.0
