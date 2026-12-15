extends SceneTree

const Lab = preload("res://demos/driving_lab/chassis.tscn")
const REQUEST = Drive3DDrivingCommand.GearRequest

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var lab = Lab.instantiate()
	root.add_child(lab)
	await process_frame
	lab._automatic.button_pressed = false
	await lab.host.tick_boundary
	await lab.host.tick_boundary
	var ok: bool = lab.actor != null and not bool(lab.backend.drivetrain_diagnostic()["automatic"])
	var key := InputEventKey.new()
	key.physical_keycode = KEY_E
	key.pressed = true
	root.push_input(key)
	await lab.host.tick_boundary
	await lab.host.tick_boundary
	ok = ok and lab.actor.get_state().gear == 2
	key = InputEventKey.new()
	key.physical_keycode = KEY_E
	key.pressed = false
	root.push_input(key)
	var button := lab.find_child("GearRequest%d" % int(REQUEST.SHIFT_UP), true, false) as Button
	if button == null:
		quit(1)
		return
	# Real Control signal wiring plus the same committed physics path as keys.
	button.pressed.emit()
	await lab.host.tick_boundary
	await lab.host.tick_boundary
	ok = ok and lab.actor.get_state().gear == 3 and int(lab.backend.drivetrain_diagnostic()["gear"]) == 3
	var neutral := lab.find_child("GearRequest%d" % int(REQUEST.NEUTRAL), true, false) as Button
	if neutral == null:
		quit(1)
		return
	neutral.pressed.emit()
	await lab.host.tick_boundary
	await lab.host.tick_boundary
	ok = ok and lab.actor.get_state().gear == 0
	ok = lab.host.shutdown() and ok
	if ok:
		print("DRIVE3D_TEST_OK")
	else:
		push_error("Lab keyboard/UI request failed to reach physical drivetrain")
	quit(0 if ok else 1)
