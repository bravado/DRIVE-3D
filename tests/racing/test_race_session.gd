extends SceneTree

const Fixture = preload("res://tests/racing/fixture.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var clock := Drive3DSimulationClock.new()
	var config := Fixture.config()
	var race := Drive3DRaceSession.new()
	var a := Fixture.ScriptedBackend.new()
	var b := Fixture.ScriptedBackend.new()
	var actor: Drive3DVehicleActor = Fixture.spawn(clock, config, 0, a)
	var other: Drive3DVehicleActor = Fixture.spawn(clock, config, 1, b)
	if actor == null or other == null or not race.prepare(clock, config, [&"car0", &"car1"]) or not race.start():
		push_error("race setup failed")
		quit(1)
		return
	var ok: bool = race.phase() == Drive3DRaceSession.Phase.COUNTDOWN
	ok = race.pause() and ok
	ok = not clock.advance() and race.observe() and race.countdown_remaining_ticks() == 2 and ok
	ok = race.resume() and ok
	for i: int in range(2):
		ok = clock.advance() and race.observe() and ok
	ok = race.phase() == Drive3DRaceSession.Phase.RUNNING and race.elapsed_seconds() == 0.0 and ok
	# High-speed segment crosses all three ordered gates in one commit.
	a.target = Vector3(0, 0, -25)
	b.target = Vector3(1, 0, -25)
	ok = clock.begin_tick() and ok
	ok = not race.observe() and ok
	ok = clock.finish_tick() and race.observe() and ok
	var rows: Array[Dictionary] = race.classification()
	ok = rows[0].actor_id == &"car0" and rows[0].progress == 3 and rows[0].laps == 0 and rows[1].progress == 3 and ok
	ok = race.observe() and race.classification()[0].progress == 3 and ok
	# Return outside all gate widths, then forward to start for lap completion.
	for lap: int in range(2):
		a.target = Vector3(20, 0, -25)
		b.target = Vector3(21, 0, -25)
		ok = clock.advance() and race.observe() and ok
		a.target.z = 5
		b.target.z = 5
		ok = clock.advance() and race.observe() and ok
		a.target.x = 0
		b.target.x = 1
		ok = clock.advance() and race.observe() and ok
		a.target.z = -25 if lap == 0 else -1
		b.target.z = a.target.z
		ok = clock.advance() and race.observe() and ok
	rows = race.classification()
	ok = race.phase() == Drive3DRaceSession.Phase.FINISHED and rows[0].laps == 2 and rows[1].laps == 2 and rows[0].actor_id == &"car0" and rows[0].lap_times.size() == 2 and ok
	ok = rows[0].finish == rows[1].finish and rows[0].last_lap > 0.0 and ok
	ok = race.reset() and clock.reset(&"car0", config.grid_pose(0)) and clock.reset(&"car1", config.grid_pose(1)) and ok
	config.countdown_ticks = 0
	ok = race.prepare(clock, config, [&"car0", &"car1"]) and race.start() and ok
	# Skip first gate by going around it, then cross second; no progress.
	a.target = Vector3(20, 0, 5)
	ok = clock.advance() and race.observe() and ok
	a.target.z = -5
	ok = clock.advance() and race.observe() and ok
	a.target.x = 0
	ok = clock.advance() and race.observe() and ok
	a.target.z = -15
	ok = clock.advance() and race.observe() and ok
	ok = race.classification()[0].progress == 0 and ok
	a.target.z = -5
	ok = clock.advance() and race.observe() and ok
	ok = race.classification()[0].wrong_way and ok
	ok = clock.reset(&"car0", config.grid_pose(0)) and clock.despawn(&"car1") and race.observe() and ok
	ok = race.phase() == Drive3DRaceSession.Phase.FINISHED and race.classification()[0].retired and ok
	ok = clock.shutdown() and ok
	if ok:
		print("DRIVE3D_TEST_OK")
	else:
		push_error("Race lifecycle, order, direction or ties failed")
	quit(0 if ok else 1)
