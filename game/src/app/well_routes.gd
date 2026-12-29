class_name WellRoutes
extends PlaythroughBot
## Plays "Whose Well" to one chosen outcome with the keyboard: together, exposed, silent, killed or ignored.

const OUTCOMES: Array[String] = ["together", "exposed", "silent", "killed", "ignored"]
const DEADLINE: int = 7

var _outcome: String


func _init(main: Main, outcome: String) -> void:
	super(main, false)
	_outcome = outcome


func _label() -> String:
	return "well route " + _outcome


func _route() -> void:
	_check("a known outcome", _outcome in OUTCOMES)
	await _choose("start")
	await _until("the journey starts", func() -> bool: return _main.game != null)
	if _failed != "":
		return
	await _go_to_room("village")
	match _outcome:
		"together":
			await _together()
		"exposed":
			await _admit(["dlg.bram.tell_all", "dlg.bram.tell_anyway"])
			_check("Bram has left", _failed != "" or not _game().world.things().has("bram"))
		"silent":
			await _admit(["dlg.bram.say_nothing"])
			await _use("thanks")
			_check("silence is paid in oil", _failed != "" or _game().session.bag.count("oil_flask") == 3)
		"killed":
			await _killed()
		"ignored":
			await _ignored()
	if _failed == "":
		var outcome: String = _game().session.quests.outcome("whose_well")
		_check("the outcome is '%s'" % outcome, outcome == _outcome)


## Pim trades the secret, Bram admits it.
func _admit(answers: Array[String]) -> void:
	await _go_to_room("well_yard")
	await _talk_to("pim", ["dlg.pim.ask_quiet", "dlg.pim.ashes"])
	var picks: Array[String] = ["dlg.bram.quiet_one"]
	picks.append_array(answers)
	await _talk_to("bram", picks)


func _together() -> void:
	await _admit(["dlg.bram.go_together"])
	await _climb("descent", "well_bottom")
	await _shutter(true)
	await _talk_to("bram_below", [])
	await _talk_to("lars", [])
	await _climb("climb", "well_yard")
	await _talk_to("lars_home", [])
	await _talk_to("bram", [])


## First he talks in the dark, then the lantern opens and he attacks.
func _killed() -> void:
	await _go_to_room("forest")
	await _use("rope")
	await _go_to_room("village")
	await _go_to_room("keeper_house")
	await _use("stove")
	await _choose("sleep")
	await _go_to_room("village")
	await _go_to_room("well_yard")
	_check("no way down before she looks", _failed != "" or not _game().world.things().has("descent"))
	await _bandage()
	await _use("grate")
	await _choose("close")
	await _climb("descent", "well_bottom")
	await _shutter(true)
	_check("nobody attacks in the dark", _failed != "" or _game().world.foes.is_empty())
	await _talk_to("lars", ["dlg.lars.wait"])
	_check("he answered", _failed != "" or _game().session.facts.read(&"lars.met"))
	await _shutter(false)
	await _until("the light makes him attack", func() -> bool: return _game().mode == Game.Mode.FIGHT)
	_check("he struck first, not she", _failed != "" or _game().world.caught_by != null)
	if _failed == "":
		var before: int = _game().session.body.blood
		await _win_fight()
		print("Lars: blood %d before, %d after" % [before, _game().session.body.blood])
	await _climb("climb", "well_yard")
	await _talk_to("bram", ["dlg.bram.confess"])


## Goes out and comes back until the deadline passes, and never asks about the well.
func _ignored() -> void:
	while _failed == "" and _game().session.facts.read(&"clock") < DEADLINE:
		for room: String in ["forest", "village", "keeper_house", "village"]:
			await _go_to_room(room)
	await _go_to_room("well_yard")
	_check("Bram is gone", _failed != "" or not _game().world.things().has("bram"))
	await _until("someone is out of the well", func() -> bool: return _game().mode == Game.Mode.FIGHT, _wander)
	if _failed == "":
		await _win_fight()


## Treats wounds before going on, as a careful player would.
func _bandage() -> void:
	while _failed == "" and _game().session.body.blood < 85 and _game().session.bag.count("bandage") > 0:
		await _tap(KEY_TAB)
		await _choose("use:bandage")
		await _tap(KEY_TAB)


func _talk_to(who: String, picks: Array[String]) -> void:
	await _use(who)
	await _until("%s talks" % who, func() -> bool: return _game().mode == Game.Mode.DIALOGUE)
	await _talk(picks)


func _climb(thing: String, room: String) -> void:
	await _use(thing)
	_check("%s leads to %s" % [thing, room], _failed != "" or _game().session.place == room)


func _shutter(shut: bool) -> void:
	if _failed == "" and _game().world.is_lit() == shut:
		await _tap(KEY_F)
		await get_tree().physics_frame
		await get_tree().physics_frame
