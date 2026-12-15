extends SceneTree

const Car = preload("res://demos/driving_lab/lab_car.gd")
class Driver extends Drive3DDriverController:
	var command := Drive3DDrivingCommand.new()
	func sample(_state: Drive3DVehicleState, _tick: int) -> Drive3DDrivingCommand:
		var next: Drive3DDrivingCommand = command.normalized()
		command.gear_request = Drive3DDrivingCommand.GearRequest.NONE
		return next
	func release_inputs() -> void:
		command = Drive3DDrivingCommand.new()

var _ok: bool = true
var _host := Drive3DPhysicsHost.new()
var _backend := Drive3DPhysicalDynamics.new()
var _driver := Driver.new()
var _actor: Drive3DVehicleActor
var _start := Transform3D(Basis.IDENTITY, Vector3(0, 0.9, 0))

func _initialize() -> void:
	call_deferred("_run")

func _expect(condition: bool, message: String) -> void:
	if not condition:
		_ok = false
		print("D3-05 FAIL: ", message)

func _wait(count: int) -> void:
	for i: int in range(count):
		await _host.tick_boundary
		if _actor.is_faulted():
			_expect(false, "physical actor faulted")
		for sample: Dictionary in _backend.force_samples():
			var force: Vector3 = sample["tangent_force_n"]
			_expect(force.is_finite(), "nonfinite tangent")
			if sample["grounded"]:
				var normal: Vector3 = sample["normal"]
				_expect(absf(force.dot(normal)) < 0.05 and force.length() <= float(sample["grip_limit_n"]) + 0.05, "combined grip/frame violation")
			else:
				_expect(force == Vector3.ZERO, "airborne force")

func _run() -> void:
	var world := Node3D.new()
	root.add_child(world)
	var ground := StaticBody3D.new()
	ground.position.y = -0.5
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(400, 1, 700)
	shape.shape = box
	ground.add_child(shape)
	world.add_child(ground)
	world.add_child(_host)
	_backend.host = _host
	_backend.drivetrain_profile = Drive3DDrivetrainProfile.stunt()
	var definition: Drive3DVehicleDefinition = Car.definition()
	_actor = _host.clock.spawn(&"handling", definition, _backend, _driver, _start)
	if _actor == null:
		push_error("D3-05 spawn failed")
		quit(1)
		return
	await _wait(121)
	_expect(_actor.get_state().grounded, "settled contact absent")
	_expect(_actor.get_capabilities().supports(Drive3DBackendCapabilities.Feature.DRIVETRAIN), "drivetrain capability absent")
	_expect(_actor.get_capabilities().supports(Drive3DBackendCapabilities.Feature.TIRE_SLIP), "slip capability absent")
	_driver.command.throttle = 1.0
	await _wait(180)
	var moving: Drive3DVehicleState = _actor.get_state()
	_expect(moving.signed_forward_speed_m_s() > 3.0 and moving.speed_m_s() < 50.0, "acceleration outside candidate envelope")
	_expect(moving.engine_rpm >= 850.0 and moving.engine_rpm <= 6800.0, "RPM bounds")
	_driver.command.gear_request = Drive3DDrivingCommand.GearRequest.SHIFT_UP
	await _wait(1)
	_expect(_actor.get_state().gear == 2, "manual upshift")
	_driver.command.gear_request = Drive3DDrivingCommand.GearRequest.SHIFT_DOWN
	await _wait(1)
	_expect(_actor.get_state().gear == 1, "manual downshift")
	_driver.command.throttle = 0.0
	_driver.command.brake = 1.0
	var brake_start: Drive3DVehicleState = _actor.get_state()
	var stop_distance: float = 0.0
	var stopped: bool = false
	for i: int in range(300):
		await _wait(1)
		var state: Drive3DVehicleState = _actor.get_state()
		stop_distance += state.speed_m_s() * Drive3DContract.DELTA_SECONDS
		if state.speed_m_s() < 0.4:
			stopped = true
			break
	_expect(stopped and stop_distance < 85.0, "braking envelope")
	print("D3-05 MEASURE acceleration_3s_m_s=%.4f rpm=%.2f brake_start_m_s=%.4f stop_distance_m=%.4f stopped=%s" % [moving.speed_m_s(), moving.engine_rpm, brake_start.speed_m_s(), stop_distance, stopped])
	_expect(_host.clock.reset(&"handling", _start), "reset")
	await _wait(90)
	_driver.command.gear_request = Drive3DDrivingCommand.GearRequest.REVERSE
	_driver.command.throttle = 0.7
	await _wait(90)
	_expect(_actor.get_state().gear == -1 and _actor.get_state().signed_forward_speed_m_s() < -0.5, "reverse motion")
	_driver.command.gear_request = Drive3DDrivingCommand.GearRequest.NEUTRAL
	await _wait(1)
	_expect(_actor.get_state().gear == 0, "neutral request")
	_expect(_host.clock.reset(&"handling", Transform3D(Basis.IDENTITY, Vector3(0, 8, 0))), "air reset")
	_driver.command.throttle = 1.0
	await _wait(8)
	var air: Drive3DVehicleState = _actor.get_state()
	_expect(not air.grounded and absf(air.linear_velocity_m_s.z) < 0.001, "airborne propulsion")
	_expect(absf(air.wheels[2].angular_speed_rad_s) > 1.0 and air.wheels[0].angular_speed_rad_s == 0.0, "independent free wheel rotation")
	_expect(air.wheels[2].longitudinal_slip == 0.0, "airborne slip")
	_expect(_host.clock.pause_actor(&"handling", true), "pause")
	var paused: Drive3DVehicleState = _actor.get_state()
	await _wait(5)
	_expect(_actor.get_state().wheels[2].angular_speed_rad_s == paused.wheels[2].angular_speed_rad_s, "paused wheel changed")
	_expect(_host.clock.reset(&"handling", _start), "paused reset")
	_expect(_actor.get_state().wheels[2].angular_speed_rad_s == 0.0 and _actor.get_state().gear == 1, "reset state")
	_expect(_host.clock.pause_actor(&"handling", false), "resume")
	await _wait(90)
	_driver.command.throttle = 0.5
	_driver.command.steering = 0.25
	await _wait(60)
	_expect(_actor.get_state().pose.origin.x > 0.02, "positive steering")
	_expect(_host.shutdown(), "shutdown")
	if _ok:
		print("DRIVE3D_TEST_OK")
	else:
		push_error("D3-05 physical handling regression failed")
	quit(0 if _ok else 1)
