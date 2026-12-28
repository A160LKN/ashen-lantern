class_name CombatView
extends CanvasLayer
## Side view of a fight. Every number shown comes from Combat itself.

signal finished
signal pause_requested

const LOG_LINES: int = 9

var fight: Combat
var _page: String = "main"
var _log: PackedStringArray = []
var _intents: Label = UiKit.label(28, UiKit.TEXT)
var _state: Label = UiKit.label(26, UiKit.DIM)
var _journal: Label = UiKit.label(26, UiKit.DIM)
var _list: MenuList = MenuList.new()
var _figures: Array[EnemyPlaceholder] = []


func _init(combat: Combat, opening: Array[CombatEvent]) -> void:
	fight = combat
	layer = 5
	_write(opening)


func _ready() -> void:
	add_child(UiKit.sheet(0, 0, 1, 1, Color("08090d")))
	for i: int in fight.enemies.size():
		var figure: EnemyPlaceholder = EnemyPlaceholder.new(fight.enemies[i], fight.lantern)
		var width: float = 0.4 / maxf(1.0, fight.enemies.size() * 0.7)
		figure.anchor_left = 0.5 + width * 0.75 * i
		figure.anchor_right = figure.anchor_left + width
		figure.anchor_top = 0.16
		figure.anchor_bottom = 0.64
		add_child(figure)
		_figures.append(figure)
	var hero: PortraitPlaceholder = PortraitPlaceholder.new()
	hero.anchor_left = 0.08
	hero.anchor_right = 0.3
	hero.anchor_top = 0.2
	hero.anchor_bottom = 0.64
	add_child(hero)
	_place(_intents, 0.04, 0.02, 0.96, 0.18)
	var sheet: ColorRect = UiKit.sheet(0, 0.64, 1, 1, Color("0d0e12"))
	add_child(sheet)
	_place(_state, 0.04, 0.655, 0.96, 0.7)
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.follow_focus = true
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_place(scroll, 0.04, 0.71, 0.46, 0.99)
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_list)
	_place(_journal, 0.5, 0.71, 0.96, 0.99)
	_list.chosen.connect(_on_chosen)
	_refresh()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"back"):
		get_viewport().set_input_as_handled()
		if _page == "main":
			pause_requested.emit()
		else:
			_open("main")


func _on_chosen(id: String) -> void:
	var words: PackedStringArray = id.split(":")
	match words[0]:
		"open":
			_open(words[1])
		"strike", "heavy":
			_resolve(fight.strike(words[1].to_int(), StringName(words[2]), words[0] == "heavy"))
		"guard":
			_resolve(fight.guard(StringName(words[1])))
		"brace":
			_resolve(fight.brace())
		"item":
			_resolve(fight.use_item(words[1]))
		"flee":
			_resolve(fight.flee())
		"light":
			fight.set_light(words[1].to_int() as Lantern.State)
			_resolve(fight.take_events())
		"flare":
			fight.flare()
			_resolve(fight.take_events())
		"back_step":
			fight.step_back()
			_resolve(fight.take_events())
		"name":
			fight.say_name(words[1].to_int())
			_resolve(fight.take_events())
		"done":
			finished.emit()


func _resolve(events: Array[CombatEvent]) -> void:
	_write(events)
	_open("main")


func _write(events: Array[CombatEvent]) -> void:
	for event: CombatEvent in events:
		var line: String = CombatText.event(event, fight)
		if line != "":
			_log.append(line)


func _open(page: String) -> void:
	_page = page
	_refresh()


func _refresh() -> void:
	var intents: PackedStringArray = []
	for view: Dictionary in fight.read():
		intents.append(CombatText.intent(view, fight))
	_intents.text = "\n".join(intents)
	_state.text = tr("combat.state").format({
		"round": fight.round_number, "blood": fight.hero.blood, "stamina": fight.hero.stamina,
		"light": tr("light.%d" % fight.lantern.state), "fuel": roundi(fight.lantern.fuel),
	})
	_journal.text = "\n".join(_log.slice(maxi(0, _log.size() - LOG_LINES)))
	for figure: EnemyPlaceholder in _figures:
		figure.queue_redraw()
	_list.show_items(_items(), 28)


func _items() -> Array[Dictionary]:
	if fight.outcome != Combat.Outcome.RUNNING:
		return [{"id": "done", "text": tr("combat.done_%d" % fight.outcome)}]
	match _page:
		"strike", "heavy":
			return _targets(_page)
		"guard":
			var out: Array[Dictionary] = []
			for part: StringName in HeroBody.PARTS:
				out.append({"id": "guard:" + part, "text": tr("part." + part)})
			return _with_back(out)
		"more":
			return _with_back(_more())
	return [
		{"id": "open:strike", "text": tr("combat.strike"), "off": fight.hero.stamina < CombatRules.COST_STRIKE},
		{"id": "open:heavy", "text": tr("combat.heavy"), "off": fight.hero.stamina < CombatRules.COST_HEAVY},
		{"id": "open:guard", "text": tr("combat.guard")},
		{"id": "brace", "text": tr("combat.brace")},
		{"id": "open:more", "text": tr("combat.more")},
	]


func _targets(action: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for i: int in fight.enemies.size():
		if fight.enemies[i].active():
			for part: StringName in fight.enemies[i].open_parts():
				var number: String = "" if fight.enemies.size() == 1 else "%d. " % (i + 1)
				var chance: int = roundi(fight.strike_chance(i, part) * 100.0)
				out.append({"id": "%s:%d:%s" % [action, i, part], "text": "%s%s, %d%%" % [number, tr("part." + part), chance]})
	return _with_back(out)


func _more() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var minor: bool = fight.can_minor()
	for state: int in 3:
		if state != fight.lantern.state:
			out.append({"id": "light:%d" % state, "text": tr("combat.light_%d" % state), "off": not minor or (state > 0 and fight.lantern.fuel <= 0.0)})
	out.append({"id": "flare", "text": tr("combat.flare"), "off": not fight.can_flare()})
	out.append({"id": "back_step", "text": tr("combat.back_step"), "off": not minor or fight.hero.stamina < 1})
	for i: int in fight.enemies.size():
		if fight.can_name(i):
			out.append({"id": "name:%d" % i, "text": tr("combat.name").format({"enemy": tr("enemy." + fight.enemies[i].id)})})
	for item: String in fight.supplies:
		if fight.supplies[item] > 0:
			out.append({"id": "item:" + item, "text": "%s ×%d" % [tr("item." + item), fight.supplies[item]]})
	var cost: int = fight.flee_cost()
	out.append({"id": "flee", "text": tr("combat.flee").format({"cost": cost}) if cost >= 0 else tr("combat.no_flee"), "off": cost < 0})
	return out


func _with_back(items: Array[Dictionary]) -> Array[Dictionary]:
	items.append({"id": "open:main", "text": tr("menu.back")})
	return items


func _place(child: Control, left: float, top: float, right: float, bottom: float) -> void:
	child.anchor_left = left
	child.anchor_top = top
	child.anchor_right = right
	child.anchor_bottom = bottom
	add_child(child)


## After the pause closes the list needs the keyboard back.
func refocus() -> void:
	_refresh()
