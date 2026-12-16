extends Node3D
## Physical human entrant plus a scripted, non-colliding mock pace car.
const Car = preload("res://demos/driving_lab/lab_car.gd")

class PaceBackend extends Drive3DVehicleDynamics:
	var definition: Drive3DVehicleDefinition
	var candidate: Drive3DVehicleState

	func capabilities() -> Drive3DBackendCapabilities:
		return Drive3DBackendCapabilities.new()

	func configure(value: Drive3DVehicleDefinition, _id: StringName) -> bool:
		definition = value
		return true

	func reset_state(pose: Transform3D) -> Drive3DVehicleState:
		return Drive3DVehicleDynamics.initial_state(definition, pose)

	func begin_step(_command: Drive3DDrivingCommand, previous: Drive3DVehicleState, _tick: int, delta: float) -> bool:
		candidate = previous
		var origin: Vector3 = previous.pose.origin
		var angle: float = atan2(-origin.z, origin.x) + delta * 0.36
		var radius: float = Vector2(origin.x, origin.z).length()
		var next := Vector3(cos(angle) * radius, origin.y, -sin(angle) * radius)
		var forward := Vector3(-sin(angle), 0, -cos(angle))
		candidate.pose = Transform3D(Basis.looking_at(forward, Vector3.UP), next)
		candidate.linear_velocity_m_s = (next - origin) / delta
		return true

	func finish_step() -> Drive3DVehicleState:
		return candidate

var host := Drive3DPhysicsHost.new()
var race := Drive3DRaceSession.new()
var config := Drive3DRaceDefinition.new()
var keyboard := Drive3DKeyboardController.new()
var gamepad := Drive3DGamepadController.new()
var touch := Drive3DTouchController.new()
var driver: Drive3DInputController = keyboard
var router := Drive3DInputRouter.new()
var backend := Drive3DPhysicalDynamics.new()
var player: Drive3DVehicleActor
var player_id: StringName = &"player"
var player_serial: int = 0
var arcade_config: Drive3DRaceDefinition
var trial_config: Drive3DRaceDefinition
var automatic := CheckButton.new()
var profile_option := OptionButton.new()
var mode_option := OptionButton.new()
var source_option := OptionButton.new()
var restart_button := Button.new()
var camera_button := Button.new()
var touch_overlay := Control.new()
var camera := Camera3D.new()
var cockpit: bool = false
var _previous: Drive3DVehicleState
var _current: Drive3DVehicleState
var _applied_profile: int = 0
var _applied_auto: bool = true
var _source_requested: int = -1
var _extension_until: int = -1
var _extension_seconds: float = 0.0
const RADIUS: float = 48.0
const ROAD_WIDTH: float = 16.0
const SEGMENTS: int = 96
var definition: Drive3DVehicleDefinition = Car.definition()
var ids: Array[StringName] = [&"player", &"pace"]
var visuals: Array[Node3D] = []
var hud := Label.new()
var banner := Label.new()
var _lab_window: Window
var _original_scale: Vector2i
var _original_aspect: Window.ContentScaleAspect
var _reset_requested: bool = false
var _pause_requested: bool = false
var _ready_to_race: bool = false

func _pose(angle: float, radius: float, y: float) -> Transform3D:
	var forward := Vector3(-sin(angle), 0, -cos(angle))
	return Transform3D(Basis.looking_at(forward, Vector3.UP), Vector3(cos(angle) * radius, y, -sin(angle) * radius))

func _box(size: Vector3, pose: Transform3D, color: Color, collision: bool = false) -> void:
	var node: Node3D
	if collision:
		var body := StaticBody3D.new()
		body.collision_layer = 1
		body.collision_mask = 0
		body.set_meta(&"drive3d_surface_id", &"race_asphalt")
		var shape := BoxShape3D.new()
		shape.size = size
		var collider := CollisionShape3D.new()
		collider.shape = shape
		body.add_child(collider)
		node = body
	else:
		node = Node3D.new()
	node.transform = pose
	Car.box(node, size, Vector3.ZERO, color)
	add_child(node)

