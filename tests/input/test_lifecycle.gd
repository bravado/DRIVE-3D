extends SceneTree

const Fixture = preload("res://tests/contracts/fixture.gd")

func _initialize() -> void:
	call_deferred("_run")

func key(code: int, pressed: bool = true) -> InputEventKey:
	var event := InputEventKey.new()
	event.physical_keycode = code as Key
	event.pressed = pressed
	return event

func _run() -> void:
	var clock := Drive3DSimulationClock.new()
	var keyboard := Drive3DKeyboardController.new()
	var pad := Drive3DGamepadController.new()
	var router := Drive3DInputRouter.new()
	root.add_child(router)
	var actor: Drive3DVehicleActor = clock.spawn(&"a", Fixture.definition(), Drive3DMockDynamics.new(), keyboard)
	if actor == null:
		router.free()
		push_error("Input lifecycle actor failed to spawn")
		quit(1)
		return
	router.bind(keyboard)
	var view := Vector2(1280, 720)
	router.dispatch(key(KEY_W), view)
	var ok: bool = clock.advance() and is_equal_approx(actor.get_state().pose.origin.z, -0.1)
	router.dispatch(key(KEY_1), view)
	router.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	ok = not router.dispatch(key(KEY_W), view) and clock.advance() and ok
	ok = keyboard.last_sample().throttle == 0.0 and keyboard.last_sample().gear_request == Drive3DDrivingCommand.GearRequest.NONE and ok
	ok = is_equal_approx(actor.get_state().pose.origin.z, -0.1) and ok
	router.notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	router.dispatch(key(KEY_W), view)
	ok = clock.pause_actor(&"a", true) and keyboard.active_inputs().is_empty() and ok
	router.dispatch(key(KEY_W), view)
	ok = clock.pause_actor(&"a", false) and clock.advance() and keyboard.last_sample().throttle == 0.0 and ok
	router.dispatch(key(KEY_W), view)
	ok = clock.reset(&"a") and clock.advance() and actor.get_state().pose.origin == Vector3.ZERO and ok
	router.dispatch(key(KEY_W), view)
	ok = clock.transfer_controller(&"a", pad) and keyboard.active_inputs().is_empty() and ok
	router.bind(pad)
	ok = not router.dispatch(key(KEY_W), view) and ok
	var event := InputEventJoypadMotion.new()
	event.device = pad.device_id
	event.axis = JOY_AXIS_TRIGGER_RIGHT
	event.axis_value = 1.0
	router.dispatch(event, view)
	ok = clock.advance() and pad.last_sample().throttle == 1.0 and ok
	router._joy_connection_changed(1, false)
	ok = pad.sample(actor.get_state(), 100).throttle == 1.0 and ok
	router._joy_connection_changed(0, false)
	ok = clock.advance() and pad.last_sample().throttle == 0.0 and ok
	router.dispatch(event, view)
	ok = clock.set_paused(true) and pad.active_inputs().is_empty() and ok
	ok = clock.set_paused(false) and clock.advance() and pad.last_sample().throttle == 0.0 and ok
	router.dispatch(event, view)
	ok = clock.despawn(&"a") and pad.active_inputs().is_empty() and ok
	ok = clock.shutdown() and ok
	router.free()
	if ok:
		print("DRIVE3D_TEST_OK")
	else:
		push_error("Input lifecycle, focus, device disconnect or mock integration failed")
	quit(0 if ok else 1)
