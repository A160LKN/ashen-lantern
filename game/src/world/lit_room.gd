class_name LitRoom
extends Node
## Spike room: a 640x360 pixel world with real 2D light and shadows, integer scaled.

const WORLD: Vector2i = Vector2i(640, 360)
const TILE: int = 32
const PILLARS: Array[Vector2] = [Vector2(208, 112), Vector2(432, 112), Vector2(208, 256), Vector2(432, 256)]

var lantern: Lantern = Lantern.new()
var _view: SubViewport = SubViewport.new()
var _screen: TextureRect = TextureRect.new()
var _layer: CanvasLayer = CanvasLayer.new()
var _light: PointLight2D = PointLight2D.new()
var _time: float = 0.0


func _ready() -> void:
	_view.size = WORLD
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_view.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	add_child(_view)
	_layer.layer = 0
	add_child(_layer)
	_screen.texture = _view.get_texture()
	_screen.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_screen.stretch_mode = TextureRect.STRETCH_SCALE
	_screen.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_layer.add_child(_screen)
	get_window().size_changed.connect(_fit)
	_fit()
	_build()


func _process(delta: float) -> void:
	_time += delta
	lantern.advance(delta)
	var breath: float = sin(_time * 2.1) * 0.03 + sin(_time * 5.3) * 0.015
	_light.texture_scale = lantern.radius_tiles() * TILE / 128.0 * (1.0 + breath)
	_light.energy = (1.25 if lantern.state != Lantern.State.SHUTTERED else 0.25) + breath


func toggle_lantern() -> void:
	lantern.toggle_shutter()


## Integer scale; the rest of the window stays dark.
func _fit() -> void:
	var window: Vector2i = get_window().size
	var factor: int = maxi(1, mini(window.x / WORLD.x, window.y / WORLD.y))
	_screen.size = Vector2(WORLD * factor)
	_screen.position = Vector2((window - WORLD * factor) / 2)


func _build() -> void:
	var ambient: CanvasModulate = CanvasModulate.new()
	ambient.color = Color(0.13, 0.145, 0.2)
	_view.add_child(ambient)
	var floor_sprite: Sprite2D = Sprite2D.new()
	floor_sprite.texture = SpikeArt.stone_floor(WORLD)
	floor_sprite.centered = false
	_view.add_child(floor_sprite)
	for at: Vector2 in PILLARS:
		_add_pillar(at)
	var hero: Sprite2D = Sprite2D.new()
	hero.texture = SpikeArt.hero()
	hero.position = Vector2(320, 186)
	_view.add_child(hero)
	_light.texture = SpikeArt.light(256)
	_light.color = Color("ffc46b")
	_light.shadow_enabled = true
	_light.shadow_filter = Light2D.SHADOW_FILTER_PCF5
	_light.shadow_filter_smooth = 2.0
	_light.position = Vector2(308, 192)
	_view.add_child(_light)


func _add_pillar(at: Vector2) -> void:
	var pillar: Sprite2D = Sprite2D.new()
	pillar.texture = SpikeArt.pillar()
	pillar.position = at - Vector2(0, 20)
	_view.add_child(pillar)
	var shape: OccluderPolygon2D = OccluderPolygon2D.new()
	shape.polygon = PackedVector2Array([Vector2(-13, -6), Vector2(13, -6), Vector2(13, 8), Vector2(-13, 8)])
	var occluder: LightOccluder2D = LightOccluder2D.new()
	occluder.occluder = shape
	occluder.position = at
	_view.add_child(occluder)
