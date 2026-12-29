class_name SaveCodec
extends RefCounted
## Text form of a save: a version, a checksum and a plain JSON payload.
## The checksum is verified before the payload is parsed or migrated.

enum Status { OK, DAMAGED, TOO_NEW }

const SCHEMA: int = 1

var status: Status = Status.DAMAGED
var data: Dictionary = {}


static func encode(payload: Dictionary) -> String:
	var text: String = JSON.stringify(payload, "", true, true)
	return JSON.stringify({"schema": SCHEMA, "checksum": _checksum(SCHEMA, text), "payload": text})


static func decode(text: String) -> SaveCodec:
	var result: SaveCodec = SaveCodec.new()
	var outer: Dictionary = _parse(text)
	if not (outer.get("schema") is float and outer.get("payload") is String and outer.get("checksum") is String):
		return result
	var schema: int = int(outer["schema"])
	if outer["checksum"] != _checksum(schema, outer["payload"]):
		return result
	if schema > SCHEMA:
		result.status = Status.TOO_NEW
		return result
	var payload: Dictionary = _parse(outer["payload"])
	while schema < SCHEMA and not payload.is_empty():
		payload = _migrate(schema, payload)
		schema += 1
	if not payload.is_empty():
		result.status = Status.OK
		result.data = payload
	return result


## Add one branch for every released schema. Schema 0 was never released.
static func _migrate(_from: int, _payload: Dictionary) -> Dictionary:
	return {}


static func _checksum(schema: int, text: String) -> String:
	return ("%d:%s" % [schema, text]).sha256_text()


## JSON.parse_string prints an engine error for bad input; a damaged save is not an engine error.
static func _parse(text: String) -> Dictionary:
	var json: JSON = JSON.new()
	if json.parse(text) != OK or not json.data is Dictionary:
		return {}
	return json.data
