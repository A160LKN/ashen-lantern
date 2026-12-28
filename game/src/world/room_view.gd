class_name RoomView
extends Node
## Draws an Exploration: a 640x360 pixel world with 2D light, scaled by whole numbers.

const WORLD: Vector2i = Vector2i(640, 360)
const FEET: Vector2 = Vector2(0, -14)

var _world: Exploration
var _view: SubViewport = SubViewport.new()
var _screen: TextureRect = TextureRect.new()
var _layer: CanvasLayer = CanvasLayer.new()
var _room: Node2D
var _hero: Sprite2D
var _light: PointLight2D
var _foes: Array[Sprite2D] = []
var _ambient: CanvasModulate = CanvasModulate.new()
var _prompt: Label = UiKit.label(20, UiKit.DIM)
var _toast: Label = UiKit.label(22, UiKit.TEXT)
var _toast_left: float = 0.0
var _time: float = 0.0


func _init(world: Exploration) -> void:
	_world = world


func _ready() -> void:
	_view.size = WORLD
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_view.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	add_child(_view)
	_view.add_child(_ambient)
	_layer.layer = 0
	add_child(_layer)
	_screen.texture = _view.get_texture()
	_screen.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_screen.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_layer.add_child(_screen)
	for text: Label in [_prompt, _toast]:
		text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		text.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
		_layer.add_child(text)
	_prompt.offset_top = -44.0
	_toast.offset_top = -84.0
	get_window().size_changed.connect(_fit)
	_fit()
	rebuild()


func _exit_tree() -> void:
	get_window().size_changed.disconnect(_fit)


func _process(delta: float) -> void:
	_time += delta
	_toast_left -= delta
	_toast.visible = _toast_left > 0.0
	sync()


func toast(text: String) -> void:
	_toast.text = text
	_toast_left = 4.0


func set_prompt(text: String) -> void:
	_prompt.text = text


## Call after entering a room or after its things changed.
func rebuild() -> void:
	if _room != null:
		_room.queue_free()
	_room = Node2D.new()
	_view.add_child(_room)
	var data: Dictionary = _world.rooms[_world.session.place]
	_ambient.color = Color(0.36, 0.33, 0.34) if data.get("lit", false) else Color(0.17, 0.185, 0.25)
	var ground: Sprite2D = Sprite2D.new()
	ground.texture = PlaceholderArt.room(_world.map, data["ground"], hash(_world.session.place))
	ground.centered = false
	_room.add_child(ground)
	_add_occluders()
	var sorted: Node2D = Node2D.new()
	sorted.y_sort_enabled = true
	_room.add_child(sorted)
	var things: Dictionary = _world.things()
	for id: String in things:
		if things[id]["type"] != "foe":
			_sprite(sorted, PlaceholderArt.thing(things[id]["type"]), RoomMap.center(Exploration._cell(things[id]["at"])))
	_foes.clear()
	for foe: Exploration.Foe in _world.foes:
		_foes.append(_sprite(sorted, PlaceholderArt.thing("foe"), foe.at))
	_hero = _sprite(sorted, PlaceholderArt.hero(), _world.hero_at)
	_hero.self_modulate = Color(0.62, 0.62, 0.66)
	_light = PointLight2D.new()
	_light.texture = PlaceholderArt.light(256)
	_light.shadow_enabled = true
	_light.shadow_filter = Light2D.SHADOW_FILTER_PCF5
	_light.shadow_filter_smooth = 2.0
	_room.add_child(_light)
	sync()


func sync() -> void:
	_hero.position = _world.hero_at
	_hero.flip_h = _world.facing.x > 0.1
	_hero.offset.y = FEET.y + (absf(sin(_time * 9.0)) * -2.0 if _world.moving else 0.0)
	for i: int in mini(_foes.size(), _world.foes.size()):
		_foes[i].position = _world.foes[i].at
	var lantern: Lantern = _world.session.lantern
	var breath: float = sin(_time * 2.1) * 0.03 + sin(_time * 5.3) * 0.015
	var shut: bool = lantern.state == Lantern.State.SHUTTERED
	_light.position = _world.hero_at + Vector2(10.0 if _hero.flip_h else -10.0, -6.0)
	_light.texture_scale = lantern.radius_tiles() * RoomMap.TILE / 128.0 * (1.0 + breath)
	_light.energy = (0.3 if shut else 1.5) + breath
	_light.color = Color("f3e3c8") if _world.session.testimony_left > 0.0 else Color("ffc46b")


func _sprite(parent: Node2D, texture: Texture2D, at: Vector2) -> Sprite2D:
	var sprite: Sprite2D = Sprite2D.new()
	sprite.texture = texture
	sprite.position = at
	sprite.offset = FEET
	parent.add_child(sprite)
	return sprite


## One occluder per horizontal run of walls. Slightly smaller, so wall faces catch light.
func _add_occluders() -> void:
	for y: int in _world.map.size.y:
		var x: int = 0
		while x < _world.map.size.x:
			var from: int = x
			while x < _world.map.size.x and _world.map.opaque(Vector2i(x, y)):
				x += 1
			if x > from:
				var pillar: bool = _world.map.tile(Vector2i(from, y)) == "o"
				var inset: Vector2 = Vector2(7, 9) if pillar else Vector2.ZERO
				var top: Vector2 = Vector2(from, y) * RoomMap.TILE + inset
				var end: Vector2 = Vector2(x, y + 1) * RoomMap.TILE - inset - (Vector2.ZERO if pillar else Vector2(0, 26))
				var shape: OccluderPolygon2D = OccluderPolygon2D.new()
				shape.polygon = PackedVector2Array([top, Vector2(end.x, top.y), end, Vector2(top.x, end.y)])
				var occluder: LightOccluder2D = LightOccluder2D.new()
				occluder.occluder = shape
				_room.add_child(occluder)
			x += 1


func _fit() -> void:
	var window: Vector2i = get_window().size
	var factor: int = maxi(1, mini(window.x / WORLD.x, window.y / WORLD.y))
	_screen.size = Vector2(WORLD * factor)
	_screen.position = Vector2((window - WORLD * factor) / 2)
