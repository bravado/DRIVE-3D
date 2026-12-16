extends SceneTree
const Car = preload("res://demos/driving_lab/lab_car.gd")
const Fixtures = preload("res://demos/stunt_lab/fixtures.gd")
const Driver = preload("res://tests/physics/stunts/driver.gd")
var host := Drive3DPhysicsHost.new()
var backend := Drive3DPhysicalDynamics.new()
var second := Drive3DPhysicalDynamics.new()
var driver := Driver.new()
var actor: Drive3DVehicleActor
var target: Drive3DVehicleActor
var ok: bool = true

func _initialize() -> void:
	call_deferred("_run")

func expect(value: bool, message: String) -> void:
	if not value:
		ok = false
		print("D3-08 FAIL ", message)

func pose(x: float, z: float) -> Transform3D:
	return Transform3D(Basis.IDENTITY, Vector3(x, 0.72, z))

func _run() -> void:
	var world := Node3D.new()
	root.add_child(world)
	Fixtures.lane(world, &"ground", &"asphalt", 0, 40, 20, -220)
	Fixtures.box(world, &"barrier", &"", Vector3(9, 3, 0.6),
		Transform3D(Basis.IDENTITY, Vector3(0, 1.5, -90)), Color.WHITE, 4)
	# Deliberately hazardous steep bank, separate from the normal traversable
	# hill. The low downhill curb is a real chassis collider, not wheel support.
	Fixtures.lane(world, &"rollover_approach", &"asphalt", 50, 10, 12, -30)
	var roll_frames: Array[Transform3D] = []
	for i: int in range(121):
		var t: float = float(i) / 120.0
		var p := Vector3(50, 8.0 * sin(PI * t) * sin(PI * t), -30.0 - 45.0 * t)
		var tangent := Vector3(0, 8.0 * PI * sin(TAU * t), -45.0)
		var normal: Vector3 = Vector3.UP.rotated(tangent.normalized(), 0.85 * sin(TAU * t))
		var frame: Transform3D = Fixtures.frame(p, tangent, normal)
		roll_frames.append(frame)
		if i >= 15 and i <= 48:
			var curb: Transform3D = frame
			curb.origin += frame.basis.x * 4.2 + frame.basis.y * 0.20
			Fixtures.box(world, StringName("rollover_curb_%d" % i), &"", Vector3(0.35, 0.40, 0.7), curb, Color.WHITE, 4)
	expect(Fixtures.ribbon(world, &"rollover_ramp", roll_frames, 10.0), "build steep rollover bank")
	world.add_child(host)
	backend.host = host
	backend.chassis_mask = 7
	second.host = host
	second.chassis_mask = 7
	actor = host.clock.spawn(&"test_car", Car.definition(), backend, driver, pose(0, 5))
	target = host.clock.spawn(&"target_car", Car.definition(), second, null, pose(12, -55))
	if actor == null or target == null:
		quit(1)
		return
	for i: int in range(90):
		await host.tick_boundary
	driver.command.throttle = 1.0
	var peak: float = 0.0
	var impulse: float = 0.0
	var min_z: float = 5.0
	var seen: Dictionary = {}
	for i: int in range(660):
		await host.tick_boundary
		var state: Drive3DVehicleState = actor.get_state()
		peak = maxf(peak, state.speed_m_s())
		min_z = minf(min_z, state.pose.origin.z)
		for event: Drive3DVehicleEvent in actor.drain_events():
			if event.kind != Drive3DVehicleEvent.Kind.COLLISION or event.subject_id != &"barrier":
				continue
			expect(not seen.has(event.tick), "duplicate subject in tick")
			seen[event.tick] = true
			impulse = maxf(impulse, event.impulse_ns)
			expect(event.position_m.is_finite() and absf(event.position_m.z + 90) < 1.0, "barrier contact position")
		if impulse > 0.0 and state.speed_m_s() < 2.0:
			break
	expect(peak > 15.0 and impulse > 0.0 and min_z > -90.0, "high-speed barrier / tunneling bound")
	print("D3-08 BARRIER peak_m_s=%.3f impulse_ns=%.3f min_center_z=%.3f" % [peak, impulse, min_z])
	expect(host.clock.reset(actor.actor_id(), pose(12, 5)), "impact reset")
	expect(not backend.can_recover_at(pose(12, -55)), "occupied recovery rejected")
	driver.command.throttle = 1.0
	var car_impulse: float = 0.0
	var target_impulse: float = 0.0
	var target_speed: float = 0.0
	for i: int in range(600):
		await host.tick_boundary
		target_speed = maxf(target_speed, target.get_state().speed_m_s())
		for event: Drive3DVehicleEvent in actor.drain_events():
			if event.kind == Drive3DVehicleEvent.Kind.COLLISION and event.subject_id == &"target_car":
				car_impulse = maxf(car_impulse, event.impulse_ns)
		for event: Drive3DVehicleEvent in target.drain_events():
			if event.kind == Drive3DVehicleEvent.Kind.COLLISION and event.subject_id == &"test_car":
				target_impulse = maxf(target_impulse, event.impulse_ns)
		if car_impulse > 0.0 and target_impulse > 0.0 and target_speed > 1.0:
			break
	expect(car_impulse > 0.0 and target_impulse > 0.0 and target_speed > 1.0, "physical two-car impact")
	print("D3-08 VEHICLES impulse_a=%.3f impulse_b=%.3f target_speed=%.3f" % [car_impulse, target_impulse, target_speed])
	expect(not actor.is_faulted() and not target.is_faulted(), "impact fault")
	expect(host.clock.pause_actor(actor.actor_id(), true), "pause")
	var paused: Drive3DVehicleState = actor.get_state()
	for i: int in range(10):
		await host.tick_boundary
	expect(actor.get_state().pose.is_equal_approx(paused.pose), "paused pose")
	expect(host.clock.reset(actor.actor_id(), pose(0, 5)), "paused reset")
	expect(actor.get_state().linear_velocity_m_s == Vector3.ZERO and actor.get_state().generation == paused.generation + 1, "reset state")
	var filtered_backend := Drive3DPhysicalDynamics.new()
	filtered_backend.host = host
	filtered_backend.chassis_layer = 8
	filtered_backend.chassis_mask = 1
	var filtered_driver := Driver.new()
	var filtered: Drive3DVehicleActor = host.clock.spawn(&"filtered_car", Car.definition(), filtered_backend, filtered_driver, pose(0, 5))
	if filtered == null:
		quit(1)
		return
	for i: int in range(90):
		await host.tick_boundary
	filtered_driver.command.throttle = 1.0
	var barrier_events: int = 0
	for i: int in range(660):
		await host.tick_boundary
		for event: Drive3DVehicleEvent in filtered.drain_events():
			if event.kind == Drive3DVehicleEvent.Kind.COLLISION and event.subject_id == &"barrier":
				barrier_events += 1
		if filtered.get_state().pose.origin.z < -94.0:
			break
	print("D3-08 FILTER barrier_events=%d final_z=%.3f speed=%.3f" % [barrier_events, filtered.get_state().pose.origin.z, filtered.get_state().speed_m_s()])
	expect(barrier_events == 0 and filtered.get_state().pose.origin.z < -94.0 and not filtered.is_faulted(), "excluded barrier must be traversed without collision")
	var rollover_backend := Drive3DPhysicalDynamics.new()
	rollover_backend.host = host
	rollover_backend.chassis_mask = 7
	rollover_backend.drivetrain_profile = Drive3DDrivetrainProfile.stunt()
	rollover_backend.drivetrain_profile.automatic = true
	var rollover_driver := Driver.new()
	var roller: Drive3DVehicleActor = host.clock.spawn(&"rollover_car", Car.definition(), rollover_backend, rollover_driver, pose(50, 5))
	if roller == null:
		quit(1)
		return
	for i: int in range(90):
		await host.tick_boundary
	var roll_up_min: float = 1.0
	var roll_impulse: float = 0.0
	var roll_rate: float = 0.0
	var roll_entry: float = 0.0
	var impulse_subject: StringName = &""
	var first_impact_tick: int = -1
	var inverted_tick: int = -1
	for i: int in range(900):
		var before: Drive3DVehicleState = roller.get_state()
		var desired := Vector3(50.0 - before.pose.origin.x, 0.0, -8.0)
		var right: Vector3 = before.pose.basis.x
		right.y = 0.0
		var forward: Vector3 = -before.pose.basis.z
		forward.y = 0.0
		rollover_driver.command.steering = clampf(2.5 * atan2(desired.dot(right.normalized()), desired.dot(forward.normalized())), -1.0, 1.0)
		rollover_driver.command.throttle = clampf((10.0 - before.speed_m_s()) * 0.35, 0.0, 1.0)
		rollover_driver.command.brake = clampf((before.speed_m_s() - 10.7) * 0.5, 0.0, 1.0)
		await host.tick_boundary
		var rs: Drive3DVehicleState = roller.get_state()
		if rs.pose.origin.z < -29.0 and roll_entry == 0.0:
			roll_entry = rs.speed_m_s()
		if roll_entry > 0.0:
			roll_up_min = minf(roll_up_min, rs.pose.basis.y.y)
			roll_rate = maxf(roll_rate, absf(rs.angular_velocity_rad_s.dot(rs.pose.basis.z)))
			if i % 12 == 0:
				print("D3-08 ROLL_TRACE tick=", rs.tick, " position=", rs.pose.origin, " up=", rs.pose.basis.y, " angular=", rs.angular_velocity_rad_s, " speed=", rs.speed_m_s(), " grounded=", rs.grounded)
		for event: Drive3DVehicleEvent in roller.drain_events():
			if event.kind == Drive3DVehicleEvent.Kind.COLLISION and String(event.subject_id).contains("rollover"):
				print("D3-08 ROLL_IMPACT tick=", event.tick, " subject=", event.subject_id, " impulse=", event.impulse_ns, " up=", rs.pose.basis.y.y)
				if roll_entry > 0.0 and inverted_tick < 0:
					if first_impact_tick < 0:
						first_impact_tick = event.tick
					if event.impulse_ns > roll_impulse:
						roll_impulse = event.impulse_ns
						impulse_subject = event.subject_id
		if roll_up_min < -0.5 and inverted_tick < 0:
			inverted_tick = rs.tick
		if inverted_tick >= 0 or rs.pose.origin.y < -10.0:
			break
	print("D3-08 ROLLOVER entry=%.3f min_up=%.3f roll_rad_s=%.3f impulse=%.3f subject=%s impact_tick=%d inverted_tick=%d" % [roll_entry, roll_up_min, roll_rate, roll_impulse, impulse_subject, first_impact_tick, inverted_tick])
	expect(roll_entry > 5.0 and roll_up_min < -0.5 and roll_rate > 1.0 and roll_impulse > 0.0 and first_impact_tick >= 0 and inverted_tick > first_impact_tick and not roller.is_faulted(), "actual impact followed by rollover from upright approach")
	expect(rollover_backend.can_recover_at(pose(50, 5)), "rollover recovery checkpoint clear")
	expect(host.clock.reset(roller.actor_id(), pose(50, 5)), "physical rollover recovery")
	expect(roller.get_state().linear_velocity_m_s == Vector3.ZERO and roller.get_state().angular_velocity_rad_s == Vector3.ZERO and roller.get_state().pose.basis.y.y > 0.99, "recovered upright and stationary")
	expect(host.shutdown(), "shutdown")
	if ok:
		print("DRIVE3D_TEST_OK")
	quit(0 if ok else 1)
