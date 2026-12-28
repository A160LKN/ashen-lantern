class_name Soundscape
extends Node
## Sound from the lantern outwards: flame, breath, steps, the place, and something further away.
## Silence is a tool: when an enemy is near, the place goes quiet and only she and the flame are left.

const FOLDER: String = "res://art/sound/"
## Two beds of different length never line up the same way twice. The number is a change in dB.
const BEDS: Dictionary[String, Dictionary] = {
	"yard": {"bed_yard_a": 0.0, "bed_yard_b": 0.0}, "forest": {"bed_forest_a": 0.0, "bed_forest_b": 0.0},
	"mine": {"bed_mine_a": 0.0, "bed_mine_b": 0.0}, "house": {"bed_yard_a": -11.0, "flame_open": 0.0},
}
const DETAILS: Dictionary[String, Array] = {
	"yard": ["yard_shutter", "yard_rope", "far"], "forest": ["forest_crack", "forest_groan", "far"],
	"mine": ["mine_drip_1", "mine_drip_2", "mine_drip_1", "mine_timber", "far"], "house": [],
}
## Room size and the share of the echo.
const ECHO: Dictionary[String, Vector2] = {
	"yard": Vector2(0.35, 0.06), "forest": Vector2(0.5, 0.04), "mine": Vector2(0.85, 0.12), "house": Vector2(0.2, 0.08),
}
const HUSH_TILES: float = 7.0
const STEP_PIXELS: float = 23.0
const SILENT: float = -60.0

var hush: float = 0.0
var air: String = ""

var _echo: AudioEffectReverb = AudioEffectReverb.new()
var _beds: Dictionary[AudioStreamPlayer, float] = {}
var _flames: Array[AudioStreamPlayer] = []
var _voice: AudioStreamPlayer
var _steps: Array[AudioStreamPlayer] = []
var _detail: AudioStreamPlayer
var _shutter: AudioStreamPlayer
var _detail_in: float = 6.0
var _breath_in: float = 1.0
var _inward: bool = true
var _walked: float = 0.0
var _last_at: Vector2 = Vector2.INF
var _step: int = 0
var _was_shut: int = -1


static func sound(sound_name: String, looped: bool = false) -> AudioStreamWAV:
	var out: AudioStreamWAV = load(FOLDER + sound_name + ".wav")
	if looped:
		out.loop_mode = AudioStreamWAV.LOOP_FORWARD
		out.loop_end = int(out.get_length() * out.mix_rate)
	return out


func _ready() -> void:
	for bus: String in ["Ambience", "Place"]:
		if AudioServer.get_bus_index(bus) < 0:
			AudioServer.add_bus()
			AudioServer.set_bus_name(AudioServer.bus_count - 1, bus)
	var place: int = AudioServer.get_bus_index("Place")
	while AudioServer.get_bus_effect_count(place) > 0:
		AudioServer.remove_bus_effect(place, 0)
	AudioServer.add_bus_effect(place, _echo)
	for flame: String in ["flame_low", "flame_open"]:
		_flames.append(_player(flame, "Master", SILENT, true))
	_voice = _player("", "Place")
	_detail = _player("", "Place")
	_shutter = _player("", "Place")
	for i: int in 2:
		_steps.append(_player("", "Place"))


## The place changes: the old air fades out under the new one.
func enter(new_air: String) -> void:
	if new_air == air:
		return
	air = new_air
	_echo.room_size = ECHO[air].x
	_echo.wet = ECHO[air].y
	_echo.dry = 1.0
	for old: AudioStreamPlayer in _beds:
		var fade: Tween = create_tween()
		fade.tween_property(old, "volume_db", SILENT, 1.6)
		fade.tween_callback(old.queue_free)
	_beds.clear()
	for bed: String in BEDS[air]:
		_beds[_player(bed, "Ambience", SILENT, true)] = BEDS[air][bed]
	_detail_in = randf_range(5.0, 14.0)


