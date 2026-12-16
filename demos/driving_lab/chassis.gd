extends Node3D

const Car = preload("res://demos/driving_lab/lab_car.gd")

var host := Drive3DPhysicsHost.new()
var backend := Drive3DPhysicalDynamics.new()
var actor: Drive3DVehicleActor
var definition: Drive3DVehicleDefinition = Car.definition()
var _keyboard := Drive3DKeyboardController.new()
var _gamepad := Drive3DGamepadController.new()
var _touch := Drive3DTouchController.new()
var _driver: Drive3DInputController = _keyboard
var _router := Drive3DInputRouter.new()
var _source_slot: int = -1
var _profile_slot: int = -1
var _profile_index: int = 0
var _actor_serial: int = 0
var _actor_id: StringName = &"coupe"
var _automatic := CheckButton.new()
var _brake_to_reverse := CheckButton.new()
var _downshift_policy := OptionButton.new()
var _layout := OptionButton.new()
var _tc := CheckButton.new()
var _stability := CheckButton.new()
var _abs := CheckButton.new()
var _drift := CheckButton.new()
var _dash := Label.new()
var _gear_label := Label.new()
var _tach := ProgressBar.new()
var _pedals := Label.new()
var _shift_label := Label.new()
var _shift_until: int = 0
var _settings := PanelContainer.new()
var _dashboard_panel: PanelContainer
var _settings_tabs := TabContainer.new()
var _setup_scroll := ScrollContainer.new()
var _assists_scroll := ScrollContainer.new()
var _camera_label := Label.new()
var _assists_status := Label.new()
var _slip_label := Label.new()
const CAMERA_NAMES: Array[String] = ["Chase", "Cockpit", "Hood", "Top-down", "Isometric", "Trackside"]
var _lab_window: Window
var _original_scale: Vector2i
var _original_aspect: Window.ContentScaleAspect
var _record := CheckButton.new()
var _record_tick: int = -1
var _record_previous_speed: float = 0.0
var _record_file: FileAccess
var _grip := SpinBox.new()
var _torque := SpinBox.new()
var _touch_overlay := Control.new()
var _telemetry := Drive3DTelemetryPanel.new()
var _camera_mode: int = 0
# Two committed presentation frames, never fed back into dynamics.
var _render_previous: Drive3DVehicleState
var _render_current: Drive3DVehicleState
var _camera_previous := Transform3D.IDENTITY
var _camera_current := Transform3D.IDENTITY
var _fov_previous: float = 65.0
var _fov_current: float = 65.0
var _render_discontinuity: bool = true
var _camera_heading: Vector3 = Vector3.FORWARD
var _last_spawn: int = 0
var _visual: Node3D
var _camera := Drive3DVehicleCamera.new()
var _hud := Label.new()
var _debug := MeshInstance3D.new()
var _lines := ImmediateMesh.new()
var _line_material := StandardMaterial3D.new()
var _reset_slot: int = -1
var _toggle_pause: bool = false
var _toggle_debug: bool = false
var _show_debug: bool = true
var _spawn_poses: Array[Transform3D] = [
	Transform3D(Basis.IDENTITY, Vector3(0, 0.9, 8)),
	Transform3D(Basis.IDENTITY, Vector3(-11, 0.9, 2)),
	Transform3D(Basis.IDENTITY, Vector3(11, 0.9, 2)),
	Transform3D(Basis.IDENTITY, Vector3(0, 0.9, -55)),
	Transform3D(Basis.IDENTITY, Vector3(45, 0.9, -5)),
	Transform3D(Basis.IDENTITY, Vector3(-50, 0.9, -5))
]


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
	sun.light_energy = 1.15
	sun.shadow_enabled = true
	add_child(sun)
	_pad(Vector3(60, 1, 72), Transform3D(Basis.IDENTITY, Vector3(0, -0.5, -12)),
		Color("#526967"), &"lab_ground")
	for x: float in [-5.5, 5.5]:
		for i: int in range(14):
			Car.box(self, Vector3(0.12, 0.018, 1.8), Vector3(x, 0.015, 14.0 - i * 4.0), Color("#e8dcae"))
	_pad(Vector3(7, 0.55, 12), Transform3D(Basis(Vector3.RIGHT, 0.18), Vector3(-11, 0.81, -10)),
		Color("#957b57"), &"lab_slope")
	_pad(Vector3(7, 0.55, 12), Transform3D(Basis(Vector3.RIGHT, -0.18), Vector3(-11, 0.81, -21.8)),
		Color("#957b57"), &"lab_slope")
	for i: int in range(5):
		var height: float = 0.07 + i * 0.035
		_pad(Vector3(5, height, 0.55), Transform3D(Basis.IDENTITY, Vector3(11, height / 2.0, -5.0 - i * 2.8)),
			Color("#e0a54c"), &"lab_bump")
	_pad(Vector3(1.15, 0.18, 3.0), Transform3D(Basis.IDENTITY, Vector3(10.1, 0.09, -22)),
		Color("#dfb65a"), &"lab_bump")
	_pad(Vector3(1.15, 0.24, 3.0), Transform3D(Basis.IDENTITY, Vector3(11.9, 0.12, -26)),
		Color("#dfb65a"), &"lab_bump")
	for x: float in [-22.0, 22.0]:
		_pad(Vector3(0.5, 0.6, 55), Transform3D(Basis.IDENTITY, Vector3(x, 0.3, -12)),
			Color("#c4bda9"), &"lab_ground")
	_pad(Vector3(18, 1, 3000), Transform3D(Basis.IDENTITY, Vector3(0, -0.5, -1540)), Color("#4c565a"), &"lab_ground")
	for i: int in range(185):
		Car.box(self, Vector3(0.14, 0.02, 2), Vector3(0, 0.02, -55 - i * 8), Color.WHITE)
	_pad(Vector3(30, 1, 100), Transform3D(Basis.IDENTITY, Vector3(45, -0.5, -35)), Color("#4c565a"), &"lab_ground")
	for i: int in range(10):
		_pad(Vector3(0.5, 0.7, 0.5), Transform3D(Basis.IDENTITY, Vector3(45 + (-1.0 if i % 2 == 0 else 1.0) * 2, 0.35, -12 - i * 7)), Color("#e0a54c"), &"lab_ground")
	_pad(Vector3(48, 1, 70), Transform3D(Basis.IDENTITY, Vector3(-50, -0.5, -25)), Color("#4c565a"), &"lab_ground")
	for i: int in range(36):
		var angle: float = TAU * float(i) / 36.0
		Car.box(self, Vector3(0.6, 0.02, 0.6), Vector3(-50 + cos(angle) * 13, 0.025, -25 + sin(angle) * 13), Color("#e8dcae"))
	add_child(host)
	add_child(_router)
	backend.host = host
	backend.surface_exists = _surface_exists
	backend.drivetrain_profile = Drive3DDrivetrainProfile.arcade()
	backend.drivetrain_profile.layout = Drive3DDrivetrainProfile.DriveLayout.REAR
	definition.handling.tire_grip = 1.25
	definition.handling.traction_assist = 0.65
	definition.handling.stability_assist = 0.65
	definition.handling.brake_assist = 0.7
	actor = host.clock.spawn(_actor_id, definition, backend, _driver, _spawn_poses[0])
	_router.bind(_driver)
	if actor == null:
		push_error("Driving Lab chassis spawn failed")
		return
	_visual = Car.visual(definition)
	add_child(_visual)
	_debug.mesh = _lines
	_line_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_line_material.vertex_color_use_as_albedo = true
	_line_material.no_depth_test = true
	_debug.material_override = _line_material
	add_child(_debug)
	add_child(_camera)
	_camera.current = true
	_camera.far = 350.0
	_camera.near = 0.025
	var canvas := CanvasLayer.new()
	add_child(canvas)
	_build_dashboard(canvas)
	for action: StringName in [&"maneuver_left", &"maneuver_right", &"straight", &"u_turn"]:
		_touch.regions.erase(action)
	for action: StringName in [&"reverse", &"neutral", &"drive", &"shift_down", &"shift_up"]:
		var region: Rect2 = _touch.regions[action]
		region.position.y = 0.61
		_touch.regions[action] = region
	canvas.add_child(_touch_overlay)
	_touch_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_touch_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_touch_overlay.draw.connect(_draw_touch)
	_touch_overlay.visible = false
	host.tick_boundary.connect(_boundary)
	_select_camera(0)
	_present()


