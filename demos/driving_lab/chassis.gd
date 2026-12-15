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
var _grip := SpinBox.new()
var _torque := SpinBox.new()
var _touch_overlay := Control.new()
var _telemetry := Drive3DTelemetryPanel.new()
var _camera_mode: int = 0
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
	_pad(Vector3(12, 1, 230), Transform3D(Basis.IDENTITY, Vector3(0, -0.5, -156)), Color("#4c565a"), &"lab_ground")
	for i: int in range(22):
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
	_camera.set_profile(Drive3DCameraProfile.preset(Drive3DCameraProfile.Mode.CHASE))
	_camera.far = 350.0
	var canvas := CanvasLayer.new()
	add_child(canvas)
	var panel := ColorRect.new()
	panel.color = Color(0.025, 0.04, 0.06, 0.88)
	panel.position = Vector2(12, 12)
	panel.size = Vector2(680, 220)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.add_child(panel)
	_hud.position = Vector2(12, 8)
	_hud.add_theme_font_size_override("font_size", 17)
	panel.add_child(_hud)
	var ui := VBoxContainer.new()
	ui.position = Vector2(12, 235)
	canvas.add_child(ui)
	var bar := HBoxContainer.new()
	ui.add_child(bar)
	for i: int in range(3):
		var button := Button.new()
		button.text = ["Keyboard", "Gamepad", "Touch"][i]
		button.focus_mode = Control.FOCUS_NONE
		button.pressed.connect(_select_source.bind(i))
		bar.add_child(button)
	for i: int in range(2):
		var button := Button.new()
		button.text = ["Arcade", "Stunt"][i]
		button.focus_mode = Control.FOCUS_NONE
		button.pressed.connect(_select_profile.bind(i))
		bar.add_child(button)
	var camera_button := Button.new()
	camera_button.text = "Camera (C)"
	camera_button.focus_mode = Control.FOCUS_NONE
	camera_button.pressed.connect(_cycle_camera)
	bar.add_child(camera_button)
	var tuning := HBoxContainer.new()
	ui.add_child(tuning)
	var grip_label := Label.new()
	grip_label.text = "Grip:"
	tuning.add_child(grip_label)
	_grip.min_value = 0.3
	_grip.max_value = 2.0
	_grip.step = 0.05
	_grip.value = definition.handling.tire_grip
	tuning.add_child(_grip)
	var torque_label := Label.new()
	torque_label.text = "Engine Nm:"
	tuning.add_child(torque_label)
	_torque.min_value = 80.0
	_torque.max_value = 500.0
	_torque.step = 10.0
	_torque.value = definition.max_drive_torque_nm
	tuning.add_child(_torque)
	var apply := Button.new()
	apply.text = "Apply tuning + respawn"
	apply.focus_mode = Control.FOCUS_NONE
	apply.pressed.connect(_apply_tuning)
	tuning.add_child(apply)
	var locations := OptionButton.new()
	locations.focus_mode = Control.FOCUS_NONE
	for name_text: String in ["Flat", "Slope", "Bumps", "Straight", "Slalom", "Drift"]:
		locations.add_item(name_text)
	locations.item_selected.connect(_select_location)
	tuning.add_child(locations)
	var reset_button := Button.new()
	reset_button.text = "Reset"
	reset_button.focus_mode = Control.FOCUS_NONE
	reset_button.pressed.connect(_reset_location)
	tuning.add_child(reset_button)
	_telemetry.add_theme_font_size_override("font_size", 13)
	_telemetry.add_theme_color_override("font_outline_color", Color.BLACK)
	_telemetry.add_theme_constant_override("outline_size", 4)
	ui.add_child(_telemetry)
	for action: StringName in [&"maneuver_left", &"maneuver_right", &"straight", &"u_turn"]:
		_touch.regions.erase(action)
	canvas.add_child(_touch_overlay)
	_touch_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_touch_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_touch_overlay.draw.connect(_draw_touch)
	_touch_overlay.visible = false
	host.tick_boundary.connect(_boundary)
	_present()


func _select_location(index: int) -> void:
	_reset_slot = index

func _reset_location() -> void:
	_reset_slot = _last_spawn

func _select_source(index: int) -> void:
	_source_slot = index

func _select_profile(index: int) -> void:
	_profile_slot = index
	_grip.value = 1.25 if index == 0 else 1.0

func _apply_tuning() -> void:
	_profile_slot = _profile_index

func _cycle_camera() -> void:
	_camera_mode = (_camera_mode + 1) % 6
	_camera.set_profile(Drive3DCameraProfile.preset(_camera_mode as Drive3DCameraProfile.Mode))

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
	next_definition.handling.traction_assist = 0.65 if index == 0 else 0.0
	next_definition.handling.stability_assist = 0.65 if index == 0 else 0.0
	next_definition.handling.brake_assist = 0.7 if index == 0 else 0.0
	var profile: Drive3DDrivetrainProfile = Drive3DDrivetrainProfile.arcade() if index == 0 else Drive3DDrivetrainProfile.stunt()
	if not profile.is_valid() or not next_definition.validation_errors().is_empty():
		return
	host.clock.despawn(_actor_id)
	_actor_serial += 1
	_actor_id = StringName("coupe_%d" % _actor_serial)
	backend.drivetrain_profile = profile
	actor = host.clock.spawn(_actor_id, next_definition, backend, _driver, _spawn_poses[_last_spawn])
	definition = next_definition
	_profile_index = index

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
	Car.update_visual(_visual, definition, state)
	_camera.present_actor(actor, Drive3DContract.DELTA_SECONDS, host.clock.is_paused(), get_world_3d().direct_space_state)
	_telemetry.present_actor(actor)
	_debug.visible = _show_debug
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