## For the listening room: one thing at a time.
func set_place_level(volume: float) -> void:
	for bed: AudioStreamPlayer in _beds:
		_beds[bed] = volume
	_detail_in = INF


func hold_breath() -> void:
	_breath_in = 1.0


## Every frame. "near" is the distance to the closest enemy in tiles, "strain" is 0 for calm and 1 for exhausted or afraid.
func follow(delta: float, near: float, strain: float, lantern_state: int, in_fight: bool) -> void:
	var wanted: float = 1.0 if in_fight else clampf((HUSH_TILES - near) / 2.5, 0.0, 1.0)
	hush = move_toward(hush, wanted, delta * (0.7 if wanted > hush else 0.12))
	for bed: AudioStreamPlayer in _beds:
		_ease(bed, lerpf(_beds[bed], SILENT, hush * hush), delta, 40.0)
	for i: int in 2:
		_ease(_flames[i], 0.0 if lantern_state == i + 1 else SILENT, delta, 160.0)
	if _was_shut >= 0 and (lantern_state == 0) != (_was_shut == 0):
		_play(_shutter, "shutter_close" if lantern_state == 0 else "shutter_open")
	_was_shut = lantern_state
	_breathe(delta, strain, lantern_state == 0)
	_detail_in -= delta
	if _detail_in <= 0.0:
		_detail_in = randf_range(4.0, 15.0) if air == "mine" else randf_range(9.0, 34.0)
		if hush < 0.2 and not (DETAILS[air] as Array).is_empty():
			_play(_detail, DETAILS[air].pick_random(), randf_range(-7.0, 0.0), 0.12)


## Steps follow the feet, not a clock. Sneaking is almost silent.
func walk(at: Vector2, moving: bool, ground: String, delta: float) -> void:
	var way: float = at.distance_to(_last_at) if moving and _last_at != Vector2.INF else 0.0
	_last_at = at
	if way <= 0.0 or way > 40.0:
		return
	_walked += way
	if _walked >= STEP_PIXELS:
		_walked = 0.0
		_step = (_step + randi_range(1, 3)) % 4
		var speed: float = way / maxf(delta, 0.001)
		_play(_steps[_step % 2], "step_%s_%d" % [ground, _step + 1], -11.0 if speed < 60.0 else (3.0 if speed > 110.0 else 0.0), 0.05)


## In the dark and in silence the breath is all there is to hear.
func _breathe(delta: float, strain: float, dark: bool) -> void:
	_breath_in -= delta
	if _breath_in > 0.0:
		return
	var hard: bool = strain > 0.5
	var kind: String = "breath_%s_%s_%d" % ["hard" if hard else "calm", "in" if _inward else "out", randi_range(1, 2)]
	_play(_voice, kind, 0.0 if hard or dark or hush > 0.5 else -8.0, 0.04)
	_breath_in = _voice.stream.get_length() + (randf_range(0.05, 0.2) if hard or _inward else randf_range(0.7, 1.5))
	_inward = not _inward


func _ease(player: AudioStreamPlayer, wanted: float, delta: float, speed: float) -> void:
	player.volume_db = move_toward(player.volume_db, wanted, delta * speed)


func _play(player: AudioStreamPlayer, sound_name: String, change: float = 0.0, detune: float = 0.0) -> void:
	player.stream = sound(sound_name)
	player.volume_db = change
	player.pitch_scale = randf_range(1.0 - detune, 1.0 + detune)
	player.play()


func _player(sound_name: String, bus: String, volume: float = 0.0, looped: bool = false) -> AudioStreamPlayer:
	var out: AudioStreamPlayer = AudioStreamPlayer.new()
	out.bus = bus
	out.volume_db = volume
	add_child(out)
	if sound_name != "":
		out.stream = sound(sound_name, looped)
		out.play(randf() * out.stream.get_length() if looped else 0.0)
	return out


func _exit_tree() -> void:
	for player: Node in get_children():
		if player is AudioStreamPlayer:
			(player as AudioStreamPlayer).stop()