func _select_location(index: int) -> void:
	_reset_slot = index

func _reset_location() -> void:
	_reset_slot = _last_spawn

func _select_source(index: int) -> void:
	_source_slot = index

func _select_profile(index: int) -> void:
	_profile_slot = index
	_grip.set_value_no_signal(1.25 if index == 0 else 1.0)

func _apply_tuning() -> void:
	if _profile_slot < 0:
		_profile_slot = _profile_index

func _cycle_camera() -> void:
	_camera_mode = (_camera_mode + 1) % 6
	_select_camera(_camera_mode)

func _select_camera(index: int) -> void:
	_camera_mode = posmod(index, CAMERA_NAMES.size())
	var profile: Drive3DCameraProfile = Drive3DCameraProfile.preset(_camera_mode as Drive3DCameraProfile.Mode)
	var cockpit: bool = _camera_mode == int(Drive3DCameraProfile.Mode.COCKPIT)
	var hood: bool = _camera_mode == int(Drive3DCameraProfile.Mode.HOOD)
	# Direct cuts between lab views. No fly-through or world-space lag.
	# Render interpolation below smooths actual motion, not camera changes.
	profile.damping_seconds = 0.0
	profile.transition_seconds = 0.0
	profile.look_ahead_seconds = 0.0
	profile.speed_fov_deg_per_m_s = 0.0
	# The lab has open viewing areas. Avoid repeated collision pull-in as
	# the chassis passes nearby obstacles. Generic library avoidance stays.
	profile.avoid_collision = false
	if cockpit:
		profile.mount_m = Car.COCKPIT_EYE_M
		profile.aim_m = Car.COCKPIT_AIM_M
		profile.base_fov_deg = 75.0
	elif hood:
		profile.mount_m = Car.HOOD_EYE_M
		profile.aim_m = Car.HOOD_AIM_M
	_camera.set_profile(profile)
	Car.set_cockpit_view(_visual, cockpit)
	_camera_label.text = "Camera: " + CAMERA_NAMES[_camera_mode]
	_render_discontinuity = true
	_camera.clear_target()
	# Also works when paused; no physics query in input callbacks.
	_commit_view(actor.get_state())

