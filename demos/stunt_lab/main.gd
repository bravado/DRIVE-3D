extends Node3D

const Car = preload("res://demos/driving_lab/lab_car.gd")
const Fixtures = preload("res://demos/stunt_lab/fixtures.gd")
var host := Drive3DPhysicsHost.new()
var backend := Drive3DPhysicalDynamics.new()
var actor: Drive3DVehicleActor
var catalog := Drive3DSurfaceCatalog.standard()
var definition: Drive3DVehicleDefinition
var _driver := Drive3DKeyboardController.new()
var _router := Drive3DInputRouter.new()
var _camera := Drive3DVehicleCamera.new()
var _visual: Node3D
var _hud := Label.new()
var _location := OptionButton.new()
var _handling := OptionButton.new()
var _automatic := CheckButton.new()
var _reset := Button.new()
var _pause := Button.new()
var _camera_button := Button.new()
var _message := Label.new()
var _index: int = 0
var _serial: int = 0
var _mode: int = 0
var _requested: int = -1
var _retune: bool = false
var _pause_requested: bool = false
var _last_event: String = "No impact / landing yet"
var _debug := MeshInstance3D.new()
var _lines := ImmediateMesh.new()

func _ready() -> void:
	var environment := WorldEnvironment.new()
	environment.environment = Environment.new()
	environment.environment.background_mode = Environment.BG_COLOR
	environment.environment.background_color = Color("#a9c4d6")
	environment.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.environment.ambient_light_color = Color("#e9f1ff")
	environment.environment.ambient_light_energy = 0.9
	add_child(environment)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, -30, 0)
	sun.shadow_enabled = true
	add_child(sun)
	if not Fixtures.build(self):
		push_error("Stunt Lab fixture validation failed")
		return
	add_child(host)
	add_child(_router)
	_router.bind(_driver)
	add_child(_camera)
	_camera.current = true
	_camera.far = 450.0
	_debug.mesh = _lines
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.vertex_color_use_as_albedo = true
	material.no_depth_test = true
	_debug.material_override = material
	add_child(_debug)
	_build_ui()
	backend.host = host
	backend.chassis_mask = 7
	backend.surface_exists = catalog.contains
	backend.surface_properties = catalog.resolve
	_spawn()
	if actor == null:
		push_error("Stunt Lab spawn failed")
		return
	_select_camera()
	host.tick_boundary.connect(_boundary)
	_present()

func _build_ui() -> void:
	var canvas := CanvasLayer.new()
	add_child(canvas)
	var margin := MarginContainer.new()
	margin.position = Vector2(12, 10)
	canvas.add_child(margin)
	var column := VBoxContainer.new()
	margin.add_child(column)
	var title := Label.new()
	title.text = "DRIVE-3D / STUNT LAB"
	title.add_theme_font_size_override("font_size", 24)
	column.add_child(title)
	for name_text: String in Fixtures.NAMES:
		_location.add_item(name_text)
	column.add_child(_location)
	_location.item_selected.connect(func(index: int) -> void: _requested = index)
	_handling.add_item("Stunt (unassisted)")
	_handling.add_item("Arcade (tire assists)")
	column.add_child(_handling)
	_handling.item_selected.connect(func(_index_value: int) -> void: _retune = true)
	_automatic.text = "Automatic transmission"
	_automatic.button_pressed = true
	column.add_child(_automatic)
	_automatic.toggled.connect(func(_value: bool) -> void: _retune = true)
	_reset.text = "Recover / R"
	_reset.pressed.connect(func() -> void: _requested = _index)
	column.add_child(_reset)
	_pause.text = "Pause / P"
	_pause.pressed.connect(func() -> void: _pause_requested = true)
	column.add_child(_pause)
	_camera_button.text = "Camera / C"
	_camera_button.pressed.connect(_cycle_camera)
	column.add_child(_camera_button)
	_message.text = "W/S drive/brake | A/D steer | Q/E gears | Space handbrake"
	_message.add_theme_font_size_override("font_size", 13)
	column.add_child(_message)
	_hud.add_theme_font_size_override("font_size", 13)
	_hud.add_theme_color_override("font_color", Color.WHITE)
	_hud.add_theme_color_override("font_outline_color", Color("#17212b"))
	_hud.add_theme_constant_override("outline_size", 5)
	column.add_child(_hud)

func _spawn() -> void:
	definition = Fixtures.loop_definition() if _index == 10 else Car.definition()
	backend.drivetrain_profile = Drive3DDrivetrainProfile.stunt() if _handling.selected == 0 else Drive3DDrivetrainProfile.arcade()
	backend.drivetrain_profile.automatic = _automatic.button_pressed
	if _handling.selected == 1:
		definition.handling.tire_grip = 1.25
		definition.handling.traction_assist = 0.65
		definition.handling.brake_assist = 0.7
		definition.handling.stability_assist = 0.65
	actor = host.clock.spawn(StringName("stunt_%d" % _serial), definition, backend, _driver, Fixtures.spawn_pose(_index))
	if actor == null:
		return
	if _visual == null:
		_visual = Car.visual(definition)
		add_child(_visual)
	_camera.clear_target()

func _cycle_camera() -> void:
	_mode = (_mode + 1) % 5
	_select_camera()

