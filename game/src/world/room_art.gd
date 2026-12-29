class_name RoomArt
extends RefCounted
## Room pictures painted ahead of time by the tools in tools/art and shipped as files.

const FOLDER: String = "res://art/rooms/"
const PROPS: String = "res://art/props/"
const STAMPS: String = FOLDER + "stamps.json"


static func color(room: String) -> Texture2D:
	return lit(FOLDER + room)


## The picture with its normal map, if one was painted.
static func lit(path: String) -> Texture2D:
	var picture: Texture2D = load(path + ".png")
	if not ResourceLoader.exists(path + "_n.png"):
		return picture
	var out: CanvasTexture = CanvasTexture.new()
	out.diffuse_texture = picture
	out.normal_texture = load(path + "_n.png")
	return out


## Real art has a normal map, a stand-in has none.
static func is_finished(room: String) -> bool:
	return ResourceLoader.exists(FOLDER + room + "_n.png")


## Changes when the plan of the room changes, so a stale picture is caught by a test.
static func stamp(room: Dictionary) -> String:
	return ("\n".join(PackedStringArray(room["rows"])) + str(room["ground"])).md5_text()
