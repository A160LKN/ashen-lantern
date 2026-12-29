extends SceneTree
## Records what the player hears: godot --headless --path game -s tools/audio/record_mix.gd -- <air> <near> <out.wav>
## Twenty seconds of walking and standing with an open lantern. "near" is the distance to an enemy in tiles.

const SECONDS: float = 20.0

var _sound: Soundscape = Soundscape.new()
var _time: float = 0.0
var _at: Vector2 = Vector2.ZERO
var _record: AudioEffectRecord = AudioEffectRecord.new()


func _initialize() -> void:
	root.add_child(_sound)
	_start.call_deferred()


func _start() -> void:
	AudioServer.add_bus_effect(0, _record)
	_record.set_recording_active(true)
	_sound.enter(OS.get_cmdline_user_args()[0])


func _process(delta: float) -> bool:
	if _sound.air == "":
		return false
	_time += delta
	var walking: bool = fmod(_time, 10.0) < 6.0
	_at += Vector2(80.0 * delta if walking else 0.0, 0.0)
	_sound.follow(delta, float(OS.get_cmdline_user_args()[1]), 0.0, 2, false)
	_sound.walk(_at, walking, "stone" if _sound.air == "mine" else "earth", delta)
	if _time < SECONDS:
		return false
	_record.get_recording().save_to_wav(OS.get_cmdline_user_args()[2])
	return true
