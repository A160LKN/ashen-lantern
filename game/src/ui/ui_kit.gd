class_name UiKit
extends RefCounted
## Shared colours, controls and materials: sooted paper, thread, bone, dull metal (art/ui).

const TEXT: Color = Color("d8d2c4")
const DIM: Color = Color("8d8a83")
const FLAME: Color = Color("ffc46b")
const BLOOD: Color = Color("b8705f")
const INK: Color = Color("1c1814")
const PAPER: Color = Color(0.05, 0.055, 0.07, 0.94)
## The smallest text in the game. At 1080p the brief asks for 24 px; a window with a title bar is a little lower than that.
const MIN_TEXT: int = 26
const PIECES: String = "res://art/ui/"


static func label(font_size: int, color: Color) -> Label:
	var out: Label = Label.new()
	out.add_theme_font_size_override("font_size", maxi(font_size, MIN_TEXT))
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


## A sheet of sooted paper with a torn rim.
static func paper(left: float, top: float, right: float, bottom: float) -> NinePatchRect:
	var out: NinePatchRect = _patch("sheet", 26)
	out.anchor_left = left
	out.anchor_top = top
	out.anchor_right = right
	out.anchor_bottom = bottom
	return out


## A running stitch that divides a sheet.
static func thread() -> TextureRect:
	var out: TextureRect = TextureRect.new()
	out.texture = piece("thread")
	out.stretch_mode = TextureRect.STRETCH_TILE
	out.custom_minimum_size = Vector2(0, 12)
	out.modulate = Color(1, 1, 1, 0.55)
	return out


## Dark words on a piece of another material: a name on bone, a key on metal.
static func plate(material_name: String, edge: int, text: Label) -> MarginContainer:
	var out: MarginContainer = MarginContainer.new()
	out.add_child(_patch(material_name, edge))
	var inside: MarginContainer = MarginContainer.new()
	inside.add_theme_constant_override("margin_left", edge)
	inside.add_theme_constant_override("margin_right", edge)
	text.autowrap_mode = TextServer.AUTOWRAP_OFF
	text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	inside.add_child(text)
	out.add_child(inside)
	return out


static func piece(material_name: String) -> Texture2D:
	return load(PIECES + material_name + ".png")


static func _patch(material_name: String, edge: int) -> NinePatchRect:
	var out: NinePatchRect = NinePatchRect.new()
	out.texture = piece(material_name)
	out.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	out.patch_margin_left = edge
	out.patch_margin_right = edge
	out.patch_margin_top = mini(edge, out.texture.get_height() / 2 - 2)
	out.patch_margin_bottom = out.patch_margin_top
	out.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return out


static func fill(parent: Control, child: Control, margin: float) -> void:
	child.set_anchors_preset(Control.PRESET_FULL_RECT)
	child.offset_left = margin
	child.offset_top = margin
	child.offset_right = -margin
	child.offset_bottom = -margin
	parent.add_child(child)
