class_name Game
extends Node
## One running journey: exploration, conversations, fights and panels. One mode at a time.

signal left

enum Mode { EXPLORE, DIALOGUE, FIGHT, PANEL, DEAD }

const SLOT: String = "journey1"
const REFUGE_ROOM: String = "keeper_house"
const SAVE_PRICE: String = "oil_flask"
const RITES: Array[String] = ["read_trace", "close_eyes", "name_nameless"]

var mode: Mode = Mode.EXPLORE
var session: Session
var world: Exploration
var fight: Combat
var view: RoomView
var panel: PanelView
var sound: Soundscape = Soundscape.new()
var overlay: CanvasLayer

var _store: SaveStore
var _settings: Settings
var _enemies: EnemyCatalog = ContentLoader.enemies()
var _foe: Exploration.Foe
var _on_panel: Callable
var _was_lit: bool = true
## State from before a conversation or a fight: leaving in the middle returns there.
var _before: Dictionary = {}


func _init(journey: Session, store: SaveStore, settings: Settings) -> void:
	session = journey
	_store = store
	_settings = settings


func _ready() -> void:
	world = Exploration.new(session, ContentLoader.rooms())
	view = RoomView.new(world)
	add_child(view)
	if not sound.is_inside_tree():
		add_child(sound)
	_enter_room()


func _process(delta: float) -> void:
	var near: float = INF
	for foe: Exploration.Foe in world.foes:
		near = minf(near, foe.at.distance_to(world.hero_at) / RoomMap.TILE)
	var life: Survival = session.survival
	var strain: float = 1.0 if life.vigour < 40.0 or life.fear > 25.0 or session.body.blood < 45 else 0.0
	sound.follow(delta, near, strain, session.lantern.state, mode == Mode.FIGHT)
	sound.walk(world.hero_at, world.moving and mode == Mode.EXPLORE, world.rooms[session.place]["ground"], delta)


func _physics_process(delta: float) -> void:
	if mode != Mode.EXPLORE:
		return
	var direction: Vector2 = Input.get_vector(&"move_left", &"move_right", &"move_up", &"move_down")
	var testimony: bool = session.testimony_left > 0.0
	if world.is_lit() != _was_lit:
		_was_lit = world.is_lit()
		if world.light_matters():
			world.refresh_foes()
			view.rebuild()
	match world.step(delta, direction, Input.is_action_pressed(&"run"), Input.is_action_pressed(&"sneak")):
		Exploration.Happening.EXIT:
			world.leave_through(world.exit)
			_enter_room()
		Exploration.Happening.EYES_OPEN:
			view.toast(tr("toast.eyes_open"))
		Exploration.Happening.FIGHT:
			_start_fight(world.caught_by, false)
	if testimony and session.testimony_left <= 0.0:
		view.rebuild()
	if mode == Mode.EXPLORE:
		_show_prompt()


func _unhandled_input(event: InputEvent) -> void:
	# Alt+Tab and other system shortcuts are not for her.
	if event is InputEventKey and ((event as InputEventKey).alt_pressed or (event as InputEventKey).meta_pressed):
		return
	if mode == Mode.PANEL and (event.is_action_pressed(&"back") or event.is_action_pressed(&"status")):
		get_viewport().set_input_as_handled()
		_close_panel()
		return
	if mode != Mode.EXPLORE:
		return
	if event.is_action_pressed(&"lantern"):
		session.lantern.toggle_shutter()
		if session.lantern.state == Lantern.State.SHUTTERED and session.facts.read(&"below.attention") >= Rites.WHISPERS_FROM:
			view.toast(tr("whisper.%d" % (1 + int(session.play_seconds) % 3)))
	elif event.is_action_pressed(&"interact"):
		_interact()
	elif event.is_action_pressed(&"status"):
		_open_status()
	elif event.is_action_pressed(&"back"):
		_open_pause()
	else:
		return
	get_viewport().set_input_as_handled()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		Controls.release_all()


## Writes the suspend save. Returns false when the disk refused.
func suspend() -> bool:
	if mode == Mode.DEAD:
		return true
	var data: Dictionary = session.snapshot() if _before.is_empty() else _before
	return _store.write(SLOT + "_suspend", data) == SaveStore.Result.OK


# --- Exploration ---


