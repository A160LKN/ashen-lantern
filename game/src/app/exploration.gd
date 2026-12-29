class_name Exploration
extends RefCounted
## Real-time simulation of the current room. The view only draws it.

enum Happening { NONE, EXIT, FIGHT, EYES_OPEN }

const WALK: float = 80.0
const RUN: float = 140.0
const SNEAK: float = 45.0
const FOE_PATROL: float = 40.0
const FOE_CHASE: float = 115.0
const NOISE_SNEAK: float = 1.0
const NOISE_WALK: float = 4.0
const NOISE_RUN: float = 9.0
const REACH: float = 44.0
const TOUCH: float = 22.0
## How far behind her the companion walks, in pixels.
const ALLY_BEHIND: float = 40.0
const TESTIMONY_SECONDS: float = 90.0


class Foe:
	extends RefCounted
	var thing: String
	var enemy: String
	var at: Vector2
	var facing: Vector2 = Vector2.LEFT
	var senses: EnemySenses = EnemySenses.new()
	var patrol: Array[Vector2i] = []
	var goal: int = 0


var session: Session
var rooms: Dictionary
var map: RoomMap
var hero_at: Vector2
var facing: Vector2 = Vector2.DOWN
var moving: bool = false
var foes: Array[Foe] = []
var exit: Dictionary = {}
var caught_by: Foe
## True when the enemy reached her from behind and moves first.
var caught_from_behind: bool = false
var ally_at: Vector2
var ally_moving: bool = false
## Where she has walked. He puts his feet only where hers have been, so he never meets a wall.
var _trail: PackedVector2Array = []


func _init(journey: Session, all_rooms: Dictionary) -> void:
	session = journey
	rooms = all_rooms
	enter(session.place, session.position)


