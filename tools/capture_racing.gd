extends SceneTree
## Drives the actual rendered Racing Lab through its public input adapters.
## The test-only pursuit controller below sends joypad events; it never
## writes a chassis pose, backend state, race ledger, or simulation clock.

const Lab = preload("res://demos/racing_lab/main.tscn")
const Car = preload("res://demos/driving_lab/lab_car.gd")

func _initialize() -> void:
	call_deferred("_run")

func frames(count: int) -> void:
	for n: int in range(count):
		await process_frame

func check(label: String, condition: bool, observed: Variant) -> bool:
	print("D3-09 ASSERT ", "PASS" if condition else "FAIL", " ", label, " observed=", observed)
	return condition

func capture(name: String) -> bool:
	await frames(4)
	await RenderingServer.frame_post_draw
	var image: Image = root.get_texture().get_image()
	if image == null or image.is_empty():
		return check(name + " image exists", false, "empty image")
	var colors: Dictionary = {}
	var nonblack: int = 0
	var sampled: int = 0
	# Sample the right-hand scene, away from the dashboard. The image
	# must contain scene colors, not merely a nonempty texture or HUD.
	for y: int in range(image.get_height() / 5, image.get_height() * 9 / 10, 12):
		for x: int in range(image.get_width() * 2 / 5, image.get_width(), 12):
			var c: Color = image.get_pixel(x, y)
			colors[Vector3i(int(c.r * 15), int(c.g * 15), int(c.b * 15))] = true
			if c.r + c.g + c.b > 0.12:
				nonblack += 1
			sampled += 1
	var saved: bool = image.save_png(ProjectSettings.globalize_path("res://build/evidence/" + name + ".png")) == OK
	print("D3-09 GRAPHICAL ", name, " size=", image.get_size(), " colors=", colors.size(), " visible=", nonblack, "/", sampled)
	var ok: bool = check(name + " PNG saved", saved, saved)
	ok = check(name + " scene color diversity >= 6", colors.size() >= 6, colors.size()) and ok
	ok = check(name + " scene samples > 0", sampled > 0, sampled) and ok
	ok = check(name + " visible fraction > 0.65", nonblack > sampled * 0.65, [nonblack, sampled]) and ok
	return ok

