extends SceneTree

const Fixture = preload("res://tests/contracts/fixture.gd")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var clock := Drive3DSimulationClock.new()
	var backend := Fixture.OtherBackend.new()
	backend.physical = true
	var actor: Drive3DVehicleActor = clock.spawn(&"car", Fixture.definition(), backend)
	if actor == null:
		push_error("Spawn failed")
		quit(1)
		return
	var ok: bool = not clock.publish_checkpoint(&"car", &"cp", 0)
	ok = clock.begin_tick() and ok
	ok = ok and not clock.publish_checkpoint(&"car", &"cp", 1)
	ok = clock.finish_tick() and ok
	ok = clock.publish_checkpoint(&"car", &"cp", 1) and ok
	ok = ok and not clock.publish_checkpoint(&"car", &"cp", 1)
	ok = clock.advance() and ok
	ok = ok and not clock.publish_checkpoint(&"car", &"cp", 1)
	var events: Array[Drive3DVehicleEvent] = actor.drain_events()
	var kinds: Array[int] = [Drive3DVehicleEvent.Kind.SPAWNED,
		Drive3DVehicleEvent.Kind.SURFACE_CHANGED, Drive3DVehicleEvent.Kind.LANDED,
		Drive3DVehicleEvent.Kind.COLLISION, Drive3DVehicleEvent.Kind.CHECKPOINT,
		Drive3DVehicleEvent.Kind.SURFACE_CHANGED, Drive3DVehicleEvent.Kind.AIRBORNE,
		Drive3DVehicleEvent.Kind.COLLISION]
	ok = ok and events.size() == kinds.size()
	var ids: Dictionary = {}
	var last_tick: int = 0
	for i: int in range(mini(events.size(), kinds.size())):
		var event: Drive3DVehicleEvent = events[i]
		ok = ok and event.kind == kinds[i] and event.sequence == i + 1
		ok = ok and event.tick >= last_tick and not ids.has(event.event_id())
		ids[event.event_id()] = true
		last_tick = event.tick
	if events.size() == kinds.size():
		ok = ok and events[1].subject_id == &"front_left" and events[1].surface_id == &"asphalt"
		ok = ok and events[5].previous_surface_id == &"asphalt" and events[5].surface_id == &""
		ok = ok and events[3].impulse_ns == 4.0
	ok = clock.reset(&"car") and ok
	ok = ok and not clock.publish_checkpoint(&"car", &"different_cp", 2)
	ok = clock.advance() and ok
	ok = clock.despawn(&"car") and ok
	for event: Drive3DVehicleEvent in actor.drain_events():
		ok = ok and not ids.has(event.event_id()) and event.generation == 1
		ids[event.event_id()] = true
	ok = clock.shutdown() and ok
	if ok:
		print("DRIVE3D_TEST_OK")
	else:
		push_error("Typed event ordering/identity failed")
	quit(0 if ok else 1)