func _ready() -> void:
	var environment := WorldEnvironment.new()
	environment.environment = Environment.new()
	environment.environment.background_mode = Environment.BG_COLOR
	environment.environment.background_color = Color("#89a8c7")
	environment.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.environment.ambient_light_color = Color.WHITE
	environment.environment.ambient_light_energy = 0.85
	add_child(environment)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-65, -25, 0)
	sun.light_energy = 1.2
	add_child(sun)
	_box(Vector3(140, 1, 140), Transform3D(Basis.IDENTITY, Vector3(0, -0.5, 0)), Color("#55755b"), true)
	for i: int in range(SEGMENTS):
		var angle: float = TAU * float(i) / float(SEGMENTS)
		_box(Vector3(ROAD_WIDTH, 0.025, 3.9), _pose(angle, RADIUS, 0.015), Color("#353e48"))
		_box(Vector3(0.16, 0.03, 1.5), _pose(angle, RADIUS, 0.04), Color("#e3dfc9"))
		_box(Vector3(0.6, 0.85, 2.8), _pose(angle, RADIUS - ROAD_WIDTH * 0.5, 0.425), Color("#d7d6cc") if i % 2 == 0 else Color("#bc423d"), true)
		_box(Vector3(0.6, 0.85, 3.85), _pose(angle, RADIUS + ROAD_WIDTH * 0.5, 0.425), Color("#d7d6cc") if i % 2 == 0 else Color("#bc423d"), true)
	config.track = Drive3DTrackDefinition.new()
	config.track.id = &"ring_lab"
	var surface := Drive3DSurfaceDefinition.new()
	surface.id = &"race_asphalt"
	config.track.surfaces.append(surface)
	config.race_id = &"ring_arcade"
	config.lap_count = 2
	config.initial_time_seconds = 45.0
	for i: int in range(8):
		var angle: float = TAU * float(i) / 8.0
		var gate := Drive3DTrackCheckpoint.new()
		gate.id = StringName("gate%d" % i)
		gate.frame = _pose(angle, RADIUS, 1.2)
		gate.width_m = ROAD_WIDTH - 0.8
		gate.height_m = 4.0
		config.track.checkpoints.append(gate)
		var stage := Drive3DRaceStage.new()
		stage.checkpoint_ids.append(gate.id)
		stage.extension_seconds = 8.0
		var line := Drive3DRacingLine.new()
		line.id = StringName("sector%d" % i)
		line.spline = Drive3DSampledSpline.new()
		for j: int in range(17):
			var sample_angle: float = angle - TAU / 8.0 + TAU / 8.0 * float(j) / 16.0
			line.spline.frames.append(_pose(sample_angle, RADIUS, 1.2))
		config.track.racing_lines.append(line)
		stage.progress_line_id = line.id
		stage.progress_half_width_m = ROAD_WIDTH * 0.5 - 0.4
		stage.progress_half_height_m = 1.6
		config.stages.append(stage)
		var mark: Transform3D = _pose(angle, RADIUS, 0.06)
		_box(Vector3(ROAD_WIDTH - 0.8, 0.035, 0.35), mark, Color.WHITE if i == 0 else Color("#eac14c"))
		var post: Transform3D = _pose(angle, RADIUS, 2)
		for side: float in [-1.0, 1.0]:
			var p: Transform3D = post
			p.origin += p.basis.x * side * (ROAD_WIDTH * 0.5 - 0.4)
			_box(Vector3(0.3, 4, 0.3), p, Color("#eac14c"))
		var label := Label3D.new()
		label.text = "START / FINISH" if i == 0 else "CP %d" % i
		label.font_size = 64
		label.pixel_size = 0.025
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.position = post.origin + Vector3.UP * 2.4
		add_child(label)
	for i: int in range(ids.size()):
		var spawn := Drive3DTrackSpawn.new()
		spawn.id = StringName("slot%d" % i)
		spawn.frame = _pose(-0.12 - 0.10 * i, RADIUS if i == 0 else RADIUS - 4.0, 0.78)
		config.track.spawns.append(spawn)
		config.grid_spawn_ids.append(spawn.id)
		var grid_mark: Transform3D = spawn.frame
		grid_mark.origin.y = 0.055
		_box(Vector3(2.4, 0.03, 3.8), grid_mark, Color("#a1adba"))
	arcade_config = config
	trial_config = Drive3DRaceDefinition.new()
	trial_config.race_id = &"ring_trial"
	trial_config.track = config.track
	trial_config.stages = config.stages
	trial_config.grid_spawn_ids = config.grid_spawn_ids
	trial_config.lap_count = 1
	trial_config.time_trial = true
	add_child(host)
	add_child(router)
	router.bind(driver)
	definition.handling.tire_grip = 1.25
	definition.handling.traction_assist = 0.65
	definition.handling.stability_assist = 0.65
	definition.handling.brake_assist = 0.7
	player = _spawn_player()
	var pace: Drive3DVehicleActor = host.clock.spawn(&"pace", definition, PaceBackend.new(), null, config.grid_pose(1))
	if player == null or pace == null:
		push_error("Racing lab spawn failed")
		return
	for id: StringName in ids:
		var visual: Node3D = Car.visual(definition)
		add_child(visual)
		if id == &"pace":
			Car.box(visual, Vector3(1.45, 0.08, 1.6), Vector3(0, 0.74, 0.2), Color("#2b9ddd"))
		visuals.append(visual)
	add_child(camera)
	camera.current = true
	camera.near = 0.025
	camera.far = 350.0
	camera.fov = 72.0
	_build_dashboard()
	_lab_window = get_window()
	_original_scale = _lab_window.content_scale_size
	_original_aspect = _lab_window.content_scale_aspect
	_lab_window.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	_lab_window.size_changed.connect(_layout_dashboard)
	_layout_dashboard()
	_ready_to_race = _restart()
	if not _ready_to_race:
		push_error("Racing lab setup failed")
		return
	host.tick_boundary.connect(_boundary)
	_present()

