extends SceneTree
const City = preload("res://demos/city_drive/main.tscn")
const Intent = preload("res://addons/drive3d/core/assisted_intent.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var city = City.instantiate()
	root.add_child(city)
	city.set_physics_process(false)
	if not city._ready_ok:
		push_error("City Drive failed to start")
		city.free()
		quit(1)
		return
	var ok: bool = city._actors.size() == 4 and city._graph.validate().is_empty()
	ok = ok and not city._graph.route(&"east_exit", &"destination").is_empty()
	ok = ok and city._graph.length_m(&"round_south_east") > 12.0
	city._keyboard.request_assisted_intent(Intent.Kind.INDICATOR_RIGHT)
	city._keyboard.request_assisted_intent(Intent.Kind.TURN_RIGHT)
	var wrong_turn: bool = false
	var roundabout: bool = false
	var reached: bool = false
	for i: int in range(6500):
		city._step()
		if city._clock.is_paused():
			ok = false
			break
		var state: Drive3DVehicleState = city._actors[0].get_state()
		if state.path_id == &"right_turn":
			wrong_turn = true
			ok = ok and not city._graph.route(state.path_id, &"destination").is_empty()
		if state.path_id == &"round_south_east" and not roundabout:
			roundabout = true
			city._keyboard.request_assisted_intent(Intent.Kind.INDICATOR_RIGHT)
			city._keyboard.request_assisted_intent(Intent.Kind.TURN_RIGHT)
		if state.path_id == &"destination" and wrong_turn and roundabout:
			reached = true
			break
	ok = ok and wrong_turn and roundabout and reached
	city._present(0.0)
	ok = ok and city._prompt.text.contains("Destination reached") and city._telemetry.text.contains("Gear N/A")
	if not ok:
		push_error("City route/traffic failed: " + str(city._actors[0].get_state().path_id) + " at " + str(city._clock.tick()) + " " + city._last_event)
	city.free()
	if ok:
		print("DRIVE3D_TEST_OK")
	quit(0 if ok else 1)
