extends SceneTree
const F = preload("res://tests/assisted/fixture.gd")
const Intent = preload("res://addons/drive3d/core/assisted_intent.gd")
const Event = preload("res://addons/drive3d/core/vehicle_event.gd")

func _initialize() -> void:
	call_deferred("_run")

func _case() -> Dictionary:
	var graph := Drive3DTrackGraph.new()
	F.line(graph, &"origin", Vector3.ZERO, Vector3(0, 0, -60))
	F.line(graph, &"neighbor", Vector3(-4, 0, 0), Vector3(-4, 0, -60))
	var traffic := Drive3DLogicalTraffic.new()
	var clock := Drive3DSimulationClock.new()
	var backend: Drive3DAssistedDynamics = F.backend(graph, &"origin", 0.0, traffic)
	backend.lane_adjacency = {[&"origin", &"left"]: &"neighbor"}
	var input := Drive3DInputController.new()
	var actor: Drive3DVehicleActor = clock.spawn(&"player", F.definition(), backend, input, backend.spawn_pose())
	var blocker_backend: Drive3DAssistedDynamics = F.backend(graph, &"neighbor", 30.0, traffic)
	var blocker: Drive3DVehicleActor = clock.spawn(&"blocker", F.definition(), blocker_backend, null, blocker_backend.spawn_pose())
	if actor == null or blocker == null:
		clock.shutdown()
		return {"ok": false}
	var actors: Array[Drive3DVehicleActor] = [actor, blocker]
	actor.drain_events()
	# Reference GD fixture: independent signal, pending lane, blocked target.
	input.request_assisted_intent(Intent.Kind.INDICATOR_LEFT)
	input.request_assisted_intent(Intent.Kind.LANE_LEFT)
	var ok: bool = true
	var transcript: Array = []
	for i: int in range(30):
		ok = F.tick(clock, traffic, actors) and ok
		for event: Drive3DVehicleEvent in actor.drain_events():
			transcript.append([event.kind, event.tick, event.maneuver, event.indicator, event.indicator_since_tick])
	ok = ok and actor.get_state().path_id == &"origin" and is_zero_approx(actor.get_state().pose.origin.x)
	ok = ok and transcript.size() == 1 and transcript[0][0] == Event.Kind.LOGICAL_INDICATOR_CHANGED
	ok = clock.despawn(&"blocker") and ok
	actors.pop_back()
	var saw_partial: bool = false
	var starts: int = 0
	var ends: int = 0
	var start_tick: int = -1
	var done: bool = false
	for i: int in range(300):
		ok = F.tick(clock, traffic, actors) and ok
		var state: Drive3DVehicleState = actor.get_state()
		if state.path_id == &"origin" and state.pose.origin.x < -0.01 and state.pose.origin.x > -3.99:
			saw_partial = true
		for event: Drive3DVehicleEvent in actor.drain_events():
			transcript.append([event.kind, event.tick, event.maneuver, event.indicator, event.indicator_since_tick])
			if event.kind == Event.Kind.LOGICAL_MANEUVER_STARTED:
				starts += 1
				start_tick = event.tick
				ok = ok and event.from_path_id == &"origin" and event.to_path_id == &"neighbor"
				ok = ok and event.indicator == &"left" and event.indicator_since_tick == 1
			if event.kind == Event.Kind.LOGICAL_MANEUVER_COMPLETED:
				ends += 1
				ok = ok and event.tick > start_tick and event.indicator == &"left" and event.indicator_since_tick == 1
		if state.path_id == &"neighbor":
			done = true
			break
	ok = ok and saw_partial and done and starts == 1 and ends == 1 and backend.indicator() == &""
	# Ordered toggle + turn + cancel is the GD-05B cancellation fixture.
	input.request_assisted_intent(Intent.Kind.INDICATOR_RIGHT)
	input.request_assisted_intent(Intent.Kind.TURN_RIGHT)
	input.request_assisted_intent(Intent.Kind.CANCEL)
	ok = F.tick(clock, traffic, actors) and ok
	ok = ok and backend.indicator() == &""
	var result: Dictionary = {"ok": ok, "events": transcript, "pose": actor.get_state().pose, "tick": clock.tick()}
	result["ok"] = clock.shutdown() and ok
	return result

func _run() -> void:
	var first: Dictionary = _case()
	var second: Dictionary = _case()
	var ok: bool = first.get("ok", false) and second.get("ok", false) and first == second
	if ok:
		print("DRIVE3D_TEST_OK")
	else:
		push_error("Lane occupancy, committed signal/maneuver lifecycle or deterministic replay failed: " + str(first))
	quit(0 if ok else 1)
