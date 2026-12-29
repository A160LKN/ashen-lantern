class_name EnemyPlaceholder
extends Control
## Placeholder enemy made of its real parts: damaged parts crack, lost parts are gone.

const LAYOUT: Dictionary[String, Rect2] = {
	"head": Rect2(0.36, 0.0, 0.28, 0.2), "torso": Rect2(0.3, 0.2, 0.4, 0.42), "trunk": Rect2(0.3, 0.15, 0.4, 0.8),
	"heart": Rect2(0.42, 0.34, 0.16, 0.16), "legs": Rect2(0.32, 0.62, 0.36, 0.36), "hands": Rect2(0.08, 0.36, 0.84, 0.1),
	"arms": Rect2(0.1, 0.26, 0.8, 0.12), "sword_arm": Rect2(0.04, 0.2, 0.24, 0.5), "shield_arm": Rect2(0.72, 0.24, 0.22, 0.38),
	"censer_arm": Rect2(0.04, 0.22, 0.24, 0.46), "hook_arm": Rect2(0.72, 0.22, 0.22, 0.44), "root_arm": Rect2(0.02, 0.3, 0.26, 0.6),
	"spore_sacs": Rect2(0.68, 0.1, 0.28, 0.36),
}

var _foe: EnemyState
var _lantern: Lantern


func _init(foe: EnemyState, lantern: Lantern) -> void:
	_foe = foe
	_lantern = lantern


func _draw() -> void:
	var light: float = [0.25, 0.7, 1.0][_lantern.state]
	var fallen: float = 1.0 if _foe.active() else 0.3
	for part: StringName in _foe.integrity:
		if not _foe.has_part(part):
			continue
		var area: Rect2 = LAYOUT[String(part)]
		var full: float = _foe.part_data(part)["integrity"]
		_hatch(Rect2(area.position * size, area.size * size), _foe.integrity[part] / full, light * fallen)


func _hatch(area: Rect2, whole: float, light: float) -> void:
	var y: float = 0.0
	while y < area.size.y:
		var half: float = area.size.x * 0.5 * sqrt(clampf(1.0 - pow(y / area.size.y * 2.0 - 1.0, 4.0), 0.0, 1.0))
		var broken: bool = fmod(y * 0.37, 1.0) > whole
		var middle: Vector2 = area.position + Vector2(area.size.x * 0.5, y)
		var tint: Color = Color("6e2f26") if broken else Color("c9a27a")
		draw_line(middle - Vector2(half, 0), middle, tint * Color(light, light, light), 2.0)
		draw_line(middle, middle + Vector2(half, 0), tint * Color(light, light, light) * Color(0.45, 0.45, 0.55), 1.0)
		y += 3.0
