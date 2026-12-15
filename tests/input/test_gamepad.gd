extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func axis(device: int, code: int, value: float) -> InputEventJoypadMotion:
	var event := InputEventJoypadMotion.new()
	event.device = device
	event.axis = code as JoyAxis
	event.axis_value = value
	return event

func button(device: int, code: int, pressed: bool) -> InputEventJoypadButton:
	var event := InputEventJoypadButton.new()
	event.device = device
	event.button_index = code as JoyButton
	event.pressed = pressed
	return event

func _run() -> void:
	var pad := Drive3DGamepadController.new()
	var other := Drive3DGamepadController.new()
	var state := Drive3DVehicleState.new()
	pad.set_device(2)
	other.set_device(3)
	pad.steering_deadzone = 0.2
	pad.pedal_deadzone = 0.1
	var ok: bool = not pad.handle_event(axis(3, JOY_AXIS_LEFT_X, 1.0))
	ok = other.handle_event(axis(3, JOY_AXIS_LEFT_X, -1.0)) and ok
	pad.handle_event(axis(2, JOY_AXIS_LEFT_X, 0.19))
	ok = pad.sample(state, 1).steering == 0.0 and ok
	pad.handle_event(axis(2, JOY_AXIS_LEFT_X, 0.6))
	pad.handle_event(axis(2, JOY_AXIS_TRIGGER_RIGHT, 1.0))
	pad.handle_event(axis(2, JOY_AXIS_TRIGGER_LEFT, 0.55))
	pad.handle_event(button(2, JOY_BUTTON_A, true))
	pad.handle_event(button(2, JOY_BUTTON_RIGHT_SHOULDER, true))
	pad.handle_event(button(2, JOY_BUTTON_DPAD_RIGHT, true))
	var cmd: Drive3DDrivingCommand = pad.sample(state, 2)
	ok = cmd.is_valid() and is_equal_approx(cmd.steering, 0.5) and is_equal_approx(cmd.throttle, 1.0) and is_equal_approx(cmd.brake, 0.5) and cmd.handbrake == 1.0 and ok
	ok = cmd.gear_request == Drive3DDrivingCommand.GearRequest.SHIFT_UP and cmd.assisted_request == Drive3DDrivingCommand.AssistedRequest.RIGHT and ok
	pad.handle_event(button(2, JOY_BUTTON_RIGHT_SHOULDER, true))
	ok = pad.sample(state, 3).gear_request == Drive3DDrivingCommand.GearRequest.NONE and ok
	ok = other.sample(state, 3).steering == -1.0 and ok
	pad.handle_event(axis(2, JOY_AXIS_LEFT_X, -1.0))
	ok = pad.sample(state, 4).steering == -1.0 and ok
	pad.set_device(4)
	ok = not pad.handle_event(axis(2, JOY_AXIS_LEFT_X, 1.0)) and pad.sample(state, 5).throttle == 0.0 and ok
	pad.signed_triggers = true
	pad.invert_steering = true
	pad.handle_event(axis(4, JOY_AXIS_TRIGGER_RIGHT, -1.0))
	pad.handle_event(axis(4, JOY_AXIS_TRIGGER_LEFT, 1.0))
	pad.handle_event(axis(4, JOY_AXIS_LEFT_X, -1.0))
	cmd = pad.sample(state, 6)
	ok = cmd.throttle == 0.0 and cmd.brake == 1.0 and cmd.steering == 1.0 and ok
	ok = Drive3DGamepadController.apply_deadzone(INF, 0.2) == 0.0 and Drive3DGamepadController.apply_deadzone(2.0, 0.2) == 1.0 and ok
	pad.release_inputs()
	ok = pad.active_inputs().is_empty() and pad.sample(state, 7).brake == 0.0 and ok
	if ok:
		print("DRIVE3D_TEST_OK")
	else:
		push_error("Gamepad device filtering, analog mapping or request edges failed")
	quit(0 if ok else 1)
