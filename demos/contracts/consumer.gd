extends RefCounted
## Can be copied beside addons/drive3d into an otherwise empty project.

class ConstantDriver extends Drive3DDriverController:
	func sample(_state: Drive3DVehicleState, _tick: int) -> Drive3DDrivingCommand:
		var command := Drive3DDrivingCommand.new()
		command.throttle = 0.5
		return command


static func definition() -> Drive3DVehicleDefinition:
	var car := Drive3DVehicleDefinition.new()
	car.definition_id = &"demo_car"
	for wheel_id: StringName in [&"front_left", &"front_right", &"rear_left", &"rear_right"]:
		var wheel := Drive3DWheelDefinition.new()
		wheel.wheel_id = wheel_id
		car.wheels.append(wheel)
	return car


static func run() -> bool:
	var clock := Drive3DSimulationClock.new()
	var actor: Drive3DVehicleActor = clock.spawn(&"player", definition(),
		Drive3DMockDynamics.new(), ConstantDriver.new())
	if actor == null:
		return false
	var ok: bool = true
	for i: int in range(60):
		if not clock.advance():
			ok = false
			break
	var state: Drive3DVehicleState = actor.get_state()
	ok = ok and state.tick == 60 and is_equal_approx(state.pose.origin.z, -3.0)
	ok = ok and is_equal_approx(state.speed_m_s(), 3.0)
	print("Mock consumer: tick=%d position=%s speed=%.2f m/s" % [
		state.tick, state.pose.origin, state.speed_m_s()])
	return clock.shutdown() and ok