func _spawn_player() -> Drive3DVehicleActor:
	backend = Drive3DPhysicalDynamics.new()
	backend.host = host
	backend.surface_exists = func(id: StringName) -> bool: return config.track.surface(id) != null
	backend.surface_properties = func(id: StringName) -> Drive3DSurfaceDefinition: return config.track.surface(id)
	var tuning: Drive3DDrivetrainProfile = Drive3DDrivetrainProfile.arcade() if _applied_profile == 0 else Drive3DDrivetrainProfile.stunt()
	tuning.automatic = _applied_auto
	backend.drivetrain_profile = tuning
	return host.clock.spawn(player_id, definition, backend, driver, config.grid_pose(0))

func _restart() -> bool:
	if race.phase() != Drive3DRaceSession.Phase.PREPARATION and not race.reset():
		return false
	config = trial_config if mode_option.selected == 1 else arcade_config
	if profile_option.selected != _applied_profile or automatic.button_pressed != _applied_auto:
		if not host.clock.despawn(player_id):
			return false
		_applied_profile = profile_option.selected
		_applied_auto = automatic.button_pressed
		player_serial += 1
		player_id = StringName("player%d" % player_serial)
		player = _spawn_player()
		if player == null:
			return false
	ids = [player_id]
	if not config.time_trial:
		ids.append(&"pace")
	visuals[1].visible = not config.time_trial
	if not host.clock.reset(player_id, config.grid_pose(0)) or not host.clock.pause_actor(player_id, true):
		return false
	if not host.clock.reset(&"pace", config.grid_pose(1)) or not host.clock.pause_actor(&"pace", true):
		return false
	_previous = null
	_current = null
	_extension_until = -1
	if not race.prepare(host.clock, config, ids) or not race.start():
		return false
	if race.phase() == Drive3DRaceSession.Phase.RUNNING:
		for id: StringName in ids:
			host.clock.pause_actor(id, false)
	return true

