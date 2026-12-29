class_name PortraitPlaceholder
extends Control
## Placeholder bust: hatching gets denser away from the light, as in an engraving.

var facing: float = 1.0


func _draw() -> void:
	var center: Vector2 = Vector2(size.x * 0.5, size.y * 0.36)
	var head: Vector2 = Vector2(size.y * 0.15, size.y * 0.2)
	var y: float = 0.0
	while y < size.y:
		var half: float = _half_width(y, center, head)
		if half > 0.0:
			var tilt: float = sin(y * 0.05) * 2.0
			var steps: int = 26
			for i: int in steps:
				var t: float = float(i) / float(steps) * 2.0 - 1.0
				var light: float = clampf(0.5 + t * facing * 0.6 - absf(y - center.y) / size.y * 0.7, 0.0, 1.0)
				var from: Vector2 = Vector2(center.x + t * half, y + tilt)
				draw_line(from, from + Vector2(half * 2.0 / steps, 0.0), Color("23262e").lerp(Color("e0b277"), light * light), 1.0 + light)
		y += 3.0


func _half_width(y: float, center: Vector2, head: Vector2) -> float:
	var skull: float = (y - center.y) / head.y
	if absf(skull) < 1.0:
		return head.x * sqrt(1.0 - skull * skull)
	if y > center.y:
		var drop: float = (y - center.y - head.y) / (size.y * 0.44)
		return head.x * 0.45 + size.x * 0.4 * sqrt(clampf(drop, 0.0, 1.0))
	return 0.0
