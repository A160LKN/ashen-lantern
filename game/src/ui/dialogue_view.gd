class_name DialogueView
extends CanvasLayer
## Shows a DialogueRunner: silhouettes, typed text and choices.

signal finished

var runner: DialogueRunner
var _letters_per_second: float
var _shown: float = 0.0
var _speaker: Label = UiKit.label(28, UiKit.INK)
var _text: Label = UiKit.label(30, UiKit.TEXT)
var _name_plate: MarginContainer = UiKit.plate("tag", 26, _speaker)
var _list: MenuList = MenuList.new()
var _portraits: Dictionary[String, Control] = {}


func _init(dialogue: DialogueRunner, other: String, letters_per_second: float) -> void:
	runner = dialogue
	_letters_per_second = letters_per_second
	layer = 5
	_add_painted("ishtra", 0.0)
	if ResourceLoader.exists("res://art/portraits/%s_calm.png" % other):
		_add_painted(other, 0.66)
	else:
		_add_portrait(other, 0.7, -1.0)


func _ready() -> void:
	var dim: ColorRect = UiKit.sheet(0, 0, 1, 1, Color(0.01, 0.012, 0.02, 0.5))
	add_child(dim)
	move_child(dim, 0)
	var panel: NinePatchRect = UiKit.paper(0.08, 0.66, 0.92, 0.985)
	add_child(panel)
	var box: VBoxContainer = VBoxContainer.new()
	UiKit.fill(panel, box, 40.0)
	box.offset_top = 34.0
	box.add_theme_constant_override("separation", 6)
	for part: Control in [_text, _list]:
		box.add_child(part)
	_name_plate.custom_minimum_size = Vector2(0, 48)
	panel.add_child(_name_plate)
	_list.chosen.connect(_on_chosen)
	_show_step()


func _process(delta: float) -> void:
	if _text.visible_characters < 0:
		return
	_shown += delta * _letters_per_second
	_text.visible_characters = int(_shown)
	if _shown >= _text.text.length():
		_text.visible_characters = -1


func _unhandled_input(event: InputEvent) -> void:
	var click: InputEventMouseButton = event as InputEventMouseButton
	var clicked: bool = click != null and click.pressed and click.button_index == MOUSE_BUTTON_LEFT
	if not (clicked or event.is_action_pressed(&"interact")) or runner.step != DialogueRunner.Step.LINE:
		return
	get_viewport().set_input_as_handled()
	if _text.visible_characters >= 0:
		_text.visible_characters = -1
		return
	runner.advance()
	_show_step()


func _on_chosen(id: String) -> void:
	runner.choose(id.to_int())
	_show_step()


func _show_step() -> void:
	_list.visible = runner.step == DialogueRunner.Step.CHOICES
	_text.visible = not _list.visible
	match runner.step:
		DialogueRunner.Step.END:
			finished.emit()
		DialogueRunner.Step.LINE:
			_speaker.text = tr("name." + runner.who)
			_text.text = tr(runner.key)
			_shown = 0.0
			_text.visible_characters = 0 if _letters_per_second > 0.0 else -1
			_light_speaker(runner.who)
			_set_mood(runner.who, runner.mood)
		DialogueRunner.Step.CHOICES:
			_speaker.text = tr("name.ishtra")
			_light_speaker("ishtra")
			var items: Array[Dictionary] = []
			for i: int in runner.choices.size():
				var tag: String = runner.choices[i]["tag"]
				var reason: String = "" if tag == "" else "  [%s]" % tr("tag." + tag)
				items.append({"id": str(i), "text": tr(runner.choices[i]["key"]) + reason})
			_list.show_items(items)


## A painted portrait keeps its shape and stands on the edge of the sheet.
func _add_painted(speaker: String, left: float) -> void:
	var portrait: TextureRect = TextureRect.new()
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	portrait.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	portrait.anchor_left = left
	portrait.anchor_right = left + 0.34
	portrait.anchor_top = 0.04
	portrait.anchor_bottom = 0.675
	add_child(portrait)
	_portraits[speaker] = portrait
	_set_mood(speaker, "")


## For the art review: her own turn with the given face.
func show_mood(mood: String) -> void:
	_light_speaker("ishtra")
	_set_mood("ishtra", mood)


## Falls back to the calm face while a mood has no picture of its own.
func _set_mood(speaker: String, mood: String) -> void:
	var portrait: TextureRect = _portraits.get(speaker) as TextureRect
	if portrait == null:
		return
	var path: String = "res://art/portraits/%s_%s.png" % [speaker, mood]
	portrait.texture = load(path if mood != "" and ResourceLoader.exists(path) else "res://art/portraits/%s_calm.png" % speaker)


func _add_portrait(speaker: String, left: float, facing: float) -> void:
	var portrait: PortraitPlaceholder = PortraitPlaceholder.new()
	portrait.facing = facing
	portrait.anchor_left = left
	portrait.anchor_right = left + 0.28
	portrait.anchor_top = 0.08
	portrait.anchor_bottom = 0.68
	add_child(portrait)
	_portraits[speaker] = portrait


func _light_speaker(who: String) -> void:
	# In a dream she sits in the chair of someone nobody can name.
	var speaker: String = who if _portraits.has(who) else "ishtra"
	for key: String in _portraits:
		_portraits[key].modulate = Color.WHITE if key == speaker else Color(0.4, 0.42, 0.5)
	# The name stands under the one who speaks: Ishtra on the left, everyone else on the right.
	var side: float = 0.0 if speaker == "ishtra" else 1.0
	_name_plate.anchor_left = side
	_name_plate.anchor_right = side
	_name_plate.grow_horizontal = Control.GROW_DIRECTION_BEGIN if side > 0.0 else Control.GROW_DIRECTION_END
	_name_plate.offset_left = -34.0 if side > 0.0 else 34.0
	_name_plate.offset_right = _name_plate.offset_left
	_name_plate.offset_top = -22.0
	_name_plate.offset_bottom = 26.0
