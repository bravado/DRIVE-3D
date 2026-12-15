extends SceneTree

const Fixture = preload("res://tests/contracts/fixture.gd")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var clock := Drive3DSimulationClock.new()
	var definition: Drive3DVehicleDefinition = Fixture.definition()
	var driver := Fixture.Driver.new()
	var backend := Fixture.OtherBackend.new()
	var actor: Drive3DVehicleActor = clock.spawn(&"assisted", definition, backend, driver)
	var physical := Fixture.OtherBackend.new()
	physical.physical = true
	var physical_driver := Fixture.Driver.new()
	var other: Drive3DVehicleActor = clock.spawn(&"physical", definition, physical, physical_driver)
	if actor == null or other == null:
		push_error("Substitute backend spawn failed")
		quit(1)
		return
	definition.wheels[0].radius_m = 99.0
	definition.handling.tire_grip = 99.0
	var detached: Drive3DVehicleDefinition = actor.get_definition()
	detached.wheels[0].wheel_id = &"external"
	backend.definition.wheels[0].radius_m = 88.0
	var ok: bool = is_equal_approx(actor.get_definition().wheels[0].radius_m, 0.33)
	ok = ok and actor.get_definition().handling.tire_grip == 1.0
	var caps: Drive3DBackendCapabilities = actor.get_capabilities()
	caps.features = 0
	ok = ok and actor.get_capabilities().supports(Drive3DBackendCapabilities.Feature.GRAPH_POSITION)
	driver.command.throttle = NAN
	driver.command.assisted_request = Drive3DDrivingCommand.AssistedRequest.LEFT
	physical_driver.command.assisted_request = Drive3DDrivingCommand.AssistedRequest.RIGHT
	ok = clock.advance() and ok
	ok = ok and backend.seen.is_valid() and backend.seen.assisted_request == Drive3DDrivingCommand.AssistedRequest.NONE
	ok = ok and physical.seen.assisted_request == Drive3DDrivingCommand.AssistedRequest.NONE
	var snapshot: Drive3DVehicleState = actor.get_state()
	ok = ok and snapshot.actor_id == &"assisted" and snapshot.tick == 1 and snapshot.generation == 0
	ok = ok and snapshot.path_id == &"lane" and snapshot.path_distance_m == 1.0
	ok = ok and snapshot.pose.origin.x == 0.0 and snapshot.wheels[0].wheel_id == &"front_left"
	snapshot.wheels[0].wheel_id = &"snapshot_edit"
	backend.candidate.pose.origin.x = 999.0
	backend.candidate.wheels[0].wheel_id = &"backend_edit"
	ok = ok and actor.get_state().pose.origin.x == 0.0
	ok = ok and actor.get_state().wheels[0].wheel_id == &"front_left"
	driver.command = Drive3DDrivingCommand.new()
	driver.command.assisted_request = Drive3DDrivingCommand.AssistedRequest.LEFT
	ok = clock.advance() and ok
	ok = ok and backend.seen.assisted_request == Drive3DDrivingCommand.AssistedRequest.LEFT
	backend.fail_next = true
	ok = not clock.advance() and ok
	ok = ok and clock.tick() == 3 and actor.get_state().tick == 2 and actor.is_faulted()
	ok = ok and actor.is_paused() and backend.paused and other.get_state().tick == 3
	ok = ok and not clock.pause_actor(&"assisted", false)
	ok = clock.reset(&"assisted") and ok
	ok = ok and not actor.is_faulted() and actor.is_paused() and actor.get_state().generation == 1
	ok = clock.pause_actor(&"assisted", false) and ok
	ok = clock.advance() and ok
	ok = ok and actor.get_state().tick == 4
	ok = clock.shutdown() and ok
	if ok:
		print("DRIVE3D_TEST_OK")
	else:
		push_error("Backend substitution/isolation/fault recovery failed")
	quit(0 if ok else 1)
