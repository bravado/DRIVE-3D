extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var scene: PackedScene = load("res://demos/replay_lab/main.tscn") as PackedScene
	var lab: Node3D = scene.instantiate() as Node3D
	root.add_child(lab)
	var host: Drive3DPhysicsHost = lab.get("host")
	var actor: Drive3DVehicleActor = lab.get("actor")
	var keyboard: Drive3DKeyboardController = lab.get("keyboard")
	var player: Drive3DReplayPlayer = lab.get("player")
	var recorder: Drive3DReplayRecording = lab.get("recorder")
	if host == null or actor == null or keyboard == null or player == null or recorder == null:
		push_error("Replay Lab initialization")
		quit(1)
		return
	lab.call("request_action", "record")
	await host.tick_boundary
	var key := InputEventKey.new()
	key.physical_keycode = KEY_W
	key.pressed = true
	keyboard.handle_event(key)
	for i: int in range(80):
		await host.tick_boundary
	key.pressed = false
	keyboard.handle_event(key)
	lab.call("request_action", "record")
	await host.tick_boundary
	var ok: bool = not actor.is_faulted() and player.frame_count() >= 80
	var doc: Dictionary = lab.get("document")
	if doc.is_empty() or not player.seek(float(player.frame_count() - 1)):
		push_error("Replay Lab failed to record: " + recorder.error)
		quit(1)
		return
	var final_state: Drive3DVehicleState = player.snapshot("coupe", false)
	var diagnostic: Dictionary = player.diagnostic("coupe")
	ok = ok and final_state != null and final_state.pose.origin.z < 19.5 and final_state.engine_rpm > 0.0
	ok = ok and diagnostic.has("effective_throttle") and diagnostic.has("automatic") and not diagnostic.automatic
	ok = ok and final_state.wheels.size() == 4 and absf(final_state.wheels[2].angular_speed_rad_s) > 0.0
	lab.call("request_action", "replay")
	await host.tick_boundary
	var tick: int = host.clock.tick()
	for i: int in range(6):
		await host.tick_boundary
	ok = ok and host.clock.is_paused() and host.clock.tick() == tick
	player.pause()
	player.seek(30)
	lab.call("_select_camera", 2)
	await process_frame
	await process_frame
	var camera: Drive3DVehicleCamera = lab.get("camera")
	var telemetry: Drive3DTelemetryPanel = lab.get("telemetry")
	ok = ok and camera.current and camera.global_position.is_finite() and telemetry.text.contains("Wheel rad/s")
	lab.call("request_action", "ghost")
	await host.tick_boundary
	for i: int in range(6):
		await host.tick_boundary
	var ghost: Drive3DReplayGhost = lab.get("ghost")
	ok = ok and not host.clock.is_paused() and host.clock.tick() > tick and ghost.visible
	ok = ok and ghost.find_children("*", "CollisionObject3D", true, false).is_empty()
	ok = host.shutdown() and ok
	if ok:
		print("DRIVE3D_TEST_OK")
	else:
		push_error("Replay Lab record/playback/ghost regression failed")
	quit(0 if ok else 1)
