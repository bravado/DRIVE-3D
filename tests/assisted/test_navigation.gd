extends SceneTree
const Consumer = preload("res://demos/contracts/consumer.gd")

class Driver extends Drive3DDriverController:
	var request: Drive3DDrivingCommand.AssistedRequest = Drive3DDrivingCommand.AssistedRequest.NONE
	func sample(_state: Drive3DVehicleState, _tick: int) -> Drive3DDrivingCommand:
		var command := Drive3DDrivingCommand.new()
		command.assisted_request = request
		request = Drive3DDrivingCommand.AssistedRequest.NONE
		return command
	func release_inputs() -> void:
		request = Drive3DDrivingCommand.AssistedRequest.NONE

func _initialize() -> void:
	call_deferred("_run")

func _path(graph: Drive3DTrackGraph, id: StringName, start: float, end: float) -> void:
	var path := Drive3DTrackPath.new()
	path.id = id
	path.spline = Drive3DSampledSpline.new()
	path.spline.frames = [Transform3D(Basis.IDENTITY, Vector3(0, 0, -start)), Transform3D(Basis.IDENTITY, Vector3(0, 0, -end))]
	graph.paths.append(path)

func _link(graph: Drive3DTrackGraph, a: StringName, b: StringName, direction: StringName) -> void:
	var link := Drive3DNavigationLink.new()
	link.from_id = a
	link.to_id = b
	link.maneuver = direction
	graph.links.append(link)

func _run() -> void:
	# Coincident branch geometry deliberately isolates graph labels from geometry.
	# A real roundabout must author actual curved sampled frames.
	var graph := Drive3DTrackGraph.new()
	_path(graph, &"entry", 0.0, 5.0)
	_path(graph, &"continue", 5.0, 10.0)
	_path(graph, &"exit", 5.0, 10.0)
	_path(graph, &"detour", 10.0, 15.0)
	_path(graph, &"goal", 10.0, 15.0)
	_path(graph, &"end", 15.0, 20.0)
	_link(graph, &"entry", &"continue", &"continue_roundabout")
	_link(graph, &"entry", &"exit", &"exit_roundabout")
	_link(graph, &"continue", &"goal", &"straight")
	_link(graph, &"exit", &"detour", &"straight")
	_link(graph, &"detour", &"end", &"straight")
	_link(graph, &"goal", &"end", &"straight")
	var backend := Drive3DAssistedDynamics.new()
	backend.graph = graph
	backend.start_path = &"entry"
	backend.start_distance_m = 4.9
	backend.destination = &"end"
	backend.track_pose = Transform3D(Basis(Vector3.FORWARD, PI * 0.5), Vector3(3, 8, 5))
	var driver := Driver.new()
	var clock := Drive3DSimulationClock.new()
	var actor: Drive3DVehicleActor = clock.spawn(&"car", Consumer.definition(), backend, driver, backend.spawn_pose())
	if actor == null:
		push_error("Navigation fixture spawn failed")
		quit(1)
		return
	var ok: bool = backend.route_from(actor.get_state())[1] == &"continue"
	driver.request = Drive3DDrivingCommand.AssistedRequest.RIGHT
	for i: int in range(30):
		ok = clock.advance() and ok
	var state: Drive3DVehicleState = actor.get_state()
	ok = ok and state.path_id == &"exit"
	var route: Array[StringName] = backend.route_from(state)
	ok = ok and route.size() == 3 and route[0] == &"exit" and route[1] == &"detour"
	ok = ok and state.pose.is_equal_approx(backend.track_pose * graph.sample(state.path_id, state.path_distance_m).pose)
	ok = ok and clock.reset(&"car", backend.spawn_pose())
	driver.request = Drive3DDrivingCommand.AssistedRequest.LEFT
	for i: int in range(30):
		ok = clock.advance() and ok
	ok = ok and actor.get_state().path_id == &"entry" and actor.get_state().speed_m_s() == 0.0
	driver.request = Drive3DDrivingCommand.AssistedRequest.STRAIGHT
	for i: int in range(30):
		ok = clock.advance() and ok
	ok = ok and actor.get_state().path_id == &"continue"
	ok = clock.shutdown() and ok
	if ok:
		print("DRIVE3D_TEST_OK")
	else:
		push_error("Navigation labels, override or reroute regression")
	quit(0 if ok else 1)
