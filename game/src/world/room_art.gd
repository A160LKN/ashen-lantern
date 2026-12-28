class_name RoomArt
extends RefCounted
## Room pictures painted ahead of time by tools/art/paint_rooms.gd and shipped as files.

const FOLDER: String = "res://art/rooms/"
const STAMPS: String = FOLDER + "stamps.json"


static func color(room: String) -> Texture2D:
	return load(FOLDER + room + ".png")


## Changes when the plan of the room changes, so a stale picture is caught by a test.
static func stamp(room: Dictionary) -> String:
	return ("\n".join(PackedStringArray(room["rows"])) + str(room["ground"])).md5_text()