func _build_dashboard() -> void:
	var canvas := CanvasLayer.new()
	add_child(canvas)
	var panel := PanelContainer.new()
	panel.position = Vector2(8, 8)
	canvas.add_child(panel)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.025, 0.04, 0.06, 0.90)
	style.content_margin_left = 10
	style.content_margin_right = 10
	style.content_margin_top = 6
	style.content_margin_bottom = 6
	panel.add_theme_stylebox_override("panel", style)
	var column := VBoxContainer.new()
	panel.add_child(column)
	hud.add_theme_font_size_override("font_size", 16)
	column.add_child(hud)
	var settings := HBoxContainer.new()
	column.add_child(settings)
	mode_option.add_item("Arcade race")
	mode_option.add_item("Time trial")
	mode_option.select(0)
	profile_option.add_item("Arcade")
	profile_option.add_item("Stunt")
	profile_option.select(0)
	automatic.text = "Auto"
	automatic.button_pressed = true
	for control: Control in [mode_option, profile_option, automatic]:
		control.focus_mode = Control.FOCUS_NONE
		settings.add_child(control)
	var actions := HBoxContainer.new()
	column.add_child(actions)
	source_option.add_item("Keyboard")
	source_option.add_item("Gamepad")
	source_option.add_item("Touch")
	source_option.select(0)
	source_option.focus_mode = Control.FOCUS_NONE
	actions.add_child(source_option)
	source_option.item_selected.connect(func(index: int) -> void: _source_requested = index)
	restart_button.text = "Restart"
	restart_button.focus_mode = Control.FOCUS_NONE
	restart_button.pressed.connect(func() -> void: _reset_requested = true)
	actions.add_child(restart_button)
	var pause_button := Button.new()
	pause_button.text = "Pause"
	pause_button.focus_mode = Control.FOCUS_NONE
	pause_button.pressed.connect(func() -> void: _pause_requested = true)
	actions.add_child(pause_button)
	camera_button.text = "Chase"
	camera_button.focus_mode = Control.FOCUS_NONE
	camera_button.pressed.connect(_cycle_camera)
	actions.add_child(camera_button)
	for action: StringName in [&"maneuver_left", &"maneuver_right", &"straight", &"u_turn"]:
		touch.regions.erase(action)
	for action: StringName in [&"reverse", &"neutral", &"drive", &"shift_down", &"shift_up"]:
		var region: Rect2 = touch.regions[action]
		region.position.y = 0.62
		touch.regions[action] = region
	canvas.add_child(banner)
	banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	banner.add_theme_font_size_override("font_size", 32)
	banner.add_theme_color_override("font_outline_color", Color("#111922"))
	banner.add_theme_constant_override("outline_size", 8)
	canvas.add_child(touch_overlay)
	touch_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	touch_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	touch_overlay.draw.connect(_draw_touch)
	touch_overlay.visible = false

func _layout_dashboard() -> void:
	if not is_instance_valid(_lab_window):
		return
	var portrait: bool = _lab_window.size.x < _lab_window.size.y
	var target := Vector2i(390, 640) if portrait else Vector2i(800, 450)
	if _lab_window.content_scale_size != target:
		_lab_window.content_scale_size = target
	var viewport_size: Vector2 = get_viewport().get_visible_rect().size
	banner.size = Vector2(330, 100)
	banner.position = Vector2(viewport_size.x * (0.5 if portrait else 0.74) - 165.0, viewport_size.y * (0.47 if portrait else 0.39) - 50.0)
	touch_overlay.queue_redraw()

func _exit_tree() -> void:
	if is_instance_valid(_lab_window):
		if _lab_window.size_changed.is_connected(_layout_dashboard):
			_lab_window.size_changed.disconnect(_layout_dashboard)
		_lab_window.content_scale_size = _original_scale
		_lab_window.content_scale_aspect = _original_aspect

func _draw_touch() -> void:
	for action: StringName in touch.regions:
		var region: Rect2 = touch.regions[action]
		var rect := Rect2(region.position * touch_overlay.size, region.size * touch_overlay.size)
		touch_overlay.draw_rect(rect, Color(0.06, 0.12, 0.20, 0.8))
		touch_overlay.draw_rect(rect, Color.WHITE, false, 1.0)
		var names: Dictionary = {&"reverse": "R", &"neutral": "N", &"drive": "D", &"shift_down": "−", &"shift_up": "+", &"throttle": "GAS", &"brake": "BRAKE", &"handbrake": "HAND", &"left": "LEFT", &"right": "RIGHT"}
		touch_overlay.draw_string(ThemeDB.fallback_font, rect.position + Vector2(4, 20), String(names.get(action, action)), HORIZONTAL_ALIGNMENT_LEFT, -1, 13)

