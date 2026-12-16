extends SceneTree

const Car = preload("res://demos/driving_lab/lab_car.gd")
const DT: float = Drive3DContract.DELTA_SECONDS
const ID: StringName = &"transmission"
const REQUEST = Drive3DDrivingCommand.GearRequest

class Driver extends Drive3DDriverController:
	var command := Drive3DDrivingCommand.new()
	func sample(_state: Drive3DVehicleState, _tick: int) -> Drive3DDrivingCommand:
		var value: Drive3DDrivingCommand = command.normalized()
		command.gear_request = Drive3DDrivingCommand.GearRequest.NONE
		return value
	func release_inputs() -> void:
		command = Drive3DDrivingCommand.new()

var host := Drive3DPhysicsHost.new()
var backend := Drive3DPhysicalDynamics.new()
var driver := Driver.new()
var actor: Drive3DVehicleActor
var definition: Drive3DVehicleDefinition = Car.definition()
var start := Transform3D(Basis.IDENTITY, Vector3(0, 0.9, 0))
var ok: bool = true
var prior_speed: float = 0.0
var elapsed: int = 0

func _initialize() -> void:
	call_deferred("_run")

func expect(value: bool, message: String) -> void:
	if not value:
		ok = false
		print("D3-05 TRANSMISSION FAIL: ", message)

func wait_ticks(count: int, phase: String = "") -> void:
	for n: int in range(count):
		await host.tick_boundary
		if actor.is_faulted():
			expect(false, "actor fault: " + phase)
			quit(1)
			return
		var s: Drive3DVehicleState = actor.get_state()
		var speed: float = s.signed_forward_speed_m_s()
		var acceleration: float = (speed - prior_speed) / DT
		prior_speed = speed
		elapsed += 1
		if not phase.is_empty() and (n == 0 or n == count - 1 or elapsed % 60 == 0):
			measure(phase, acceleration)

func measure(phase: String, acceleration: float) -> void:
	var s: Drive3DVehicleState = actor.get_state()
	var d: Dictionary = backend.drivetrain_diagnostic()
	print("D3-05 TRANS,%s,%d,%.4f,%.3f,%d,%.3f,%.3f,%.4f,%s" % [phase, elapsed, s.signed_forward_speed_m_s(), s.engine_rpm, s.gear, d["engine_torque_nm"], d["wheel_torque_nm"], acceleration, str(d["limiter_active"])])

func reset() -> void:
	expect(host.clock.reset(ID, start), "reset")
	driver.release_inputs()
	await wait_ticks(120)
	prior_speed = actor.get_state().signed_forward_speed_m_s()
	elapsed = 0

func select_gear(gear: int) -> void:
	for n: int in range(1, gear):
		driver.command.gear_request = REQUEST.SHIFT_UP
		await wait_ticks(1)
	expect(actor.get_state().gear == gear, "select manual gear %d" % gear)

func reach_speed(target: float) -> void:
	driver.command.throttle = 1.0
	for n: int in range(1200):
		if actor.get_state().signed_forward_speed_m_s() >= target:
			return
		await wait_ticks(1)
	expect(false, "failed to reach coast test speed")

