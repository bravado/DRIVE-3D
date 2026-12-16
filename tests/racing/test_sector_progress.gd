extends SceneTree

const Fixture = preload("res://tests/racing/fixture.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var config := Fixture.config()
	config.countdown_ticks = 0
	var line := Drive3DRacingLine.new()
	line.id = &"first_sector"
	line.spline = Drive3DSampledSpline.new()
	line.spline.frames.append(config.track.checkpoints[0].frame)
	line.spline.frames.append(config.track.checkpoints[1].frame)
	config.track.racing_lines.append(line)
	config.stages[1].progress_line_id = line.id
	config.stages[1].progress_half_width_m = 3.0
	config.stages[1].progress_half_height_m = 1.5
	var clock := Drive3DSimulationClock.new()
	var race := Drive3DRaceSession.new()
	var a := Fixture.ScriptedBackend.new()
	var b := Fixture.ScriptedBackend.new()
	var first: Drive3DVehicleActor = Fixture.spawn(clock, config, 0, a)
	var second: Drive3DVehicleActor = Fixture.spawn(clock, config, 1, b)
	if first == null or second == null or not race.prepare(clock, config, [&"car0", &"car1"]) or not race.start():
		push_error("Sector fixture setup failed")
		quit(1)
		return
	a.target = Vector3(0, 0, -2)
	b.target = Vector3(1, 0, -4)
	var ok: bool = clock.advance() and race.observe()
	var rows: Array[Dictionary] = race.classification()
	ok = rows[0].actor_id == &"car1" and is_equal_approx(float(rows[0].sector_fraction), 0.4) and rows[0].progress == 1 and ok
	b.target.z = -1
	ok = clock.advance() and race.observe() and ok
	rows = race.classification()
	ok = rows[0].actor_id == &"car0" and is_equal_approx(float(rows[1].sector_fraction), 0.1) and bool(rows[1].wrong_way) and ok
	# Same horizontal position on a different deck is not the racing line.
	a.target = Vector3(0, 5, -6)
	ok = clock.advance() and race.observe() and ok
	rows = race.classification()
	ok = rows[0].actor_id == &"car1" and float(rows[1].sector_fraction) == 0.0 and ok
	# Re-entry cannot restore speculative progress within this sector.
	a.target = Vector3(0, 0, -8)
	ok = clock.advance() and race.observe() and ok
	ok = float(race.classification()[1].sector_fraction) == 0.0 and ok
	# Go around gate 1 and cross gate 2 instead. No accepted stage.
	a.target.x = 20
	ok = clock.advance() and race.observe() and ok
	a.target.z = -15
	ok = clock.advance() and race.observe() and ok
	a.target.x = 0
	ok = clock.advance() and race.observe() and ok
	a.target.z = -21
	ok = clock.advance() and race.observe() and ok
	ok = race.classification()[1].progress == 1 and race.classification()[1].laps == 0 and ok
	ok = clock.reset(&"car1", config.grid_pose(1)) and race.observe() and ok
	rows = race.classification()
	ok = rows[1].retired and float(rows[1].sector_fraction) == 0.0 and rows[1].reason == &"vehicle_reset" and ok
	ok = clock.shutdown() and ok
	if ok:
		print("DRIVE3D_TEST_OK")
	else:
		push_error("Sector rank, reverse motion, overpass, shortcut or reset failed")
	quit(0 if ok else 1)
