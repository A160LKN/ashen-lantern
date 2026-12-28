class_name ContentLoader
extends RefCounted
## Reads JSON content shipped with the game.


static func read_json(path: String) -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if parsed is Dictionary:
		return parsed
	push_error("Broken content file: " + path)
	return {}


static func enemies() -> EnemyCatalog:
	return EnemyCatalog.new(read_json("res://content/enemies/enemies.json"))