func coast_tests() -> void:
	var losses: Array[float] = []
	for gear: int in range(6):
		await reset()
		# Identical first-gear launch to ~15 m/s, then shift to target
		# with closed throttle. Only the selected ratio differs.
		await reach_speed(15.0)
		driver.command.throttle = 0.0
		if gear == 0:
			driver.command.gear_request = REQUEST.NEUTRAL
			await wait_ticks(1)
		else:
			for n: int in range(1, gear):
				driver.command.gear_request = REQUEST.SHIFT_UP
				await wait_ticks(1)
		await wait_ticks(1)
		expect(actor.get_state().gear == gear, "coast gear selection")
		var initial: Drive3DVehicleState = actor.get_state()
		var sample: Dictionary = backend.drivetrain_diagnostic()
		if gear == 0:
			expect(float(sample["engine_braking_nm"]) == 0.0 and float(sample["wheel_torque_nm"]) == 0.0, "neutral no engine drag")
		else:
			expect(float(sample["engine_torque_nm"]) < 0.0 and float(sample["engine_brake_wheel_nm"]) < 0.0, "forward engine drag sign")
		await wait_ticks(120, "coast_%d" % gear)
		var final: Drive3DVehicleState = actor.get_state()
		var loss: float = initial.signed_forward_speed_m_s() - final.signed_forward_speed_m_s()
		losses.append(loss)
		print("D3-05 COAST gear=%d start_m_s=%.4f end_m_s=%.4f loss_m_s=%.4f avg_decel_m_s2=%.4f start_rpm=%.2f engine_nm=%.2f wheel_nm=%.2f" % [gear, initial.signed_forward_speed_m_s(), final.signed_forward_speed_m_s(), loss, loss / 2.0, initial.engine_rpm, sample["engine_torque_nm"], sample["wheel_torque_nm"]])
		expect(final.signed_forward_speed_m_s() > 0.0 and loss > 0.0, "passive coast deceleration")
	expect(losses[1] > losses[0] + 1.0 and losses[1] > losses[5] + 1.0, "first gear materially stronger than neutral/fifth")
	for gear: int in range(1, 5):
		expect(losses[gear] > losses[gear + 1], "lower gear increases engine braking")
	# Same-speed comparison: safe 2->1 with throttle and brake released.
	await reset()
	await reach_speed(15.0)
	driver.command.throttle = 0.0
	driver.command.gear_request = REQUEST.SHIFT_UP
	await wait_ticks(1)
	var before: Drive3DVehicleState = actor.get_state()
	var drag_before: float = absf(float(backend.drivetrain_diagnostic()["engine_brake_wheel_nm"]))
	driver.command.gear_request = REQUEST.SHIFT_DOWN
	await wait_ticks(1, "coast_downshift")
	var after: Drive3DVehicleState = actor.get_state()
	expect(after.gear == 1 and after.engine_rpm > before.engine_rpm * 1.25, "safe downshift raises RPM")
	expect(absf(after.signed_forward_speed_m_s() - before.signed_forward_speed_m_s()) < 0.5, "downshift does not teleport speed")
	expect(absf(float(backend.drivetrain_diagnostic()["engine_brake_wheel_nm"])) > drag_before * 1.25, "downshift raises resistive torque")
	await wait_ticks(120, "downshift_deceleration")
	expect(actor.get_state().signed_forward_speed_m_s() < after.signed_forward_speed_m_s() - 1.0, "downshift decelerates without service brake")
	# Unsafe 2->1 at a road speed beyond first gear's redline.
	await reset()
	await reach_speed(15.0)
	driver.command.gear_request = REQUEST.SHIFT_UP
	await wait_ticks(1)
	await reach_speed(27.0)
	driver.command.throttle = 0.0
	driver.command.gear_request = REQUEST.SHIFT_DOWN
	await wait_ticks(1, "overrev_rejected")
	var guard: Dictionary = backend.drivetrain_diagnostic()
	expect(actor.get_state().gear == 2 and bool(guard["shift_rejected"]) and float(guard["projected_shift_rpm"]) > float(guard["redline_rpm"]), "over-rev downshift blocked")
	# Reverse drag has the opposite wheel-torque sign to forward drag.
	await reset()
	driver.command.gear_request = REQUEST.REVERSE
	driver.command.throttle = 1.0
	await wait_ticks(120)
	var reverse_start: float = actor.get_state().signed_forward_speed_m_s()
	driver.command.throttle = 0.0
	await wait_ticks(1)
	expect(float(backend.drivetrain_diagnostic()["engine_brake_wheel_nm"]) > 0.0, "reverse braking torque opposes reverse rotation")
	await wait_ticks(120, "reverse_coast")
	expect(actor.get_state().signed_forward_speed_m_s() > reverse_start and actor.get_state().signed_forward_speed_m_s() <= 0.1, "reverse coast slows without reversing")
	await wait_ticks(600)
	expect(actor.get_state().signed_forward_speed_m_s() <= 0.1, "no reverse coast launch")
	print("D3-05 COAST SUMMARY losses_m_s=", losses)