func _enter_room() -> void:
	sound.enter(world.rooms[session.place]["air"])
	view.rebuild()
	view.toast(_room_words())
	if world.rooms[session.place].get("wild", false):
		session.facts.write(&"sortie.active", true, "left for the wilds")
	elif session.place == REFUGE_ROOM and session.facts.read(&"sortie.active"):
		session.facts.write(&"sortie.active", false, "came back")
		var scars: Array[StringName] = session.end_sortie()
		view.toast(tr("toast.scar" if scars.size() > 0 else "toast.sortie"))


## He counts aloud. In some rooms the number does not agree with hers.
func _room_words() -> String:
	var bark: String = "bark.%s.%s" % [session.companion(), session.place]
	var said: String = tr(bark)
	return tr("room." + session.place) + ("" if said == bark else "\n%s: «%s»" % [tr("name." + session.companion()), said])


func _show_prompt() -> void:
	var key: String = Controls.label(&"interact")
	var prey: Exploration.Foe = world.ambush_target()
	var id: String = world.nearby()
	if prey != null:
		view.set_prompt(key, tr("prompt.ambush"), prey.at)
	elif id != "":
		var thing: Dictionary = world.things()[id]
		view.set_prompt(key, tr("prompt." + thing.get("prompt", thing["type"])), RoomMap.center(Exploration._cell(thing["at"])))
	else:
		view.hide_prompt()


func _interact() -> void:
	var prey: Exploration.Foe = world.ambush_target()
	if prey != null:
		_start_fight(prey, true)
		return
	var id: String = world.nearby()
	if id == "":
		return
	var thing: Dictionary = world.things()[id]
	match thing["type"]:
		"npc":
			_start_dialogue(thing["dialogue"])
		"pickup":
			_take(id, thing)
		"ash":
			var words: Dictionary = {"name": tr("ash." + thing["name"])}
			var taken: bool = session.register.take(thing["name"], _all_names())
			view.toast(tr("toast.ash" if taken else "toast.names_full").format(words))
			view.rebuild()
		"sign":
			_read_sign(thing)
		"way":
			if thing.has("fact"):
				session.facts.write(StringName(thing["fact"]), true, "went through")
			session.survival.vigour = maxf(0.0, session.survival.vigour - session.effort(float(thing.get("vigour", 0))))
			var dreaming: bool = session.in_dream()
			world.leave_through(thing)
			_enter_room()
			if dreaming:
				session.wake()
				view.toast(tr("toast.woke_truth" if session.facts.read(&"dream.saw_quarrel") else ("toast.woke_stayed" if session.facts.read(&"dream.stayed") else "toast.woke")))
		"dream":
			world.enter("dream_supper", Vector2.ZERO)
			_enter_room()
		"dream_talk":
			world.enter("dream_supper", Vector2.ZERO)
			_start_dialogue("supper")
		"rites":
			for rite: String in RITES:
				session.facts.write(StringName("rite." + rite), true, "picture")
			_open_rites()
		"refuge":
			_open_refuge()
		"grave":
			_open_grave()


func _read_sign(thing: Dictionary) -> void:
	if thing.has("fact"):
		session.facts.write(StringName(thing["fact"]), true, "read a sign")
		session.quests.refresh()
		view.rebuild()
	_show_panel(tr("room." + session.place), tr(thing["text"]), [{"id": "close", "text": tr("menu.close")}], func(_id: String) -> void: _close_panel())


## What does not fit stays in the world, and the player is told.
func _take(id: String, thing: Dictionary) -> void:
	var words: Dictionary = {"item": tr("item." + thing["item"]), "amount": int(thing["amount"])}
	var amount: int = int(thing["amount"])
	var left_over: int = session.bag.add(thing["item"], amount)
	if left_over > 0:
		session.bag.remove(thing["item"], amount - left_over)
		view.toast(tr("toast.bag_full").format(words))
		return
	session.facts.write(StringName("room.%s.%s" % [session.place, id]), 1, "taken")
	view.toast(tr("toast.took").format(words))
	view.rebuild()


func _all_names() -> Array[String]:
	var out: Array[String] = []
	out.assign(ContentLoader.names().keys())
	return out


func _carried_names() -> Array[String]:
	return _all_names().filter(func(id: String) -> bool: return session.register.fate(id) == AshRegister.Fate.CARRIED)


# --- Conversations and fights ---


