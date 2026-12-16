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
		if actor != null:
			var observed: Drive3DVehicleState = actor.get_state()
			print("D3-08 STATE tick=%d pose=%s speed=%.3f grounded=%s gear=%d rpm=%.1f velocity=%s angular=%s" % [observed.tick, observed.pose, observed.speed_m_s(), observed.grounded, observed.gear, observed.engine_rpm, observed.linear_velocity_m_s, observed.angular_velocity_rad_s])
			print("D3-08 FORCES ", backend.force_samples())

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

func loop_attempt(approach_m: float, coast: bool = false) -> Dictionary:
	expect(host.clock.reset(actor.actor_id(), Fixtures.loop_start(approach_m)), "loop reset approach=%s" % approach_m)
	await ticks(90)
	actor.drain_events()
	driver.command.throttle = 1.0
	var entry_speed: float = 0.0
	var top_speed: float = 0.0
	var peak_height: float = 0.0
	var stage: int = 0
	var air_ticks: int = 0
	var detached: bool = false
	var entered_tick: int = -1
	var peak_impulse: float = 0.0
	var top_confirmed: bool = false
	var apex_speed: float = 0.0
	var max_radial_error: float = 0.0
	var max_lateral_error: float = 0.0
	var last_impulse_id: StringName = &""
	for i: int in range(1000):
		await ticks(1)
		var state: Drive3DVehicleState = actor.get_state()
		var p: Vector3 = state.pose.origin - Fixtures.LOOP_ENTRY
		var speed: float = state.speed_m_s()
		peak_height = maxf(peak_height, p.y)
		if stage == 0 and p.z < 1.0:
			entry_speed = speed
			entered_tick = i
			stage = 1
			if coast:
				driver.command.throttle = 0.0
		if stage == 1 and state.grounded and p.y > 15.0 and state.pose.basis.y.y < -0.5:
			top_speed = speed
			stage = 2
		if stage == 2 and state.grounded and p.y > 18.0 and state.pose.basis.y.y < -0.8:
			top_confirmed = true
			if absf(p.z) < 1.0:
				apex_speed = speed
		if stage == 2 and state.grounded and p.y < 7.0 and p.z > 2.0:
			stage = 3
		if stage == 3 and state.grounded and p.y < 2.0 and state.pose.basis.y.y > 0.7:
			stage = 4
		if stage == 4 and state.grounded and p.z < -5.0 and p.y < 2.0 and state.pose.basis.y.y > 0.8 and absf(p.x - (Fixtures.LOOP_OFFSET_M - p.z * Fixtures.LOOP_OFFSET_M / (TAU * Fixtures.LOOP_RADIUS_M))) < Fixtures.LOOP_WIDTH_M * 0.5:
			stage = 5
		if stage >= 1 and stage <= 3 and p.y > 2.0:
			var angle: float = fposmod(atan2(-p.z, Fixtures.LOOP_RADIUS_M - p.y), TAU)
			max_radial_error = maxf(max_radial_error, absf(Vector2(p.z, p.y - Fixtures.LOOP_RADIUS_M).length() - (Fixtures.LOOP_RADIUS_M - 0.72)))
			max_lateral_error = maxf(max_lateral_error, absf(p.x - Fixtures.LOOP_OFFSET_M * angle / TAU))
		for event: Drive3DVehicleEvent in actor.drain_events():
			if event.kind == Drive3DVehicleEvent.Kind.COLLISION and event.impulse_ns > peak_impulse:
				peak_impulse = event.impulse_ns
				last_impulse_id = event.subject_id
		# Loss of all four real contacts on the upper half, before any impact.
		if stage >= 1 and stage < 4 and p.y > Fixtures.LOOP_RADIUS_M and state.pose.basis.y.y < 0.0 and not state.grounded and peak_impulse == 0.0:
			air_ticks += 1
			detached = detached or air_ticks >= 3
		else:
			air_ticks = 0
		if entered_tick >= 0 and ((i - entered_tick) % 6 == 0):
			var energy: float = 0.5 * speed * speed + 9.81 * p.y
			print("D3-08 LOOP_TRACE approach=%.1f tick=%d stage=%d position=%s up=%s speed=%.3f energy_j_kg=%.3f gear=%d rpm=%.0f grounded=%s impulse=%.1f" % [approach_m, state.tick, stage, p, state.pose.basis.y, speed, energy, state.gear, state.engine_rpm, state.grounded, peak_impulse])
			if i - entered_tick < 180:
				print("D3-08 LOOP_WHEELS ", backend.force_samples())
				for wheel: Drive3DWheelState in state.wheels:
					print("D3-08 LOOP_SLIP ", wheel.wheel_id, " long=", wheel.longitudinal_slip, " lateral=", wheel.lateral_slip_rad, " compression=", wheel.suspension_compression_m, " normal=", wheel.contact_normal)
				print("D3-08 LOOP_DRIVE ", backend.drivetrain_diagnostic())
		if stage == 5 or state.pose.origin.y < -15.0 or (entered_tick >= 0 and i - entered_tick > 420):
			break
	print("D3-08 LOOP approach_m=%.1f coast=%s entry_m_s=%.3f inverted_m_s=%.3f apex_m_s=%.3f stage=%d peak_y=%.3f detached=%s peak_impulse_ns=%.1f subject=%s radial_error=%.3f lateral_error=%.3f" % [approach_m, coast, entry_speed, top_speed, apex_speed, stage, peak_height, detached, peak_impulse, last_impulse_id, max_radial_error, max_lateral_error])
	return {"stage": stage, "entry": entry_speed, "top": top_speed, "apex": apex_speed, "top_confirmed": top_confirmed, "detached": detached, "peak": peak_height, "impulse": peak_impulse, "radial_error": max_radial_error, "lateral_error": max_lateral_error}

