class_name PlaythroughBot
extends Node
## Plays the build through real key events: menu, walk, talk, fight, treat, save, quit, load, die, recover.
## It reads the game to decide, but acts only with the keyboard.

const STEP_LIMIT: float = 45.0
const SPEED: float = 3.0
const MARK: StringName = &"bot"

var _main: Main
var _short: bool
var _held: Array[Key] = []
var _failed: String = ""
var _started: int = 0


func _init(main: Main, short: bool) -> void:
	_main = main
	_short = short


func _ready() -> void:
	_started = Time.get_ticks_msec()
	Engine.time_scale = SPEED
	_play.call_deferred()


## Someone typing on the real keyboard must not spoil the run.
func _input(event: InputEvent) -> void:
	if event is InputEventKey and not event.has_meta(MARK):
		print("ignored a key from outside: ", (event as InputEventKey).as_text_physical_keycode())
		get_viewport().set_input_as_handled()


func _play() -> void:
	await _route()
	_release_all()
	var seconds: float = (Time.get_ticks_msec() - _started) / 1000.0
	if _failed != "":
		_print_state()
	print("%s: %s in %.0f s, locale=%s" % [_label(), "ok" if _failed == "" else "FAILED at " + _failed, seconds, TranslationServer.get_locale()])
	get_tree().quit(0 if _failed == "" else 1)


func _label() -> String:
	return "smoke" if _short else "playthrough"


func _route() -> void:
	await _begin_and_talk()
	if not _short:
		await _fight_and_gather()
		await _save_quit_and_continue()
		await _die_and_recover()


func _print_state() -> void:
	var list: MenuList = _active_list()
	if list != null:
		print("list: ", list.ids(), " focus: '", list.focused_id(), "' ready: ", list.ready_to_choose())
	if _game() != null:
		var session: Session = _game().session
		print("mode: ", Game.Mode.keys()[_game().mode], " place: ", session.place, " at: ", session.position, " blood: ", session.body.blood)
		if _game().fight != null:
			print("fight: round ", _game().fight.round_number, " outcome ", _game().fight.outcome, " stamina ", _game().fight.hero.stamina)


func _begin_and_talk() -> void:
	await _choose("start")
	await _until("the journey starts", func() -> bool: return _main.game != null)
	if _failed != "":
		return
	var before: Lantern.State = _game().session.lantern.state
	await _tap(KEY_F)
	_check("one press toggles the lantern once", _game().session.lantern.state != before)
	await _tap(KEY_F)
	await _go_to_room("village")
	await _go_to_room("oska_house")
	await _use("oska")
	await _until("the talk opens", func() -> bool: return _game().mode == Game.Mode.DIALOGUE)
	await _talk(["dlg.oska.ask_daughter"] as Array[String])
	_check("the quest is noticed", _failed != "" or _game().session.quests.stage("two_plates") == "notice")


func _fight_and_gather() -> void:
	await _go_to_room("village")
	await _go_to_room("forest")
	await _until("the dog comes", func() -> bool: return _game().mode == Game.Mode.FIGHT, _wander)
	await _win_fight()
	var hurt: int = _game().session.body.blood if _failed == "" else 0
	_check("the fight left wounds", hurt < 100)
	await _tap(KEY_TAB)
	await _choose("use:bandage")
	_check("the bandage helped", _failed != "" or _game().session.body.blood > hurt)
	await _tap(KEY_TAB)
	await _use("moss")
	await _go_to_room("collier_hut")
	await _use("marta")
	_check("Marta is carried", _failed != "" or _game().session.register.fate("marta_fell") == AshRegister.Fate.CARRIED)


func _save_quit_and_continue() -> void:
	for room: String in ["forest", "village", "keeper_house"]:
		await _go_to_room(room)
	_check("the sortie moved the clock", _failed != "" or _game().session.facts.read(&"clock") == 1)
	await _use("stove")
	await _choose("save")
	_check("the save costs oil", _failed != "" or _game().session.bag.count("oil_flask") == 0)
	await _go_to_room("village")
	if _failed != "":
		return
	var before: Dictionary = _game().session.snapshot()
	await _tap(KEY_ESCAPE)
	await _choose("quit")
	await _until("the menu is back", func() -> bool: return _main.menu != null)
	await _choose("continue")
	await _until("the journey continues", func() -> bool: return _main.game != null)
	if _failed != "":
		return
	var after: Dictionary = _game().session.snapshot()
	for key: String in ["facts", "bag", "place", "seed"]:
		_check("%s survived" % key, JSON.stringify(before[key], "", true) == JSON.stringify(after[key], "", true))
	_check("wounds survived", JSON.stringify(before["survival"]["wounds"], "", true) == JSON.stringify(after["survival"]["wounds"], "", true))


func _die_and_recover() -> void:
	await _tap(KEY_TAB)
	await _choose("burn:marta_fell")
	await _choose("burn_now:marta_fell")
	_check("Marta is forgotten", _failed != "" or _game().session.facts.read(&"forgotten.marta_fell"))
	await _go_to_room("forest")
	await _go_to_room("collier_hut")
	await _until("the one she feared", func() -> bool: return _game().mode == Game.Mode.FIGHT, _wander)
	while _failed == "" and _game().fight != null and _game().fight.outcome == Combat.Outcome.RUNNING:
		await _choose("open:guard")
		await _choose("guard:head")
	await _choose("done")
	await _until("the death screen", func() -> bool: return _game().mode == Game.Mode.DEAD)
	await _choose("return")
	await _until("she is back by the fire", func() -> bool: return _game().mode == Game.Mode.EXPLORE)
	if _failed == "":
		_check("back at the refuge", _game().session.place == "keeper_house")
		_check("the true save remembers Marta", _game().session.register.fate("marta_fell") == AshRegister.Fate.CARRIED)


