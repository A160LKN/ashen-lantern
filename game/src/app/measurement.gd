class_name Measurement
extends Node
## Measures the build itself: room changes and frame times. Run it in the exported game, in a window.

const SLOW_CHANGE_MS: float = 50.0
const ROUNDS: int = 3
const SECONDS_PER_ROOM: float = 3.0

var _main: Main


func _init(main: Main) -> void:
	_main = main


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	var menu_ms: int = Time.get_ticks_msec()
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	_main.start_journey(Main.AUTOMATIC_SEED)
	var game: Game = _main.game
	await RenderingServer.frame_post_draw
	var changes: Array[float] = []
	for i: int in ROUNDS:
		for room: String in game.world.rooms:
			var started: int = Time.get_ticks_usec()
			game.world.enter(room, Vector2.ZERO)
			game._enter_room()
			await RenderingServer.frame_post_draw
			changes.append((Time.get_ticks_usec() - started) / 1000.0)
			if changes.back() > SLOW_CHANGE_MS:
				print("measure: slow change to %s in round %d, %.0f ms" % [room, i + 1, changes.back()])
	var frames: Array[float] = []
	for room: String in game.world.rooms:
		frames.append_array(await _play_room(game, room))
	print("measure: %s, %s, window %s" % [OS.get_processor_name(), RenderingServer.get_video_adapter_name(), get_window().size])
	print("measure: menu ready %d ms after the engine started" % menu_ms)
	print("measure: room change, %s" % _summary(changes))
	print("measure: frame without vsync, %s" % _summary(frames))
	print("measure: memory %.0f MB static, %.0f MB video" % [OS.get_static_memory_peak_usage() / 1048576.0, Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0])
	get_tree().quit()


## She walks with the lantern open, the most expensive light, and the room changes under her once a second.
func _play_room(game: Game, room: String) -> Array[float]:
	var out: Array[float] = []
	game.world.enter(room, Vector2.ZERO)
	game._enter_room()
	game.world.foes.clear()
	game.view.rebuild()
	game.session.lantern.fuel = Lantern.CAPACITY
	game.session.lantern.set_state(Lantern.State.OPEN)
	await RenderingServer.frame_post_draw
	var last: int = Time.get_ticks_usec()
	var until: int = last + int(SECONDS_PER_ROOM * 1e6)
	var next_change: int = last + 1000000
	while last < until:
		game.world.facing = Vector2.RIGHT.rotated(last / 1e6)
		game.world.hero_at = game.world.map.slide(game.world.hero_at, game.world.facing)
		if last > next_change:
			next_change += 1000000
			game.view.rebuild()
		await RenderingServer.frame_post_draw
		var now: int = Time.get_ticks_usec()
		out.append((now - last) / 1000.0)
		last = now
	return out


static func _summary(values: Array[float]) -> String:
	var sorted: Array[float] = values.duplicate()
	sorted.sort()
	var total: float = 0.0
	for value: float in sorted:
		total += value
	return "%d samples: mean %.2f ms, median %.2f ms, 99%% under %.2f ms, longest %.2f ms" % [
		sorted.size(), total / sorted.size(), sorted[sorted.size() / 2], sorted[int(sorted.size() * 0.99)], sorted.back(),
	]