static func fact_declarations(all_rooms: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for room: String in all_rooms:
		for thing: String in all_rooms[room]["things"]:
			if all_rooms[room].has("trace"):
				out["trace." + room] = {"type": "bool", "default": false}
			if all_rooms[room]["things"][thing]["type"] in ["pickup", "foe"]:
				out["room.%s.%s" % [room, thing]] = {"type": "int", "default": 0}
	return out


func enter(room: String, at: Vector2) -> void:
	session.place = room
	map = RoomMap.new(rooms[room]["rows"])
	hero_at = at
	if not map.walkable(RoomMap.cell_at(at)):
		hero_at = _arrival(rooms[room]["start"])
	session.position = hero_at
	exit = {}
	_trail.clear()
	ally_at = hero_at
	refresh_foes()


func things() -> Dictionary:
	var out: Dictionary = {}
	var all: Dictionary = rooms[session.place]["things"]
	for id: String in all:
		if _present(id, all[id]):
			out[id] = all[id]
	return out


func is_lit() -> bool:
	return session.lantern.state != Lantern.State.SHUTTERED


## Some things and people exist only with the lantern open, or only with it shut.
func light_matters() -> bool:
	return (rooms[session.place]["things"] as Dictionary).values().any(func(thing: Dictionary) -> bool: return thing.has("light"))


## The closest thing she can reach and see.
func nearby() -> String:
	var best: String = ""
	var best_distance: float = REACH
	var present: Dictionary = things()
	for id: String in present:
		var at: Vector2 = RoomMap.center(_cell(present[id]["at"]))
		var distance: float = hero_at.distance_to(at)
		if present[id]["type"] != "foe" and distance <= best_distance and map.sees(hero_at, at):
			best = id
			best_distance = distance
	return best


## A calm enemy within reach can be attacked first.
func ambush_target() -> Foe:
	for foe: Foe in foes:
		if foe.senses.state == EnemySenses.State.CALM and foe.at.distance_to(hero_at) <= REACH:
			return foe
	return null


func step(delta: float, direction: Vector2, wants_run: bool, sneaking: bool) -> Happening:
	moving = direction != Vector2.ZERO
	var running: bool = moving and wants_run and not sneaking and session.body.crippled_legs() == 0
	session.lantern.advance(delta)
	if session.testimony_left > 0.0:
		session.testimony_left = maxf(0.0, session.testimony_left - delta)
	var lit: bool = session.lantern.state != Lantern.State.SHUTTERED or rooms[session.place].get("lit", false)
	running = session.survival.advance(delta, lit, running)
	session.play_seconds += delta
	if moving:
		facing = direction.normalized()
		var speed: float = SNEAK if sneaking else (RUN if running else WALK)
		speed *= 1.0 - 0.25 * session.body.crippled_legs()
		if session.bag.load_level() == Inventory.Load.OVERLOADED:
			speed *= 0.7
		hero_at = map.slide(hero_at, facing * speed * delta)
	_step_ally()
	session.position = hero_at
	for way: Dictionary in rooms[session.place]["exits"]:
		if RoomMap.cell_at(hero_at) == _cell(way["at"]):
			exit = way
			return Happening.EXIT
	var noise: float = 0.0
	if moving:
		noise = NOISE_SNEAK if sneaking else (NOISE_RUN if running else NOISE_WALK)
	var eyes_open: bool = session.rites.advance(delta, is_lit())
	var happening: Happening = _step_foes(delta, noise * session.rites.noise_factor())
	return Happening.EYES_OPEN if eyes_open and happening == Happening.NONE else happening


func _step_ally() -> void:
	ally_moving = false
	if _trail.is_empty() or _trail[-1].distance_to(hero_at) >= 1.0:
		_trail.append(hero_at)
	var way: float = 0.0
	for i: int in range(_trail.size() - 1, 0, -1):
		way += _trail[i].distance_to(_trail[i - 1])
		if way >= ALLY_BEHIND:
			ally_moving = ally_at != _trail[i - 1]
			ally_at = _trail[i - 1]
			_trail = _trail.slice(i - 1)
			return


func leave_through(way: Dictionary) -> void:
	enter(way["to"], _arrival(way["arrive"]))


func refresh_foes() -> void:
	foes.clear()
	caught_by = null
	var present: Dictionary = things()
	for id: String in present:
		if present[id]["type"] != "foe":
			continue
		var foe: Foe = Foe.new()
		foe.thing = id
		foe.enemy = present[id]["enemy"]
		for point: Array in present[id]["patrol"]:
			foe.patrol.append(_cell(point))
		foe.at = RoomMap.center(foe.patrol[0])
		foes.append(foe)


## After running away the enemy starts searching where it stands, far enough to breathe.
func push_away(foe: Foe) -> void:
	foe.at = RoomMap.center(foe.patrol[0])
	foe.senses = EnemySenses.new()
	hero_at = _arrival(rooms[session.place]["start"])


func _step_foes(delta: float, noise: float) -> Happening:
	for foe: Foe in foes:
		var noticed: bool = session.rites.unseen_left <= 0.0 and EnemySenses.notices(map, foe.at, foe.facing, hero_at, session.lantern, noise)
		var state: EnemySenses.State = foe.senses.update(delta, noticed, hero_at)
		var target: Vector2i = foe.patrol[foe.goal]
		if state == EnemySenses.State.ALERT:
			foe.facing = (foe.senses.last_known - foe.at).normalized()
			continue
		if state == EnemySenses.State.CALM and foe.at.distance_to(RoomMap.center(target)) < 4.0:
			foe.goal = (foe.goal + 1) % foe.patrol.size()
		elif state != EnemySenses.State.CALM:
			target = RoomMap.cell_at(foe.senses.last_known)
		_walk(foe, target, (FOE_CHASE if state == EnemySenses.State.CHASE else FOE_PATROL) * delta)
		if state == EnemySenses.State.CHASE and foe.at.distance_to(hero_at) <= TOUCH:
			caught_by = foe
			caught_from_behind = facing.dot(foe.at - hero_at) < 0.0
			return Happening.FIGHT
	return Happening.NONE


func _walk(foe: Foe, target: Vector2i, distance: float) -> void:
	var from: Vector2i = RoomMap.cell_at(foe.at)
	var next: Vector2 = foe.senses.last_known if from == target and foe.senses.state != EnemySenses.State.CALM else RoomMap.center(target)
	var way: Array[Vector2i] = map.path(from, target)
	if way.size() > 0:
		next = RoomMap.center(way[0])
	if next != foe.at:
		foe.facing = (next - foe.at).normalized()
		foe.at = foe.at.move_toward(next, distance)


func _present(id: String, thing: Dictionary) -> bool:
	if not Condition.holds(thing.get("when", ""), session.facts):
		return false
	if thing.has("testimony") and (session.testimony != thing["testimony"] or session.testimony_left <= 0.0):
		return false
	if thing.has("light") and (thing["light"] == "lit") != is_lit():
		return false
	match thing["type"]:
		"pickup", "foe":
			return session.facts.read(StringName("room.%s.%s" % [session.place, id])) == 0
		"ash":
			return session.register.fate(thing["name"]) == AshRegister.Fate.UNKNOWN
	return true


static func _cell(point: Array) -> Vector2i:
	return Vector2i(int(point[0]), int(point[1]))


static func _arrival(point: Array) -> Vector2:
	return RoomMap.center(_cell(point))
