class_name Palette
extends RefCounted
## The colours of docs/ART_DIRECTION.md section 3 as ramps, dark to light. Every painted pixel is one of them.

const RAMPS: Array[String] = [
	"0d0e12 15171d 1d2027 282b34 353842 444752 565965 6b6e79 85878f a3a4a9",
	"17130f 241d18 332922 45372d 594839 705c48 8a745b a48e72",
	"2b2a29 3d3b38 54514b 6d6960 88826f a09a88 b9b1a0 d3cdbd",
	"26110f 3c1c18 562a23 713a30 8d4a3f",
	"2a1420 43202c 5e2c3b 7a3d4d",
	"3a2218 57351f 754c35 96684a b48463",
	"b8bac4 dcdde2 f1f1f3",
	"7a4a1c c08f3e ffc46b ffe6b0",
]
const DITHER: PackedFloat32Array = [0.0, 0.5, 0.125, 0.625, 0.75, 0.25, 0.875, 0.375, 0.1875, 0.6875, 0.0625, 0.5625, 0.9375, 0.4375, 0.8125, 0.3125]

static var _colors: Array[Color] = []


## Call once before any worker thread snaps colours.
static func prepare() -> void:
	_colors.clear()
	for ramp: String in RAMPS:
		for code: String in ramp.split(" "):
			_colors.append(Color(code))


static func snap(color: Color, at: Vector2i) -> Color:
	var shift: float = (DITHER[(at.y % 4) * 4 + at.x % 4] - 0.47) * 0.022
	var wanted: Vector3 = Vector3(color.r + shift, color.g + shift, color.b + shift)
	var best: Color = _colors[0]
	var best_distance: float = INF
	for known: Color in _colors:
		var distance: float = (Vector3(known.r, known.g, known.b) - wanted).length_squared()
		if distance < best_distance:
			best_distance = distance
			best = known
	return best
