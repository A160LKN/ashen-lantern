class_name Controls
extends RefCounted
## Key bindings by physical position, so a Russian layout changes nothing.

const KEYS: Dictionary[StringName, Array] = {
	&"move_up": [KEY_W, KEY_UP], &"move_down": [KEY_S, KEY_DOWN],
	&"move_left": [KEY_A, KEY_LEFT], &"move_right": [KEY_D, KEY_RIGHT],
	&"interact": [KEY_E, KEY_SPACE], &"run": [KEY_SHIFT], &"sneak": [KEY_CTRL],
	&"lantern": [KEY_F], &"status": [KEY_TAB], &"back": [KEY_ESCAPE], &"fullscreen": [KEY_F11],
}
const MENU_KEYS: Dictionary[StringName, Array] = {
	&"ui_up": [KEY_W], &"ui_down": [KEY_S], &"ui_accept": [KEY_E],
}


static func install() -> void:
	for action: StringName in KEYS:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
			_bind(action, KEYS[action])
	# The engine uses Tab to move the focus, which would swallow the status key.
	for action: StringName in [&"ui_focus_next", &"ui_focus_prev"]:
		InputMap.action_erase_events(action)
	for action: StringName in MENU_KEYS:
		if InputMap.action_get_events(action).all(func(event: InputEvent) -> bool: return not _is_key(event, MENU_KEYS[action][0])):
			_bind(action, MENU_KEYS[action])


## The label printed on the key in the player's own layout.
static func label(action: StringName) -> String:
	var physical: Key = KEYS[action][0]
	var printed: Key = DisplayServer.keyboard_get_label_from_physical(physical) if DisplayServer.get_name() != "headless" else physical
	return OS.get_keycode_string(printed)


## Losing the window must not leave her walking.
static func release_all() -> void:
	for action: StringName in KEYS:
		Input.action_release(action)


static func _bind(action: StringName, keys: Array) -> void:
	for key: Key in keys:
		var event: InputEventKey = InputEventKey.new()
		event.physical_keycode = key
		InputMap.action_add_event(action, event)


static func _is_key(event: InputEvent, key: Key) -> bool:
	return event is InputEventKey and (event as InputEventKey).physical_keycode == key
