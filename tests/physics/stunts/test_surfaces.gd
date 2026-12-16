extends SceneTree
const Car = preload("res://demos/driving_lab/lab_car.gd")
const Fixtures = preload("res://demos/stunt_lab/fixtures.gd")
const Driver = preload("res://tests/physics/stunts/driver.gd")
var host := Drive3DPhysicsHost.new()
var backend := Drive3DPhysicalDynamics.new()
var driver := Driver.new()
var actor: Drive3DVehicleActor
var catalog := Drive3DSurfaceCatalog.standard()
var ok: bool = true

func _initialize() -> void:
	call_deferred("_run")

func expect(value: bool, message: String) -> void:
	if not value:
		ok = false
		print("D3-08 FAIL ", message)
		if actor != null:
			print("D3-08 SURFACE_STATE ", actor.get_state().pose, " speed=", actor.get_state().speed_m_s(), " forces=", backend.force_samples())

func ticks(count: int) -> void:
	for i: int in range(count):
		await host.tick_boundary
		expect(not actor.is_faulted(), "actor fault")
		for sample: Dictionary in backend.force_samples():
			var tangent: Vector3 = sample["tangent_force_n"]
			var suspension: Vector3 = sample["suspension_force_n"]
			expect(tangent.is_finite() and suspension.is_finite(), "finite force")
			if not sample["grounded"]:
				expect(tangent == Vector3.ZERO and suspension == Vector3.ZERO, "airborne forces")
			else:
				expect(tangent.length() <= float(sample["grip_limit_n"]) + 0.1, "combined bound")

func trial(index: int) -> Vector2:
	expect(host.clock.reset(actor.actor_id(), Fixtures.spawn_pose(index)), "reset")
	await ticks(90)
	driver.command.throttle = 1.0
	await ticks(180)
	var speed: float = actor.get_state().speed_m_s()
	# Brake from matched speed, not from unequal 3-second terminal speeds.
	expect(host.clock.reset(actor.actor_id(), Fixtures.spawn_pose(index)), "matched-speed reset")
	await ticks(90)
	driver.command.throttle = 1.0
	for i: int in range(600):
		await ticks(1)
		if actor.get_state().speed_m_s() >= 6.0:
			break
	var start: Drive3DVehicleState = actor.get_state()
	expect(start.speed_m_s() >= 6.0 and start.speed_m_s() < 6.4, "matched braking start")
	driver.command.throttle = 0.0
	driver.command.brake = 1.0
	for i: int in range(300):
		await ticks(1)
		if actor.get_state().speed_m_s() < 0.4:
			break
	var distance: float = start.pose.origin.distance_to(actor.get_state().pose.origin)
	expect(actor.get_state().speed_m_s() < 0.4, "stopped")
	print("D3-08 SURFACE %s accel_3s=%.3f brake_start=%.3f stop_m=%.3f" % [
		Fixtures.IDS[index], speed, start.speed_m_s(), distance])
	return Vector2(speed, distance)

func _run() -> void:
	var world := Node3D.new()
	root.add_child(world)
	for i: int in range(6):
		Fixtures.lane(world, Fixtures.IDS[i], Fixtures.IDS[i], Fixtures.spawn_pose(i).origin.x, 9, 12, -190)
	Fixtures.lane(world, &"split_left", &"asphalt", 9.75, 4.5, 12, -190)
	Fixtures.lane(world, &"split_right", &"low_grip", 14.25, 4.5, 12, -190)
	world.add_child(host)
	backend.host = host
	backend.surface_exists = catalog.contains
	backend.surface_properties = catalog.resolve
	actor = host.clock.spawn(&"surfaces", Car.definition(), backend, driver, Fixtures.spawn_pose(0))
	if actor == null:
		quit(1)
		return
	var original: Drive3DSurfaceDefinition = catalog.resolve(&"asphalt")
	original.grip_multiplier = 0.0
	expect(catalog.resolve(&"asphalt").grip_multiplier == 1.0, "catalog snapshot isolation")
	var invalid := Drive3DSurfaceDefinition.new()
	invalid.id = &"bad"
	invalid.lateral_grip_multiplier = -2.0
	var entries: Array[Drive3DSurfaceDefinition] = [invalid]
	expect(not catalog.replace(entries) and catalog.contains(&"asphalt"), "atomic invalid catalog rejection")
	var asphalt: Vector2 = await trial(0)
	for index: int in range(1, 5):
		var measured: Vector2 = await trial(index)
		expect(measured.is_finite() and measured.x > 0.0 and measured.y > 0.0, "material measurement %s: %s" % [Fixtures.IDS[index], measured])
	var ice: Vector2 = await trial(5)
	expect(asphalt.x > ice.x + 0.5, "material acceleration ordering")
	expect(ice.y > asphalt.y + 0.3, "material braking ordering")
	expect(host.clock.reset(actor.actor_id(), Fixtures.spawn_pose(6)), "mixed reset")
	actor.drain_events()
	await ticks(90)
	var state: Drive3DVehicleState = actor.get_state()
	expect(state.wheels[0].surface_id == &"asphalt" and state.wheels[2].surface_id == &"asphalt", "left surface")
	expect(state.wheels[1].surface_id == &"low_grip" and state.wheels[3].surface_id == &"low_grip", "right surface")
	var samples: Array[Dictionary] = backend.force_samples()
	expect(float(samples[0].get("longitudinal_grip", 0.0)) > float(samples[1].get("longitudinal_grip", 0.0)), "independent grip")
	var transitions: Dictionary = {}
	for event: Drive3DVehicleEvent in actor.drain_events():
		if event.kind == Drive3DVehicleEvent.Kind.SURFACE_CHANGED:
			transitions[event.subject_id] = event.surface_id
	expect(transitions.size() == 4, "one transition per wheel to mixed surfaces")
	expect(backend.can_recover_at(Fixtures.spawn_pose(0)), "safe supported checkpoint")
	expect(not backend.can_recover_at(Transform3D(Basis.IDENTITY, Vector3(500, 0.72, 0))), "reject unsupported checkpoint")
	var profile := Drive3DDrivetrainProfile.new()
	var solved: Dictionary = Drive3DTireModel.solve(profile, 0.33, 30, 200, 0, Vector2(8, 4), 2000, 0.8, 0.01, 1.0, 1.0 / 60.0, 0.3)
	var force: Vector2 = solved["force"]
	expect(Vector2(force.x / 1600.0, force.y / 600.0).length() <= 1.0001, "ellipse cap")
	expect(host.shutdown(), "shutdown")
	if ok:
		print("DRIVE3D_TEST_OK")
	quit(0 if ok else 1)
