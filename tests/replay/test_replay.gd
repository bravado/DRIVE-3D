extends SceneTree

const Fixture = preload("res://tests/contracts/fixture.gd")
const Codec = preload("res://addons/drive3d/replay/replay_codec.gd")
const Archive = preload("res://addons/drive3d/replay/replay_archive.gd")

var failures: int = 0

func _initialize() -> void:
	call_deferred("_run")

func check(value: bool, message: String) -> void:
	if not value:
		failures += 1
		push_error(message)

func _bindings(actor: Drive3DVehicleActor, controller: Drive3DReplayController) -> Dictionary:
	var signature: String = Codec.signature("fixture")
	return {"actor": actor, "controller": controller, "drivetrain": signature, "backend": signature, "ruleset": signature, "configuration": signature}

func collision_free(node: Node) -> bool:
	if node is CollisionObject3D or node is CollisionShape3D or node is CollisionPolygon3D:
		return false
	for child: Node in node.get_children(true):
		if not collision_free(child):
			return false
	return true

func _run() -> void:
	var clock := Drive3DSimulationClock.new()
	var a_backend := Fixture.OtherBackend.new()
	a_backend.physical = true
	var b_backend := Fixture.OtherBackend.new()
	b_backend.physical = true
	var a_controller := Drive3DReplayController.new()
	var b_controller := Drive3DReplayController.new()
	var source := Fixture.Driver.new()
	a_controller.source = source
	var a: Drive3DVehicleActor = clock.spawn(&"alpha", Fixture.definition(), a_backend, a_controller)
	var b: Drive3DVehicleActor = clock.spawn(&"beta", Fixture.definition(), b_backend, b_controller, Transform3D(Basis.IDENTITY, Vector3(5, 0, 0)))
	if a == null or b == null:
		push_error("Replay fixture spawn failed")
		quit(1)
		return
	var recorder := Drive3DReplayRecording.new()
	check(recorder.start("session-1", 9223372036854775807, Codec.signature("track"), {"alpha": _bindings(a, a_controller), "beta": _bindings(b, b_controller)}, {"purpose": "test"}), "Start recording")
	check(recorder.capture(0, {"alpha": a.drain_events(), "beta": b.drain_events()}), "Initial frame")
	source.command.throttle = 0.8
	source.command.gear_request = Drive3DDrivingCommand.GearRequest.SHIFT_UP
	source.command.assisted_request = Drive3DDrivingCommand.AssistedRequest.LEFT
	source.command.assisted_intents.append(Drive3DAssistedIntent.new(Drive3DAssistedIntent.Kind.INDICATOR_RIGHT))
	check(clock.advance(), "Step 1")
	check(Codec.equal_data(a_controller.command_at(&"alpha", 1), Codec.command(a_backend.seen)), "Recorded physical command equals authoritative backend dispatch")
	var mock_controller := Drive3DReplayController.new()
	mock_controller.backend_kind = Drive3DBackendCapabilities.Kind.MOCK
	var mock_source := Fixture.Driver.new()
	mock_source.command.assisted_request = Drive3DDrivingCommand.AssistedRequest.LEFT
	mock_source.command.assisted_intents.append(Drive3DAssistedIntent.new(Drive3DAssistedIntent.Kind.CANCEL))
	mock_controller.source = mock_source
	var mock_command: Drive3DDrivingCommand = mock_controller.sample(a.get_state(), 1)
	check(mock_command.assisted_request == 0 and mock_command.assisted_intents.is_empty() and mock_controller.command_at(&"alpha", 1)[6].is_empty(), "Mock decorator strips both assisted command fields")
	check(clock.publish_checkpoint(&"alpha", &"finish", 1), "Checkpoint event")
	check(recorder.capture(1, {"alpha": a.drain_events(), "beta": b.drain_events()}), "First committed frame")
	var expected_a: Dictionary = Codec.state(a.get_state())
	check(clock.reset(&"alpha", Transform3D(Basis.IDENTITY, Vector3(100, 0, 0))), "Reset at boundary")
	check(clock.pause_actor(&"beta", true), "Pause participant")
	check(clock.advance(), "Step 2")
	check(recorder.capture(2, {"alpha": a.drain_events(), "beta": b.drain_events()}), "Reset discontinuity frame")
	check(clock.advance(), "Step 3")
	check(recorder.capture(3, {"alpha": a.drain_events(), "beta": b.drain_events()}), "Paused participant frame")
	recorder.stop()
	var doc: Dictionary = recorder.document()
	var manifest: Dictionary = recorder.compatibility()
	var defs: Dictionary = recorder.definitions()
	check(source.calls == 3, "Exactly one controller sample per active tick")
	check(doc.frames.size() == 4, "Four complete frames")
	if doc.frames.size() != 4:
		push_error(recorder.error)
		quit(1)
		return
	check(doc.frames[1].actors.alpha.state == expected_a, "Committed snapshot fidelity")
	check(doc.frames[1].actors.alpha.command == [0.8, 0.0, 0.0, 0.0, 4, 0, []], "Normalized effective command and physical intent stripping")
	check(doc.frames[2].actors.beta.command == null and doc.frames[2].actors.beta.state.tick == 1, "Paused participant retains committed tick")
	check(doc.frames[1].actors.alpha.events.back()[0] == Drive3DVehicleEvent.Kind.CHECKPOINT, "Typed checkpoint")
	var raw: String = Archive.encode(doc, manifest, defs)
	check(not raw.is_empty(), "Encode replay")
	var restored: Dictionary = Archive.decode(raw, manifest, defs)
	check(restored.ok, "Decode replay: " + str(restored.get("error", "")))
	var player := Drive3DReplayPlayer.new()
	check(player.load_document(doc, manifest, defs), "Load playback")
	check(player.participant_ids().size() == 2, "Two participants")
	check(player.seek(0.5), "Fractional seek")
	var state: Drive3DVehicleState = player.snapshot("alpha")
	check(state != null and is_equal_approx(state.pose.origin.z, -0.5), "Authoritative pose interpolation")
	check(player.seek(1.5), "Seek across reset")
	state = player.snapshot("alpha")
	check(state != null and state.pose.origin.x == 0.0 and state.generation == 0, "No interpolation through reset")
	player.step()
	state = player.snapshot("alpha")
	check(state != null and state.generation == 1 and state.pose.origin.x == 100.0, "Single frame step")
	check(player.snapshot("beta").tick == 1, "Paused telemetry")
	player.restart()
	check(player.set_speed(2.0), "Set playback speed")
	player.play()
	player.advance(1.0 / 60.0)
	check(is_equal_approx(player.cursor(), 2.0), "Variable speed")
	player.pause()
	player.advance(1.0)
	check(is_equal_approx(player.cursor(), 2.0), "Pause timeline")
	check(not player.seek(NAN) and not player.set_speed(INF), "Nonfinite playback controls")
	var ghost := Drive3DReplayGhost.new()
	root.add_child(ghost)
	check(ghost.configure(defs.alpha), "Configure ghost")
	var before: int = clock.tick()
	ghost.present(player.snapshot("alpha"))
	check(collision_free(ghost), "Ghost has no physics body")
	check(clock.tick() == before and clock.get_actor(&"ghost") == null, "Ghost does not touch live clock")
	ghost.queue_free()
	var bad: Dictionary = doc.duplicate(true)
	bad.version = 999
	check(not Archive.validate(bad, manifest, defs).ok, "Unsupported version")
	bad = doc.duplicate(true)
	bad.compatibility.track = Codec.signature("other")
	check(not Archive.validate(bad, manifest, defs).ok, "Track signature mismatch")
	bad = doc.duplicate(true)
	bad.compatibility.participants.alpha.drivetrain = Codec.signature("other")
	check(not Archive.validate(bad, manifest, defs).ok, "Drivetrain signature mismatch")
	bad = doc.duplicate(true)
	bad.frames[1].actors.alpha.state.pose[3][0] = INF
	check(not Archive.validate(bad, manifest, defs).ok, "Nonfinite snapshot")
	bad = doc.duplicate(true)
	bad.frames[1].actors.alpha.events.append(bad.frames[1].actors.alpha.events.back())
	check(not Archive.validate(bad, manifest, defs).ok, "Duplicate event identity")
	bad = doc.duplicate(true)
	bad.frames[1].actors.alpha.command = null
	check(not Archive.validate(bad, manifest, defs).ok, "Missing command")
	bad = doc.duplicate(true)
	bad.frames[1].actors.alpha.state["resource_path"] = "res://evil.gd"
	check(not Archive.validate(bad, manifest, defs).ok, "Reject arbitrary resource field")
	bad = doc.duplicate(true)
	bad.frames.resize(Codec.MAX_TICKS + 1)
	check(not Archive.validate(bad, manifest, defs).ok, "Tick limit")
	check(not Archive.decode("x".repeat(Codec.MAX_BYTES + 1), manifest, defs).ok, "Byte limit")
	check(not Archive.decode("{bad", manifest, defs).ok, "Malformed JSON")
	check(not Archive.decode("[".repeat(30) + "]".repeat(30), manifest, defs).ok, "Depth limit")
	check(not Archive.decode(raw + "broken", manifest, defs).ok, "Malformed envelope")
	check(not Archive.verify_assisted(doc, manifest, defs, func(_input: Dictionary) -> Array: return []), "Never claim physical determinism")
	var legacy: Dictionary = doc.duplicate(true)
	legacy.version = 1
	for frame: Dictionary in legacy.frames:
		frame.erase("operations")
		for entry: Dictionary in frame.actors.values():
			if entry.command != null:
				entry.command.resize(6)
			for row: Array in entry.events:
				row.resize(10)
	check(Archive.validate(legacy, manifest, defs).ok, "Explicit schema 1 compatibility")
	legacy.version = 2
	check(not Archive.validate(legacy, manifest, defs).ok, "Reject mislabeled legacy rows")
	var path: String = "user://d3-replay-test-%d.json" % Time.get_ticks_usec()
	check(Archive.save_local(path, raw, manifest, defs) == OK, "Atomic save")
	check(Archive.load_local(path, manifest, defs).ok, "Load persisted replay")
	check(Archive.save_local(path, "broken", manifest, defs) != OK and Archive.load_local(path, manifest, defs).ok, "Invalid save preserves prior file")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	check(clock.shutdown(), "Shutdown")
	if failures == 0:
		print("DRIVE3D_TEST_OK")
	quit(0 if failures == 0 else 1)
