extends SceneTree
const Fixture = preload("res://tests/contracts/fixture.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var definition: Drive3DVehicleDefinition = Fixture.definition()
	var caps := Drive3DBackendCapabilities.new()
	var state: Drive3DVehicleState = Drive3DVehicleDynamics.initial_state(definition, Transform3D.IDENTITY)
	state.actor_id = &"car"
	state.linear_velocity_m_s = Vector3(0, 0, -10)
	var text_value: String = Drive3DTelemetryPanel.format_snapshot(state, caps)
	var ok: bool = text_value.contains("36.0 km/h") and text_value.contains("Gear N/A | RPM N/A")
	ok = ok and text_value.contains("compression N/A | slip N/A") and not text_value.contains("no contact")
	var debug := Drive3DVehicleDebug.new()
	root.add_child(debug)
	ok = ok and debug.build_segments(state, caps, definition).size() == 4
	caps.kind = Drive3DBackendCapabilities.Kind.PHYSICAL
	caps.features = (Drive3DBackendCapabilities.Feature.WHEEL_CONTACT
		| Drive3DBackendCapabilities.Feature.SUSPENSION | Drive3DBackendCapabilities.Feature.TIRE_SLIP
		| Drive3DBackendCapabilities.Feature.DRIVETRAIN)
	state.gear = 2
	state.engine_rpm = 2300
	state.grounded = true
	state.wheels[0].grounded = true
	state.wheels[0].contact_normal = Vector3.RIGHT
	state.wheels[0].contact_position_m = Vector3(2, 0, 0)
	state.wheels[0].suspension_compression_m = 0.1
	state.wheels[0].longitudinal_slip = 0.2
	text_value = Drive3DTelemetryPanel.format_snapshot(state, caps)
	ok = ok and text_value.contains("Gear 2 | RPM 2300") and text_value.contains("0.100 m") and text_value.contains("0.200 ratio")
	var forces: Array[Dictionary] = [
		{"actor_id": &"car", "tick": 0, "generation": 0, "origin_m": Vector3.ZERO, "force_n": Vector3(0, 1000, 0)},
		{"actor_id": &"car", "tick": -1, "generation": 0, "origin_m": Vector3.ZERO, "force_n": Vector3.RIGHT}]
	var segments: Array[Dictionary] = debug.build_segments(state, caps, definition, forces)
	ok = ok and segments.size() == 7
	if segments.size() == 7:
		var normal_end: Vector3 = segments[4]["end"]
		ok = ok and normal_end.is_equal_approx(Vector3(2.6, 0, 0))
		ok = ok and segments[6]["end"] == Vector3.UP
	debug.present(state, caps, definition, forces)
	debug.clear_target()
	ok = ok and Drive3DTelemetryPanel.format_snapshot(null, null) == "No vehicle target"
	debug.free()
	if ok:
		print("DRIVE3D_TEST_OK")
	else:
		push_error("Telemetry capability/force gating failed")
	quit(0 if ok else 1)