## Ordinary steering/pedal commands only; neither controller moves the body.
func steer_toward(state: Drive3DVehicleState, target: Vector3, target_speed: float) -> void:
	var desired: Vector3 = target - state.pose.origin
	desired.y = 0.0
	var right: Vector3 = state.pose.basis.x
	right.y = 0.0
	var forward: Vector3 = -state.pose.basis.z
	forward.y = 0.0
	var error: float = atan2(desired.dot(right.normalized()), desired.dot(forward.normalized()))
	driver.command.steering = clampf(error * 2.5, -1.0, 1.0)
	driver.command.throttle = clampf((target_speed - state.speed_m_s()) * 0.35, 0.0, 1.0)
	driver.command.brake = clampf((state.speed_m_s() - target_speed - 0.7) * 0.5, 0.0, 1.0)

func corner_trial() -> void:
	expect(host.clock.reset(actor.actor_id(), Fixtures.spawn_pose(9)), "full bank approach reset")
	await ticks(90)
	var max_error: float = 0.0
	var contact_ticks: int = 0
	var entered: bool = false
	var exited: bool = false
	for i: int in range(900):
		var state: Drive3DVehicleState = actor.get_state()
		var p: Vector3 = state.pose.origin
		var target := Vector3(68, 0, -35)
		if p.z < -27.0:
			var angle: float = clampf(atan2(-p.z - 30.0, 93.0 - p.x), 0.0, PI * 0.5)
			var lookahead: float = minf(PI * 0.5, angle + 0.20)
			target = Vector3(93.0 - 25.0 * cos(lookahead), 0.0, -30.0 - 25.0 * sin(lookahead))
			if angle >= 1.40:
				target = Vector3(106, 0, -55)
			if p.z <= -30.0 and p.x <= 93.0:
				entered = true
				max_error = maxf(max_error, absf(Vector2(p.x - 93.0, p.z + 30.0).length() - 25.0))
				if state.grounded:
					contact_ticks += 1
		if p.x > 96.0 and absf(p.z + 55.0) < 4.5 and state.grounded:
			exited = true
			break
		if p.y < -3.0:
			break
		steer_toward(state, target, 8.0)
		await ticks(1)
	print("D3-08 BANK_FULL entered=%s exited=%s max_radial_error=%.3f grounded_ticks=%d" % [entered, exited, max_error, contact_ticks])
	expect(entered and exited and max_error < 4.0 and contact_ticks >= 60, "complete banked corner within road bounds")