func _start_dialogue(id: String) -> void:
	_before = session.snapshot()
	mode = Mode.DIALOGUE
	view.hide_words()
	var runner: DialogueRunner = DialogueRunner.new(ContentLoader.dialogue(id), session.facts, "talk: " + id)
	var speaker: String = "oska" if id == "supper" else id
	var talk: DialogueView = DialogueView.new(runner, speaker, Settings.TEXT_SPEEDS[_settings.text_speed])
	talk.finished.connect(_end_dialogue)
	_show_overlay(talk)


func _end_dialogue() -> void:
	session.quests.refresh()
	_back_to_world()


func _start_fight(foe: Exploration.Foe, ambush: bool) -> void:
	_before = session.snapshot()
	mode = Mode.FIGHT
	view.hide_words()
	_foe = foe
	fight = session.begin_fight(_enemies.spawn(foe.enemy))
	for fact: StringName in session.facts.declared():
		if fact.begins_with("known.") and session.facts.read(fact):
			fight.known.append(fact.trim_prefix("known."))
	var opening: Array[CombatEvent] = []
	if ambush:
		fight.open_with_ambush()
	elif world.caught_from_behind:
		opening = fight.open_caught()
	var screen: CombatView = CombatView.new(fight, opening)
	screen.finished.connect(_end_fight)
	screen.pause_requested.connect(_open_pause)
	_show_overlay(screen)


func _end_fight() -> void:
	session.end_fight(fight)
	var fact: StringName = StringName("room.%s.%s" % [session.place, _foe.thing])
	match fight.outcome:
		Combat.Outcome.DEAD:
			_die()
			return
		Combat.Outcome.WON:
			session.facts.write(fact, 1, "fight won")
		Combat.Outcome.SPARED:
			session.facts.write(fact, 2, "spared")
		Combat.Outcome.FLED:
			world.push_away(_foe)
	if fight.outcome != Combat.Outcome.FLED:
		world.refresh_foes()
	fight = null
	session.quests.refresh()
	_back_to_world()


func _die() -> void:
	_drop_overlay()
	fight = null
	mode = Mode.DEAD
	_store.remove(SLOT + "_suspend")
	_store.remove(SLOT + "_recovery")
	_show_panel(tr("death.title"), tr("death.text"), [
		{"id": "return", "text": tr("death.return")}, {"id": "menu", "text": tr("death.menu")},
	], _on_death_choice, Mode.DEAD)


func _on_death_choice(id: String) -> void:
	var saved: Session = Session.from_snapshot(_store.read(SLOT)) if id == "return" else null
	if saved == null:
		left.emit()
		return
	_close_panel()
	_before = {}
	session = saved
	remove_child(view)
	view.queue_free()
	_ready()


func _show_overlay(next: CanvasLayer) -> void:
	overlay = next
	add_child(next)


func _drop_overlay() -> void:
	if overlay != null:
		overlay.queue_free()
		overlay = null


func _back_to_world() -> void:
	_drop_overlay()
	_before = {}
	mode = Mode.EXPLORE
	view.rebuild()


# --- Panels ---


func _show_panel(title: String, body: String, items: Array[Dictionary], handler: Callable, next: Mode = Mode.PANEL) -> void:
	if panel == null:
		panel = PanelView.new()
		panel.layer = 8
		panel.chosen.connect(func(id: String) -> void: _on_panel.call(id))
		add_child(panel)
	_on_panel = handler
	mode = next
	view.hide_words()
	panel.display(title, body, items)


func _close_panel() -> void:
	if panel != null:
		panel.queue_free()
		panel = null
	mode = Mode.FIGHT if fight != null else Mode.EXPLORE
	if fight != null:
		(overlay as CombatView).refocus()


func _open_pause() -> void:
	_show_panel(tr("menu.pause"), "", [
		{"id": "close", "text": tr("menu.resume")}, {"id": "quit", "text": tr("menu.save_quit")},
	], _on_pause_choice)


func _on_pause_choice(id: String) -> void:
	if id == "close":
		_close_panel()
	elif suspend():
		left.emit()
	else:
		_show_panel(tr("menu.pause"), tr("save.failed"), [{"id": "close", "text": tr("menu.resume")}], _on_pause_choice)


