extends SceneTree

const Fixture = preload("res://tests/contracts/fixture.gd")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var clock := Drive3DSimulationClock.new()
	var definition: Drive3DVehicleDefinition = Fixture.definition()
	var ok: bool = definition.validation_errors().is_empty()
	var backend := Drive3DMockDynamics.new()
	definition.mass_kg = NAN
	ok = ok and not definition.validation_errors().is_empty()
	ok = ok and clock.spawn(&"bad", definition, backend) == null
	definition.mass_kg = 1200.0
	definition.wheels[1].wheel_id = definition.wheels[0].wheel_id
	ok = ok and not definition.validation_errors().is_empty()
	definition = Fixture.definition()
	definition.wheels[0].radius_m = -1.0
	ok = ok and not definition.validation_errors().is_empty()
	definition = Fixture.definition()
	definition.handling.tire_grip = INF
	ok = ok and not definition.validation_errors().is_empty()
	definition = Fixture.definition()
	definition.wheels.append(null)
	ok = ok and not definition.validation_errors().is_empty()
	definition = Fixture.definition()
	definition.handling = null
	ok = ok and not definition.validation_errors().is_empty()
	definition = Fixture.definition()
	var scaled := Transform3D(Basis.IDENTITY.scaled(Vector3(2, 1, 1)), Vector3.ZERO)
	ok = ok and clock.spawn(&"bad", definition, backend, null, scaled) == null
	ok = ok and clock.spawn(&"", definition, backend) == null
	var command := Drive3DDrivingCommand.new()
	command.throttle = 4.0
	command.steering = -2.0
	command.brake = -0.2
	var normalized: Drive3DDrivingCommand = command.normalized()
	ok = ok and not command.is_valid() and normalized.is_valid()
	ok = ok and normalized.throttle == 1.0 and normalized.steering == -1.0 and normalized.brake == 0.0
	command.handbrake = NAN
	command.gear_request = Drive3DDrivingCommand.GearRequest.REVERSE
	normalized = command.normalized()
	ok = ok and normalized.throttle == 0.0 and normalized.gear_request == Drive3DDrivingCommand.GearRequest.NONE
	command.handbrake = INF
	ok = ok and command.normalized().handbrake == 0.0
	var caps := Drive3DBackendCapabilities.new()
	caps.kind = Drive3DBackendCapabilities.Kind.ASSISTED
	caps.features = Drive3DBackendCapabilities.Feature.WHEEL_CONTACT
	ok = ok and not caps.is_valid()
	caps.kind = Drive3DBackendCapabilities.Kind.PHYSICAL
	caps.features = Drive3DBackendCapabilities.Feature.GRAPH_POSITION
	ok = ok and not caps.is_valid()
	ok = ok and clock.spawn(&"good", definition, backend) != null
	ok = clock.shutdown() and ok
	if ok:
		print("DRIVE3D_TEST_OK")
	else:
		push_error("Resource/command validation failed")
	quit(0 if ok else 1)
