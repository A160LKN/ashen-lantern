extends GutTest
## Nobody here can listen, so the tests check what can be checked: files, places, triggers and silence.

var sound: Soundscape


func before_each() -> void:
	sound = Soundscape.new()
	add_child_autofree(sound)


func test_every_room_has_its_air_and_its_steps() -> void:
	for id: String in ContentLoader.rooms():
		var room: Dictionary = ContentLoader.rooms()[id]
		assert_has(Soundscape.BEDS, room["air"], id)
		for i: int in 4:
			assert_not_null(Soundscape.sound("step_%s_%d" % [room["ground"], i + 1]))
	for air: String in Soundscape.BEDS:
		for file: String in Soundscape.BEDS[air].keys() + Soundscape.DETAILS[air]:
			assert_not_null(Soundscape.sound(file), file)


func test_the_beds_loop_and_their_pair_does_not_repeat_for_a_long_time() -> void:
	for air: String in ["yard", "forest", "mine"]:
		var pair: Array = Soundscape.BEDS[air].keys()
		var first: AudioStreamWAV = Soundscape.sound(pair[0], true)
		var second: AudioStreamWAV = Soundscape.sound(pair[1], true)
		assert_eq(first.loop_mode, AudioStreamWAV.LOOP_FORWARD)
		assert_gt(first.loop_end, 0)
		for turns: int in range(1, 6):
			var rest: float = fmod(first.get_length() * turns, second.get_length())
			assert_gt(minf(rest, second.get_length() - rest), 0.2, air)


func test_an_enemy_nearby_silences_the_place() -> void:
	sound.enter("forest")
	for i: int in 90:
		sound.follow(0.05, INF, 0.0, 1, false)
	assert_eq(sound.hush, 0.0)
	var bed: AudioStreamPlayer = sound._beds.keys()[0]
	assert_eq(bed.volume_db, 0.0)
	for i: int in 90:
		sound.follow(0.05, 3.0, 0.0, 1, false)
	assert_eq(sound.hush, 1.0)
	assert_eq(bed.volume_db, Soundscape.SILENT)
	assert_eq(sound._flames[0].volume_db, 0.0, "the flame stays")


func test_steps_follow_the_feet() -> void:
	sound.walk(Vector2.ZERO, false, "stone", 0.05)
	for i: int in 5:
		sound.walk(Vector2.ZERO, true, "stone", 0.05)
	assert_null(sound._steps[0].stream if sound._steps[0].stream != null else sound._steps[1].stream, "no steps on the spot")
	for i: int in 12:
		sound.walk(Vector2(4.0 * i, 0), true, "stone", 0.05)
	assert_not_null(sound._steps[0].stream if sound._steps[0].stream != null else sound._steps[1].stream)


func test_the_shutter_is_heard_only_when_it_moves() -> void:
	sound.enter("yard")
	sound.follow(0.05, INF, 0.0, 1, false)
	sound.follow(0.05, INF, 0.0, 2, false)
	assert_null(sound._shutter.stream)
	sound.follow(0.05, INF, 0.0, 0, false)
	assert_not_null(sound._shutter.stream)


func test_every_line_of_the_listening_sheet_plays() -> void:
	var room: ListeningRoom = ListeningRoom.new()
	add_child_autofree(room)
	for line: String in ListeningRoom.LINES:
		room._on_chosen(line)
		room._process(0.1)
		assert_true(room._sound.is_inside_tree(), line)
