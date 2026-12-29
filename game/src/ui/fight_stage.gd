class_name FightStage
extends Control
## The painted side of a fight: a place, Ishtra with her lantern and an enemy built of its parts.
## Same pixels and same light as the map. The view above it only sends numbers.

const FOLDER: String = "res://art/fight/"
const SIZE: Vector2i = Vector2i(640, 240)
## Painted enemies. The order of the names is the order of the parts in the mask.
const FOES: Dictionary[String, Dictionary] = {
	"ember_dog": {"parts": [&"torso", &"head", &"legs"], "at": Vector2(402, 218), "shadow": Vector2(78, 9)},
}
const HERO_AT: Vector2 = Vector2(196, 230)
## Behind her shoulder. When he covers her he is a step ahead.
const ALLY_AT: Vector2 = Vector2(118, 222)
const HERO_FRAME: Vector2 = Vector2(120, 208)
const LANTERN: Vector2 = Vector2(111, 106)
## Enough damage to show: below these shares of its integrity a part is cut, then torn.
const CUT_BELOW: float = 0.85
const TORN_BELOW: float = 0.45

var _fight: Combat
var _place: String
var _view: SubViewport = SubViewport.new()
var _screen: TextureRect = TextureRect.new()
var _hero: Sprite2D = Sprite2D.new()
var _ally: Sprite2D = Sprite2D.new()
var _foe: Sprite2D = Sprite2D.new()
var _glow: Sprite2D = Sprite2D.new()
var _light: PointLight2D = PointLight2D.new()
var _flame: Sprite2D = Sprite2D.new()
var _time: float = 0.0
var _jolt: float = 0.0
var _lunge: float = 0.0
var _blood: int
var _hurt: float = 0.0


static func paints(fight: Combat) -> bool:
	return fight.enemies.size() == 1 and FOES.has(fight.enemies[0].id)


func _init(fight: Combat, place: String = "forest") -> void:
	_fight = fight
	_place = place
	_blood = fight.hero.blood
	_hurt = _whole()
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	_view.size = SIZE
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_view.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	add_child(_view)
	var dark: CanvasModulate = CanvasModulate.new()
	dark.color = Color(0.2, 0.215, 0.29)
	_view.add_child(dark)
	var back: Sprite2D = Sprite2D.new()
	back.texture = RoomArt.lit(FOLDER + _place)
	back.centered = false
	_view.add_child(back)
	var sky: DirectionalLight2D = DirectionalLight2D.new()
	sky.color = Color("7f90b8")
	sky.energy = 0.2
	sky.height = 0.45
	sky.rotation = deg_to_rad(-35.0)
	_view.add_child(sky)
	_add_shadow(HERO_AT, Vector2(34, 6))
	_add_foe()
	if _fight.ally != "":
		_add_shadow(ALLY_AT, Vector2(38, 6))
		_ally.texture = RoomArt.lit(FOLDER + _fight.ally)
		_ally.hframes = 2
		_ally.centered = false
		_ally.position = ALLY_AT - Vector2(HERO_FRAME.x / 2.0, HERO_FRAME.y - 4.0)
		_view.add_child(_ally)
	_hero.texture = RoomArt.lit(FOLDER + "ishtra")
	_hero.hframes = 2
	_hero.centered = false
	_hero.material = _shader("hero_wounds")
	_view.add_child(_hero)
	_flame.texture = _flame_picture()
	_flame.material = CanvasItemMaterial.new()
	(_flame.material as CanvasItemMaterial).light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	_view.add_child(_flame)
	_light.texture = PlaceholderArt.light(256)
	_light.height = 60.0
	_light.color = Color("ffc46b")
	_view.add_child(_light)
	_add_falling_ash()
	_screen.texture = _view.get_texture()
	_screen.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_screen.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	add_child(_screen)
	resized.connect(_fit)
	_fit()
	refresh()


func _process(delta: float) -> void:
	_time += delta
	_jolt = move_toward(_jolt, 0.0, delta * 3.2)
	_lunge = move_toward(_lunge, 0.0, delta * 2.6)
	var hero_at: Vector2 = HERO_AT - Vector2(HERO_FRAME.x / 2.0, HERO_FRAME.y - 4.0) - Vector2(5.0 * _lunge, 0).round()
	_hero.position = hero_at
	_hero.frame = int(_time / 1.7) % 2
	_ally.frame = int(_time / 2.1) % 2
	_ally.modulate = _ally.modulate.lerp(Color.WHITE if _fight.ally_strength > 0 else Color(0.4, 0.42, 0.5, 0.55), minf(1.0, delta * 2.0))
	var state: int = _fight.lantern.state
	var breath: float = sin(_time * 2.1) * 0.03 + sin(_time * 5.3) * 0.015
	_light.position = hero_at + LANTERN
	_light.texture_scale = [0.55, 2.35, 3.2][state] * (1.0 + breath)
	_light.energy = [0.35, 2.0, 2.6][state] + breath
	_flame.position = hero_at + LANTERN
	_flame.visible = state != Lantern.State.SHUTTERED
	(_hero.material as ShaderMaterial).set_shader_parameter("shut", not _flame.visible)
	var foe: Dictionary = FOES[_fight.enemies[0].id]
	var shake: float = sin(_time * 70.0) * 4.0 * _jolt
	_foe.position = ((foe["at"] as Vector2) + Vector2(shake - 34.0 * sin(_lunge * PI), 0)).round()
	_foe.frame_coords = Vector2i(0, int(_time / 1.15) % 2)
	_glow.frame_coords = _foe.frame_coords
	(_glow.material as ShaderMaterial).set_shader_parameter("heat", 0.85 + 0.25 * sin(_time * 2.7) + 0.12 * sin(_time * 7.1))
	var fallen: bool = not _fight.enemies[0].active()
	_foe.modulate = _foe.modulate.lerp(Color(0.35, 0.36, 0.4, 0.4) if fallen else Color.WHITE, minf(1.0, delta * 2.0))