func _cycle_camera() -> void:
	cockpit = not cockpit
	camera_button.text = "Cockpit" if cockpit else "Chase"
	Car.set_cockpit_view(visuals[0], cockpit)

func _boundary(_tick: int, _previous_ok: bool) -> void:
	if not _ready_to_race:
		return
	if _source_requested >= 0:
		var sources: Array[Drive3DInputController] = [keyboard, gamepad, touch]
		if host.clock.transfer_controller(player_id, sources[_source_requested]):
			driver = sources[_source_requested]
			router.bind(driver)
			touch_overlay.visible = _source_requested == 2
			touch_overlay.queue_redraw()
		_source_requested = -1
	var before: Drive3DRaceSession.Phase = race.phase()
	race.observe()
	if before == Drive3DRaceSession.Phase.COUNTDOWN and race.phase() == Drive3DRaceSession.Phase.RUNNING:
		for id: StringName in ids:
			host.clock.pause_actor(id, false)
	if _reset_requested:
		_ready_to_race = _restart()
		_reset_requested = false
		if not _ready_to_race:
			push_error("Racing Lab restart failed")
			host.shutdown()
			return
	elif _pause_requested:
		if race.phase() == Drive3DRaceSession.Phase.PAUSED:
			race.resume()
		else:
			race.pause()
	_pause_requested = false
	for row: Dictionary in race.classification():
		if (float(row.finish) >= 0.0 or bool(row.retired)) and not host.clock.is_paused():
			host.clock.pause_actor(row.actor_id, true)
	for id: StringName in [player_id, &"pace"]:
		var actor: Drive3DVehicleActor = host.clock.get_actor(id)
		if actor != null:
			actor.drain_events()
	for event: Drive3DRaceEvent in race.drain_events():
		if event.kind == Drive3DRaceEvent.Kind.TIME_EXTENDED and event.actor_id == player_id:
			_extension_until = host.clock.tick() + 120
			_extension_seconds = event.value_seconds
	_present()