## External follow cameras track translation and heading, not suspension
## pitch/roll. The cockpit/hood keep the full local vehicle frame.
func _view_state(state: Drive3DVehicleState) -> Drive3DVehicleState:
	if _camera_mode in [int(Drive3DCameraProfile.Mode.CHASE), int(Drive3DCameraProfile.Mode.TOP_DOWN), int(Drive3DCameraProfile.Mode.ISOMETRIC)]:
		var result: Drive3DVehicleState = state.snapshot()
		var forward: Vector3 = -state.pose.basis.z
		forward.y = 0.0
		if forward.length_squared() > 0.0001:
			_camera_heading = forward.normalized()
		result.pose = Transform3D(Basis.looking_at(_camera_heading, Vector3.UP), state.pose.origin)
		return result
	return state

func _commit_view(state: Drive3DVehicleState) -> void:
	var discontinuity: bool = _render_discontinuity or _render_current == null
	if _render_current != null:
		discontinuity = discontinuity or state.actor_id != _render_current.actor_id or state.generation != _render_current.generation or state.tick <= _render_current.tick
	if discontinuity:
		_camera.clear_target()
	_camera.present(_view_state(state), actor.get_capabilities(), Drive3DContract.DELTA_SECONDS)
	_render_previous = state if discontinuity else _render_current
	_render_current = state
	_camera_previous = _camera.global_transform if discontinuity else _camera_current
	_camera_current = _camera.global_transform
	_fov_previous = _camera.fov if discontinuity else _fov_current
	_fov_current = _camera.fov
	_render_discontinuity = false
	Car.update_visual(_visual, definition, state)

func _process(_delta: float) -> void:
	if _render_current == null or _render_previous == null:
		return
	var alpha: float = clampf(Engine.get_physics_interpolation_fraction(), 0.0, 1.0)
	# Both car and camera use the same frame interval; camera and vehicle
	# cannot race ahead of one another between physics updates.
	var display: Drive3DVehicleState = _render_current.snapshot()
	display.pose = _render_previous.pose.interpolate_with(_render_current.pose, alpha)
	for i: int in range(display.wheels.size()):
		display.wheels[i].suspension_compression_m = lerpf(_render_previous.wheels[i].suspension_compression_m, _render_current.wheels[i].suspension_compression_m, alpha)
		display.wheels[i].steering_angle_rad = lerpf(_render_previous.wheels[i].steering_angle_rad, _render_current.wheels[i].steering_angle_rad, alpha)
	Car.update_visual(_visual, definition, display)
	if _camera_mode in [int(Drive3DCameraProfile.Mode.COCKPIT), int(Drive3DCameraProfile.Mode.HOOD)]:
		var profile: Drive3DCameraProfile = _camera.get_profile()
		var local_basis := Basis.looking_at((profile.aim_m - profile.mount_m).normalized(), Vector3.UP)
		_camera.global_transform = display.pose * Transform3D(local_basis, profile.mount_m)
	else:
		_camera.global_transform = _camera_previous.interpolate_with(_camera_current, alpha)
	_camera.fov = lerpf(_fov_previous, _fov_current, alpha)

