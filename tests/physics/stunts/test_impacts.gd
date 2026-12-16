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
	# Separate, level T-bone test course. A tall narrow high-COM vehicle is
	# struck below its COM by an ordinary coupe using the real engine collider.
	Fixtures.lane(world, &"rollover_ground", &"asphalt", 50, 35, 20, -200)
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
	var van: Drive3DVehicleDefinition = Car.definition()
	van.definition_id = &"rollover_van"
	van.mass_kg = 950.0
	van.chassis_size_m = Vector3(1.3, 1.1, 2.6)
	van.center_of_mass_m = Vector3(0, 0.50, 0)
	for wheel: Drive3DWheelDefinition in van.wheels:
		wheel.mount_position_m = Vector3(signf(wheel.mount_position_m.x) * 0.56, -0.30, signf(wheel.mount_position_m.z) * 0.95)
	var victim_pose := Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(50, 0.83, -65))
	var roller: Drive3DVehicleActor = host.clock.spawn(&"rollover_van", van, rollover_backend, null, victim_pose)
	var striker_backend := Drive3DPhysicalDynamics.new()
	striker_backend.host = host
	var striker_driver := Driver.new()
	var striker: Drive3DVehicleActor = host.clock.spawn(&"rollover_striker", Car.definition(), striker_backend, striker_driver, pose(50, 5))
	if roller == null or striker == null:
		quit(1)
		return
	for i: int in range(90):
		await host.tick_boundary
	expect(roller.get_state().pose.basis.y.y > 0.99 and roller.get_state().speed_m_s() < 0.2 and roller.get_state().grounded, "rollover victim starts upright and stationary")
	striker_driver.command.throttle = 1.0
	var roll_up_min: float = 1.0
	var roll_impulse: float = 0.0
	var roll_rate: float = 0.0
	var roll_entry: float = 0.0
	var first_impact_tick: int = -1
	var inverted_tick: int = -1
	for i: int in range(660):
		var approach_speed: float = striker.get_state().speed_m_s()
		await host.tick_boundary
		var rs: Drive3DVehicleState = roller.get_state()
		for event: Drive3DVehicleEvent in roller.drain_events():
			if event.kind == Drive3DVehicleEvent.Kind.COLLISION and event.subject_id == &"rollover_striker":
				print("D3-08 ROLL_IMPACT tick=", event.tick, " impulse=", event.impulse_ns, " point=", event.position_m, " up=", rs.pose.basis.y.y)
				if first_impact_tick < 0:
					first_impact_tick = event.tick
					roll_entry = approach_speed
				roll_impulse = maxf(roll_impulse, event.impulse_ns)
		if first_impact_tick >= 0:
			roll_up_min = minf(roll_up_min, rs.pose.basis.y.y)
			roll_rate = maxf(roll_rate, absf(rs.angular_velocity_rad_s.dot(rs.pose.basis.z)))
			if i % 6 == 0:
				print("D3-08 ROLL_TRACE tick=", rs.tick, " position=", rs.pose.origin, " up=", rs.pose.basis.y, " angular=", rs.angular_velocity_rad_s, " speed=", rs.speed_m_s(), " grounded=", rs.grounded)
			if roll_up_min < -0.5:
				inverted_tick = rs.tick
				break
		if rs.pose.origin.y < -10.0:
			break
	print("D3-08 ROLLOVER entry=%.3f min_up=%.3f roll_rad_s=%.3f impulse=%.3f impact_tick=%d inverted_tick=%d" % [roll_entry, roll_up_min, roll_rate, roll_impulse, first_impact_tick, inverted_tick])
	expect(roll_entry > 10.0 and roll_up_min < -0.5 and roll_rate > 1.0 and roll_impulse > 0.0 and first_impact_tick >= 0 and inverted_tick > first_impact_tick and not roller.is_faulted() and not striker.is_faulted(), "actual T-bone impact followed by rollover from upright approach")
	var recovery := Transform3D(Basis.IDENTITY, Vector3(60, 0.83, 5))
	expect(rollover_backend.can_recover_at(recovery), "rollover recovery checkpoint clear")
	expect(host.clock.reset(roller.actor_id(), recovery), "physical rollover recovery")
	expect(roller.get_state().linear_velocity_m_s == Vector3.ZERO and roller.get_state().angular_velocity_rad_s == Vector3.ZERO and roller.get_state().pose.basis.y.y > 0.99, "recovered upright and stationary")
	expect(host.shutdown(), "shutdown")
	if ok:
		print("DRIVE3D_TEST_OK")
	quit(0 if ok else 1)
