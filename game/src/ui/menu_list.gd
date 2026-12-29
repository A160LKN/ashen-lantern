class_name MenuList
extends VBoxContainer
## The one list every screen uses. Keyboard, mouse and the playthrough bot share it.

signal chosen(id: String)
signal pointed(id: String)

const GROUP: StringName = &"menu_list"
const LOCK_SECONDS: float = 0.2

## Held here: a texture loaded inside a draw call is freed before it reaches the screen.
var _needle: Texture2D = UiKit.piece("needle")
var _locked: float = 0.0
var _ids: Array[String] = []


func _init() -> void:
	add_to_group(GROUP)
	add_theme_constant_override("separation", 4)


func _process(delta: float) -> void:
	_locked = maxf(0.0, _locked - delta)


## Items are {"id", "text", optional "off"}. A choice cannot be confirmed in the first moment.
func show_items(items: Array[Dictionary], font_size: int = 28) -> void:
	for child: Node in get_children():
		remove_child(child)
		child.queue_free()
	_ids.clear()
	_locked = LOCK_SECONDS
	var first: Button
	var last: Button
	for item: Dictionary in items:
		var button: Button = _button(item, font_size)
		add_child(button)
		_ids.append(item["id"])
		if not button.disabled:
			first = button if first == null else first
			last = button
	if first != null and is_inside_tree():
		first.focus_neighbor_top = first.get_path_to(last)
		last.focus_neighbor_bottom = last.get_path_to(first)
		first.grab_focus()


func ids() -> Array[String]:
	return _ids


func ready_to_choose() -> bool:
	return _locked <= 0.0 and is_visible_in_tree()


func focused_id() -> String:
	for i: int in _ids.size():
		if (get_child(i) as Button).has_focus():
			return _ids[i]
	return ""


## A click elsewhere drops the focus; the next arrow key brings it back.
func _unhandled_input(event: InputEvent) -> void:
	if focused_id() == "" and is_visible_in_tree() and (event.is_action_pressed(&"ui_down") or event.is_action_pressed(&"ui_up")):
		for button: Button in get_children():
			if not button.disabled:
				button.grab_focus()
				return


func _button(item: Dictionary, font_size: int) -> Button:
	var button: Button = Button.new()
	button.text = item["text"]
	button.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	button.disabled = item.get("off", false)
	button.focus_mode = Control.FOCUS_NONE if button.disabled else Control.FOCUS_ALL
	button.flat = true
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	button.add_theme_font_size_override("font_size", font_size)
	button.add_theme_color_override("font_color", UiKit.DIM)
	button.add_theme_color_override("font_disabled_color", Color("4d4c4a"))
	for state: String in ["font_focus_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
		button.add_theme_color_override(state, UiKit.FLAME)
	var bare: StyleBoxEmpty = StyleBoxEmpty.new()
	bare.content_margin_left = 48.0
	for state: String in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		button.add_theme_stylebox_override(state, bare)
	# A needle points at the chosen line, so colour is not the only sign.
	button.draw.connect(func() -> void:
		if button.has_focus():
			button.draw_texture(_needle, Vector2(4, button.size.y / 2.0 - 6.0)))
	button.mouse_entered.connect(func() -> void: if not button.disabled: button.grab_focus())
	button.focus_entered.connect(pointed.emit.bind(item["id"]))
	button.pressed.connect(_on_pressed.bind(item["id"]))
	return button


func _on_pressed(id: String) -> void:
	if _locked <= 0.0:
		chosen.emit(id)