func _draw_touch() -> void:
	for action: StringName in _touch.regions:
		var region: Rect2 = _touch.regions[action]
		var rect := Rect2(region.position * _touch_overlay.size, region.size * _touch_overlay.size)
		_touch_overlay.draw_rect(rect, Color(0.1, 0.2, 0.3, 0.75))
		_touch_overlay.draw_rect(rect, Color.WHITE, false, 1.0)
		_touch_overlay.draw_string(ThemeDB.fallback_font, rect.position + Vector2(5, 22), String(action), HORIZONTAL_ALIGNMENT_LEFT, -1, 15)

func _respawn(index: int) -> void:
	var next_definition: Drive3DVehicleDefinition = Car.definition()
	next_definition.handling.tire_grip = _grip.value
	next_definition.max_drive_torque_nm = _torque.value
	next_definition.handling.traction_assist = 0.65 if _tc.button_pressed else 0.0
	next_definition.handling.stability_assist = 0.65 if _stability.button_pressed else 0.0
	next_definition.handling.brake_assist = 0.7 if _abs.button_pressed else 0.0
	var profile: Drive3DDrivetrainProfile = Drive3DDrivetrainProfile.arcade() if index == 0 else Drive3DDrivetrainProfile.stunt()
	profile.automatic = _automatic.button_pressed
	profile.brake_to_reverse = _brake_to_reverse.button_pressed
	profile.downshift_policy = _downshift_policy.get_selected_id() as Drive3DDrivetrainProfile.DownshiftPolicy
	profile.layout = _layout.get_selected_id() as Drive3DDrivetrainProfile.DriveLayout
	profile.drift_assist = 0.7 if _drift.button_pressed else 0.0
	if not profile.is_valid() or not next_definition.validation_errors().is_empty():
		return
	host.clock.despawn(_actor_id)
	_actor_serial += 1
	_actor_id = StringName("coupe_%d" % _actor_serial)
	backend.drivetrain_profile = profile
	actor = host.clock.spawn(_actor_id, next_definition, backend, _driver, _spawn_poses[_last_spawn])
	definition = next_definition
	_profile_index = index
	_render_discontinuity = true
	_record_tick = -1
	_shift_until = 0
	_shift_label.text = ""

func _surface_exists(id: StringName) -> bool:
	return id in [&"lab_ground", &"lab_slope", &"lab_bump"]


func _pad(size: Vector3, pose: Transform3D, color: Color, id: StringName) -> void:
	var body := StaticBody3D.new()
	body.transform = pose
	body.collision_layer = 1
	body.collision_mask = 0
	body.set_meta(&"drive3d_surface_id", id)
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collision.shape = shape
	body.add_child(collision)
	Car.box(body, size, Vector3.ZERO, color)
	add_child(body)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_driver.release_inputs()


func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey:
		return
	var key := event as InputEventKey
	if not key.pressed or key.echo:
		return
	match key.physical_keycode:
		KEY_R, KEY_F1: _reset_slot = 0
		KEY_F2: _reset_slot = 1
		KEY_F3: _reset_slot = 2
		KEY_F4: _reset_slot = 3
		KEY_F5: _reset_slot = 4
		KEY_F6: _reset_slot = 5
		KEY_C: _cycle_camera()
		KEY_P: _toggle_pause = true
		KEY_V: _toggle_debug = true


func _boundary(_tick: int, _ok: bool) -> void:
	if _source_slot >= 0:
		var sources: Array[Drive3DInputController] = [_keyboard, _gamepad, _touch]
		if host.clock.transfer_controller(_actor_id, sources[_source_slot]):
			_driver = sources[_source_slot]
			_router.bind(_driver)
			_touch_overlay.visible = _source_slot == 2
			_touch_overlay.queue_redraw()
		_source_slot = -1
	if _profile_slot >= 0:
		_respawn(_profile_slot)
		_profile_slot = -1
		if actor == null:
			push_error("Driving Lab respawn failed")
			host.shutdown()
			return
	if _reset_slot >= 0:
		host.clock.reset(_actor_id, _spawn_poses[_reset_slot])
		if actor.is_paused():
			host.clock.pause_actor(_actor_id, false)
		_last_spawn = _reset_slot
		_render_discontinuity = true
		_record_tick = -1
		_shift_until = 0
		_shift_label.text = ""
		_reset_slot = -1
	if _toggle_pause:
		host.clock.pause_actor(_actor_id, not actor.is_paused())
		_toggle_pause = false
	if _toggle_debug:
		_show_debug = not _show_debug
		_toggle_debug = false
	actor.drain_events()
	_present()


func _line(start: Vector3, end: Vector3, color: Color) -> void:
	_lines.surface_set_color(color)
	_lines.surface_add_vertex(start)
	_lines.surface_set_color(color)
	_lines.surface_add_vertex(end)


