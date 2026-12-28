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


func snapshot() -> Dictionary[String, int]:
	var states: Dictionary[String, int] = {}
	for stream: Stream in _streams:
		states[Stream.keys()[stream]] = _streams[stream].state
	return states


func restore(states: Dictionary[String, int]) -> void:
	for stream: Stream in _streams:
		_streams[stream].state = states[Stream.keys()[stream]]