## After every action: wounds, and a jolt for the one who was hurt.
func refresh() -> void:
	var foe: EnemyState = _fight.enemies[0]
	var states: Vector4 = Vector4.ZERO
	var parts: Array = FOES[foe.id]["parts"]
	for i: int in parts.size():
		states[i] = state_of(foe, parts[i])
	for sprite: Sprite2D in [_foe, _glow]:
		(sprite.material as ShaderMaterial).set_shader_parameter("states", states)
	var wounds: PackedFloat32Array = []
	for part: StringName in HeroBody.PARTS:
		wounds.append(_fight.hero.wounds[part])
	(_hero.material as ShaderMaterial).set_shader_parameter("wounds", wounds)
	if _whole() < _hurt:
		_jolt = 1.0
	if _fight.hero.blood < _blood:
		_lunge = 1.0
	_hurt = _whole()
	_blood = _fight.hero.blood


func aim(part: StringName) -> void:
	(_glow.material as ShaderMaterial).set_shader_parameter("aimed", float(FOES[_fight.enemies[0].id]["parts"].find(part) + 1))


## 0 whole, 1 cut, 2 torn, 3 lost.
static func state_of(foe: EnemyState, part: StringName) -> int:
	if not foe.has_part(part):
		return 3
	var share: float = foe.integrity[part] / float(foe.part_data(part)["integrity"])
	return 2 if share < TORN_BELOW else (1 if share < CUT_BELOW else 0)


func _whole() -> float:
	return _fight.enemies[0].integrity.values().reduce(func(sum: float, one: float) -> float: return sum + one, 0.0)


func _add_foe() -> void:
	var foe: Dictionary = FOES[_fight.enemies[0].id]
	_add_shadow(foe["at"] + Vector2(6, -2), foe["shadow"])
	var path: String = FOLDER + _fight.enemies[0].id
	for sprite: Sprite2D in [_foe, _glow]:
		sprite.texture = load(path + ".png")
		sprite.hframes = 4
		sprite.vframes = 2
		sprite.offset = Vector2(0, -sprite.texture.get_height() / 4.0 + 7.0)
		sprite.material = _shader("foe" if sprite == _foe else "foe_glow")
		(sprite.material as ShaderMaterial).set_shader_parameter("marks", load(path + "_m.png"))
	(_foe.material as ShaderMaterial).set_shader_parameter("bumps", load(path + "_n.png"))
	_foe.add_child(_glow)
	_view.add_child(_foe)


## A small fire behind the glass: pale at the wick, dark orange at the tip.
func _flame_picture() -> ImageTexture:
	var rows: PackedStringArray = ["..o..", "..o..", ".oyo.", ".oyo.", "oywyo", ".ywy.", "..y.."]
	var colors: Dictionary[String, Color] = {"o": Color("d9701e"), "y": Color("ffb53f"), "w": Color("ffe9ae")}
	var image: Image = Image.create_empty(5, rows.size(), false, Image.FORMAT_RGBA8)
	for y: int in rows.size():
		for x: int in 5:
			if colors.has(rows[y][x]):
				image.set_pixel(x, y, colors[rows[y][x]])
	return ImageTexture.create_from_image(image)


func _shader(shader_name: String) -> ShaderMaterial:
	var out: ShaderMaterial = ShaderMaterial.new()
	out.shader = load("res://src/ui/%s.gdshader" % shader_name)
	return out


func _add_shadow(at: Vector2, radius: Vector2) -> void:
	var points: PackedVector2Array = []
	for i: int in 20:
		points.append(at + (Vector2.from_angle(TAU * i / 20.0) * radius).round())
	var shadow: Polygon2D = Polygon2D.new()
	shadow.polygon = points
	shadow.color = Color(0.02, 0.022, 0.03, 0.6)
	_view.add_child(shadow)


func _add_falling_ash() -> void:
	var ash: CPUParticles2D = CPUParticles2D.new()
	ash.amount = 26
	ash.lifetime = 14.0
	ash.preprocess = 14.0
	ash.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	ash.emission_rect_extents = Vector2(SIZE.x / 2.0, 90)
	ash.position = Vector2(SIZE.x / 2.0, 40)
	ash.direction = Vector2(0.3, 1.0)
	ash.gravity = Vector2.ZERO
	ash.initial_velocity_min = 9.0
	ash.initial_velocity_max = 19.0
	ash.color = Color("a3a4a9")
	_view.add_child(ash)


## Whole multiples only. The lower edge stays, so the feet never leave the picture.
func _fit() -> void:
	var factor: int = maxi(1, ceili(size.x / SIZE.x - 0.01))
	_screen.size = Vector2(SIZE * factor)
	_screen.position = Vector2((size.x - _screen.size.x) / 2.0, size.y - _screen.size.y).round()
