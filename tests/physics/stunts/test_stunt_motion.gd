extends SceneTree
const Car = preload("res://demos/driving_lab/lab_car.gd")
const Fixtures = preload("res://demos/stunt_lab/fixtures.gd")
const Driver = preload("res://tests/physics/stunts/driver.gd")
var host := Drive3DPhysicsHost.new()
var backend := Drive3DPhysicalDynamics.new()
var driver := Driver.new()
var actor: Drive3DVehicleActor
var ok: bool = true

func _initialize() -> void:
	call_deferred("_run")

func expect(value: bool, message: String) -> void:
	if not value:
		ok = false
		print("D3-08 FAIL ", message)

func ticks(count: int) -> void:
	for i: int in range(count):
		await host.tick_boundary
		expect(not actor.is_faulted(), "stunt actor fault")
		for sample: Dictionary in backend.force_samples():
			var tangent: Vector3 = sample["tangent_force_n"]
			var support: Vector3 = sample["suspension_force_n"]
			expect(tangent.is_finite() and support.is_finite(), "finite stunt forces")
			if not sample["grounded"]:
				expect(tangent == Vector3.ZERO and support == Vector3.ZERO, "airborne forces")

func _run() -> void:
	var world := Node3D.new()
	root.add_child(world)
	if not Fixtures.build(world):
		quit(1)
		return
	world.add_child(host)
	backend.host = host
	backend.drivetrain_profile = Drive3DDrivetrainProfile.stunt()
	backend.drivetrain_profile.automatic = true
	var catalog := Drive3DSurfaceCatalog.standard()
	backend.surface_exists = catalog.contains
	backend.surface_properties = catalog.resolve
	actor = host.clock.spawn(&"stunt_motion", Car.definition(), backend, driver, Fixtures.spawn_pose(8))
	if actor == null:
		quit(1)
		return
	await ticks(90)
	actor.drain_events()
	driver.command.throttle = 1.0
	var took_off: bool = false
	var landed: bool = false
	var max_height: float = 0.0
	var air_ticks: int = 0
	var launch_speed: float = 0.0
	for i: int in range(720):
		await ticks(1)
		var state: Drive3DVehicleState = actor.get_state()
		max_height = maxf(max_height, state.pose.origin.y)
		for event: Drive3DVehicleEvent in actor.drain_events():
			if event.kind == Drive3DVehicleEvent.Kind.AIRBORNE and state.pose.origin.z < -80.0:
				took_off = true
				launch_speed = state.speed_m_s()
			if event.kind == Drive3DVehicleEvent.Kind.LANDED and took_off and state.pose.origin.z < -96.0:
				landed = true
		if took_off and not state.grounded:
			air_ticks += 1
		if landed or state.pose.origin.y < -15:
			break
	print("D3-08 JUMP launch_m_s=%.3f air_ticks=%d peak_y=%.3f landed=%s" % [launch_speed, air_ticks, max_height, landed])
	expect(took_off and landed and air_ticks >= 5 and max_height > 3.0, "ramp gap and physical landing")
	# Begin at the supported bank mid-section using the authored frame,
	# then steer along its local curve; no motion injection.
	var a: float = PI * 0.25
	var forward := Vector3(sin(a), 0, -cos(a))
	var normal: Vector3 = Vector3.UP.rotated(forward, 0.42)
	var bank_pose: Transform3D = Fixtures.frame(Vector3(68 + 25 * (1 - cos(a)), 0, -30 - 25 * sin(a)), forward, normal)
	bank_pose.origin += bank_pose.basis.y * 0.72
	expect(host.clock.reset(actor.actor_id(), bank_pose), "bank reset")
	await ticks(60)
	var tilted: bool = false
	for wheel: Drive3DWheelState in actor.get_state().wheels:
		tilted = tilted or (wheel.grounded and absf(wheel.contact_normal.x) > 0.12)
	driver.command.throttle = 0.5
	driver.command.steering = 0.22
	await ticks(120)
	expect(tilted and actor.get_state().pose.origin.distance_to(bank_pose.origin) > 1.0, "bank local contact and motion")
	print("D3-08 BANK tilted=%s displacement=%.3f" % [tilted, actor.get_state().pose.origin.distance_to(bank_pose.origin)])
	# Full physical run from the runway. Ascending, inverted and descending
	# observations must occur in order, not merely an elevated ballistic arc.
	expect(host.clock.reset(actor.actor_id(), Fixtures.spawn_pose(10)), "loop reset")
	await ticks(90)
	driver.command.throttle = 1.0
	var entry_speed: float = 0.0
	var top_speed: float = 0.0
	var stage: int = 0
	for i: int in range(1000):
		await ticks(1)
		var state: Drive3DVehicleState = actor.get_state()
		var p: Vector3 = state.pose.origin - Fixtures.LOOP_ENTRY
		if stage == 0 and p.z < 1.0:
			entry_speed = state.speed_m_s()
			stage = 1
		if stage == 1 and state.grounded and p.y > 15.0 and state.pose.basis.y.y < -0.5:
			top_speed = state.speed_m_s()
			stage = 2
		if stage == 2 and state.grounded and p.y < 7.0 and p.z > 2.0:
			stage = 3
		if stage == 3 and state.grounded and p.y < 2.0 and state.pose.basis.y.y > 0.7:
			stage = 4
			break
		if state.pose.origin.y < -15:
			break
	print("D3-08 LOOP entry_m_s=%.3f top_m_s=%.3f stage=%d" % [entry_speed, top_speed, stage])
	expect(stage == 4, "complete unassisted physical loop")
	# Insufficient-speed case: release a stationary inverted chassis at
	# the actual loop ceiling. Gravity must pull it away, not adhere.
	var top := Transform3D(Basis(Vector3.RIGHT, PI), Fixtures.LOOP_ENTRY + Vector3(0, 2.0 * Fixtures.LOOP_RADIUS_M - 0.72, 0))
	expect(host.clock.reset(actor.actor_id(), top), "inverted reset")
	await ticks(30)
	var detached: Drive3DVehicleState = actor.get_state()
	expect(not detached.grounded and detached.pose.origin.y < top.origin.y - 0.4, "natural inverted detachment")
	print("D3-08 DETACH drop_m=%.3f" % (top.origin.y - detached.pose.origin.y))
	expect(host.clock.pause_actor(actor.actor_id(), true), "pause inverted")
	var paused: Drive3DVehicleState = actor.get_state()
	await ticks(8)
	expect(actor.get_state().pose.is_equal_approx(paused.pose), "pause holds inverted pose")
	expect(backend.can_recover_at(Fixtures.spawn_pose(10)), "clear recovery")
	expect(host.clock.reset(actor.actor_id(), Fixtures.spawn_pose(10)), "recover")
	expect(actor.get_state().linear_velocity_m_s == Vector3.ZERO and actor.get_state().angular_velocity_rad_s == Vector3.ZERO, "recovery velocity")
	expect(host.shutdown(), "shutdown")
	if ok:
		print("DRIVE3D_TEST_OK")
	quit(0 if ok else 1)
