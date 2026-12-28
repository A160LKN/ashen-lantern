class_name DialogueView
extends CanvasLayer
## Spike dialogue: silhouettes instead of portraits, native-resolution text.

const LINES: Array[Array] = [
	["name.vedan", "dlg.vedan.soup.1"],
	["name.ishtra", "dlg.vedan.soup.2"],
	["name.vedan", "dlg.vedan.soup.3"],
	["name.ishtra", "dlg.vedan.soup.4"],
	["name.vedan", "dlg.vedan.soup.5"],
]

var _index: int = 0
var _speaker: Label = Label.new()
var _text: Label = Label.new()
var _portraits: Dictionary[String, PortraitPlaceholder] = {}


func _ready() -> void:
	var dim: ColorRect = ColorRect.new()
	dim.color = Color(0.01, 0.012, 0.02, 0.55)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	_add_portrait("name.ishtra", 0.02, 1.0)
	_add_portrait("name.vedan", 0.7, -1.0)
	var panel: ColorRect = ColorRect.new()
	panel.color = Color("0d0e12")
	panel.anchor_top = 0.72
	panel.anchor_right = 1.0
	panel.anchor_bottom = 1.0
	add_child(panel)
	var box: VBoxContainer = VBoxContainer.new()
	box.anchor_left = 0.2
	box.anchor_right = 0.8
	box.anchor_bottom = 1.0
	box.offset_top = 22.0
	panel.add_child(box)
	_speaker.add_theme_font_size_override("font_size", 22)
	_speaker.add_theme_color_override("font_color", Color("ffc46b"))
	_text.add_theme_font_size_override("font_size", 28)
	_text.add_theme_color_override("font_color", Color("d8d2c4"))
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_speaker)
	box.add_child(_text)
	_show_line()


## Returns false when the conversation is over.
func advance() -> bool:
	if _index + 1 >= LINES.size():
		return false
	_index += 1
	_show_line()
	return true


func _add_portrait(speaker: String, left: float, facing: float) -> void:
	var portrait: PortraitPlaceholder = PortraitPlaceholder.new()
	portrait.facing = facing
	portrait.anchor_left = left
	portrait.anchor_right = left + 0.28
	portrait.anchor_top = 0.12
	portrait.anchor_bottom = 0.72
	add_child(portrait)
	_portraits[speaker] = portrait


func _show_line() -> void:
	var speaker: String = LINES[_index][0]
	_speaker.text = speaker
	_text.text = LINES[_index][1]
	for key: String in _portraits:
		_portraits[key].modulate = Color.WHITE if key == speaker else Color(0.4, 0.42, 0.5)
