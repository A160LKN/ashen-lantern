class_name MainMenu
extends CanvasLayer
## Spike menu. Final art comes in phase 7.

signal start_requested

var _items: VBoxContainer


func _ready() -> void:
	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	_items = VBoxContainer.new()
	_items.add_theme_constant_override("separation", 14)
	center.add_child(_items)
	var title: Label = Label.new()
	title.text = "menu.title"
	title.add_theme_font_size_override("font_size", 54)
	title.add_theme_color_override("font_color", Color("d8c9a8"))
	_items.add_child(title)
	_add_item("menu.start", start_requested.emit).grab_focus()
	_add_item("menu.language", _switch_language)
	_add_item("menu.quit", get_tree().quit)


func _add_item(key: String, action: Callable) -> Button:
	var button: Button = Button.new()
	button.text = key
	button.flat = true
	button.add_theme_font_size_override("font_size", 26)
	button.add_theme_color_override("font_color", Color("8d8a83"))
	button.add_theme_color_override("font_focus_color", Color("ffc46b"))
	button.add_theme_color_override("font_hover_color", Color("ffc46b"))
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	button.pressed.connect(action)
	_items.add_child(button)
	return button


func _switch_language() -> void:
	TranslationServer.set_locale("en" if TranslationServer.get_locale().begins_with("ru") else "ru")
