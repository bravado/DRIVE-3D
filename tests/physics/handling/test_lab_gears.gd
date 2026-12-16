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
	# Cockpit must be attached to each committed pose, not world-damped.
	lab._select_camera(1)
	for i: int in range(12):
		await lab.host.tick_boundary
		var target: Vector3 = lab.actor.get_state().pose * lab._camera.get_profile().mount_m
		ok = ok and lab._camera.global_position.distance_to(target) < 0.001
	ok = ok and lab._camera_label.text == "Camera: Cockpit"
	ok = ok and not (lab._visual.get_node("ExteriorCabin") as Node3D).visible
	# Camera eye is below roof underside, with visible interior.
	ok = ok and lab._camera.get_profile().mount_m.y < 0.60
	ok = ok and (lab._visual.get_node("CockpitInterior") as Node3D).visible
	var tilted: Drive3DVehicleState = lab.actor.get_state().snapshot()
	tilted.pose.basis = Basis(Vector3.RIGHT, 0.25) * Basis(Vector3.FORWARD, 0.2)
	for mode: int in [0, 3, 4]:
		lab._select_camera(mode)
		var view: Drive3DVehicleState = lab._view_state(tilted)
		ok = ok and view.pose.basis.y.is_equal_approx(Vector3.UP)
		ok = ok and view.pose.origin.is_equal_approx(tilted.pose.origin)
		ok = ok and lab._camera.get_profile().transition_seconds == 0.0
		ok = ok and lab._camera.get_profile().damping_seconds == 0.0
		ok = ok and (lab._visual.get_node("ExteriorCabin") as Node3D).visible
	lab._select_camera(2)
	ok = ok and lab._camera.global_position.distance_to(lab.actor.get_state().pose * lab._camera.get_profile().mount_m) < 0.001
	lab._select_camera(0)
	ok = ok and (lab._visual.get_node("ExteriorCabin") as Node3D).visible
	lab._open_assists()
	ok = ok and lab._settings.visible and lab._settings_tabs.current_tab == 1
	lab._tc.button_pressed = false
	await lab.host.tick_boundary
	await lab.host.tick_boundary
	ok = ok and lab.definition.handling.traction_assist == 0.0 and lab._assists_status.text.contains("TC OFF")
	ok = ok and not bool(lab.backend.drivetrain_diagnostic()["automatic"])
	ok = lab.host.shutdown() and ok
	if ok:
		print("DRIVE3D_TEST_OK")
	else:
		push_error("Lab keyboard/UI request failed to reach physical drivetrain")
	quit(0 if ok else 1)