func twist_trial() -> void:
	expect(host.clock.reset(actor.actor_id(), Fixtures.spawn_pose(11)), "twisted hill reset")
	await ticks(90)
	var peak_y: float = 0.0
	var max_offset: float = 0.0
	var positive: bool = false
	var negative: bool = false
	var exited: bool = false
	for i: int in range(900):
		var state: Drive3DVehicleState = actor.get_state()
		var p: Vector3 = state.pose.origin
		peak_y = maxf(peak_y, p.y)
		if p.z < Fixtures.TWIST_START_Z and p.z > Fixtures.TWIST_END_Z:
			max_offset = maxf(max_offset, absf(p.x - 155.0))
			for wheel: Drive3DWheelState in state.wheels:
				if wheel.grounded:
					positive = positive or wheel.contact_normal.x > 0.25
					negative = negative or wheel.contact_normal.x < -0.25
		if p.z < Fixtures.TWIST_END_Z - 3.0 and state.grounded:
			exited = true
			break
		if p.y < -3.0:
			break
		if i % 30 == 0:
			print("D3-08 TWIST_TRACE tick=", state.tick, " position=", p, " speed=", state.speed_m_s(), " gear=", state.gear, " up=", state.pose.basis.y, " steering=", driver.command.steering)
		steer_toward(state, Vector3(155, 0, p.z - 5.0), 14.0)
		await ticks(1)
	print("D3-08 TWIST exited=%s peak_y=%.3f max_offset=%.3f opposite_normals=%s/%s" % [exited, peak_y, max_offset, positive, negative])
	expect(exited and peak_y > 6.0 and max_offset < 4.0 and positive and negative, "complete twisted hill with opposite bank contacts")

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
	await corner_trial()
	await twist_trial()
	# Use the same explicitly configured loop vehicle as Stunt Lab.
	expect(host.clock.despawn(actor.actor_id()), "despawn standard stunt coupe")
	actor = host.clock.spawn(&"loop_motion", Fixtures.loop_definition(), backend, driver, Fixtures.spawn_pose(10))
	if actor == null:
		quit(1)
		return
	# Reproduce the measured operating speed, while retaining the short and
	# high-speed approaches as characterization (not guaranteed safe speeds).
	var successes: int = 0
	for approach_m: float in [20.0, 45.0, Fixtures.LOOP_APPROACH_M, Fixtures.LOOP_APPROACH_M, 130.0, 130.0]:
		var trial: Dictionary = await loop_attempt(approach_m)
		if approach_m == Fixtures.LOOP_APPROACH_M:
			var complete: bool = int(trial["stage"]) == 5 and bool(trial["top_confirmed"]) and float(trial["apex"]) > 0.0 and float(trial["impulse"]) == 0.0 and float(trial["radial_error"]) < 1.0 and float(trial["lateral_error"]) < 2.5
			expect(complete, "complete unassisted physical loop without collision, including grounded exit: %s" % trial)
			successes += 1 if complete else 0
	expect(successes == 2, "repeat nominal approach completion successes=%d" % successes)
	var low_detach: bool = false
	# Reach the loop on physical acceleration, then release the accelerator.
	# Passive engine braking and gravity are the only additional speed losses.
	for approach_m: float in [30.0, 40.0, 45.0]:
		var low: Dictionary = await loop_attempt(approach_m, true)
		low_detach = low_detach or (int(low["stage"]) < 5 and float(low["entry"]) > 0.0 and bool(low["detached"]))
	expect(low_detach, "natural upper-half detachment after insufficient-speed driven approach")
	# Insufficient-speed case: release a stationary inverted chassis at
	# the actual loop ceiling. Gravity must pull it away, not adhere.
	var top: Transform3D = Fixtures.loop_frame(PI)
	top.origin += top.basis.y * 0.72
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
