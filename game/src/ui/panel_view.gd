class_name PanelView
extends CanvasLayer
## A sheet with a title, text and a list. Menu, pause, refuge, status and death use it.

signal chosen(id: String)

var _title: Label = UiKit.label(34, UiKit.FLAME)
var _body: Label = UiKit.label(20, UiKit.TEXT)
var _list: MenuList = MenuList.new()


func _init() -> void:
	layer = 5


func _ready() -> void:
	var dim: ColorRect = UiKit.sheet(0, 0, 1, 1, Color(0.01, 0.012, 0.02, 0.6))
	add_child(dim)
	var sheet: NinePatchRect = UiKit.paper(0.22, 0.06, 0.78, 0.94)
	add_child(sheet)
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.follow_focus = true
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	UiKit.fill(sheet, scroll, 44.0)
	var box: VBoxContainer = VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 14)
	scroll.add_child(box)
	for part: Control in [_title, UiKit.thread(), _body, _list]:
		box.add_child(part)
	_list.chosen.connect(chosen.emit)


func display(title: String, body: String, items: Array[Dictionary]) -> void:
	_title.text = title
	_body.text = body
	_body.visible = body != ""
	_list.show_items(items)