func arcade_downshift_test() -> void:
	await wait_ticks(120)
	await reach_speed(15.0)
	driver.command.gear_request = REQUEST.SHIFT_UP
	await wait_ticks(1)
	await reach_speed(29.0)
	var before: Drive3DVehicleState = actor.get_state()
	driver.command.gear_request = REQUEST.SHIFT_DOWN
	await wait_ticks(1, "arcade_downshift_full_throttle")
	var after: Drive3DVehicleState = actor.get_state()
	var diag: Dictionary = backend.drivetrain_diagnostic()
	var limit: float = diag["gear_speed_limit_m_s"]
	expect(after.gear == 1 and not bool(diag["shift_rejected"]), "arcade downshift accepted above redline")
	expect(bool(diag["overspeed_active"]) and float(diag["propulsion_engine_nm"]) == 0.0 and float(diag["wheel_torque_nm"]) < 0.0, "overspeed governor brakes even at full throttle")
	expect(absf(after.signed_forward_speed_m_s() - before.signed_forward_speed_m_s()) < 0.5, "no instantaneous speed change")
	await wait_ticks(360, "arcade_governor")
	var final: Drive3DVehicleState = actor.get_state()
	expect(final.gear == 1 and final.signed_forward_speed_m_s() <= limit + 0.2 and final.signed_forward_speed_m_s() >= limit * 0.85, "first gear governed speed reached and held")
	print("D3-05 ARCADE DOWNSHIFT start_m_s=%.4f end_m_s=%.4f limit_m_s=%.4f throttle=%.1f" % [before.signed_forward_speed_m_s(), final.signed_forward_speed_m_s(), limit, driver.command.throttle])
	driver.command.gear_request = REQUEST.SHIFT_UP
	await wait_ticks(1)
	await wait_ticks(240, "arcade_upshift_recovery")
	expect(actor.get_state().gear == 2 and actor.get_state().signed_forward_speed_m_s() > limit * 1.2, "upshift restores higher speed range")

func directional_pedal_tests() -> void:
	await wait_ticks(120)
	driver.command.brake = 0.7
	await wait_ticks(120, "brake_reverse")
	var s: Drive3DVehicleState = actor.get_state()
	var diag: Dictionary = backend.drivetrain_diagnostic()
	expect(s.gear == -1 and s.signed_forward_speed_m_s() < -2.0, "brake pedal selects reverse and propels")
	expect(float(diag["effective_throttle"]) > 0.6 and float(diag["effective_brake"]) == 0.0 and float(diag["wheel_torque_nm"]) < 0.0, "reverse pedal mapping and torque")
	driver.command.brake = 0.0
	driver.command.throttle = 1.0
	await wait_ticks(1, "reverse_to_forward_brake")
	expect(actor.get_state().gear == -1 and float(backend.drivetrain_diagnostic()["effective_brake"]) == 1.0, "forward pedal brakes moving reverse")
	await wait_ticks(240, "forward_pedal")
	expect(actor.get_state().gear > 0 and actor.get_state().signed_forward_speed_m_s() > 2.0, "forward pedal selects forward after stopping")
	driver.command.throttle = 0.0
	driver.command.brake = 1.0
	await wait_ticks(1, "forward_to_reverse_brake")
	expect(actor.get_state().gear > 0 and float(backend.drivetrain_diagnostic()["effective_brake"]) == 1.0, "brake pedal brakes moving forward")
	await wait_ticks(300, "reverse_pedal_again")
	expect(actor.get_state().gear == -1 and actor.get_state().signed_forward_speed_m_s() < -2.0, "held brake reverses after stopping")
	driver.command.throttle = 1.0
	await wait_ticks(1)
	expect(float(backend.drivetrain_diagnostic()["effective_throttle"]) == 0.0 and float(backend.drivetrain_diagnostic()["effective_brake"]) == 1.0, "both pedals brake priority")
	driver.command.gear_request = REQUEST.NEUTRAL
	await wait_ticks(1)
	driver.command.throttle = 0.0
	await wait_ticks(120)
	expect(actor.get_state().gear == 0 and absf(float(backend.drivetrain_diagnostic()["wheel_torque_nm"])) < 0.001, "explicit neutral stays neutral with brake")
	print("D3-05 DIRECTIONAL PEDALS reverse_launch_m_s=%.4f final_gear=%d" % [s.signed_forward_speed_m_s(), actor.get_state().gear])

