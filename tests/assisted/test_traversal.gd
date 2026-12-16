extends SceneTree
const Consumer = preload("res://demos/contracts/consumer.gd")

class Driver extends Drive3DDriverController:
	var command := Drive3DDrivingCommand.new()
	func sample(_state: Drive3DVehicleState, _tick: int) -> Drive3DDrivingCommand:
		var result: Drive3DDrivingCommand = command.normalized()
		command.assisted_request = Drive3DDrivingCommand.AssistedRequest.NONE
		return result
	func release_inputs() -> void:
		command = Drive3DDrivingCommand.new()

func _initialize() -> void:
	call_deferred("_run")

func _graph() -> Drive3DTrackGraph:
	var graph := Drive3DTrackGraph.new()
	for i: int in range(3):
		var path := Drive3DTrackPath.new()
		path.id = StringName("p%d" % i)
		path.spline = Drive3DSampledSpline.new()
		path.spline.frames = [Transform3D(Basis.IDENTITY, Vector3(0, 0, -float(i) * 5.0)), Transform3D(Basis.IDENTITY, Vector3(0, 0, -float(i + 1) * 5.0))]
		graph.paths.append(path)
		if i > 0:
			var link := Drive3DNavigationLink.new()
			link.from_id = StringName("p%d" % (i - 1))
			link.to_id = path.id
			graph.links.append(link)
	return graph

func _run() -> void:
	var clock := Drive3DSimulationClock.new()
	var backend := Drive3DAssistedDynamics.new()
	backend.graph = _graph()
	backend.start_path = &"p0"
	backend.destination = &"p2"
	var driver := Driver.new()
	var actor: Drive3DVehicleActor = clock.spawn(&"car", Consumer.definition(), backend, driver, backend.spawn_pose())
	if actor == null:
		push_error("Assisted spawn failed")
		quit(1)
		return
	var ok: bool = actor.get_capabilities().features == Drive3DBackendCapabilities.Feature.GRAPH_POSITION
	for i: int in range(120):
		ok = clock.advance() and ok
	# From rest, 3 m/s² for 2 s = 6 m, preserving the 1 m overshoot.
	var state: Drive3DVehicleState = actor.get_state()
	ok = ok and state.path_id == &"p1" and absf(state.path_distance_m - 1.0) < 0.001
	ok = ok and absf(state.speed_m_s() - 6.0) < 0.001 and not state.grounded
	driver.command.throttle = 1.0
	driver.command.brake = 1.0
	for i: int in range(60):
		ok = clock.advance() and ok
	ok = ok and actor.get_state().speed_m_s() == 0.0
	var held: Transform3D = actor.get_state().pose
	ok = clock.advance() and ok
	ok = ok and actor.get_state().pose.is_equal_approx(held)
	driver.command.brake = 0.0
	ok = clock.advance() and ok
	ok = ok and actor.get_state().speed_m_s() > 0.0
	ok = clock.reset(&"car", backend.spawn_pose()) and ok
	ok = ok and actor.get_state().generation == 1 and actor.get_state().path_id == &"p0"
	for i: int in range(120):
		ok = clock.advance() and ok
	ok = ok and actor.get_state().pose.is_equal_approx(state.pose)
	ok = clock.shutdown() and ok
	if ok:
		print("DRIVE3D_TEST_OK")
	else:
		push_error("Assisted traversal/braking/replay regression")
	quit(0 if ok else 1)
