class_name DepthRoute
extends WellRoutes
## Plays the way below with the keyboard and burns nobody: Vedan, the sentry's name, Hald, the mine, the cradle, the Mother.


func _init(main: Main) -> void:
	super(main, "")


func _label() -> String:
	return "depth route"


func _route() -> void:
	await _choose("start")
	await _until("the journey starts", func() -> bool: return _main.game != null)
	if _failed != "":
		return
	await _talk_to("vedan", ["dlg.vedan.ask_lantern", "dlg.vedan.refuse", "dlg.vedan.ask_before", "dlg.vedan.leave"])
	await _go_to_room("village")
	await _go_to_room("forest")
	await _face(&"room.forest.dog", 1)
	await _bandage()
	await _go_to_room("crypt_threshold")
	await _shutter(true)
	await _use("plate")
	await _choose("close")
	await _shutter(false)
	await _face(&"room.crypt_threshold.guard", 2)
	await _talk_to("hald", ["dlg.hald.ask_door", "dlg.hald.leave"])
	await _rest()
	await _go_to_room("forest")
	await _go_to_room("kilns")
	await _use("names")
	await _choose("close")
	await _use("front")
	await _choose("close")
	await _climb("dug", "mine_drift")
	await _shutter(true)
	await _use("cradle")
	await _choose("close")
	await _bandage()
	await _climb("down", "mine_nest")
	await _shutter(false)
	await _face(&"room.mine_nest.mother", 2)
	for quest: String in ["first_name", "warm_shaft"]:
		var outcome: String = "" if _failed != "" else _game().session.quests.outcome(quest)
		_check("%s ends as '%s'" % [quest, outcome], outcome == {"first_name": "dark", "warm_shaft": "quieted"}[quest])


## Home to sleep, and back to the forest.
func _rest() -> void:
	for room: String in ["forest", "village", "keeper_house"]:
		await _go_to_room(room)
	await _use("stove")
	await _choose("sleep")
	await _go_to_room("village")


func _fact(id: StringName) -> Variant:
	return _game().session.facts.read(id)


## Walks up to the enemy in the room until the fact about it has the wanted value.
func _face(fact: StringName, value: int) -> void:
	var left_time: float = STEP_LIMIT
	while _failed == "" and _fact(fact) != value:
		if _game().mode == Game.Mode.FIGHT:
			_release_all()
			await _win_fight()
		elif _game().world.foes.size() > 0:
			_steer(RoomMap.cell_at(_game().world.foes[0].at))
		await get_tree().physics_frame
		left_time -= get_physics_process_delta_time()
		if left_time <= 0.0:
			_failed = fact
	_release_all()


## The weak part, as a player who has met this enemy before.
func _target(foe: EnemyState) -> String:
	var weak: String = foe.definition["weak_part"]
	if weak != "" and foe.has_part(StringName(weak)) and foe.definition["parts"][weak].get("vital", false):
		return weak
	return "torso" if foe.has_part(&"torso") else "trunk"


## Says the name as soon as the enemy can hear it.
func _win_fight() -> void:
	while _failed == "" and _game().fight.outcome == Combat.Outcome.RUNNING:
		var fight: Combat = _game().fight
		var foe: EnemyState = fight.enemies[0]
		var first: String = foe.definition.get("naming", {}).get("after_losing", "")
		var deaf: bool = first != "" and foe.has_part(StringName(first))
		if fight.can_name(0) and not deaf:
			await _choose("open:more")
			await _choose("name:0")
		elif fight.read()[0].get("maiming_now", false) or fight.hero.stamina < CombatRules.COST_STRIKE:
			await _choose("brace")
		elif fight.hero.blood < 45 and fight.supplies["bandage"] > 0 and fight.can_minor():
			await _choose("open:more")
			await _choose("item:bandage")
		else:
			await _choose("open:strike")
			await _choose("strike:0:" + (first if deaf and fight.can_name(0) else _target(foe)))
	await _choose("done")
	await _until("the fight ends", func() -> bool: return _game().mode == Game.Mode.EXPLORE)
