class_name RoomView
extends Node
## Draws an Exploration: a 640x360 pixel world with 2D light, scaled by whole numbers.

const WORLD: Vector2i = Vector2i(640, 360)
## Eleven tiles. A maximised window on a 1080p screen is only 1061 px high and still gets the triple scale.
const ROOM_HEIGHT: int = 352
const FEET: Vector2 = Vector2(0, -14)
## Items on this light layer take the lantern without shadows: people and things that cast their own.
const UNSHADED: int = 2
const LOW_WALL: float = 13.0

var _world: Exploration
var _view: SubViewport = SubViewport.new()
var _screen: TextureRect = TextureRect.new()
var _layer: CanvasLayer = CanvasLayer.new()
var _room: Node2D
var _hero: Figure
var _people: Array[Figure] = []
var _ally: Figure
var _light: PointLight2D
var _near_light: PointLight2D
## Fires that belong to the room: kilns and stoves.
var _fires: Array[PointLight2D] = []
var _flame: Sprite2D
var _finished: bool = false
var _foes: Array[Sprite2D] = []
var _ambient: CanvasModulate = CanvasModulate.new()
var _prompt: HBoxContainer = HBoxContainer.new()
var _prompt_key: Label = UiKit.label(26, UiKit.TEXT)
var _prompt_words: Label = UiKit.label(28, UiKit.TEXT)
var _prompt_at: Vector2
var _toast: Label = UiKit.label(28, UiKit.TEXT)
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
	_prompt_key.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var cap: MarginContainer = UiKit.plate("key", 11, _prompt_key)
	cap.custom_minimum_size = Vector2(40, 40)
	_prompt.add_child(cap)
	_prompt_words.autowrap_mode = TextServer.AUTOWRAP_OFF
	_prompt.add_child(_prompt_words)
	_prompt.add_theme_constant_override("separation", 10)
	_layer.add_child(_prompt)
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_toast.offset_top = -112.0
	_toast.offset_bottom = -16.0
	_toast.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_layer.add_child(_toast)
	for text: Label in [_prompt_words, _toast]:
		text.add_theme_color_override("font_outline_color", Color("0d0e12"))
		text.add_theme_constant_override("outline_size", 8)
	get_window().size_changed.connect(_fit)
	_fit()
	rebuild()


func _exit_tree() -> void:
	get_window().size_changed.disconnect(_fit)


func _process(delta: float) -> void:
	_time += delta
	_toast_left -= delta
	_toast.visible = _toast_left > 0.0
	sync(delta)


func toast(text: String) -> void:
	_toast.text = text
	_toast_left = 4.0


## The hint stands above the thing it is about.
func set_prompt(key: String, words: String, at: Vector2) -> void:
	_prompt.visible = true
	_prompt_key.text = key
	_prompt_words.text = words
	_prompt_at = at


func hide_prompt() -> void:
	_prompt.visible = false


## Before a window opens: nothing shows through it.
func hide_words() -> void:
	hide_prompt()
	_toast_left = 0.0
	_toast.visible = false


