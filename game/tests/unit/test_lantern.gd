extends GutTest


func test_full_low_lantern_lasts_about_33_minutes() -> void:
	var lantern: Lantern = Lantern.new()
	lantern.advance(33.0 * 60.0)
	assert_almost_eq(lantern.fuel, 1.0, 0.001)
	assert_eq(lantern.state, Lantern.State.LOW)


func test_shuttered_lantern_burns_nothing() -> void:
	var lantern: Lantern = Lantern.new()
	lantern.set_state(Lantern.State.SHUTTERED)
	lantern.advance(600.0)
	assert_eq(lantern.fuel, Lantern.CAPACITY)


func test_empty_lantern_goes_dark_and_cannot_be_lit() -> void:
	var lantern: Lantern = Lantern.new()
	lantern.set_state(Lantern.State.OPEN)
	lantern.advance(3600.0)
	assert_eq(lantern.state, Lantern.State.SHUTTERED)
	assert_false(lantern.set_state(Lantern.State.LOW))


func test_toggle_returns_to_last_lit_state() -> void:
	var lantern: Lantern = Lantern.new()
	lantern.set_state(Lantern.State.OPEN)
	lantern.toggle_shutter()
	lantern.toggle_shutter()
	assert_eq(lantern.state, Lantern.State.OPEN)


func test_flare_needs_enough_fuel() -> void:
	var lantern: Lantern = Lantern.new()
	lantern.fuel = 29.9
	assert_false(lantern.flare())
	assert_almost_eq(lantern.fuel, 29.9, 0.001)


func test_fuel_that_does_not_fit_is_returned() -> void:
	var lantern: Lantern = Lantern.new()
	lantern.fuel = 90.0
	assert_almost_eq(lantern.add_fuel(30.0), 20.0, 0.001)


func test_result_does_not_depend_on_frame_rate() -> void:
	var fast: Lantern = Lantern.new()
	var slow: Lantern = Lantern.new()
	for i: int in 600:
		fast.advance(0.1)
	slow.advance(60.0)
	assert_almost_eq(fast.fuel, slow.fuel, 0.001)
