extends SceneTree
const F = preload("res://tests/assisted/fixture.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var graph := Drive3DTrackGraph.new()
	F.line(graph, &"a", Vector3(0, 0, 0), Vector3(0, 0, -20))
	F.line(graph, &"az", Vector3(0, 0, -20), Vector3(0, 0, -30))
	F.line(graph, &"ae", Vector3(0, 0, -30), Vector3(0, 0, -90))
	F.line(graph, &"b", Vector3(10, 0, 0), Vector3(10, 0, -20))
	F.line(graph, &"bz", Vector3(10, 0, -20), Vector3(10, 0, -30))
	F.line(graph, &"be", Vector3(10, 0, -30), Vector3(10, 0, -90))
	F.link(graph, &"a", &"az")
	F.link(graph, &"az", &"ae")
	F.link(graph, &"b", &"bz")
	F.link(graph, &"bz", &"be")
	var traffic := Drive3DLogicalTraffic.new()
	traffic.path_zones = {&"az": &"junction", &"bz": &"junction"}
	traffic.stop_gates = {[&"a", &"az"]: 3}
	traffic.red_gates = {[&"b", &"bz"]: true}
	var clock := Drive3DSimulationClock.new()
	var a_backend: Drive3DAssistedDynamics = F.backend(graph, &"a", 20.0, traffic)
	var b_backend: Drive3DAssistedDynamics = F.backend(graph, &"b", 20.0, traffic)
	var c_backend: Drive3DAssistedDynamics = F.backend(graph, &"ae", 2.0, traffic)
	var a: Drive3DVehicleActor = clock.spawn(&"a", F.definition(), a_backend, null, a_backend.spawn_pose())
	var b: Drive3DVehicleActor = clock.spawn(&"b", F.definition(), b_backend, null, b_backend.spawn_pose())
	var c: Drive3DVehicleActor = clock.spawn(&"leader", F.definition(), c_backend, null, c_backend.spawn_pose())
	if a == null or b == null or c == null:
		clock.shutdown()
		quit(1)
		return
	var actors: Array[Drive3DVehicleActor] = [a, b, c]
	var ok: bool = clock.pause_actor(&"leader", true)
	for i: int in range(10):
		ok = F.tick(clock, traffic, actors) and ok
		ok = ok and a.get_state().path_id == &"a" and b.get_state().path_id == &"b"
	# Downstream occupied; red and dwell both block entry. Remove leader.
	ok = clock.despawn(&"leader") and ok
	actors.pop_back()
	ok = F.tick(clock, traffic, actors) and ok
	ok = ok and a.get_state().path_id == &"az"
	traffic.red_gates[[&"b", &"bz"]] = false
	var saw_rear_hold: bool = false
	var b_entered: bool = false
	for i: int in range(500):
		ok = F.tick(clock, traffic, actors) and ok
		var sa: Drive3DVehicleState = a.get_state()
		var sb: Drive3DVehicleState = b.get_state()
		if sa.path_id == &"az":
			ok = ok and sb.path_id == &"b"
		if sa.path_id == &"ae" and sa.path_distance_m < traffic.rear_clearance_m - 0.001:
			saw_rear_hold = true
			ok = ok and sb.path_id == &"b"
		if sb.path_id == &"bz":
			b_entered = true
			break
	ok = ok and saw_rear_hold and b_entered
	# Reset and verify the full-stop timer without a downstream obstacle.
	ok = clock.reset(&"a", a_backend.spawn_pose()) and ok
	ok = clock.reset(&"b", b_backend.spawn_pose()) and ok
	traffic.red_gates[[&"b", &"bz"]] = true
	for i: int in range(3):
		ok = F.tick(clock, traffic, actors) and ok
		ok = ok and a.get_state().path_id == &"a"
	ok = F.tick(clock, traffic, actors) and ok
	ok = ok and a.get_state().path_id == &"az"
	ok = clock.shutdown() and ok
	if ok:
		print("DRIVE3D_TEST_OK")
	else:
		push_error("Signal, full-stop dwell, downstream occupancy or rear clearance regression")
	quit(0 if ok else 1)