func _run() -> void:
	var world := Node3D.new()
	root.add_child(world)
	var ground := StaticBody3D.new()
	ground.position.y = -0.5
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1000, 1, 24000)
	shape.shape = box
	ground.add_child(shape)
	world.add_child(ground)
	world.add_child(host)
	backend.host = host
	backend.drivetrain_profile = Drive3DDrivetrainProfile.stunt()
	actor = host.clock.spawn(ID, definition, backend, driver, start)
	if actor == null:
		quit(1)
		return
	print("D3-05 TRANS columns: phase,tick,signed_m_s,rpm,gear,engine_nm,driven_wheel_nm,accel_m_s2,limiter")
	var launch: Array[float] = []
	var top: Array[float] = []
	for gear: int in range(1, 6):
		await reset()
		await select_gear(gear)
		driver.command.throttle = 1.0
		await wait_ticks(180, "launch_%d" % gear)
		launch.append(actor.get_state().signed_forward_speed_m_s())
		var peak: float = launch[-1]
		var tail_start: float = 0.0
		var limiter_seen: bool = false
		for second: int in range(57):
			await wait_ticks(60, "max_%d" % gear)
			var state: Drive3DVehicleState = actor.get_state()
			peak = maxf(peak, state.signed_forward_speed_m_s())
			limiter_seen = limiter_seen or bool(backend.drivetrain_diagnostic()["limiter_active"])
			expect(state.gear == gear, "manual gear retention %d" % gear)
			if second == 51:
				tail_start = state.signed_forward_speed_m_s()
		top.append(peak)
		var last: Drive3DVehicleState = actor.get_state()
		print("D3-05 TOP gear=%d peak_m_s=%.4f final_m_s=%.4f tail_delta_m_s=%.4f" % [gear, peak, last.signed_forward_speed_m_s(), last.signed_forward_speed_m_s() - tail_start])
		expect(peak > 3.0, "gear %d produces motion" % gear)
		if gear == 1:
			expect(limiter_seen and last.engine_rpm > 6000.0 and last.engine_rpm <= 6800.0, "first gear sustained limiter")
	expect(launch[0] > launch[4] * 1.25, "first gear must accelerate materially faster than fifth")
	expect(top[1] > top[0] * 1.20 and top[2] > top[0] * 1.20, "higher gears materially extend speed")
	await reset()
	driver.command.throttle = 1.0
	await wait_ticks(120, "before_upshift")
	driver.command.throttle = 0.0
	var before: Drive3DVehicleState = actor.get_state()
	driver.command.gear_request = REQUEST.SHIFT_UP
	await wait_ticks(1, "after_upshift")
	var after: Drive3DVehicleState = actor.get_state()
	expect(after.gear == 2 and after.engine_rpm < before.engine_rpm * 0.85, "upshift materially reduces RPM")
	expect(absf(after.signed_forward_speed_m_s() - before.signed_forward_speed_m_s()) < 1.0, "RPM comparison at same road speed")
	await reset()
	driver.command.gear_request = REQUEST.NEUTRAL
	driver.command.throttle = 1.0
	await wait_ticks(180, "neutral")
	expect(actor.get_state().gear == 0 and actor.get_state().engine_rpm > 6000.0 and absf(float(backend.drivetrain_diagnostic()["wheel_torque_nm"])) < 0.001, "neutral free rev without drive torque")
	expect(actor.get_state().speed_m_s() < 0.5, "neutral does not propel car")
	await reset()
	driver.command.gear_request = REQUEST.REVERSE
	driver.command.throttle = 0.7
	await wait_ticks(120, "reverse")
	expect(actor.get_state().gear == -1 and actor.get_state().signed_forward_speed_m_s() < -0.8 and float(backend.drivetrain_diagnostic()["wheel_torque_nm"]) <= 0.0, "reverse propulsion")
	driver.command.gear_request = REQUEST.DRIVE
	await wait_ticks(1, "reject_drive")
	expect(actor.get_state().gear == -1, "reject forward selection while reversing")
	await reset()
	driver.command.throttle = 1.0
	await wait_ticks(120)
	driver.command.gear_request = REQUEST.REVERSE
	await wait_ticks(1, "reject_reverse")
	expect(actor.get_state().gear == 1, "reject reverse while moving forward")
	await coast_tests()
	await reset()
	driver.command.gear_request = REQUEST.SHIFT_DOWN
	await wait_ticks(1)
	expect(actor.get_state().gear == -1, "first downshift selects reverse")
	driver.command.brake = 1.0
	await wait_ticks(120)
	expect(actor.get_state().gear == -1 and actor.get_state().speed_m_s() < 0.5 and float(backend.drivetrain_diagnostic()["effective_throttle"]) == 0.0, "conventional reverse brake never propels")
	driver.command.brake = 0.0
	driver.command.gear_request = REQUEST.SHIFT_UP
	await wait_ticks(1)
	expect(actor.get_state().gear == 1, "reverse upshift selects first")
	await reach_speed(8.0)
	driver.command.gear_request = REQUEST.SHIFT_DOWN
	await wait_ticks(1)
	expect(actor.get_state().gear == 1 and bool(backend.drivetrain_diagnostic()["direction_blocked"]), "moving first-to-reverse blocked")
	expect(host.clock.despawn(ID), "despawn manual")
	driver.release_inputs()
	backend.drivetrain_profile = Drive3DDrivetrainProfile.arcade()
	backend.drivetrain_profile.automatic = false
	actor = host.clock.spawn(&"transmission_arcade_manual", definition, backend, driver, start)
	if actor == null:
		quit(1)
		return
	await arcade_downshift_test()
	expect(host.clock.despawn(&"transmission_arcade_manual"), "despawn arcade manual")
	driver.release_inputs()
	backend.drivetrain_profile = Drive3DDrivetrainProfile.arcade()
	actor = host.clock.spawn(&"transmission_auto", definition, backend, driver, start)
	if actor == null:
		quit(1)
		return
	await wait_ticks(120)
	driver.command.throttle = 1.0
	await wait_ticks(1800, "automatic_acceleration")
	expect(actor.get_state().gear >= 3, "automatic progresses through multiple gears")
	driver.command.throttle = 0.0
	driver.command.brake = 1.0
	await wait_ticks(600, "automatic_braking")
	expect(actor.get_state().gear == 1 and actor.get_state().speed_m_s() < 1.0, "automatic downshift at stop")
	expect(host.clock.despawn(&"transmission_auto"), "despawn auto")
	driver.release_inputs()
	backend.drivetrain_profile = Drive3DDrivetrainProfile.arcade()
	backend.drivetrain_profile.automatic = false
	backend.drivetrain_profile.brake_to_reverse = true
	actor = host.clock.spawn(&"transmission_directional", definition, backend, driver, start)
	if actor == null:
		quit(1)
		return
	await directional_pedal_tests()
	expect(host.shutdown(), "shutdown")
	print("D3-05 SUMMARY launch_3s_m_s=", launch, " max_60s_m_s=", top)
	if ok:
		print("DRIVE3D_TEST_OK")
	quit(0 if ok else 1)
