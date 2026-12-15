extends SceneTree

const Fixture = preload("res://tests/contracts/fixture.gd")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var clock := Drive3DSimulationClock.new()
	var definition: Drive3DVehicleDefinition = Fixture.definition()
	var first := Fixture.Driver.new()
	var second := Fixture.Driver.new()
	var backend := Drive3DMockDynamics.new()
	var actor: Drive3DVehicleActor = clock.spawn(&"a", definition, backend, first)
	var other: Drive3DVehicleActor = clock.spawn(&"b", definition, Drive3DMockDynamics.new(), second)
	if actor == null or other == null:
		push_error("Spawn failed")
		quit(1)
		return
	var ok: bool = clock.spawn(&"c", definition, backend) == null
	ok = ok and clock.spawn(&"c", definition, Drive3DMockDynamics.new(), first) == null
	ok = ok and clock.spawn(&"a", definition, Drive3DMockDynamics.new()) == null
	ok = ok and not clock.transfer_controller(&"a", second)
	first.command.throttle = 1.0
	ok = clock.begin_tick() and ok
	ok = ok and clock.tick() == 0 and actor.get_state().tick == 0
	ok = ok and not clock.begin_tick() and not clock.reset(&"a") and not clock.despawn(&"a")
	ok = ok and not clock.transfer_controller(&"a", null) and not clock.set_paused(true)
	ok = clock.finish_tick() and ok
	ok = ok and not clock.finish_tick() and first.calls == 1 and first.last_tick == 1
	ok = ok and is_equal_approx(actor.get_state().pose.origin.z, -0.1)
	ok = ok and other.get_state().pose.origin == Vector3.ZERO
	ok = clock.transfer_controller(&"a", null) and ok
	ok = clock.transfer_controller(&"b", first) and ok
	ok = clock.pause_actor(&"a", true) and ok
	ok = clock.advance() and ok
	ok = ok and actor.get_state().tick == 1 and other.get_state().tick == 2
	ok = clock.set_paused(true) and ok
	ok = ok and not clock.advance() and clock.tick() == 2
	var pose := Transform3D(Basis.IDENTITY, Vector3(1, 2, 3))
	ok = clock.reset(&"a", pose) and ok
	ok = ok and actor.get_state().generation == 1 and actor.get_state().pose == pose and actor.is_paused()
	ok = clock.set_paused(false) and ok
	ok = clock.pause_actor(&"a", false) and ok
	ok = clock.advance() and ok
	ok = ok and actor.get_state().tick == 3 and actor.get_state().pose == pose
	ok = clock.despawn(&"a") and ok
	ok = ok and not actor.is_active() and clock.get_actor(&"a") == null
	ok = ok and clock.spawn(&"a", definition, backend) == null
	ok = ok and clock.spawn(&"c", definition, backend, second) != null
	var events: Array[Drive3DVehicleEvent] = actor.drain_events()
	var expected: Array[int] = [
		Drive3DVehicleEvent.Kind.SPAWNED, Drive3DVehicleEvent.Kind.CONTROLLER_CHANGED,
		Drive3DVehicleEvent.Kind.PAUSED, Drive3DVehicleEvent.Kind.RESET,
		Drive3DVehicleEvent.Kind.RESUMED, Drive3DVehicleEvent.Kind.DESPAWNED]
	ok = ok and events.size() == expected.size()
	for i: int in range(mini(events.size(), expected.size())):
		ok = ok and events[i].kind == expected[i] and events[i].sequence == i + 1
	ok = ok and actor.drain_events().is_empty()
	ok = clock.shutdown() and ok
	if ok:
		print("DRIVE3D_TEST_OK")
	else:
		push_error("Lifecycle/ownership failed")
	quit(0 if ok else 1)
