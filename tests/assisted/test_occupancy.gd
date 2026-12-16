extends SceneTree
const Consumer = preload("res://demos/contracts/consumer.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var graph := Drive3DTrackGraph.new()
	var path := Drive3DTrackPath.new()
	path.id = &"road"
	path.spline = Drive3DSampledSpline.new()
	path.spline.frames = [Transform3D.IDENTITY, Transform3D(Basis.IDENTITY, Vector3(0, 0, -100))]
	graph.paths.append(path)
	var clock := Drive3DSimulationClock.new()
	var traffic := Drive3DLogicalTraffic.new()
	var actors: Array[Drive3DVehicleActor] = []
	for i: int in range(2):
		var backend := Drive3DAssistedDynamics.new()
		backend.graph = graph
		backend.start_path = &"road"
		backend.start_distance_m = 10.0 * float(i)
		backend.traffic = traffic
		backend.cruise_m_s = 10.0 if i == 0 else 2.0
		var actor: Drive3DVehicleActor = clock.spawn(StringName("car%d" % i), Consumer.definition(), backend, null, backend.spawn_pose())
		if actor == null:
			clock.shutdown()
			push_error("Traffic spawn failed")
			quit(1)
			return
		actors.append(actor)
	var ok: bool = true
	for i: int in range(600):
		ok = traffic.prepare(clock.tick() + 1, actors) and ok
		ok = clock.advance() and ok
		ok = ok and actors[1].get_state().path_distance_m - actors[0].get_state().path_distance_m >= 5.999
	ok = ok and actors[0].get_state().path_distance_m > 0.0
	ok = not traffic.prepare(clock.tick(), actors) and ok
	ok = clock.shutdown() and ok
	if ok:
		print("DRIVE3D_TEST_OK")
	else:
		push_error("Logical occupancy regression")
	quit(0 if ok else 1)