func _win_fight() -> void:
	while _failed == "" and _game().fight.outcome == Combat.Outcome.RUNNING:
		var fight: Combat = _game().fight
		if fight.read()[0].get("maiming_now", false) or fight.hero.stamina < CombatRules.COST_STRIKE:
			await _choose("brace")
			continue
		if fight.hero.blood < 35 and fight.supplies["bandage"] > 1:
			await _choose("open:more")
			await _choose("item:bandage")
			continue
		await _choose("open:strike")
		await _choose("strike:0:torso")
	await _choose("done")
	await _until("the fight ends", func() -> bool: return _game().mode == Game.Mode.EXPLORE)


## Picks the first wanted answer on offer, or else the first answer.
func _talk(wanted: Array[String]) -> void:
	while _failed == "" and _game().mode == Game.Mode.DIALOGUE:
		var runner: DialogueRunner = (_game().overlay as DialogueView).runner
		if runner.step == DialogueRunner.Step.CHOICES:
			var keys: Array = runner.choices.map(func(item: Dictionary) -> String: return item["key"])
			var known: Array[String] = wanted.filter(func(key: String) -> bool: return key in keys)
			await _choose(str(keys.find(known[0]) if known.size() > 0 else 0))
		else:
			await _tap(KEY_SPACE)


# --- Moving ---


func _go_to_room(room: String) -> void:
	if _failed != "":
		return
	for way: Dictionary in _game().world.rooms[_game().session.place]["exits"]:
		if way["to"] == room:
			await _walk_to(Exploration._cell(way["at"]), "walk to " + room, func() -> bool: return _game().session.place == room)
			return
	_failed = "no way to " + room


func _use(thing: String) -> void:
	if _failed != "":
		return
	if not _game().world.things().has(thing):
		_failed = "no " + thing
		return
	var cell: Vector2i = Exploration._cell(_game().world.things()[thing]["at"])
	await _walk_to(cell, "walk to " + thing, func() -> bool: return _game().world.nearby() == thing)
	await _tap(KEY_E)


## Holds direction keys along the shortest path. A fight on the way is fought.
func _walk_to(cell: Vector2i, what: String, done: Callable) -> void:
	var left_time: float = STEP_LIMIT
	while _failed == "" and not done.call():
		if _game().mode == Game.Mode.FIGHT:
			_release_all()
			await _win_fight()
			continue
		_steer(cell)
		await get_tree().physics_frame
		left_time -= get_physics_process_delta_time()
		if left_time <= 0.0:
			_failed = what
	_release_all()


func _steer(cell: Vector2i) -> void:
	var world: Exploration = _game().world
	var way: Array[Vector2i] = world.map.path(RoomMap.cell_at(world.hero_at), cell)
	var gap: Vector2 = RoomMap.center(way[0] if way.size() > 0 else cell) - world.hero_at
	_hold(KEY_D, gap.x > 3.0)
	_hold(KEY_A, gap.x < -3.0)
	_hold(KEY_S, gap.y > 3.0)
	_hold(KEY_W, gap.y < -3.0)


func _wander() -> void:
	_steer(RoomMap.cell_at(_game().world.foes[0].at) if _game().world.foes.size() > 0 else Vector2i(9, 5))


# --- Keys ---


func _choose(id: String) -> void:
	var limit: float = STEP_LIMIT
	while _failed == "" and limit > 0.0:
		var list: MenuList = _active_list()
		if list != null and id in list.ids() and list.ready_to_choose():
			if list.focused_id() == id:
				await _tap(KEY_E)
				return
			await _tap(KEY_S)
		else:
			await get_tree().process_frame
		limit -= get_process_delta_time()
	if _failed == "":
		_failed = "choose " + id


func _active_list() -> MenuList:
	var found: MenuList = null
	for node: Node in get_tree().get_nodes_in_group(MenuList.GROUP):
		if (node as MenuList).is_visible_in_tree() and not node.is_queued_for_deletion() and node.get_child_count() > 0:
			found = node
	return found


func _until(what: String, done: Callable, meanwhile: Callable = Callable()) -> void:
	var left_time: float = STEP_LIMIT
	while _failed == "" and not done.call():
		if meanwhile.is_valid():
			meanwhile.call()
		await get_tree().physics_frame
		left_time -= get_physics_process_delta_time()
		if left_time <= 0.0:
			_failed = what
	_release_all()


func _tap(key: Key) -> void:
	_send(key, true)
	await get_tree().process_frame
	_send(key, false)
	await get_tree().process_frame
	await get_tree().process_frame


func _hold(key: Key, down: bool) -> void:
	if down != (key in _held):
		_send(key, down)
		if down:
			_held.append(key)
		else:
			_held.erase(key)


func _release_all() -> void:
	for key: Key in _held.duplicate():
		_hold(key, false)


static func _send(key: Key, down: bool) -> void:
	var event: InputEventKey = InputEventKey.new()
	event.physical_keycode = key
	event.pressed = down
	event.set_meta(MARK, true)
	Input.parse_input_event(event)


func _check(what: String, passed: bool) -> void:
	if not passed and _failed == "":
		_failed = what


func _game() -> Game:
	return _main.game
