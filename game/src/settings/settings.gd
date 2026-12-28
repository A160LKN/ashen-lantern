class_name Settings
extends RefCounted
## Player settings, kept apart from saves. Plain JSON: ConfigFile can decode objects.

const TEXT_SPEEDS: Dictionary[String, float] = {"slow": 25.0, "normal": 45.0, "instant": 0.0}

var locale: String = "ru" if OS.get_locale_language() == "ru" else "en"
var fullscreen: bool = false
var text_speed: String = "normal"
var volume: int = 100
var _path: String


func _init(path: String = "user://settings.json") -> void:
	_path = path
	if not FileAccess.file_exists(path):
		return
	var json: JSON = JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK or not json.data is Dictionary:
		return
	var saved: Dictionary = json.data
	if saved.get("locale") in ["ru", "en"]:
		locale = saved["locale"]
	if saved.get("fullscreen") is bool:
		fullscreen = saved["fullscreen"]
	if saved.get("text_speed") in TEXT_SPEEDS:
		text_speed = saved["text_speed"]
	if saved.get("volume") is float:
		volume = clampi(int(saved["volume"]), 0, 100)


func apply() -> void:
	AudioServer.set_bus_volume_linear(0, volume / 100.0)
	TranslationServer.set_locale(locale)
	if DisplayServer.get_name() != "headless":
		var mode: DisplayServer.WindowMode = DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED
		if DisplayServer.window_get_mode() != mode:
			DisplayServer.window_set_mode(mode)


func save() -> void:
	var file: FileAccess = FileAccess.open(_path, FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify({"locale": locale, "fullscreen": fullscreen, "text_speed": text_speed, "volume": volume}))
