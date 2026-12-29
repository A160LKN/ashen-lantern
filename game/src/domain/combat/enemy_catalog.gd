class_name EnemyCatalog
extends RefCounted
## Enemy definitions already parsed from JSON by the content layer.

var _definitions: Dictionary


func _init(definitions: Dictionary) -> void:
	_definitions = definitions


func ids() -> Array[String]:
	var out: Array[String] = []
	out.assign(_definitions.keys())
	return out


func is_boss(id: String) -> bool:
	return _definitions[id]["tier"] == "boss"


func spawn(id: String, count: int = 1) -> Array[EnemyState]:
	var out: Array[EnemyState] = []
	for i: int in count:
		out.append(EnemyState.new(id, _definitions[id]))
	return out
