extends Node3D
## Independent physical replay/ghost fixture. No race or traffic dependency.
const Car = preload("res://demos/driving_lab/lab_car.gd")
const SAVE_PATH: String = "user://drive3d-replay.json"
const CAMERA_NAMES: Array[String] = ["Chase", "Cockpit", "Hood", "Top-down", "Isometric", "Trackside"]
const START := Transform3D(Basis.IDENTITY, Vector3(0, 0.9, 20))
var host := Drive3DPhysicsHost.new()
var backend := Drive3DPhysicalDynamics.new()
var definition: Drive3DVehicleDefinition = Car.definition()
var keyboard := Drive3DKeyboardController.new()
var router := Drive3DInputRouter.new()
var controller := Drive3DReplayController.new()
var actor: Drive3DVehicleActor
var recorder := Drive3DReplayRecording.new()
var player := Drive3DReplayPlayer.new()
var ghost := Drive3DReplayGhost.new()
var camera := Drive3DVehicleCamera.new()
var telemetry := Drive3DTelemetryPanel.new()
var timeline := HSlider.new()
var status := Label.new()
var camera_label := Label.new()
var live_visual: Node3D
var replay_visual: Node3D
var expected: Dictionary = {}
var definitions: Dictionary = {}
var document: Dictionary = {}
var _bindings: Dictionary = {}
var _mode: String = "live"
var _pending: String = ""
var _record_tick: int = -1
var _ghost_start_tick: int = 0
var _camera_index: int = 0
var _transfer_panel := PanelContainer.new()
var _transfer_text := TextEdit.new()
var _track_signature: String

func _ready() -> void:
	var environment := WorldEnvironment.new()
	environment.environment = Environment.new()
	environment.environment.background_mode = Environment.BG_COLOR
	environment.environment.background_color = Color("#9fbbc9")
	environment.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.environment.ambient_light_color = Color("#e7eff5")
	environment.environment.ambient_light_energy = 0.85
	add_child(environment)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55, -32, 0)
	sun.shadow_enabled = true
	add_child(sun)
	var floor_size := Vector3(130, 1, 500)
	var floor_position := Vector3(0, -0.5, -180)
	var floor_body := StaticBody3D.new()
	floor_body.position = floor_position
	floor_body.set_meta("drive3d_surface_id", &"lab_ground")
	add_child(floor_body)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = floor_size
	shape.shape = box
	floor_body.add_child(shape)
	Car.box(floor_body, floor_size, Vector3.ZERO, Color("#475b61"))
	for i: int in range(48):
		for x: float in [-8.0, 0.0, 8.0]:
			Car.box(self, Vector3(0.15, 0.02, 2), Vector3(x, 0.02, 30 - i * 8), Color("#e7dfb4"))
	_track_signature = Drive3DReplayCodec.signature(["replay-lab-pad-v1", Drive3DReplayCodec.vector(floor_size), Drive3DReplayCodec.vector(floor_position)])
	add_child(host)
	add_child(router)
	controller.source = keyboard
	router.bind(keyboard)
	backend.host = host
	backend.surface_exists = func(id: StringName) -> bool: return id == &"lab_ground"
	backend.drivetrain_profile = Drive3DDrivetrainProfile.arcade()
	backend.drivetrain_profile.automatic = false
	actor = host.clock.spawn(&"coupe", definition, backend, controller, START)
	if actor == null:
		push_error("Replay Lab could not spawn vehicle")
		return
	var build: String = Drive3DReplayCodec.signature("DRIVE-3D/f6a6456a584d1d5fbf66ddbec9e34de08b9a25f1/physical")
	_bindings = {"coupe": {"actor": actor, "controller": controller,
		"drivetrain": Drive3DReplaySignatures.definition(backend.drivetrain_profile),
		"backend": build, "ruleset": Drive3DReplayCodec.signature("replay-lab-free-drive-v1"),
		"configuration": Drive3DReplayCodec.signature(["60hz", "lab_ground", "manual"]),
		"diagnostic": backend.drivetrain_diagnostic}}
	if not recorder.start("compatibility", 0, _track_signature, _bindings):
		push_error(recorder.error)
		return
	expected = recorder.compatibility()
	definitions = recorder.definitions()
	recorder.stop()
	live_visual = Car.visual(definition)
	add_child(live_visual)
	replay_visual = Car.visual(definition)
	add_child(replay_visual)
	replay_visual.visible = false
	add_child(ghost)
	ghost.configure(definition)
	ghost.hide()
	add_child(camera)
	camera.current = true
	camera.far = 600
	_build_ui()
	_select_camera(0)
	host.tick_boundary.connect(_boundary)
	status.text = "Live — W/A/S/D, Space, Q/E, 1/2/3. Manual transmission."

func request_action(action: String) -> void:
	_pending = action

func _finish_recording() -> void:
	recorder.stop()
	var candidate: Dictionary = recorder.document()
	if player.load_document(candidate, expected, definitions):
		document = candidate
		timeline.max_value = maxi(0, player.frame_count() - 1)
		timeline.set_value_no_signal(0.0)
		status.text = "Recorded %d frames (%.2f s)" % [player.frame_count(), player.duration_seconds()]
	else:
		status.text = "Recording rejected: " + recorder.error

