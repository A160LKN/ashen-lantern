class_name UiKit
extends RefCounted
## Shared colours and controls. The final look comes in phase 7.

const TEXT: Color = Color("d8d2c4")
const DIM: Color = Color("8d8a83")
const FLAME: Color = Color("ffc46b")
const PAPER: Color = Color(0.05, 0.055, 0.07, 0.94)


static func label(font_size: int, color: Color) -> Label:
	var out: Label = Label.new()
	out.add_theme_font_size_override("font_size", font_size)
	out.add_theme_color_override("font_color", color)
	out.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	out.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	return out


static func sheet(left: float, top: float, right: float, bottom: float, color: Color = PAPER) -> ColorRect:
	var out: ColorRect = ColorRect.new()
	out.color = color
	out.anchor_left = left
	out.anchor_top = top
	out.anchor_right = right
	out.anchor_bottom = bottom
	return out


static func fill(parent: Control, child: Control, margin: float) -> void:
	child.set_anchors_preset(Control.PRESET_FULL_RECT)
	child.offset_left = margin
	child.offset_top = margin
	child.offset_right = -margin
	child.offset_bottom = -margin
	parent.add_child(child)
