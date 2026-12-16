extends SceneTree
const F = preload("res://tests/assisted/fixture.gd")
const Codec = preload("res://addons/drive3d/replay/replay_codec.gd")
const Archive = preload("res://addons/drive3d/replay/replay_archive.gd")
const Verifier = preload("res://addons/drive3d/replay/replay_assisted_verifier.gd")

var failures: int = 0
func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)

func _traffic() -> Drive3DLogicalTraffic:
	var traffic := Drive3DLogicalTraffic.new()
	traffic.path_zones = {&"az": &"junction", &"bz": &"junction"}
	traffic.stop_gates = {[&"a", &"az"]: 3}
	traffic.red_gates = {[&"b", &"bz"]: true}
	return traffic

func _backends(graph: Drive3DTrackGraph, traffic: Drive3DLogicalTraffic) -> Dictionary:
	return {"a": F.backend(graph, &"a", 20.0, traffic), "b": F.backend(graph, &"b", 20.0, traffic)}

func _run() -> void:
	var graph := Drive3DTrackGraph.new()
	for row: Array in [[&"a", &"az", &"ae", 0.0], [&"b", &"bz", &"be", 10.0]]:
		var x: float = row[3]
		F.line(graph, row[0], Vector3(x, 0, 0), Vector3(x, 0, -20))
		F.line(graph, row[1], Vector3(x, 0, -20), Vector3(x, 0, -30))
		F.line(graph, row[2], Vector3(x, 0, -30), Vector3(x, 0, -90))
		F.link(graph, row[0], row[1])
		F.link(graph, row[1], row[2])
	var traffic: Drive3DLogicalTraffic = _traffic()
	var backends: Dictionary = _backends(graph, traffic)
	var clock := Drive3DSimulationClock.new()
	var actors: Array[Drive3DVehicleActor] = []
	var bindings: Dictionary = {}
	var ruleset: String = Codec.signature("shared-zone-dwell-rear-clearance")
	for id: String in ["a", "b"]:
		var backend: Drive3DAssistedDynamics = backends[id]
		var controller := Drive3DReplayController.new()
		controller.backend_kind = Drive3DBackendCapabilities.Kind.ASSISTED
		var actor: Drive3DVehicleActor = clock.spawn(StringName(id), F.definition(), backend, controller, backend.spawn_pose())
		if actor == null:
			quit(1)
			return
		actors.append(actor)
		bindings[id] = Verifier.binding(actor, controller, backend, traffic, ruleset)
	var recorder := Drive3DReplayRecording.new()
	check(recorder.start("shared-traffic", 73, Verifier.track_signature(graph), bindings), "Start shared traffic recording")
	check(recorder.capture(0, {"a": actors[0].drain_events(), "b": actors[1].drain_events()}), "Initial shared traffic frame")
	var saw_rear_hold: bool = false
	var saw_b_enter: bool = false
	for i: int in range(320):
		var operations: Array = []
		if i == 10:
			operations = [["red_gate", "b", "bz", false]]
			check(Verifier.apply_operation(operations[0], clock, graph, traffic, backends), "Switch real red gate to green")
		if not F.tick(clock, traffic, actors):
			check(false, "Shared traffic advance at %d" % i)
			break
		if not recorder.capture(clock.tick(), {"a": actors[0].drain_events(), "b": actors[1].drain_events()}, operations):
			check(false, "Shared traffic capture: " + recorder.error)
			break
		var sa: Drive3DVehicleState = actors[0].get_state()
		var sb: Drive3DVehicleState = actors[1].get_state()
		if i < 3:
			check(sa.path_id == &"a", "Stop dwell must hold a")
		if i < 10 or sa.path_id == &"az":
			check(sb.path_id == &"b", "Red or occupied zone must hold b")
		if sa.path_id == &"ae" and sa.path_distance_m < traffic.rear_clearance_m - 0.001:
			saw_rear_hold = true
			check(sb.path_id == &"b", "Rear clearance must hold b")
		if sb.path_id == &"bz":
			saw_b_enter = true
			break
	check(saw_rear_hold and saw_b_enter, "Expected rear reservation and eventual green admission")
	recorder.stop()
	var doc: Dictionary = recorder.document()
	var defs: Dictionary = recorder.definitions()
	var raw: String = Archive.encode(doc, recorder.compatibility(), defs)
	var decoded: Dictionary = Archive.decode(raw, recorder.compatibility(), defs)
	check(decoded.ok, "Shared traffic archive: " + str(decoded.get("error", "")))
	if decoded.ok:
		var fresh: Drive3DLogicalTraffic = _traffic()
		check(Verifier.verify(decoded.document, defs, graph, fresh, _backends(graph, fresh), 73, ruleset), "Exact multi-actor logical replay with real dwell and zone reservations")
		var tampered: Dictionary = decoded.document.duplicate(true)
		tampered.frames[11].operations.clear()
		fresh = _traffic()
		check(not Verifier.verify(tampered, defs, graph, fresh, _backends(graph, fresh), 73, ruleset), "Reject missing red-gate operation")
		graph.paths[0].width_m += 0.25
		fresh = _traffic()
		check(not Verifier.verify(decoded.document, defs, graph, fresh, _backends(graph, fresh), 73, ruleset), "Reject changed authored graph")
	check(clock.shutdown(), "Shared traffic shutdown")
	if failures == 0:
		print("DRIVE3D_TEST_OK")
	quit(0 if failures == 0 else 1)
