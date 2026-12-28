extends GutTest


func test_cosmetic_rolls_do_not_change_combat() -> void:
	var quiet: RandomStreams = RandomStreams.new(7)
	var noisy: RandomStreams = RandomStreams.new(7)
	for i: int in 50:
		noisy.roll(RandomStreams.Stream.COSMETIC)
	assert_eq(quiet.roll(RandomStreams.Stream.COMBAT), noisy.roll(RandomStreams.Stream.COMBAT))


func test_snapshot_restores_the_same_sequence() -> void:
	var streams: RandomStreams = RandomStreams.new(3)
	streams.roll(RandomStreams.Stream.LOOT)
	var saved: Dictionary[String, String] = streams.snapshot()
	var expected: float = streams.roll(RandomStreams.Stream.LOOT)
	streams.restore(saved)
	assert_eq(streams.roll(RandomStreams.Stream.LOOT), expected)