## Call after entering a room or after its things changed.
func rebuild() -> void:
	if _room != null:
		_room.queue_free()
	_room = Node2D.new()
	_view.add_child(_room)
	var data: Dictionary = _world.rooms[_world.session.place]
	_finished = RoomArt.is_finished(data.get("picture", _world.session.place))
	_ambient.color = Color(0.36, 0.33, 0.34) if data.get("lit", false) else Color(0.17, 0.185, 0.25)
	if _finished:
		_ambient.color = Color(0.36, 0.32, 0.31) if data["air"] == "house" else Color(0.225, 0.24, 0.31)
		if data["air"] != "house":
			_add_sky()
	if _world.session.in_dream():
		_ambient.color = Color(0.5, 0.53, 0.62)
	var ground: Sprite2D = Sprite2D.new()
	ground.texture = RoomArt.color(data.get("picture", _world.session.place))
	ground.centered = false
	_room.add_child(ground)
	_add_occluders()
	var sorted: Node2D = Node2D.new()
	sorted.y_sort_enabled = true
	_room.add_child(sorted)
	var things: Dictionary = _world.things()
	_people.clear()
	var props: Dictionary = data.get("props", {})
	for look: String in props:
		_prop(sorted, look, props[look], 0.0)
		_add_shadow_caster(_point(props[look]["at"]), Vector2(29, 17))
	for id: String in things:
		var thing: Dictionary = things[id]
		var at: Vector2 = RoomMap.center(Exploration._cell(thing["at"]))
		if thing["type"] == "npc" and Figure.exists(thing.get("figure", thing["dialogue"])):
			_people.append(_figure(sorted, thing.get("figure", thing["dialogue"]), at))
			_add_shadow_caster(at + Vector2(0, 3), Vector2(6, 3))
		elif thing.has("on"):
			_prop(sorted, thing["look"], props[thing["on"]], 1.0)
		elif thing.has("look"):
			# Pictures are two tiles high and stand on the lower half; the flasks are only one.
			_prop(sorted, thing["look"], {"at": [at.x, at.y], "shift": [0, 0 if thing["look"] == "flasks" else -16]}, 0.0)
		elif thing["type"] != "foe":
			_sprite(sorted, PlaceholderArt.thing(thing["type"]), at)
	_foes.clear()
	for foe: Exploration.Foe in _world.foes:
		_foes.append(_sprite(sorted, PlaceholderArt.thing("foe"), foe.at))
	var row: int = _hero.row if is_instance_valid(_hero) else 3
	_ally = null
	if _world.session.companion() != "":
		_ally = _figure(sorted, _world.session.companion(), _world.ally_at)
	_hero = _figure(sorted, "ishtra", _world.hero_at)
	_hero.row = row
	# She stands next to the flame: without this her front burns out.
	_hero.self_modulate = Color.WHITE if _finished else Color(0.8, 0.8, 0.84)
	_hero.light_mask = UNSHADED
	_flame = Sprite2D.new()
	_flame.texture = PlaceholderArt.flame()
	_flame.material = CanvasItemMaterial.new()
	(_flame.material as CanvasItemMaterial).light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	_hero.add_child(_flame)
	_light = PointLight2D.new()
	_light.texture = PlaceholderArt.light(256)
	_light.shadow_enabled = true
	_light.shadow_filter = Light2D.SHADOW_FILTER_PCF5
	_light.shadow_filter_smooth = 2.0
	_light.height = 70.0
	_light.range_item_cull_mask = 1
	_room.add_child(_light)
	_near_light = PointLight2D.new()
	_near_light.texture = _light.texture
	_near_light.height = 80.0
	_near_light.range_item_cull_mask = UNSHADED
	_room.add_child(_near_light)
	_fires.clear()
	for fire: Array in data.get("glow", []):
		_add_fire(_point(fire))
	if _finished and data["air"] in ["yard", "forest"]:
		_add_falling_ash()
	sync()


func sync(delta: float = 0.0) -> void:
	_hero.position = _world.hero_at
	_hero.face(_world.facing)
	_hero.pose(delta, _world.moving)
	if _ally != null:
		if _world.ally_moving:
			_ally.face(_world.ally_at - _ally.position)
		_ally.position = _world.ally_at
		_ally.pose(delta, _world.ally_moving)
	for person: Figure in _people:
		person.pose(delta, false)
	if _prompt.visible:
		_prompt.position = (_screen.position + (_prompt_at + Vector2(0, -62)) * _screen.size.x / WORLD.x - _prompt.size / 2.0).round()
	for i: int in mini(_foes.size(), _world.foes.size()):
		_foes[i].position = _world.foes[i].at
	for i: int in _fires.size():
		_fires[i].energy = 1.1 + 0.18 * sin(_time * 3.1 + i * 2.0) + 0.09 * sin(_time * 8.3 + i)
	var lantern: Lantern = _world.session.lantern
	var breath: float = sin(_time * 2.1) * 0.03 + sin(_time * 5.3) * 0.015
	var shut: bool = lantern.state == Lantern.State.SHUTTERED
	_light.position = _world.hero_at + Figure.LANTERN_AT[_hero.row] + Vector2(0, 11)
	_light.texture_scale = lantern.radius_tiles() * RoomMap.TILE / 128.0 * (1.0 + breath)
	# Relief costs brightness: a surface that turns away gets less than a flat one.
	_light.energy = ((0.3 if shut else 1.5) + breath) * (1.55 if _finished else 1.0)
	_light.color = Color("f3e3c8") if _world.session.testimony_left > 0.0 else Color("ffc46b")
	_flame.position = Figure.FLAME_AT[_hero.row]
	_flame.visible = _hero.row != 2 and not shut
	_flame.modulate = Color(_light.color.lightened(0.45), 1.0) * (1.0 + breath * 2.0)
	_near_light.position = _light.position - Vector2(0, 22)
	_near_light.texture_scale = _light.texture_scale
	_near_light.energy = _light.energy * 0.85
	_near_light.color = _light.color


func _point(pair: Array) -> Vector2:
	return Vector2(pair[0], pair[1])


