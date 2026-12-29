class_name CombatView
extends CanvasLayer
## Side view of a fight. Every number shown comes from Combat itself.

signal finished
signal pause_requested

const LOG_LINES: int = 5
const PAPER_TOP: float = 0.65
const GAUGE_WIDTH: float = 170.0
const GAUGES: Dictionary[String, Color] = {"blood": Color("b0503f"), "stamina": Color("b9b1a0"), "lantern": Color("ffc46b"), "round": Color.WHITE}

var fight: Combat
var _page: String = "main"
var _log: PackedStringArray = []
var _intents: Label = UiKit.label(28, UiKit.TEXT)
var _wounds: Label = UiKit.label(26, UiKit.BLOOD)
var _gauges: Dictionary[String, Array] = {}
var _stage: FightStage
var _journal: Label = UiKit.label(26, UiKit.DIM)
var _list: MenuList = MenuList.new()
var _figures: Array[EnemyPlaceholder] = []


func _init(combat: Combat, opening: Array[CombatEvent]) -> void:
	fight = combat
	layer = 5
	_write(opening)


func _ready() -> void:
	add_child(UiKit.sheet(0, 0, 1, 1, Color("08090d")))
	if FightStage.paints(fight):
		_stage = FightStage.new(fight)
		_stage.set_anchors_preset(Control.PRESET_FULL_RECT)
		_stage.anchor_bottom = PAPER_TOP + 0.03
		_stage.clip_contents = true
		add_child(_stage)
	else:
		_add_stand_ins()
	var says: NinePatchRect = UiKit.paper(0.56, 0.015, 0.985, 0.155)
	add_child(says)
	_intents.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	UiKit.fill(says, _intents, 24.0)
	var sheet: NinePatchRect = UiKit.paper(0.01, PAPER_TOP, 0.99, 0.995)
	add_child(sheet)
	_add_gauges(sheet)
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.follow_focus = true
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_place(scroll, 0.035, PAPER_TOP + 0.07, 0.42, 0.97)
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_list)
	_place(_wounds, 0.44, PAPER_TOP + 0.07, 0.62, 0.97)
	_place(_journal, 0.64, PAPER_TOP + 0.07, 0.965, 0.97)
	_journal.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_journal.clip_text = true
	_list.chosen.connect(_on_chosen)
	_list.pointed.connect(_on_pointed)
	_refresh()


func _add_stand_ins() -> void:
	for i: int in fight.enemies.size():
		var figure: EnemyPlaceholder = EnemyPlaceholder.new(fight.enemies[i], fight.lantern)
		var width: float = 0.4 / maxf(1.0, fight.enemies.size() * 0.7)
		figure.anchor_left = 0.5 + width * 0.75 * i
		figure.anchor_right = figure.anchor_left + width
		figure.anchor_top = 0.16
		figure.anchor_bottom = PAPER_TOP
		add_child(figure)
		_figures.append(figure)
	var hero: PortraitPlaceholder = PortraitPlaceholder.new()
	hero.anchor_left = 0.08
	hero.anchor_right = 0.3
	hero.anchor_top = 0.2
	hero.anchor_bottom = PAPER_TOP
	add_child(hero)


## Bone tags on the rim of the sheet. A thread under a tag is as long as what is left.
func _add_gauges(sheet: Control) -> void:
	var row: HBoxContainer = HBoxContainer.new()
	row.position = Vector2(34, -22)
	row.add_theme_constant_override("separation", 18)
	sheet.add_child(row)
	for id: String in GAUGES:
		var words: Label = UiKit.label(26, UiKit.INK)
		var tag: MarginContainer = UiKit.plate("tag", 26, words)
		tag.custom_minimum_size = Vector2(0, 48)
		var column: VBoxContainer = VBoxContainer.new()
		column.add_theme_constant_override("separation", 2)
		column.add_child(tag)
		var thread: TextureRect = UiKit.thread()
		thread.modulate = GAUGES[id]
		thread.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		thread.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		column.add_child(thread)
		row.add_child(column)
		_gauges[id] = [words, thread]


