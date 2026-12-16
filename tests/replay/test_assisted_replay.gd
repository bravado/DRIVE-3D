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

func _backend(graph: Drive3DTrackGraph, traffic: Drive3DLogicalTraffic) -> Drive3DAssistedDynamics:
	var backend: Drive3DAssistedDynamics = F.backend(graph, &"origin", 0.0, traffic)
	backend.lane_adjacency = {[&"origin", &"left"]: &"neighbor"}
	return backend

func _run() -> void:
	var graph := Drive3DTrackGraph.new()
	F.line(graph, &"origin", Vector3.ZERO, Vector3(0, 0, -60))
	F.line(graph, &"neighbor", Vector3(-4, 0, 0), Vector3(-4, 0, -60))
	F.line(graph, &"exit", Vector3(-4, 0, -60), Vector3(-4, 0, -120))
	F.link(graph, &"neighbor", &"exit")
	var traffic := Drive3DLogicalTraffic.new()
	var backend: Drive3DAssistedDynamics = _backend(graph, traffic)
	var clock := Drive3DSimulationClock.new()
	var input := Drive3DInputController.new()
	var controller := Drive3DReplayController.new()
	controller.backend_kind = Drive3DBackendCapabilities.Kind.ASSISTED
	controller.source = input
	var actor: Drive3DVehicleActor = clock.spawn(&"player", F.definition(), backend, controller, backend.spawn_pose())
	if actor == null:
		quit(1)
		return
	var ruleset: String = Codec.signature("static-lane-test")
	var recorder := Drive3DReplayRecording.new()
	check(recorder.start("logical", 42, Verifier.track_signature(graph), {"player": Verifier.binding(actor, controller, backend, traffic, ruleset)}), "Assisted recording start")
	check(recorder.capture(0, {"player": actor.drain_events()}), "Assisted initial capture")
	input.request_assisted_intent(Drive3DAssistedIntent.Kind.INDICATOR_LEFT)
	input.request_assisted_intent(Drive3DAssistedIntent.Kind.LANE_LEFT)
	var actors: Array[Drive3DVehicleActor] = [actor]
	var kinds: Dictionary = {}
	for i: int in range(240):
		var operations: Array = []
		match i:
			10:
				operations = [["pause_clock", true], ["pause_clock", false]]
			11:
				operations = [["red_gate", "neighbor", "exit", true]]
			12:
				operations = [["red_gate", "neighbor", "exit", false]]
			20:
				operations = [["pause_actor", "player", true]]
			22:
				operations = [["pause_actor", "player", false]]
		for operation: Array in operations:
			check(Verifier.apply_operation(operation, clock, graph, traffic, {"player": backend}), "Apply logical host operation " + str(operation))
		check(F.tick(clock, traffic, actors), "Logical tick %d" % i)
		var events: Array[Drive3DVehicleEvent] = actor.drain_events()
		for event: Drive3DVehicleEvent in events:
			kinds[int(event.kind)] = true
		check(recorder.capture(clock.tick(), {"player": events}, operations), "Logical capture %d: %s" % [i, recorder.error])
		if actor.get_state().path_id == &"neighbor":
			break
	check(actor.get_state().path_id == &"neighbor", "Completed lane change")
	for kind: int in [12, 13, 14, 15]:
		check(kinds.has(kind), "Observed logical event kind %d" % kind)
	var reset_ops: Array = [["reset", "player"]]
	check(Verifier.apply_operation(reset_ops[0], clock, graph, traffic, {"player": backend}), "Reset logical actor")
	check(F.tick(clock, traffic, actors), "Logical tick after reset")
	check(recorder.capture(clock.tick(), {"player": actor.drain_events()}, reset_ops), "Capture reset operation")
	recorder.stop()
	var doc: Dictionary = recorder.document()
	var manifest: Dictionary = recorder.compatibility()
	var defs: Dictionary = recorder.definitions()
	check(doc.frames[1].actors.player.command[6] == [7, 5], "Ordered intent wire data")
	var raw: String = Archive.encode(doc, manifest, defs)
	var decoded: Dictionary = Archive.decode(raw, manifest, defs)
	check(decoded.ok and Codec.equal_data(decoded.get("document", {}).get("frames", []), doc.frames), "Logical full archive round-trip: " + str(decoded.get("error", "")))
	var fresh := Drive3DLogicalTraffic.new()
	check(Verifier.verify(doc, defs, graph, fresh, {"player": _backend(graph, fresh)}, 42, ruleset), "Real deterministic logical reproduction")
	if decoded.ok:
		fresh = Drive3DLogicalTraffic.new()
		check(Verifier.verify(decoded.document, defs, graph, fresh, {"player": _backend(graph, fresh)}, 42, ruleset), "Deterministic reproduction of decoded wire data")
	var numbers: Array = [0.007, 0.000000000000000123, -0.12345678901234567, "~d3f:not-a-number", "~d3s:hello"]
	var errors: Array = []
	check(Codec.equal_data(Codec.unwire_data(JSON.parse_string(JSON.stringify(Codec.wire_data(numbers))), errors), numbers) and errors.is_empty(), "Exact binary64 and escaped string round trip")
	for malformed: Variant in ["~d3f:bad", "~d3f:000000000000f07f", "~d3s:unescaped", 0.125]:
		errors.clear()
		Codec.unwire_data(malformed, errors)
		check(not errors.is_empty(), "Reject malformed/nonfinite/raw fractional wire value: " + str(malformed))
	fresh = Drive3DLogicalTraffic.new()
	fresh.minimum_center_gap_m = 7.0
	check(not Verifier.verify(doc, defs, graph, fresh, {"player": _backend(graph, fresh)}, 42, ruleset), "Reject different traffic configuration")
	fresh = Drive3DLogicalTraffic.new()
	check(not Verifier.verify(doc, defs, graph, fresh, {"player": _backend(graph, fresh)}, 43, ruleset), "Reject different seed")
	fresh = Drive3DLogicalTraffic.new()
	check(not Verifier.verify(doc, defs, graph, fresh, {"player": _backend(graph, fresh)}, 42, Codec.signature("wrong")), "Reject different ruleset")
	var tampered: Dictionary = doc.duplicate(true)
	tampered.frames[21].operations.clear()
	fresh = Drive3DLogicalTraffic.new()
	check(not Verifier.verify(tampered, defs, graph, fresh, {"player": _backend(graph, fresh)}, 42, ruleset), "Reject missing lifecycle operation")
	for invalid: Variant in [["reset", ""], ["pause_actor", "player", 1], ["red_gate", "neighbor", "exit", null], ["pause_clock", "yes"], ["unknown"]]:
		check(not Codec.valid_operation(invalid), "Reject malformed operation " + str(invalid))
	var row: Array = doc.frames[1].actors.player.command.duplicate(true)
	for invalid: Variant in [null, [0], [10], [1.5], ["1"], range(65)]:
		row[6] = invalid
		check(not Codec.valid_command(row), "Reject invalid ordered intents: " + str(invalid))
	for kind: int in [12, 13, 14, 15]:
		var event := Drive3DVehicleEvent.new()
		event.kind = kind as Drive3DVehicleEvent.Kind
		event.actor_id = &"player"
		event.subject_id = &"neighbor"
		event.tick = 10
		event.sequence = 1
		event.from_path_id = &"origin"
		event.to_path_id = &"neighbor"
		event.maneuver = &"lane_left"
		event.indicator = &"left"
		event.indicator_since_tick = 2
		event.offset_s = 0.007
		var encoded: Array = Codec.event(event)
		var restored: Drive3DVehicleEvent = Codec.read_event(encoded)
		check(restored != null and Codec.event(restored) == encoded, "Logical payload round-trip kind %d" % kind)
		for pair: Array in [[10, ""], [11, null], [12, "unknown"], [13, "hazard"], [14, 11], [14, -1], [15, -0.1], [15, INF], [15, 1.0]]:
			var bad: Array = encoded.duplicate(true)
			bad[pair[0]] = pair[1]
			check(not Codec.valid_event(bad), "Reject malformed logical field %s" % str(pair))
		check(not Codec.valid_event(encoded, 1), "Legacy schema cannot carry logical event")
	check(clock.shutdown(), "Logical shutdown")
	if failures == 0:
		print("DRIVE3D_TEST_OK")
	quit(0 if failures == 0 else 1)
