extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func finger(index: int, point: Vector2, pressed: bool, canceled: bool = false, device: int = 0) -> InputEventScreenTouch:
	var event := InputEventScreenTouch.new()
	event.device = device
	event.index = index
	event.position = point
	event.pressed = pressed
	event.canceled = canceled
	return event

func _run() -> void:
	var touch := Drive3DTouchController.new()
	touch.steering_rate = 0.0
	var state := Drive3DVehicleState.new()
	var viewport := Vector2(1000, 1000)
	var ok: bool = touch.handle_event(finger(1, Vector2(250, 800), true), viewport)
	ok = touch.handle_event(finger(2, Vector2(900, 800), true), viewport) and ok
	ok = touch.handle_event(finger(3, Vector2(700, 800), true), viewport) and ok
	ok = touch.handle_event(finger(1, Vector2(500, 800), true, false, 1), viewport) and ok
	var cmd: Drive3DDrivingCommand = touch.sample(state, 1)
	ok = cmd.steering == 1.0 and cmd.throttle == 1.0 and cmd.brake == 1.0 and cmd.handbrake == 1.0 and ok
	var drag := InputEventScreenDrag.new()
	drag.index = 1
	drag.position = Vector2(90, 800)
	ok = touch.handle_event(drag, viewport) and touch.sample(state, 2).steering == 1.0 and ok
	touch.handle_event(finger(1, Vector2(-1, -1), false), viewport)
	cmd = touch.sample(state, 3)
	ok = cmd.steering == 0.0 and cmd.throttle == 1.0 and cmd.handbrake == 1.0 and ok
	touch.handle_event(finger(2, Vector2.ZERO, true, true), viewport)
	ok = touch.sample(state, 4).throttle == 0.0 and touch.sample(state, 5).brake == 1.0 and ok
	touch.handle_event(finger(7, Vector2(100, 510), true), viewport)
	touch.handle_event(finger(8, Vector2(600, 640), true), viewport)
	cmd = touch.sample(state, 6)
	ok = cmd.gear_request == Drive3DDrivingCommand.GearRequest.REVERSE and cmd.assisted_request == Drive3DDrivingCommand.AssistedRequest.RIGHT and ok
	ok = not touch.handle_event(finger(9, Vector2.ZERO, true), Vector2.ZERO) and ok
	touch.release_inputs()
	cmd = touch.sample(state, 7)
	ok = touch.active_inputs().is_empty() and cmd.brake == 0.0 and cmd.handbrake == 0.0 and cmd.gear_request == Drive3DDrivingCommand.GearRequest.NONE and ok
	touch.regions = {&"throttle": Rect2(0, 0, 1, 1)}
	touch.handle_event(finger(9, Vector2(100, 50), true), Vector2(200, 100))
	ok = touch.sample(state, 8).throttle == 1.0 and ok
	if ok:
		print("DRIVE3D_TEST_OK")
	else:
		push_error("Touch ownership, cancellation, simultaneous controls or remapping failed")
	quit(0 if ok else 1)
