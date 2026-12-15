extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func key(code: int, pressed: bool, echo: bool = false) -> InputEventKey:
	var event := InputEventKey.new()
	event.physical_keycode = code as Key
	event.pressed = pressed
	event.echo = echo
	return event

func _run() -> void:
	var controller := Drive3DKeyboardController.new()
	var other := Drive3DKeyboardController.new()
	var state := Drive3DVehicleState.new()
	controller.steering_rate = 0.0
	controller.handle_event(key(KEY_D, true))
	controller.handle_event(key(KEY_W, true))
	controller.handle_event(key(KEY_S, true))
	controller.handle_event(key(KEY_SPACE, true))
	var cmd: Drive3DDrivingCommand = controller.sample(state, 1)
	var ok: bool = cmd.is_valid() and cmd.steering == 1.0 and cmd.throttle == 1.0 and cmd.brake == 1.0 and cmd.handbrake == 1.0
	ok = other.sample(state, 1).throttle == 0.0 and ok
	controller.handle_event(key(KEY_A, true))
	ok = controller.sample(state, 2).steering == 0.0 and ok
	controller.handle_event(key(KEY_LEFT, true))
	controller.handle_event(key(KEY_A, false))
	controller.handle_event(key(KEY_D, false))
	ok = controller.sample(state, 3).steering == -1.0 and ok
	controller.handle_event(key(KEY_1, true))
	controller.handle_event(key(KEY_3, true))
	controller.handle_event(key(KEY_J, true))
	controller.handle_event(key(KEY_U, true))
	controller.handle_event(key(KEY_3, true, true))
	cmd = controller.sample(state, 4)
	ok = cmd.gear_request == Drive3DDrivingCommand.GearRequest.DRIVE and cmd.assisted_request == Drive3DDrivingCommand.AssistedRequest.U_TURN and ok
	cmd = controller.sample(state, 5)
	ok = cmd.gear_request == Drive3DDrivingCommand.GearRequest.NONE and cmd.assisted_request == Drive3DDrivingCommand.AssistedRequest.NONE and ok
	controller.handle_event(key(KEY_E, true))
	controller.release_inputs()
	controller.handle_event(key(KEY_W, true, true))
	cmd = controller.sample(state, 6)
	ok = cmd.throttle == 0.0 and cmd.steering == 0.0 and cmd.brake == 0.0 and cmd.handbrake == 0.0 and cmd.gear_request == Drive3DDrivingCommand.GearRequest.NONE and ok
	controller.bindings = {KEY_Z: &"right"}
	controller.steering_rate = 6.0
	controller.steering_sensitivity = 0.5
	controller.handle_event(key(KEY_D, true))
	ok = controller.active_inputs().is_empty() and ok
	controller.handle_event(key(KEY_Z, true))
	cmd = controller.sample(state, 7)
	ok = is_equal_approx(cmd.steering, 0.1) and ok
	for tick: int in range(8, 20):
		cmd = controller.sample(state, tick)
	ok = is_equal_approx(cmd.steering, 0.5) and ok
	cmd.steering = -1.0
	ok = is_equal_approx(controller.last_sample().steering, 0.5) and ok
	if ok:
		print("DRIVE3D_TEST_OK")
	else:
		push_error("Keyboard mapping, edges, smoothing or isolation failed")
	quit(0 if ok else 1)