func _open_refuge() -> void:
	var items: Array[Dictionary] = [
		{"id": "save", "text": tr("refuge.save"), "off": session.bag.count(SAVE_PRICE) == 0},
		{"id": "sleep", "text": tr("refuge.sleep")},
	]
	for recipe: String in ContentLoader.recipes():
		if session.crafting.remembered(recipe) and session.bag.has_all(ContentLoader.recipes()[recipe]["needs"]):
			items.append({"id": "make:" + recipe, "text": "%s: %s" % [tr("refuge.craft"), tr("item." + recipe)]})
	items.append({"id": "close", "text": tr("menu.close")})
	_show_panel(tr("refuge.title"), tr("toast.no_oil") if session.bag.count(SAVE_PRICE) == 0 else "", items, _on_refuge_choice)


func _on_refuge_choice(id: String) -> void:
	match id:
		"save":
			_true_save()
		"sleep":
			session.sleep()
			view.toast(tr("toast.slept"))
			if session.dream_waiting() != "":
				world.enter(session.dream_waiting(), Vector2.ZERO)
				_enter_room()
		"close":
			pass
		_:
			var recipe: String = id.trim_prefix("make:")
			if session.crafting.craft(ContentLoader.recipes()[recipe]["needs"], session.bag) != "":
				view.toast(tr("toast.made").format({"item": tr("item." + recipe)}))
	_close_panel()


## The flask is spent only when the file is safely in place.
func _true_save() -> void:
	if not session.bag.remove(SAVE_PRICE):
		return
	if _store.write(SLOT, session.snapshot()) == SaveStore.Result.OK:
		_store.remove(SLOT + "_recovery")
		view.toast(tr("toast.saved"))
	else:
		session.bag.add(SAVE_PRICE)
		view.toast(tr("save.failed"))


func _open_grave() -> void:
	var items: Array[Dictionary] = []
	for id: String in _carried_names():
		items.append({"id": id, "text": tr("ash." + id)})
	if items.is_empty():
		view.toast(tr("toast.no_names"))
		return
	items.append({"id": "", "text": tr("menu.close")})
	_show_panel(tr("grave.title"), tr("grave.text"), items, _on_grave_choice)


func _on_grave_choice(id: String) -> void:
	if id != "" and session.register.bury(id):
		session.draw_attention(-1)
		session.quests.refresh()
		view.toast(tr("toast.buried").format({"name": tr("ash." + id)}))
	_close_panel()


func _open_status() -> void:
	var life: Survival = session.survival
	var lines: PackedStringArray = [tr("status.gauges").format({
		"blood": session.body.blood, "vigour": roundi(life.vigour), "cap": roundi(life.vigour_cap()),
		"hunger": roundi(life.hunger), "mind": roundi(life.mind), "fuel": roundi(session.lantern.fuel),
	})]
	for part: StringName in HeroBody.PARTS:
		if session.body.wounds[part] != HeroBody.Wound.NONE:
			lines.append(tr("status.wound_%d" % session.body.wounds[part]).format({"part": tr("part." + part)}))
		if session.body.scars.has(part):
			lines.append(tr("status.scar").format({"part": tr("part." + part)}))
	if life.infected:
		lines.append(tr("status.infected"))
	var items: Array[Dictionary] = []
	var bag: Dictionary[String, int] = session.bag.contents()
	for id: String in bag:
		if ContentLoader.items()[id].has("use"):
			items.append({"id": "use:" + id, "text": tr("status.use").format({"item": tr("item." + id), "amount": bag[id]})})
		else:
			lines.append("%s ×%d. %s" % [tr("item." + id), bag[id], tr("item.%s.text" % id)])
	for id: String in _carried_names():
		items.append({"id": "burn:" + id, "text": tr("status.burn").format({"name": tr("ash." + id)})})
	if RITES.any(session.knows_rite):
		items.append({"id": "rites", "text": tr("status.rites")})
	if session.companion() != "":
		items.append({"id": "talk:" + session.companion(), "text": tr("status.talk").format({"name": tr("name." + session.companion())})})
	items.append({"id": "close", "text": tr("menu.close")})
	_show_panel(tr("status.title"), "\n".join(lines), items, _on_status_choice)


