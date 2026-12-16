extends SceneTree
const Fixture = preload("res://tests/racing/fixture.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var clock := Drive3DSimulationClock.new()
	var config := Fixture.config()
	config.countdown_ticks = 0
	config.lap_count = 1
	config.time_trial = true
	config.initial_time_seconds = 0.04
	config.stages[1].extension_seconds = 1.0
	# An alternative branch gate, explicitly in stage 1.
	var alternate := Drive3DTrackCheckpoint.new()
	alternate.id = &"branch"
	alternate.frame.origin = Vector3(15, 0, -10)
	config.track.checkpoints.append(alternate)
	config.stages[1].checkpoint_ids.append(alternate.id)
	var backend := Fixture.ScriptedBackend.new()
	var actor: Drive3DVehicleActor = Fixture.spawn(clock, config, 0, backend)
	var race := Drive3DRaceSession.new()
	if actor == null or not race.prepare(clock, config, [&"car0"]) or not race.start():
		push_error("trial setup failed")
		quit(1)
		return
	var ok: bool = true
	# First gate and ordinary stage grant enough time for completion.
	for target: Vector3 in [Vector3(0,0,-25), Vector3(20,0,-25), Vector3(20,0,5), Vector3(0,0,5), Vector3(0,0,-1)]:
		backend.target = target
		ok = clock.advance() and race.observe() and ok
	var best: float = race.personal_best_seconds(&"car0")
	ok = best > 0.04 and race.phase() == Drive3DRaceSession.Phase.FINISHED and ok
	ok = race.reset() and clock.reset(&"car0", config.grid_pose(0)) and race.prepare(clock, config, [&"car0"]) and race.start() and ok
	for i: int in range(3):
		ok = clock.advance() and race.observe() and ok
	ok = race.phase() == Drive3DRaceSession.Phase.FINISHED and race.classification()[0].reason == &"timeout" and race.personal_best_seconds(&"car0") == best and ok
	ok = clock.shutdown() and ok
	if ok:
		print("DRIVE3D_TEST_OK")
	else:
		push_error("Arcade deadline or trial record failed")
	quit(0 if ok else 1)