func _boundary(tick: int, _ok: bool) -> void:
	var events: Array[Drive3DVehicleEvent] = actor.drain_events()
	if recorder.is_recording() and tick != _record_tick:
		if not recorder.capture(tick, {"coupe": events}):
			var reason: String = recorder.error
			_finish_recording()
			status.text += " — " + reason
		_record_tick = tick
	if _mode == "ghost":
		player.seek(float(tick - _ghost_start_tick))
	var action: String = _pending
	_pending = ""
	if action == "":
		return
	if recorder.is_recording() and action != "record":
		_finish_recording()
	match action:
		"record":
			if recorder.is_recording():
				_finish_recording()
				return
			_enter_live()
			if not host.clock.reset(&"coupe", START) or not host.clock.pause_actor(&"coupe", false):
				status.text = "Could not reset recording vehicle"
				return
			if not recorder.start("lab-%d-%d" % [Time.get_ticks_usec(), tick], 0, _track_signature, _bindings):
				status.text = recorder.error
				return
			if not recorder.capture(tick, {"coupe": actor.drain_events()}):
				status.text = recorder.error
				return
			_record_tick = tick
			status.text = "Recording — press Record/Stop to finish"
		"replay":
			if document.is_empty():
				status.text = "Record or load a run first"
				return
			host.clock.set_paused(true)
			_mode = "replay"
			ghost.hide()
			live_visual.hide()
			replay_visual.show()
			player.restart()
			player.play()
			camera.clear_target()
			status.text = "Playback — independent timeline, no live physics"
		"ghost":
			if document.is_empty():
				status.text = "Record or load a run first"
				return
			player.restart()
			var initial: Drive3DVehicleState = player.snapshot("coupe", false)
			_enter_live()
			if initial == null or not host.clock.reset(&"coupe", initial.pose) or not host.clock.pause_actor(&"coupe", false):
				status.text = "Could not start ghost challenge"
				return
			_ghost_start_tick = tick
			_mode = "ghost"
			status.text = "Ghost challenge — cyan car is visual only"
		"live":
			_enter_live()
			status.text = "Live"
		"reset":
			_enter_live()
			host.clock.reset(&"coupe", START)
			host.clock.pause_actor(&"coupe", false)
			status.text = "Reset"
		"load":
			var result: Dictionary = Drive3DReplayArchive.load_local(SAVE_PATH, expected, definitions)
			_accept_import(result)
		"save":
			var raw: String = _export_raw()
			if not raw.is_empty():
				var error: Error = Drive3DReplayArchive.save_local(SAVE_PATH, raw, expected, definitions)
				status.text = "Saved locally" if error == OK else "Save failed: %d" % error

func _enter_live() -> void:
	host.clock.set_paused(false)
	player.pause()
	_mode = "live"
	ghost.hide()
	replay_visual.hide()
	live_visual.show()
	camera.clear_target()

func _process(delta: float) -> void:
	if actor == null or live_visual == null:
		return
	var state: Drive3DVehicleState = actor.get_state()
	var caps: Drive3DBackendCapabilities = actor.get_capabilities()
	var diag: Dictionary = backend.drivetrain_diagnostic()
	if _mode == "replay":
		player.advance(delta)
		state = player.snapshot("coupe")
		caps = player.capabilities("coupe")
		diag = player.diagnostic("coupe")
		if state != null:
			Car.update_visual(replay_visual, definition, state)
			Car.set_cockpit_view(replay_visual, _camera_index == 1)
		timeline.set_value_no_signal(player.cursor())
	else:
		Car.update_visual(live_visual, definition, state)
		Car.set_cockpit_view(live_visual, _camera_index == 1)
		if _mode == "ghost":
			ghost.present(player.snapshot("coupe"))
			timeline.set_value_no_signal(player.cursor())
	if state == null:
		return
	camera.present(state, caps, delta)
	telemetry.present(state, caps)
	if caps.supports(Drive3DBackendCapabilities.Feature.WHEEL_KINEMATICS):
		var wheel_speeds := PackedStringArray()
		for wheel: Drive3DWheelState in state.wheels:
			wheel_speeds.append("%.1f" % wheel.angular_speed_rad_s)
		telemetry.text += "\nWheel rad/s: " + ", ".join(wheel_speeds)
	if not diag.is_empty():
		telemetry.text += "\n%s | Effective T %.2f B %.2f" % ["AUTO" if diag.get("automatic", false) else "MANUAL", float(diag.get("effective_throttle", 0.0)), float(diag.get("effective_brake", 0.0))]
	if recorder.is_recording():
		status.text = "Recording: %.2f s · %d frames" % [float(recorder.frame_count() - 1) / 60.0, recorder.frame_count()]

func _select_camera(index: int) -> void:
	_camera_index = index
	var profile: Drive3DCameraProfile = Drive3DCameraProfile.preset(index as Drive3DCameraProfile.Mode)
	if index == 1:
		profile.mount_m = Car.COCKPIT_EYE_M
		profile.aim_m = Car.COCKPIT_AIM_M
	elif index == 2:
		profile.mount_m = Car.HOOD_EYE_M
		profile.aim_m = Car.HOOD_AIM_M
	camera.set_profile(profile)
	camera.clear_target()
	camera_label.text = "Camera: " + CAMERA_NAMES[index]