func _open_rites() -> void:
	var known: Array[String] = RITES.filter(session.knows_rite)
	var lines: PackedStringArray = known.map(func(id: String) -> String: return "%s. %s" % [tr("rite." + id), tr("rite.%s.text" % id)])
	var room: Dictionary = world.rooms[session.place]
	var items: Array[Dictionary] = []
	if "read_trace" in known:
		var silent: bool = not room.has("trace") or session.facts.read(StringName("trace." + session.place))
		items.append({"id": "rite:read_trace", "text": tr("rite.no_trace" if silent else "rite.do_read_trace"), "off": silent or session.bag.count("ash_handful") == 0})
	if "close_eyes" in known:
		items.append({"id": "rite:close_eyes", "text": tr("rite.do_close_eyes"), "off": world.is_lit() or session.bag.count("salt") == 0 or session.rites.unseen_left > 0.0})
	items.append({"id": "close", "text": tr("menu.close")})
	_show_panel(tr("status.rites"), "\n\n".join(lines), items, _on_status_choice)


func _perform(id: String) -> void:
	_close_panel()
	if id == "close_eyes" and session.close_eyes(world.is_lit()):
		view.toast(tr("toast.eyes_closed"))
	elif id == "read_trace":
		var words: String = session.read_trace(world.rooms[session.place])
		if words != "":
			_show_panel(tr("rite.read_trace"), tr(words), [{"id": "close", "text": tr("menu.close")}], func(_id: String) -> void: _close_panel())


func _on_status_choice(id: String) -> void:
	var words: PackedStringArray = id.split(":")
	match words[0]:
		"use":
			var wounded: Array[StringName] = HeroBody.PARTS.filter(func(part: StringName) -> bool: return session.body.wounds[part] == HeroBody.Wound.HEAVY)
			session.use_item(words[1], wounded[0] if wounded.size() > 0 else &"")
			_open_status()
		"rites":
			_open_rites()
		"rite":
			_perform(words[1])
		"talk":
			_close_panel()
			_start_dialogue(words[1])
		"burn":
			var warning: String = tr("status.burn_warning").format({"name": tr("ash." + words[1])})
			if words[1] == "captain_rott" and session.companion() == "hald":
				warning += "\n\n" + tr("status.burn_hald")
			_show_panel(tr("status.burn_title"), warning, [
				{"id": "close", "text": tr("menu.back")}, {"id": "burn_now:" + words[1], "text": tr("status.burn_yes")},
			], _on_status_choice)
		"burn_now":
			var before: String = session.companion()
			session.burn_name(words[1])
			_close_panel()
			world.refresh_foes()
			view.rebuild()
			view.toast(tr("toast.burned" if session.companion() == before else "toast.hald_left"))
		_:
			_close_panel()


## Command line screenshots: a room id, "dialogue", "fight", "status" or "refuge".
func show_for_picture(scene: String) -> void:
	settings_for_picture()
	if ContentLoader.rooms().has(scene):
		world.enter(scene, Vector2.ZERO)
		_enter_room()
	if scene == "well_yard":
		world.hero_at = Vector2(322, 176)
		world.facing = Vector2.DOWN
	if scene.begins_with("portrait_"):
		show_for_picture("yard_talk")
		(overlay as DialogueView).show_mood(scene.trim_prefix("portrait_"))
	if scene.begins_with("with_hald_"):
		session.facts.write(&"hald.follows", true, "picture")
		show_for_picture(scene.trim_prefix("with_hald_"))
		world.ally_at += Vector2(-34, 6)
		return
	match scene:
		"vedan":
			_start_dialogue("vedan")
		"yard_talk":
			world.enter("well_yard", Vector2.ZERO)
			_enter_room()
			_start_dialogue("bram")
		"dialogue":
			_start_dialogue("oska")
		"fight":
			world.enter("forest", Vector2.ZERO)
			_start_fight(world.foes[0], true)
		"fight_wounds":
			world.enter("forest", Vector2.ZERO)
			_start_fight(world.foes[0], true)
			(overlay as CombatView).show_wounds()
		"status":
			session.register.take("marta_fell", _all_names())
			session.body.wounds[&"left_arm"] = HeroBody.Wound.HEAVY
			_open_status()
		"dream":
			world.enter("dream_supper", Vector2.ZERO)
			_enter_room()
		"dream_talk":
			world.enter("dream_supper", Vector2.ZERO)
			_enter_room()
			_start_dialogue("supper")
		"rites":
			for rite: String in RITES:
				session.facts.write(StringName("rite." + rite), true, "picture")
			_open_rites()
		"refuge":
			_open_refuge()


func settings_for_picture() -> void:
	_settings.text_speed = "instant"
