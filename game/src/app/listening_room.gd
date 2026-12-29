class_name ListeningRoom
extends Node
## A short playable sheet for the owner: each line of the menu plays one thing, through the same code as the game.

signal left

const LINES: Array[String] = ["flame", "shutter", "steps", "breath", "yard", "forest", "mine", "silence"]

var _sound: Soundscape
var _line: String = ""
var _time: float = 0.0
var _panel: PanelView = PanelView.new()


func _ready() -> void:
	_panel.chosen.connect(_on_chosen)
	add_child(_panel)
	var items: Array[Dictionary] = []
	for line: String in LINES:
		items.append({"id": line, "text": tr("listen." + line)})
	items.append({"id": "back", "text": tr("menu.back")})
	_panel.display(tr("menu.listen"), tr("listen.text"), items)


func _on_chosen(id: String) -> void:
	if id == "back":
		queue_free()
		left.emit()
		return
	if _sound != null:
		_sound.queue_free()
	_sound = Soundscape.new()
	add_child(_sound)
	_line = id
	_time = 0.0
	_sound.enter({"yard": "yard", "forest": "forest", "mine": "mine", "silence": "forest"}.get(id, "house"))
	if not id in ["yard", "forest", "mine", "silence"]:
		_sound.set_place_level(Soundscape.SILENT)


func _process(delta: float) -> void:
	if _line == "":
		return
	_time += delta
	var lantern: int = 0
	var strain: float = 0.0
	match _line:
		"flame":
			lantern = 1 if _time < 7.0 else 2
		"shutter":
			lantern = int(_time / 2.0) % 2
		"breath":
			strain = 0.0 if _time < 10.0 else 1.0
		"silence":
			lantern = 1
	_sound.follow(delta, 3.0 if _line == "silence" and _time > 12.0 else 99.0, strain, lantern, false)
	if _line != "breath" and _line != "silence":
		_sound.hold_breath()
	if _line == "steps":
		_sound.walk(Vector2(fmod(_time, 24.0) * 80.0, 0), true, ["stone", "earth", "boards"][int(_time / 4.0) % 3], delta)