func _present() -> void:
	var state: Drive3DVehicleState = actor.get_state()
	_commit_view(state)
	_present_dashboard(state)
	_telemetry.present_actor(actor)
	_debug.visible = _show_debug and _camera_mode != int(Drive3DCameraProfile.Mode.COCKPIT)
	_lines.clear_surfaces()
	_lines.surface_begin(Mesh.PRIMITIVE_LINES)
	var com: Vector3 = state.pose * definition.center_of_mass_m
	for axis: Vector3 in [Vector3.RIGHT, Vector3.UP, Vector3.BACK]:
		_line(com - axis * 0.25, com + axis * 0.25, Color.MAGENTA)
	_line(com, com + state.linear_velocity_m_s * 0.35, Color.CYAN)
	for i: int in range(definition.wheels.size()):
		var wheel: Drive3DWheelDefinition = definition.wheels[i]
		var entry: Drive3DWheelState = state.wheels[i]
		var mount: Vector3 = state.pose * wheel.mount_position_m
		var end: Vector3 = mount - state.pose.basis.y * (wheel.radius_m + wheel.suspension_travel_m)
		_line(mount, end, Color.ORANGE if not entry.grounded else Color.WHITE)
		if entry.grounded:
			_line(mount, entry.contact_position_m, Color.LIME_GREEN)
			_line(entry.contact_position_m, entry.contact_position_m + entry.contact_normal * 0.45, Color.YELLOW)
	for sample: Dictionary in backend.force_samples():
		if sample["grounded"]:
			var point: Vector3 = sample["point"]
			var force: Vector3 = sample["suspension_force_n"]
			_line(point, point + force / definition.mass_kg * 0.18, Color.DEEP_SKY_BLUE)
	_lines.surface_end()
	var status: String = "FAULT (R to recover)" if actor.is_faulted() else ("PAUSED" if actor.is_paused() else "LIVE")
	var text: String = "DRIVE-3D / CHASSIS LAB   |   %s   |   tick %d   |   %.1f km/h\n" % [status, state.tick, state.speed_m_s() * 3.6]
	text += "WASD / arrows   Space: handbrake   1/2/3: R/N/D   Q/E: shift\nR/F1: flat   F2: slope   F3: bumps   F4: straight   F5: slalom   F6: drift\n"
	text += "Green: contacts   Yellow: normal   Blue: load   Cyan: velocity   Pink: COM\n"
	var samples: Array[Dictionary] = backend.force_samples()
	for i: int in range(state.wheels.size()):
		var entry: Drive3DWheelState = state.wheels[i]
		var load: float = 0.0
		if i < samples.size():
			var force: Vector3 = samples[i]["suspension_force_n"]
			load = force.length()
		text += "%s   %s   %.0f mm   %.0f N   %s\n" % [entry.wheel_id,
			"CONTACT" if entry.grounded else "AIR", entry.suspension_compression_m * 1000.0, load,
			entry.surface_id]
	_hud.text = text
	if _touch_overlay.visible:
		_touch_overlay.queue_redraw()

