extends GutTest

const FOLDER: String = "user://test_saves"
const FUZZED: int = 600

var store: SaveStore


func before_each() -> void:
	_clear()
	store = SaveStore.new(FOLDER)


func after_all() -> void:
	_clear()


func _clear() -> void:
	if DirAccess.dir_exists_absolute(FOLDER):
		for file: String in DirAccess.get_files_at(FOLDER):
			DirAccess.remove_absolute(FOLDER + "/" + file)


func _lived_in_session() -> Session:
	var session: Session = Session.new_journey(987654321987)
	session.facts.write(&"met.oska", true, "test")
	session.register.take("garet_coal", ["garet_coal"] as Array[String])
	session.body.wounds[&"left_leg"] = HeroBody.Wound.HEAVY
	session.body.scars[&"head"] = true
	session.body.statuses[&"bleeding"] = 2
	session.lantern.fuel = 33.3
	session.end_sortie()
	session.random.roll(RandomStreams.Stream.COMBAT)
	session.position = Vector2(12.5, -4.0)
	session.play_seconds = 1234.5
	return session


func test_everything_survives_a_round_trip() -> void:
	var session: Session = _lived_in_session()
	assert_eq(store.write("one", session.snapshot()), SaveStore.Result.OK)
	var loaded: Session = Session.from_snapshot(store.read("one"))
	assert_eq(JSON.stringify(loaded.snapshot(), "", true, true), JSON.stringify(session.snapshot(), "", true, true))
	for stream: RandomStreams.Stream in RandomStreams.Stream.values():
		assert_eq(loaded.random.roll(stream), session.random.roll(stream))


func test_missing_save_is_not_an_error() -> void:
	assert_true(store.read("nothing").is_empty())
	assert_eq(store.last_result, SaveStore.Result.MISSING)


## A crash after any step of a write leaves either the old or the new state.
func test_crash_while_writing_keeps_a_good_copy() -> void:
	for step: int in 4:
		_clear()
		store.stop_after_step = -1
		store.write("one", {"turn": 1})
		store.write("one", {"turn": 2})
		store.stop_after_step = step
		store.write("one", {"turn": 3})
		var turn: int = int(store.read("one").get("turn", 0))
		assert_between(turn, 2, 3, "crashed after step %d" % step)


func test_damaged_save_falls_back_and_is_not_deleted() -> void:
	store.write("one", {"turn": 1})
	store.write("one", {"turn": 2})
	var file: FileAccess = FileAccess.open(store.path("one"), FileAccess.WRITE)
	file.store_string("{ broken")
	file.close()
	assert_eq(int(store.read("one")["turn"]), 1)
	assert_eq(store.last_result, SaveStore.Result.FROM_BACKUP)
	assert_true(FileAccess.file_exists(store.path("one")))
	store.write("one", {"turn": 3})
	assert_eq(int(store.read("one")["turn"]), 3)
	assert_true(FileAccess.file_exists(store.path("one") + ".bak1"), "the good backup was kept")
	assert_true(FileAccess.file_exists(store.path("one") + ".damaged"), "the damaged file was kept")


func test_newer_version_is_refused_with_its_own_answer() -> void:
	var payload: String = "{\"turn\":1}"
	var text: String = JSON.stringify({"schema": 99, "checksum": ("99:" + payload).sha256_text(), "payload": payload})
	assert_eq(SaveCodec.decode(text).status, SaveCodec.Status.TOO_NEW)


func test_fuzzed_saves_never_load_as_good() -> void:
	var good: PackedByteArray = SaveCodec.encode(_lived_in_session().snapshot()).to_utf8_buffer()
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 42
	for i: int in FUZZED:
		var bytes: PackedByteArray = good.duplicate()
		match i % 3:
			0:
				bytes.resize(rng.randi_range(0, good.size() - 1))
			1:
				var at: int = rng.randi_range(0, good.size() - 1)
				bytes[at] = (bytes[at] + rng.randi_range(1, 90)) % 127
			2:
				bytes = bytes.slice(0, rng.randi_range(1, good.size() / 2)) + bytes.slice(rng.randi_range(good.size() / 2, good.size() - 1))
		var decoded: SaveCodec = SaveCodec.decode(bytes.get_string_from_ascii())
		if decoded.status == SaveCodec.Status.OK and JSON.stringify(decoded.data, "", true, true).to_utf8_buffer() != good:
			if Session.from_snapshot(decoded.data) == null or not _same_payload(decoded.data):
				fail_test("fuzz %d was accepted" % i)
				return
	pass_test("%d damaged files refused" % FUZZED)


func _same_payload(data: Dictionary) -> bool:
	return JSON.stringify(Session.from_snapshot(data).snapshot(), "", true, true) == JSON.stringify(_lived_in_session().snapshot(), "", true, true)


## A valid checksum over nonsense, as after editing the file by hand.
func test_hand_edited_shapes_are_refused_without_a_crash() -> void:
	var good: Dictionary = JSON.parse_string(JSON.stringify(_lived_in_session().snapshot(), "", true, true))
	assert_not_null(Session.from_snapshot(good))
	for key: String in good:
		for junk: Variant in [null, "junk", [], {}, true]:
			var bad: Dictionary = good.duplicate(true)
			bad[key] = junk
			if typeof(junk) != typeof(good[key]):
				assert_null(Session.from_snapshot(bad), "%s = %s" % [key, junk])
	good["survival"]["statuses"] = {"bleeding": "a lot"}
	assert_null(Session.from_snapshot(good))


func test_suspend_is_consumed_only_after_a_replacement() -> void:
	store.write("one_suspend", {"turn": 5})
	store.stop_after_step = 0
	store.consume_suspend("one", {"turn": 5})
	assert_eq(int(store.read("one_suspend")["turn"]), 5)
	store.stop_after_step = -1
	assert_eq(store.consume_suspend("one", {"turn": 5}), SaveStore.Result.OK)
	assert_true(store.read("one_suspend").is_empty())
	assert_eq(int(store.read("one_recovery")["turn"]), 5)