func _show_gauge(id: String, text: String, share: float) -> void:
	(_gauges[id][0] as Label).text = text
	(_gauges[id][1] as TextureRect).visible = share > 0.0
	(_gauges[id][1] as TextureRect).custom_minimum_size = Vector2(GAUGE_WIDTH * clampf(share, 0.0, 1.0), 12)


## The part under the needle is outlined on the enemy.
func _on_pointed(id: String) -> void:
	if _stage != null:
		var words: PackedStringArray = id.split(":")
		_stage.aim(StringName(words[2]) if words[0] in ["strike", "heavy"] and words.size() > 2 else &"")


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
		"give":
			_resolve(fight.give_name(words[1].to_int(), words[2]))
		"ally":
			fight.call_ally()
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
	_show_gauge("blood", tr("combat.blood").format({"blood": fight.hero.blood}), fight.hero.blood / float(HeroBody.BLOOD_MAX))
	_show_gauge("stamina", tr("combat.stamina").format({"stamina": fight.hero.stamina}), fight.hero.stamina / float(CombatRules.STAMINA_MAX))
	_show_gauge("lantern", tr("combat.lantern").format({"light": tr("light.%d" % fight.lantern.state), "fuel": roundi(fight.lantern.fuel)}), fight.lantern.fuel / 100.0)
	_show_gauge("round", tr("combat.round").format({"round": fight.round_number}), 0.0)
	var wounds: PackedStringArray = []
	for part: StringName in HeroBody.PARTS:
		if fight.hero.wounds[part] != HeroBody.Wound.NONE:
			wounds.append(tr("status.wound_%d" % fight.hero.wounds[part]).format({"part": tr("part." + part)}))
	if not wounds.is_empty():
		wounds.insert(0, tr("name.ishtra") + ":")
	if fight.ally != "":
		wounds.append(tr("combat.ally_stands" if fight.ally_strength > 0 else "combat.ally_down").format({"ally": tr("name." + fight.ally), "strength": fight.ally_strength}))
	_wounds.text = "\n".join(wounds)
	if _stage != null:
		_stage.refresh()
		_stage.aim(&"")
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
		"names":
			return _with_back(_names())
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
	if fight.ally_strength > 0:
		out.append({"id": "ally", "text": tr("combat.ally_cover").format({"ally": tr("name." + fight.ally)}), "off": not fight.can_call_ally()})
	out.append({"id": "flare", "text": tr("combat.flare"), "off": not fight.can_flare()})
	out.append({"id": "back_step", "text": tr("combat.back_step"), "off": not minor or fight.hero.stamina < 1})
	for i: int in fight.enemies.size():
		if fight.can_name(i):
			out.append({"id": "name:%d" % i, "text": tr("combat.name").format({"enemy": tr("enemy." + fight.enemies[i].id)})})
	if range(fight.enemies.size()).any(func(i: int) -> bool: return fight.can_give_name(i)):
		out.append({"id": "open:names", "text": tr("combat.rite_name")})
	for item: String in fight.supplies:
		if fight.supplies[item] > 0:
			out.append({"id": "item:" + item, "text": "%s ×%d" % [tr("item." + item), fight.supplies[item]]})
	var cost: int = fight.flee_cost()
	out.append({"id": "flee", "text": tr("combat.flee").format({"cost": cost}) if cost >= 0 else tr("combat.no_flee"), "off": cost < 0})
	return out


func _names() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for i: int in fight.enemies.size():
		if fight.can_give_name(i):
			for id: String in fight.names:
				out.append({"id": "give:%d:%s" % [i, id], "text": tr("combat.give_name").format({"name": tr("ash." + id)})})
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


## For pictures: the middle of a hard fight, with the needle on the head.
func show_wounds() -> void:
	var foe: EnemyState = fight.enemies[0]
	foe.integrity[&"head"] *= 0.7
	foe.integrity[&"torso"] *= 0.4
	foe.integrity[&"legs"] = 0.0
	fight.hero.lose_blood(38)
	fight.hero.wounds[&"left_arm"] = HeroBody.Wound.HEAVY
	fight.hero.wounds[&"right_leg"] = HeroBody.Wound.LIGHT
	_open("strike")


## After the pause closes the list needs the keyboard back.
func refocus() -> void:
	_refresh()