func key(code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.pressed = down
	root.push_input(event, true)

func axis(which: JoyAxis, value: float) -> void:
	var event := InputEventJoypadMotion.new()
	event.device = 0
	event.axis = which
	event.axis_value = value
	root.push_input(event, true)

func finger(index: int, point: Vector2, down: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.position = point * root.get_visible_rect().size
	event.pressed = down
	root.push_input(event, true)

func click(button: Button) -> bool:
	# Container layout is deferred when settings/HUD text changes. Resolve
	# the final button rect before injecting an actual mouse event.
	await frames(4)
	var pressed: Array[bool] = [false]
	var on_pressed := func() -> void: pressed[0] = true
	button.pressed.connect(on_pressed)
	var point: Vector2 = button.get_global_transform_with_canvas() * (button.size * 0.5)
	var motion := InputEventMouseMotion.new()
	motion.position = point
	motion.global_position = point
	root.push_input(motion, true)
	await process_frame
	for down: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = point
		event.global_position = point
		event.button_index = MOUSE_BUTTON_LEFT
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		event.pressed = down
		root.push_input(event, true)
		await process_frame
	button.pressed.disconnect(on_pressed)
	return check("restart GUI pressed signal", pressed[0], [point, button.get_global_rect(), button.visible, button.disabled])

func player_row(lab) -> Dictionary:
	for row: Dictionary in lab.race.classification():
		if row.actor_id == lab.player_id:
			return row
	return {}

func green(lab) -> bool:
	for n: int in range(200):
		await lab.host.tick_boundary
		if lab.race.phase() == Drive3DRaceSession.Phase.RUNNING:
			return true
	return false

func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://build/evidence"))
	root.size = Vector2i(1280, 720)
	var lab = Lab.instantiate()
	root.add_child(lab)
	await frames(8)
	if not lab._ready_to_race:
		push_error("Racing Lab setup failed")
		quit(1)
		return
	var initial: Drive3DVehicleState = lab.player.get_state()
	var ok: bool = check("initial countdown phase", lab.race.phase() == Drive3DRaceSession.Phase.COUNTDOWN, lab.race.phase())
	ok = (await capture("racing-countdown")) and ok
	key(KEY_W, true)
	for n: int in range(30):
		await lab.host.tick_boundary
	key(KEY_W, false)
	var held: Drive3DVehicleState = lab.player.get_state()
	var displacement: float = held.pose.origin.distance_to(initial.pose.origin)
	ok = check("countdown displacement < 0.001 m", displacement < 0.001, displacement) and ok
	ok = check("countdown speed < 0.001 m/s", held.speed_m_s() < 0.001, held.speed_m_s()) and ok
	ok = check("countdown elapsed = 0", lab.race.elapsed_seconds() == 0.0, lab.race.elapsed_seconds()) and ok
	var started: bool = await green(lab)
	ok = check("initial green within 200 boundaries", started, lab.race.phase()) and ok
	key(KEY_W, true)
	var crossed: bool = false
	for n: int in range(240):
		await lab.host.tick_boundary
		var row: Dictionary = player_row(lab)
		if not row.is_empty() and int(row.progress) >= 1:
			crossed = true
			break
	key(KEY_W, false)
	var first: Dictionary = player_row(lab)
	print("D3-09 KEYBOARD start=", crossed, " speed_m_s=", lab.player.get_state().speed_m_s(), " row=", first)
	ok = check("keyboard first ordered gate crossed", crossed, first) and ok
	ok = check("arcade deadline extended", float(first.get("deadline", 0.0)) > lab.config.initial_time_seconds, [first.get("deadline"), lab.config.initial_time_seconds]) and ok
	ok = check("keyboard speed > 0.5 m/s", lab.player.get_state().speed_m_s() > 0.5, lab.player.get_state().speed_m_s()) and ok
	ok = (await capture("racing-first-checkpoint")) and ok
	key(KEY_C, true)
	key(KEY_C, false)
	ok = (await capture("racing-cockpit")) and ok
	ok = check("cockpit selected", lab.cockpit, [lab.cockpit, lab.camera_button.text]) and ok
	var eye_error: float = lab.camera.global_position.distance_to(lab.visuals[0].global_transform * Car.COCKPIT_EYE_M)
	ok = check("cockpit eye error < 0.01 m", eye_error < 0.01, [eye_error, lab.camera.global_position, lab.visuals[0].global_transform * Car.COCKPIT_EYE_M]) and ok
	key(KEY_P, true)
	key(KEY_P, false)
	await lab.host.tick_boundary
	var paused_tick: int = lab.host.clock.tick()
	await lab.host.tick_boundary
	ok = check("pause phase", lab.race.phase() == Drive3DRaceSession.Phase.PAUSED, lab.race.phase()) and ok
	ok = check("paused tick unchanged", lab.host.clock.tick() == paused_tick, [paused_tick, lab.host.clock.tick()]) and ok
	ok = (await capture("racing-paused")) and ok
	# Explicit restart from pause, selecting Stunt with automatic, proving
	# that preset selection does not dictate the transmission setting.
	lab.profile_option.select(1)
	lab.automatic.button_pressed = true
	ok = (await click(lab.restart_button)) and ok
	await lab.host.tick_boundary
	ok = check("restart from pause enters countdown", lab.race.phase() == Drive3DRaceSession.Phase.COUNTDOWN, lab.race.phase()) and ok
	ok = check("Stunt automatic independently applied", bool(lab.backend.drivetrain_diagnostic()["automatic"]), lab.backend.drivetrain_diagnostic()) and ok
	ok = check("Stunt profile applied", lab._applied_profile == 1, [lab._applied_profile, lab.profile_option.selected, lab.player_id]) and ok
	# Select Arcade/manual and verify a real keyboard shift after green.
	lab.profile_option.select(0)
	lab.automatic.button_pressed = false
	ok = (await click(lab.restart_button)) and ok
	await lab.host.tick_boundary
	ok = check("Arcade manual independently applied", not bool(lab.backend.drivetrain_diagnostic()["automatic"]), lab.backend.drivetrain_diagnostic()) and ok
	ok = check("Arcade profile applied", lab._applied_profile == 0, [lab._applied_profile, lab.profile_option.selected, lab.player_id]) and ok
	started = await green(lab)
	ok = check("manual race green within 200 boundaries", started, lab.race.phase()) and ok
	key(KEY_E, true)
	key(KEY_E, false)
	await lab.host.tick_boundary
	await lab.host.tick_boundary
	ok = check("manual keyboard upshift reaches gear 2", lab.player.get_state().gear == 2, [lab.player.get_state().gear, lab.backend.drivetrain_diagnostic(), lab.keyboard.active_inputs()]) and ok
	# Mobile source uses real independent touch contacts, not sampled mocks.
	lab.source_option.select(2)
	lab.source_option.item_selected.emit(2)
	await lab.host.tick_boundary
	root.size = Vector2i(844, 390)
	await frames(8)
	finger(0, Vector2(0.10, 0.85), true)
	finger(1, Vector2(0.90, 0.85), true)
	await lab.host.tick_boundary
	await lab.host.tick_boundary
	var command: Drive3DDrivingCommand = lab.driver.last_sample()
	ok = check("multitouch left steering", command.steering < 0.0, [command.steering, lab.touch.active_inputs()]) and ok
	ok = check("multitouch simultaneous throttle", command.throttle > 0.0, [command.throttle, lab.touch.active_inputs()]) and ok
	ok = check("touch overlay visible", lab.touch_overlay.visible, lab.touch_overlay.visible) and ok
	ok = (await capture("racing-mobile-controls")) and ok
	finger(0, Vector2(0.10, 0.85), false)
	finger(1, Vector2(0.90, 0.85), false)
	root.size = Vector2i(390, 844)
	await frames(8)
	ok = (await capture("racing-mobile-portrait")) and ok
	# One real, physical time-trial lap using a test-only pursuit driver.
	lab.mode_option.select(1)
	lab.automatic.button_pressed = true
	lab.source_option.select(1)
	lab.source_option.item_selected.emit(1)
	key(KEY_C, true)
	key(KEY_C, false)
	ok = (await click(lab.restart_button)) and ok
	await lab.host.tick_boundary
	root.size = Vector2i(640, 360)
	started = await green(lab)
	ok = check("time trial green within 200 boundaries", started, lab.race.phase()) and ok
	var max_speed: float = 0.0
	var max_error: float = 0.0
	var mid_capture: bool = false
	for n: int in range(3600):
		if lab.race.phase() == Drive3DRaceSession.Phase.FINISHED:
			break
		var state: Drive3DVehicleState = lab.player.get_state()
		var p: Vector3 = state.pose.origin
		var speed: float = state.speed_m_s()
		max_speed = maxf(max_speed, speed)
		max_error = maxf(max_error, absf(Vector2(p.x, p.z).length() - lab.RADIUS))
		var angle: float = atan2(-p.z, p.x) + 0.20
		var goal := Vector3(cos(angle) * lab.RADIUS, p.y, -sin(angle) * lab.RADIUS)
		var local: Vector3 = state.pose.basis.inverse() * (goal - p)
		var curvature: float = 2.0 * local.x / maxf(1.0, local.x * local.x + local.z * local.z)
		var steer: float = clampf(atan(2.36 * curvature) * (1.0 + speed / 14.0) / 0.48, -1.0, 1.0)
		axis(JOY_AXIS_LEFT_X, signf(steer) * (0.15 + 0.85 * absf(steer)) if absf(steer) > 0.001 else 0.0)
		axis(JOY_AXIS_TRIGGER_RIGHT, clampf(0.05 + 0.40 * maxf(0.0, 12.0 - speed), 0.0, 1.0))
		axis(JOY_AXIS_TRIGGER_LEFT, clampf((speed - 13.0) * 0.4, 0.0, 1.0))
		await lab.host.tick_boundary
		var row: Dictionary = player_row(lab)
		if not mid_capture and int(row.get("progress", 0)) >= 4:
			mid_capture = true
			ok = (await capture("racing-mid-lap")) and ok
	axis(JOY_AXIS_LEFT_X, 0.0)
	axis(JOY_AXIS_TRIGGER_RIGHT, 0.0)
	axis(JOY_AXIS_TRIGGER_LEFT, 0.0)
	var result: Dictionary = player_row(lab)
	var completed: bool = check("trial finished phase", lab.race.phase() == Drive3DRaceSession.Phase.FINISHED, lab.race.phase())
	completed = check("trial completed one lap", int(result.get("laps", 0)) == 1, result.get("laps")) and completed
	completed = check("trial completed nine ordered gates", int(result.get("progress", 0)) == 9, result.get("progress")) and completed
	completed = check("trial not retired", not bool(result.get("retired", true)), [result.get("retired"), result.get("reason")]) and completed
	completed = check("trial positive finish time", float(result.get("finish", -1.0)) > 0.0, result.get("finish")) and completed
	var best: float = lab.race.personal_best_seconds(lab.player_id)
	print("D3-09 MEASURE completed=", completed, " total_s=", result.get("finish"), " peak_m_s=", max_speed, " radial_error_m=", max_error, " physical_steps=", lab.backend.completed_integrations(), " PB=", best, " result=", result)
	ok = completed and ok
	ok = check("mid-lap capture reached", mid_capture, mid_capture) and ok
	ok = check("personal best matches finish", is_equal_approx(best, float(result.get("finish", -1.0))), [best, result.get("finish")]) and ok
	ok = check("physical integrations > 60", lab.backend.completed_integrations() > 60, lab.backend.completed_integrations()) and ok
	ok = check("peak speed > 5 m/s", max_speed > 5.0, max_speed) and ok
	ok = check("radial error inside road tolerance", max_error < lab.ROAD_WIDTH * 0.5 + 0.5, [max_error, lab.ROAD_WIDTH * 0.5 + 0.5]) and ok
	root.size = Vector2i(1280, 720)
	ok = (await capture("racing-results")) and ok
	ok = (await click(lab.restart_button)) and ok
	await lab.host.tick_boundary
	ok = check("finished race restart enters countdown", lab.race.phase() == Drive3DRaceSession.Phase.COUNTDOWN, lab.race.phase()) and ok
	ok = check("restart clears gate progress", int(player_row(lab).get("progress", -1)) == 0, player_row(lab).get("progress")) and ok
	ok = check("restart retains personal best", is_equal_approx(lab.race.personal_best_seconds(lab.player_id), best), [lab.race.personal_best_seconds(lab.player_id), best]) and ok
	ok = (await capture("racing-restart")) and ok
	await lab.host.tick_boundary
	var stopped: bool = lab.host.shutdown()
	ok = check("host shutdown at committed boundary", stopped, [stopped, lab.host.clock.is_tick_pending()]) and ok
	if ok:
		print("DRIVE3D_RACING_GRAPHICS_OK")
	else:
		push_error("Racing Lab graphical or physical race acceptance failed")
	quit(0 if ok else 1)