func _present() -> void:
	if player == null:
		return
	var state: Drive3DVehicleState = player.get_state()
	if _current == null or _current.actor_id != state.actor_id or _current.generation != state.generation or _current.tick >= state.tick:
		_previous = state
	else:
		_previous = _current
	_current = state
	Car.update_visual(visuals[0], definition, state)
	var pace: Drive3DVehicleActor = host.clock.get_actor(&"pace")
	if pace != null:
		Car.update_visual(visuals[1], definition, pace.get_state())
	var phase: Drive3DRaceSession.Phase = race.phase()
	var status: String = "GO!" if race.elapsed_seconds() < 1.0 else "RACING"
	banner.text = ""
	banner.modulate = Color.WHITE
	match phase:
		Drive3DRaceSession.Phase.COUNTDOWN:
			var seconds: int = ceili(float(race.countdown_remaining_ticks()) / 60.0)
			status = "START IN %d" % seconds
			banner.text = str(seconds)
			banner.modulate = Color("#ffd15d")
		Drive3DRaceSession.Phase.RUNNING:
			if race.elapsed_seconds() < 1.0:
				banner.text = "GO!"
				banner.modulate = Color("#7bf3a0")
		Drive3DRaceSession.Phase.PAUSED:
			status = "PAUSED"
			banner.text = "PAUSED"
		Drive3DRaceSession.Phase.FINISHED: status = "RESULTS"
		Drive3DRaceSession.Phase.PREPARATION: status = "READY"
	var gear: String = "R" if state.gear == -1 else ("N" if state.gear == 0 else str(state.gear))
	var lines := PackedStringArray([status + "  |  %03.0f km/h  %s %s" % [state.speed_m_s() * 3.6, "A" if _applied_auto else "M", gear],
		"%s • %.0f RPM • %s" % ["Arcade" if _applied_profile == 0 else "Stunt", state.engine_rpm, "Cockpit" if cockpit else "Chase"]])
	for row: Dictionary in race.classification():
		var name_text: String = "YOU" if row.actor_id == player_id else "PACE"
		var result: String = "DNF" if row.retired else ("%.2fs FIN" % float(row.finish) if float(row.finish) >= 0.0 else "CP %d" % int(row.next))
		lines.append("%d. %s  LAP %d/%d  %s" % [row.position, name_text, row.laps, config.lap_count, result])
		if row.actor_id == player_id:
			lines.append("Lap %.2f | S %.2f | Total %.2f" % [row.current_lap_seconds, row.current_sector_seconds, row.total_seconds])
			if row.remaining_seconds >= 0.0:
				lines.append("TIME %.1fs%s" % [row.remaining_seconds, "  +%.0fs" % _extension_seconds if host.clock.tick() < _extension_until else ""])
			if row.wrong_way:
				lines.append("WRONG WAY — TURN AROUND")
				if phase == Drive3DRaceSession.Phase.RUNNING and float(row.finish) < 0.0 and not row.retired:
					banner.text = "WRONG WAY"
					banner.modulate = Color("#ff685a")
			if row.retired:
				lines.append("Race ended: %s — restart" % row.reason)
			if float(row.finish) >= 0.0:
				lines.append("Best lap %.2fs" % float(row.best_lap))
				if phase == Drive3DRaceSession.Phase.FINISHED:
					banner.text = "FINISH!\nP%d • %.2fs" % [row.position, row.finish]
					banner.modulate = Color("#ffd15d")
			elif row.retired and phase == Drive3DRaceSession.Phase.FINISHED:
				banner.text = "RACE OVER\nRESTART"
				banner.modulate = Color("#ff685a")
			if config.time_trial:
				var best: float = race.personal_best_seconds(player_id)
				lines.append("PB: %.2fs" % best if best >= 0.0 else "PB: —")
	if driver == touch:
		lines.append("Hold steer + pedal • +/− shift")
	elif driver == gamepad:
		lines.append("Stick / triggers • LB/RB gears")
	else:
		lines.append("WASD • Q/E gears • C view • R restart")
	if profile_option.selected != _applied_profile or automatic.button_pressed != _applied_auto or (mode_option.selected == 1) != config.time_trial:
		lines.append("Restart to apply setup")
	hud.text = "\n".join(lines)

func _process(_delta: float) -> void:
	if _previous == null or _current == null:
		return
	var alpha: float = clampf(Engine.get_physics_interpolation_fraction(), 0.0, 1.0)
	var display: Drive3DVehicleState = _current.snapshot()
	display.pose = _previous.pose.interpolate_with(_current.pose, alpha)
	for i: int in range(display.wheels.size()):
		display.wheels[i].suspension_compression_m = lerpf(_previous.wheels[i].suspension_compression_m, _current.wheels[i].suspension_compression_m, alpha)
		display.wheels[i].steering_angle_rad = lerpf(_previous.wheels[i].steering_angle_rad, _current.wheels[i].steering_angle_rad, alpha)
	Car.update_visual(visuals[0], definition, display)
	if cockpit:
		var local_basis := Basis.looking_at((Car.COCKPIT_AIM_M - Car.COCKPIT_EYE_M).normalized(), Vector3.UP)
		camera.global_transform = display.pose * Transform3D(local_basis, Car.COCKPIT_EYE_M)
	else:
		var forward: Vector3 = -display.pose.basis.z
		forward.y = 0.0
		if forward.length_squared() > 0.0001:
			var level := Transform3D(Basis.looking_at(forward.normalized(), Vector3.UP), display.pose.origin)
			var mount: Vector3 = level * Vector3(0, 3.4, 7.5)
			var aim: Vector3 = level * Vector3(0, 0.7, -5.5)
			camera.global_transform = Transform3D(Basis.looking_at((aim - mount).normalized(), Vector3.UP), mount)

func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var key := event as InputEventKey
		if key.pressed and not key.echo:
			match key.physical_keycode:
				KEY_R: _reset_requested = true
				KEY_P: _pause_requested = true
				KEY_C: _cycle_camera()

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and driver != null:
		driver.release_inputs()
