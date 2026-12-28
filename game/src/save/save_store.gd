class_name SaveStore
extends RefCounted
## Files of the journeys. A write never leaves the player without a good copy.
## Order: temporary file, read back, rotate two backups, put in place.

enum Result { OK, FROM_BACKUP, MISSING, DAMAGED, TOO_NEW, CANNOT_WRITE }

const SUFFIXES: PackedStringArray = ["", ".tmp", ".bak1", ".bak2"]

var last_result: Result = Result.MISSING
## Tests stop a write after this many steps to imitate a crash. -1 means never.
var stop_after_step: int = -1
var _folder: String


func _init(folder: String = "user://saves") -> void:
	_folder = folder
	DirAccess.make_dir_recursive_absolute(folder)


func path(slot: String) -> String:
	return "%s/%s.json" % [_folder, slot]


func write(slot: String, payload: Dictionary) -> Result:
	var target: String = path(slot)
	var text: String = SaveCodec.encode(payload)
	var file: FileAccess = FileAccess.open(target + ".tmp", FileAccess.WRITE)
	if file == null or not file.store_string(text):
		return Result.CANNOT_WRITE
	file.flush()
	file.close()
	if stop_after_step == 0:
		return Result.CANNOT_WRITE
	if FileAccess.get_file_as_string(target + ".tmp") != text:
		return Result.CANNOT_WRITE
	var moves: Array[PackedStringArray] = [[".bak1", ".bak2"], ["", ".bak1"], [".tmp", ""]]
	if FileAccess.file_exists(target) and _decode(target).status != SaveCodec.Status.OK:
		# Keep the damaged file for the player and leave the good backups alone.
		moves = [["", ".damaged"], [".tmp", ""]]
	for i: int in moves.size():
		if stop_after_step == i + 1:
			return Result.CANNOT_WRITE
		var from: String = target + moves[i][0]
		if not FileAccess.file_exists(from):
			continue
		if DirAccess.rename_absolute(from, target + moves[i][1]) != OK:
			return Result.CANNOT_WRITE
	return Result.OK


## Returns the newest good copy and tells through last_result where it came from.
func read(slot: String) -> Dictionary:
	last_result = Result.MISSING
	for suffix: String in SUFFIXES:
		var file: String = path(slot) + suffix
		if not FileAccess.file_exists(file):
			continue
		var decoded: SaveCodec = _decode(file)
		if decoded.status == SaveCodec.Status.OK:
			last_result = Result.OK if last_result == Result.MISSING and suffix in ["", ".tmp"] else Result.FROM_BACKUP
			return decoded.data
		if decoded.status == SaveCodec.Status.TOO_NEW:
			last_result = Result.TOO_NEW
			return {}
		if suffix != ".tmp":
			last_result = Result.DAMAGED
	return {}


## Call only after the suspended journey is running again. The replacement is written first.
func consume_suspend(slot: String, running: Dictionary) -> Result:
	var written: Result = write(slot + "_recovery", running)
	if written != Result.OK:
		return written
	remove(slot + "_suspend")
	return Result.OK


func remove(slot: String) -> void:
	for suffix: String in SUFFIXES:
		if FileAccess.file_exists(path(slot) + suffix):
			DirAccess.remove_absolute(path(slot) + suffix)


func _decode(file: String) -> SaveCodec:
	if not FileAccess.file_exists(file):
		return SaveCodec.new()
	return SaveCodec.decode(FileAccess.get_file_as_bytes(file).get_string_from_utf8())