func _select_camera() -> void:
	var profile: Drive3DCameraProfile = Drive3DCameraProfile.preset(_mode as Drive3DCameraProfile.Mode)
	profile.damping_seconds = 0.0
	profile.transition_seconds = 0.0
	profile.look_ahead_seconds = 0.0
	profile.speed_fov_deg_per_m_s = 0.0
	profile.avoid_collision = false
	if _mode == 1:
		profile.mount_m = Car.COCKPIT_EYE_M
		profile.aim_m = Car.COCKPIT_AIM_M
	elif _mode == 2:
		profile.mount_m = Car.HOOD_EYE_M
		profile.aim_m = Car.HOOD_AIM_M
	_camera.set_profile(profile)
	_camera.clear_target()
	Car.set_cockpit_view(_visual, _mode == 1)
	_camera_button.text = "Camera: " + ["Chase", "Cockpit", "Hood", "Top-down", "Isometric"][_mode] + " / C"

func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey:
		return
	var key := event as InputEventKey
	if not key.pressed or key.echo:
		return
	match key.physical_keycode:
		KEY_R: _requested = _index
		KEY_P: _pause_requested = true
		KEY_C: _cycle_camera()

func _boundary(_tick: int, _ok: bool) -> void:
	if actor == null:
		return
	for event: Drive3DVehicleEvent in actor.drain_events():
		if event.kind == Drive3DVehicleEvent.Kind.COLLISION:
			_last_event = "Impact %s: %.1f N s at %s" % [event.subject_id, event.impulse_ns, event.position_m]
		elif event.kind == Drive3DVehicleEvent.Kind.LANDED:
			_last_event = "Landed at tick %d" % event.tick
		elif event.kind == Drive3DVehicleEvent.Kind.AIRBORNE:
			_last_event = "Airborne at tick %d" % event.tick
	if _requested >= 0 or _retune:
		var next: int = _requested if _requested >= 0 else _index
		if backend.can_recover_at(Fixtures.spawn_pose(next)):
			var change_vehicle: bool = (next == 10) != (_index == 10)
			_index = next
			_location.select(_index)
			if _retune or change_vehicle:
				host.clock.despawn(actor.actor_id())
				_serial += 1
				_spawn()
			else:
				host.clock.reset(actor.actor_id(), Fixtures.spawn_pose(_index))
				if actor.is_paused():
					host.clock.pause_actor(actor.actor_id(), false)
			_camera.clear_target()
			_last_event = "Recovered: " + Fixtures.NAMES[_index]
		else:
			_location.select(_index)
			_last_event = "Recovery blocked: unsupported or occupied checkpoint"
		_requested = -1
		_retune = false
	if actor == null:
		host.shutdown()
		return
	if _pause_requested:
		host.clock.pause_actor(actor.actor_id(), not actor.is_paused())
		_pause_requested = false
	_present()

func _line(a: Vector3, b: Vector3, color: Color) -> void:
	_lines.surface_set_color(color)
	_lines.surface_add_vertex(a)
	_lines.surface_set_color(color)
	_lines.surface_add_vertex(b)

func _present() -> void:
	var state: Drive3DVehicleState = actor.get_state()
	Car.update_visual(_visual, definition, state)
	_camera.present(state, actor.get_capabilities(), Drive3DContract.DELTA_SECONDS)
	var lines := PackedStringArray()
	lines.append("%s | %s | tick %d" % [Fixtures.NAMES[_index], "CONTACT" if state.grounded else "AIRBORNE", state.tick])
	lines.append("%.1f km/h | gear %d | %.0f RPM" % [state.speed_m_s() * 3.6, state.gear, state.engine_rpm])
	lines.append("FAULT" if actor.is_faulted() else ("PAUSED" if actor.is_paused() else "Physical / no adhesion"))
	lines.append(_last_event)
	var samples: Array[Dictionary] = backend.force_samples()
	_lines.clear_surfaces()
	_lines.surface_begin(Mesh.PRIMITIVE_LINES)
	for i: int in range(state.wheels.size()):
		var wheel: Drive3DWheelState = state.wheels[i]
		var sample: Dictionary = samples[i] if i < samples.size() else {}
		var mount: Vector3 = state.pose * definition.wheels[i].mount_position_m
		if wheel.grounded:
			_line(mount, wheel.contact_position_m, Color.GREEN)
			_line(wheel.contact_position_m, wheel.contact_position_m + wheel.contact_normal, Color.YELLOW)
		else:
			_line(mount, mount - state.pose.basis.y * 0.59, Color.ORANGE)
		var support: Vector3 = sample.get("suspension_force_n", Vector3.ZERO)
		var tire: Vector3 = sample.get("tangent_force_n", Vector3.ZERO)
		if bool(sample.get("grounded", false)):
			var point: Vector3 = sample["point"]
			_line(point, point + support * 0.0002, Color.CYAN)
			_line(point, point + tire * 0.0002, Color.MAGENTA)
		lines.append("%s %s | grip %.2f/%.2f | slip %.2f/%.2f | %.0f N" % [
			wheel.wheel_id, wheel.surface_id if wheel.grounded else "AIR",
			float(sample.get("longitudinal_grip", 0.0)), float(sample.get("lateral_grip", 0.0)),
			wheel.longitudinal_slip, wheel.lateral_slip_rad, support.length()])
	_lines.surface_end()
	_hud.text = "\n".join(lines)