func _button(parent: Control, label: String, callback: Callable) -> void:
	var button := Button.new()
	button.text = label
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(callback)
	parent.add_child(button)

func _build_ui() -> void:
	var canvas := CanvasLayer.new()
	add_child(canvas)
	var panel := PanelContainer.new()
	panel.position = Vector2(12, 12)
	canvas.add_child(panel)
	var column := VBoxContainer.new()
	panel.add_child(column)
	var title := Label.new()
	title.text = "DRIVE-3D / Replay Lab"
	title.add_theme_font_size_override("font_size", 22)
	column.add_child(title)
	column.add_child(status)
	var controls := HBoxContainer.new()
	column.add_child(controls)
	for pair: Array in [["Record / Stop", "record"], ["Replay", "replay"], ["Race ghost", "ghost"], ["Live", "live"], ["Reset", "reset"]]:
		_button(controls, pair[0], request_action.bind(pair[1]))
	var playback := HBoxContainer.new()
	column.add_child(playback)
	_button(playback, "Play / Pause", func() -> void:
		if _mode == "replay":
			if player.is_playing():
				player.pause()
			else:
				player.play())
	_button(playback, "Restart", func() -> void:
		if _mode == "replay":
			player.restart()
			camera.clear_target())
	_button(playback, "< Frame", func() -> void: _step(-1))
	_button(playback, "Frame >", func() -> void: _step(1))
	var speed := OptionButton.new()
	for label: String in ["0.25x", "0.5x", "1x", "2x", "4x"]:
		speed.add_item(label)
	speed.select(2)
	speed.focus_mode = Control.FOCUS_NONE
	speed.item_selected.connect(func(index: int) -> void: player.set_speed([0.25, 0.5, 1.0, 2.0, 4.0][index]))
	playback.add_child(speed)
	timeline.custom_minimum_size.x = 480
	timeline.max_value = 0
	timeline.step = 0.01
	timeline.focus_mode = Control.FOCUS_NONE
	timeline.value_changed.connect(func(value: float) -> void:
		if _mode == "replay":
			player.pause()
			player.seek(value)
			camera.clear_target())
	column.add_child(timeline)
	var files := HBoxContainer.new()
	column.add_child(files)
	_button(files, "Save local", request_action.bind("save"))
	_button(files, "Load local", request_action.bind("load"))
	_button(files, "Export / Import", _open_transfer)
	_button(files, "Camera", func() -> void: _select_camera((_camera_index + 1) % CAMERA_NAMES.size()))
	column.add_child(camera_label)
	telemetry.add_theme_font_size_override("font_size", 13)
	column.add_child(telemetry)
	canvas.add_child(_transfer_panel)
	_transfer_panel.position = Vector2(20, 20)
	var transfer := VBoxContainer.new()
	_transfer_panel.add_child(transfer)
	var help := Label.new()
	help.text = "Copy the exported JSON, or paste a replay JSON and press Import. Web: Download JSON."
	transfer.add_child(help)
	_transfer_text.custom_minimum_size = Vector2(740, 350)
	transfer.add_child(_transfer_text)
	var buttons := HBoxContainer.new()
	transfer.add_child(buttons)
	_button(buttons, "Export text", func() -> void: _transfer_text.text = _export_raw())
	_button(buttons, "Import text", func() -> void:
		var result: Dictionary = Drive3DReplayArchive.decode(_transfer_text.text, expected, definitions)
		_accept_import(result)
		_close_transfer())
	if OS.has_feature("web"):
		_button(buttons, "Download JSON", func() -> void:
			var raw: String = _export_raw()
			if not raw.is_empty():
				JavaScriptBridge.download_buffer(raw.to_utf8_buffer(), "drive3d-replay.json", "application/json"))
	_button(buttons, "Close", _close_transfer)
	_transfer_panel.hide()

func _step(direction: int) -> void:
	if _mode == "replay":
		player.step(direction)
		camera.clear_target()

func _export_raw() -> String:
	if document.is_empty():
		status.text = "No recording to export"
		return ""
	var raw: String = Drive3DReplayArchive.encode(document, expected, definitions)
	if raw.is_empty():
		status.text = "Export rejected"
	return raw

func _open_transfer() -> void:
	router.set_input_focused(false)
	_transfer_panel.show()

func _close_transfer() -> void:
	_transfer_panel.hide()
	router.set_input_focused(true)

func _accept_import(result: Dictionary) -> void:
	if recorder.is_recording():
		status.text = "Stop recording before importing"
		return
	if not result.ok:
		status.text = result.error
		return
	if not player.load_document(result.document, expected, definitions):
		status.text = "Replay load failed"
		return
	document = result.document
	timeline.max_value = maxi(0, player.frame_count() - 1)
	timeline.set_value_no_signal(0)
	camera.clear_target()
	status.text = "Loaded %d frames" % player.frame_count()