func _button(parent: Control, title: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = title
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = Vector2(42, 32)
	button.pressed.connect(callback)
	parent.add_child(button)
	return button

func _build_dashboard(canvas: CanvasLayer) -> void:
	_lab_window = get_window()
	_original_scale = _lab_window.content_scale_size
	_original_aspect = _lab_window.content_scale_aspect
	_lab_window.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	_lab_window.size_changed.connect(_layout_dashboard)
	var panel := PanelContainer.new()
	_dashboard_panel = panel
	panel.position = Vector2(8, 8)
	canvas.add_child(panel)
	var ui := VBoxContainer.new()
	panel.add_child(ui)
	var headline := HBoxContainer.new()
	ui.add_child(headline)
	_gear_label.add_theme_font_size_override("font_size", 42)
	_gear_label.custom_minimum_size.x = 65
	headline.add_child(_gear_label)
	_dash.add_theme_font_size_override("font_size", 20)
	headline.add_child(_dash)
	_tach.max_value = 6800.0
	_tach.show_percentage = false
	_tach.draw.connect(func() -> void:
		var width: float = _tach.size.x * 300.0 / _tach.max_value
		_tach.draw_rect(Rect2(_tach.size.x - width, 0.0, width, _tach.size.y), Color(0.9, 0.17, 0.12, 0.65))
	)
	_tach.custom_minimum_size = Vector2(295, 18)
	ui.add_child(_tach)
	_pedals.add_theme_font_size_override("font_size", 15)
	ui.add_child(_pedals)
	_shift_label.add_theme_font_size_override("font_size", 15)
	ui.add_child(_shift_label)
	var gears := HBoxContainer.new()
	ui.add_child(gears)
	for entry: Array in [["R", Drive3DDrivingCommand.GearRequest.REVERSE], ["N", Drive3DDrivingCommand.GearRequest.NEUTRAL], ["D", Drive3DDrivingCommand.GearRequest.DRIVE], ["−", Drive3DDrivingCommand.GearRequest.SHIFT_DOWN], ["+", Drive3DDrivingCommand.GearRequest.SHIFT_UP]]:
		var gear_button: Button = _button(gears, entry[0], _request_gear.bind(entry[1]))
		gear_button.name = "GearRequest%d" % int(entry[1])
	_button(gears, "Setup", _toggle_settings)
	var quick := HBoxContainer.new()
	ui.add_child(quick)
	_button(quick, "Reset", _reset_location)
	_button(quick, "Straight", _select_location.bind(3))
	_button(quick, "Camera", _cycle_camera)
	_button(quick, "Pause", func() -> void: _toggle_pause = true)
	var camera_row := HBoxContainer.new()
	ui.add_child(camera_row)
	_camera_label.text = "Camera: Chase"
	_camera_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	camera_row.add_child(_camera_label)
	_button(camera_row, "Assists", _open_assists)
	_assists_status.add_theme_font_size_override("font_size", 12)
	ui.add_child(_assists_status)
	canvas.add_child(_settings)
	_settings.position = Vector2(335, 8)
	_settings.size = Vector2(295, 300)
	_settings_tabs.custom_minimum_size = Vector2(285, 150)
	_settings.add_child(_settings_tabs)
	_setup_scroll.name = "Setup"
	_setup_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_settings_tabs.add_child(_setup_scroll)
	var settings := VBoxContainer.new()
	settings.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_setup_scroll.add_child(settings)
	_assists_scroll.name = "Assists"
	_assists_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_settings_tabs.add_child(_assists_scroll)
	var assists := VBoxContainer.new()
	assists.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_assists_scroll.add_child(assists)
	var assistance_help := Label.new()
	assistance_help.text = "Assists (on/off) · changes reset car"
	assistance_help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	assists.add_child(assistance_help)
	var bar := HBoxContainer.new()
	settings.add_child(bar)
	for n: int in range(3):
		_button(bar, ["Keys", "Pad", "Touch"][n], _select_source.bind(n))
	var profiles := HBoxContainer.new()
	settings.add_child(profiles)
	_button(profiles, "Arcade", _select_profile.bind(0))
	_button(profiles, "Stunt", _select_profile.bind(1))
	_automatic.text = "Automatic (off = manual)"
	_automatic.button_pressed = true
	_automatic.focus_mode = Control.FOCUS_NONE
	settings.add_child(_automatic)
	_brake_to_reverse.text = "Brake-to-reverse"
	_brake_to_reverse.focus_mode = Control.FOCUS_NONE
	settings.add_child(_brake_to_reverse)
	_brake_to_reverse.toggled.connect(func(_value: bool) -> void: _apply_tuning())
	_downshift_policy.add_item("Arcade downshift", Drive3DDrivetrainProfile.DownshiftPolicy.ARCADE)
	_downshift_policy.add_item("Protected downshift", Drive3DDrivetrainProfile.DownshiftPolicy.PROTECTED)
	_downshift_policy.select(0)
	_downshift_policy.focus_mode = Control.FOCUS_NONE
	settings.add_child(_downshift_policy)
	_downshift_policy.item_selected.connect(func(_value: int) -> void: _apply_tuning())
	_layout.add_item("FWD", Drive3DDrivetrainProfile.DriveLayout.FRONT)
	_layout.add_item("RWD", Drive3DDrivetrainProfile.DriveLayout.REAR)
	_layout.add_item("AWD", Drive3DDrivetrainProfile.DriveLayout.ALL)
	_layout.select(1)
	_layout.focus_mode = Control.FOCUS_NONE
	settings.add_child(_layout)
	for pair: Array in [[_tc, "Traction control"], [_stability, "Stability assistance"], [_abs, "ABS"], [_drift, "Drift assistance"]]:
		var toggle := pair[0] as CheckButton
		toggle.text = pair[1]
		toggle.button_pressed = true
		toggle.focus_mode = Control.FOCUS_NONE
		assists.add_child(toggle)
	_automatic.toggled.connect(func(_value: bool) -> void: _apply_tuning())
	_layout.item_selected.connect(func(_value: int) -> void: _apply_tuning())
	for toggle: CheckButton in [_tc, _stability, _abs, _drift]:
		toggle.toggled.connect(func(_value: bool) -> void: _apply_tuning())
	_grip.min_value = 0.3
	_grip.max_value = 2.0
	_grip.step = 0.05
	_grip.value = definition.handling.tire_grip
	_grip.prefix = "Grip "
	assists.add_child(_grip)
	_grip.value_changed.connect(func(_value: float) -> void: _apply_tuning())
	_torque.min_value = 80.0
	_torque.max_value = 500.0
	_torque.step = 10.0
	_torque.value = definition.max_drive_torque_nm
	_torque.prefix = "Engine Nm "
	settings.add_child(_torque)
	_button(settings, "Apply tuning + reset", _apply_tuning)
	var locations := OptionButton.new()
	for name_text: String in ["Flat", "Slope", "Bumps", "Transmission straight", "Slalom", "Drift"]:
		locations.add_item(name_text)
	locations.item_selected.connect(_select_location)
	settings.add_child(locations)
	_record.text = "Record acceleration (CSV)"
	_record.toggled.connect(_toggle_record)
	settings.add_child(_record)
	var help := Label.new()
	help.text = "WASD / arrows · Space brake\n1/2/3 R/N/D · Q/E shift\nV debug · C camera · P pause"
	settings.add_child(help)
	var slip_heading := Label.new()
	slip_heading.text = "Live tire slip: ratio / angle (deg)"
	assists.add_child(slip_heading)
	_slip_label.add_theme_font_size_override("font_size", 13)
	_slip_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	assists.add_child(_slip_label)
	var telemetry_scroll := ScrollContainer.new()
	telemetry_scroll.name = "Telemetry"
	telemetry_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_settings_tabs.add_child(telemetry_scroll)
	var telemetry_box := VBoxContainer.new()
	telemetry_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	telemetry_scroll.add_child(telemetry_box)
	_telemetry.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_telemetry.add_theme_font_size_override("font_size", 12)
	telemetry_box.add_child(_telemetry)
	telemetry_box.add_child(_hud)
	_hud.add_theme_font_size_override("font_size", 12)
	_hud.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_settings.visible = true
	_layout_dashboard()

func _layout_dashboard() -> void:
	if not is_instance_valid(_lab_window):
		return
	var portrait: bool = _lab_window.size.x < _lab_window.size.y
	var target := Vector2i(390, 640) if portrait else Vector2i(640, 360)
	if _lab_window.content_scale_size != target:
		_lab_window.content_scale_size = target
	var viewport_size: Vector2 = get_viewport().get_visible_rect().size
	var top: float = maxf(250.0, _dashboard_panel.position.y + _dashboard_panel.size.y + 8.0)
	_settings.position = Vector2(8, top) if portrait else Vector2(335, 8)
	_settings.size = Vector2(295, maxf(150.0, viewport_size.y - _settings.position.y - 8.0))

func _exit_tree() -> void:
	if is_instance_valid(_lab_window):
		if _lab_window.size_changed.is_connected(_layout_dashboard):
			_lab_window.size_changed.disconnect(_layout_dashboard)
		_lab_window.content_scale_size = _original_scale
		_lab_window.content_scale_aspect = _original_aspect
	_record_file = null

func _toggle_settings() -> void:
	if _settings.visible and _settings_tabs.current_tab == 0:
		_settings.visible = false
	else:
		_settings_tabs.current_tab = 0
		_settings.visible = true

func _open_assists() -> void:
	if _settings.visible and _settings_tabs.current_tab == 1:
		_settings.visible = false
	else:
		_settings_tabs.current_tab = 1
		_settings.visible = true

func _request_gear(request: Drive3DDrivingCommand.GearRequest) -> void:
	_driver.request_gear(request)

func _toggle_record(enabled: bool) -> void:
	_record_tick = -1
	_record_file = null
	_record.text = "Record acceleration (CSV)"
	if enabled:
		_record_file = FileAccess.open("user://transmission.csv", FileAccess.WRITE)
		if _record_file != null:
			_record_file.store_line("tick,seconds,speed_m_s,rpm,gear,engine_nm,wheel_nm,accel_m_s2,throttle,brake,limiter,propulsion_engine_nm,engine_braking_nm,propulsion_wheel_nm,engine_brake_wheel_nm,shift_rejected,projected_shift_rpm,gear_speed_limit_m_s,overspeed_braking_nm,overspeed_active,effective_throttle,effective_brake,brake_to_reverse,direction_blocked")
			_record_file.flush()
			_record.text = "Recording: user://transmission.csv"
		else:
			_record.set_pressed_no_signal(false)

func _present_dashboard(state: Drive3DVehicleState) -> void:
	var data: Dictionary = backend.drivetrain_diagnostic()
	if data.is_empty():
		return
	_assists_status.text = "TC %s · ABS %s · STAB %s · DRIFT %s" % [
		"ON" if definition.handling.traction_assist > 0.0 else "OFF",
		"ON" if definition.handling.brake_assist > 0.0 else "OFF",
		"ON" if definition.handling.stability_assist > 0.0 else "OFF",
		"ON" if _drift.button_pressed else "OFF"]
	var slip_lines := PackedStringArray()
	for wheel: Drive3DWheelState in state.wheels:
		slip_lines.append("%s: %+.2f / %+.1f°" % [wheel.wheel_id, wheel.longitudinal_slip, rad_to_deg(wheel.lateral_slip_rad)] if wheel.grounded else "%s: AIR" % wheel.wheel_id)
	_slip_label.text = "\n".join(slip_lines)
	var gear: int = state.gear
	_gear_label.text = "R" if gear < 0 else ("N" if gear == 0 else str(gear))
	_dash.text = "%03.0f km/h  %s\n%s · %s" % [state.speed_m_s() * 3.6, "AUTO" if data["automatic"] else "MANUAL", "ARCADE" if _profile_index == 0 else "STUNT", _layout.get_item_text(_layout.selected)]
	_tach.max_value = float(data["redline_rpm"])
	_tach.value = state.engine_rpm
	_tach.queue_redraw()
	_tach.modulate = Color.TOMATO if state.engine_rpm >= _tach.max_value - 300.0 else Color.WHITE
	_pedals.text = "%4.0f RPM / %.0f REDLINE  %s\nT %3.0f%%   B %3.0f%%    %.2f × %.2f\nEngine %+.0f Nm  Wheels %+.0f Nm\nEngine brake %.0f Nm" % [state.engine_rpm, data["redline_rpm"], "LIMIT" if data["limiter_active"] else "", float(data["effective_throttle"]) * 100.0, float(data["effective_brake"]) * 100.0, data["gear_ratio"], data["final_drive"], data["engine_torque_nm"], data["wheel_torque_nm"], float(data["engine_braking_nm"]) + float(data["overspeed_braking_nm"])]
	var limit: float = float(data["gear_speed_limit_m_s"]) * 3.6
	_pedals.text += "\nGear limit: %.0f km/h" % limit if gear != 0 else "\nGear limit: —"
	if data["brake_to_reverse"]:
		_pedals.text += "\nDirectional pedals: W forward / S reverse"
	if data["direction_blocked"]:
		_shift_label.text = "STOP TO CHANGE DIRECTION"
		_shift_until = state.tick + 90
	elif data["overspeed_active"]:
		_shift_label.text = "GEAR LIMIT — SLOWING"
		_shift_until = state.tick + 45
	elif data["shift_rejected"]:
		_shift_until = state.tick + 90
		_shift_label.text = "SHIFT BLOCKED: %.0f RPM" % float(data["projected_shift_rpm"])
	elif data["gear"] != data["previous_gear"]:
		_shift_until = state.tick + 45
		var prior: int = data["previous_gear"]
		_shift_label.text = "SHIFT %s → %s" % ["R" if prior < 0 else ("N" if prior == 0 else str(prior)), _gear_label.text]
	elif state.tick > _shift_until or _shift_label.text.is_empty():
		_shift_label.text = "ENGINE BRAKING" if float(data["engine_braking_nm"]) > 1.0 and float(data["engine_torque_nm"]) < 0.0 else "GEAR HELD"
	if actor.is_faulted():
		_shift_label.text = "FAULT — Reset"
	elif actor.is_paused():
		_shift_label.text = "PAUSED"
	if _record_file != null and state.tick != _record_tick:
		var speed: float = state.signed_forward_speed_m_s()
		var acceleration: float = (speed - _record_previous_speed) / Drive3DContract.DELTA_SECONDS if _record_tick >= 0 else 0.0
		_record_file.store_line("%d,%.4f,%.5f,%.2f,%d,%.3f,%.3f,%.4f,%.3f,%.3f,%s,%.3f,%.3f,%.3f,%.3f,%s,%.1f,%.4f,%.3f,%s,%.3f,%.3f,%s,%s" % [state.tick, state.tick * Drive3DContract.DELTA_SECONDS, speed, state.engine_rpm, gear, data["engine_torque_nm"], data["wheel_torque_nm"], acceleration, data["throttle"], data["brake"], str(data["limiter_active"]), data["propulsion_engine_nm"], data["engine_braking_nm"], data["propulsion_wheel_nm"], data["engine_brake_wheel_nm"], str(data["shift_rejected"]), data["projected_shift_rpm"], data["gear_speed_limit_m_s"], data["overspeed_braking_nm"], str(data["overspeed_active"]), data["effective_throttle"], data["effective_brake"], str(data["brake_to_reverse"]), str(data["direction_blocked"])])
		_record_previous_speed = speed
		_record_tick = state.tick
		if state.tick % 60 == 0:
			_record_file.flush()