func _prop(parent: Node2D, look: String, place: Dictionary, above: float) -> void:
	var sprite: Sprite2D = _sprite(parent, RoomArt.lit(RoomArt.PROPS + look), _point(place["at"]) + Vector2(0, above))
	sprite.offset = _point(place["shift"]) - Vector2(0, above)
	sprite.light_mask = UNSHADED


func _figure(parent: Node2D, who: String, at: Vector2) -> Figure:
	var figure: Figure = Figure.new(who)
	figure.position = at
	if _finished:
		figure.light_mask = UNSHADED
	var ground_shadow: Sprite2D = Sprite2D.new()
	ground_shadow.texture = PlaceholderArt.ground_shadow()
	ground_shadow.position = Vector2(0, 5)
	ground_shadow.show_behind_parent = true
	figure.add_child(ground_shadow)
	parent.add_child(figure)
	return figure


## A cold sky without a source: it only gives the dark some relief.
func _add_sky() -> void:
	var sky: DirectionalLight2D = DirectionalLight2D.new()
	sky.color = Color("7f90b8")
	sky.energy = 0.22
	sky.height = 0.45
	sky.rotation = deg_to_rad(-35.0)
	sky.range_item_cull_mask = 1 | UNSHADED
	_room.add_child(sky)


func _add_fire(at: Vector2) -> void:
	var fire: PointLight2D = PointLight2D.new()
	fire.texture = PlaceholderArt.light(256)
	fire.texture_scale = 0.5
	fire.height = 24.0
	fire.color = Color("ff8a3c")
	fire.position = at
	fire.range_item_cull_mask = 1 | UNSHADED
	_room.add_child(fire)
	_fires.append(fire)


func _add_falling_ash() -> void:
	var ash: CPUParticles2D = CPUParticles2D.new()
	ash.amount = 22
	ash.lifetime = 14.0
	ash.preprocess = 14.0
	ash.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	ash.emission_rect_extents = Vector2(WORLD.x / 2.0, 90)
	ash.position = Vector2(WORLD.x / 2.0, 60)
	ash.direction = Vector2(0.3, 1.0)
	ash.gravity = Vector2.ZERO
	ash.initial_velocity_min = 9.0
	ash.initial_velocity_max = 19.0
	ash.color = Color("a3a4a9")
	_room.add_child(ash)


func _add_shadow_caster(at: Vector2, radius: Vector2) -> void:
	if not _finished:
		return
	var points: PackedVector2Array = []
	for i: int in 10:
		points.append(at + Vector2.from_angle(TAU * i / 10.0) * radius)
	_occlude(points)


func _occlude(points: PackedVector2Array) -> void:
	var shape: OccluderPolygon2D = OccluderPolygon2D.new()
	shape.polygon = points
	var occluder: LightOccluder2D = LightOccluder2D.new()
	occluder.occluder = shape
	_room.add_child(occluder)


func _sprite(parent: Node2D, texture: Texture2D, at: Vector2) -> Sprite2D:
	var sprite: Sprite2D = Sprite2D.new()
	sprite.texture = texture
	sprite.position = at
	sprite.offset = FEET
	parent.add_child(sprite)
	return sprite


## One occluder per horizontal run of walls. Slightly smaller, so wall faces catch light.
func _add_occluders() -> void:
	if _finished:
		_add_finished_occluders()
		return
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
				_occlude(PackedVector2Array([top, Vector2(end.x, top.y), end, Vector2(top.x, end.y)]))
			x += 1


## Painted walls: the face above a floor takes light in full, the near side of a low wall as well.
func _add_finished_occluders() -> void:
	var map: RoomMap = _world.map
	for y: int in map.size.y:
		for x: int in map.size.x:
			var cell: Vector2i = Vector2i(x, y)
			if not map.opaque(cell) or not map.opaque(cell + Vector2i.DOWN):
				continue
			var top: Vector2 = Vector2(cell * RoomMap.TILE)
			var end: Vector2 = top + Vector2(RoomMap.TILE, RoomMap.TILE)
			top.y += LOW_WALL if not map.opaque(cell + Vector2i.UP) else 0.0
			top.x += LOW_WALL if not map.opaque(cell + Vector2i.LEFT) else 0.0
			end.x -= LOW_WALL if not map.opaque(cell + Vector2i.RIGHT) else 0.0
			_occlude(PackedVector2Array([top, Vector2(end.x, top.y), end, Vector2(top.x, end.y)]))


func _fit() -> void:
	var window: Vector2i = get_window().size
	var factor: int = maxi(1, mini(window.x / WORLD.x, window.y / ROOM_HEIGHT))
	_screen.size = Vector2(WORLD * factor)
	_screen.position = Vector2((window.x - WORLD.x * factor) / 2, maxi(0, window.y - WORLD.y * factor) / 2)
