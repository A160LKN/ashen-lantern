class_name RandomStreams
extends RefCounted
## Separate seeded streams, so cosmetic calls never change gameplay results.

enum Stream { COMBAT, LOOT, EVENTS, COSMETIC }

var _streams: Dictionary[Stream, RandomNumberGenerator] = {}


func _init(run_seed: int) -> void:
	for stream: Stream in Stream.values():
		var rng: RandomNumberGenerator = RandomNumberGenerator.new()
		rng.seed = hash([run_seed, stream])
		_streams[stream] = rng


func roll(stream: Stream) -> float:
	return _streams[stream].randf()


## States are text: JSON numbers cannot hold 64 bits.
func snapshot() -> Dictionary[String, String]:
	var states: Dictionary[String, String] = {}
	for stream: Stream in _streams:
		states[Stream.keys()[stream]] = str(_streams[stream].state)
	return states


func restore(states: Dictionary) -> void:
	for stream: Stream in _streams:
		_streams[stream].state = (states[Stream.keys()[stream]] as String).to_int()
