extends Node3D
## Standalone composition. The physics host owns all motion and lifecycle.
var host := Drive3DPhysicsHost.new()
var camera := Drive3DVehicleCamera.new()
var actors: Array[Drive3DVehicleActor] = []
var backends: Array[Drive3DPhysicalDynamics] = []
var views: Array[Drive3DVehiclePresentation] = []
var models: Array[Drive3DPresentationDefinition] = []
var _keyboard := Drive3DKeyboardController.new()
var _touch := Drive3DTouchController.new()
var _driver: Drive3DInputController = _keyboard
var _router := Drive3DInputRouter.new()
var _selected: int = 0
var _mode: int = 0
var _pending_select: int = -1
var _pending_tuning: bool = false
var _pending_reset: bool = false
var _pending_pause: bool = false
var _pending_source: bool = false
var _shutdown_requested: bool = false
var shutdown_complete: bool = false
var _serial: int = 0
var _surface_catalog: Dictionary = {}
var _previous_camera := Transform3D.IDENTITY
var _current_camera := Transform3D.IDENTITY
var _previous_state: Drive3DVehicleState
var _current_state: Drive3DVehicleState
var _camera_cut: bool = true
var _model_select := OptionButton.new()
var _handling := OptionButton.new()
var _transmission := CheckButton.new()
var _paint := ColorPickerButton.new()
var _mute := CheckButton.new()
var _effects := CheckButton.new()
var _volume := HSlider.new()
var _source := CheckButton.new()
var _status := Label.new()
var _touch_overlay := Control.new()
var _settings := VBoxContainer.new()
var _panel := PanelContainer.new()
var _original_scale: Vector2i
var _original_aspect: Window.ContentScaleAspect
const CAMERA_NAMES: Array[String] = ["Chase", "Cockpit", "Hood", "Top-down", "Isometric", "Trackside"]

func _ready() -> void:
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("#95b5ce")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color("#e2edf5")
	env.environment.ambient_light_energy = 0.9
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55, -35, 0)
	sun.light_energy = 1.1
	sun.shadow_enabled = true
	add_child(sun)
	_surface(&"show_asphalt", &"asphalt", 1.0, 0.015)
	_surface(&"show_gravel", &"gravel", 0.65, 0.05)
	_surface(&"show_dirt", &"dirt", 0.55, 0.07)
	_pad(Vector3(46,1,210), Vector3(0,-0.5,-80), Color("#505a64"), &"show_asphalt")
	_pad(Vector3(14,1,210), Vector3(-30,-0.5,-80), Color("#a89982"), &"show_gravel")
	_pad(Vector3(14,1,210), Vector3(30,-0.5,-80), Color("#9e7856"), &"show_dirt")
	for n: int in range(23):
		for x: float in [-12.0, 12.0]:
			_visual_box(Vector3(0.12,0.025,2.0), Vector3(x,0.014,15-n*8.0), Color("#f1dc9c"))
	_visual_box(Vector3(32,0.025,0.18), Vector3(0,0.014,-35), Color.WHITE)
	_visual_box(Vector3(32,0.025,0.18), Vector3(0,0.014,-55), Color.WHITE)
	for n: int in range(8):
		_pad(Vector3(0.6,0.6,0.6), Vector3(-5.0 if n%2 == 0 else 5.0,0.30,-65-n*8), Color("#e8a74b"), &"show_asphalt")
	_pad(Vector3(0.6,0.8,25), Vector3(-20,0.4,-150), Color("#d9cdbc"), &"show_asphalt")
	add_child(host)
	add_child(_router)
	add_child(camera)
	camera.make_current()
	camera.near = 0.025
	camera.far = 350.0
	for i: int in range(3):
		var m: Drive3DPresentationDefinition = Drive3DVehicleModels.preset(i as Drive3DVehicleModels.Model)
		m.surface_tags = {&"show_asphalt": &"asphalt", &"show_gravel": &"gravel", &"show_dirt": &"dirt"}
		models.append(m)
		actors.append(null)
		backends.append(null)
		views.append(null)
		_spawn(i)
	_router.bind(_driver)
	_build_ui()
	_select_camera(0)
	host.tick_boundary.connect(_boundary)
	_present(true)

func _surface(id: StringName, tag: StringName, grip: float, resistance: float) -> void:
	var s := Drive3DSurfaceDefinition.new()
	s.id = id
	s.effects_tags.append(tag)
	s.grip_multiplier = grip
	s.rolling_resistance = resistance
	_surface_catalog[id] = s

func _visual_box(size_m: Vector3, at: Vector3, color: Color) -> void:
	var n := MeshInstance3D.new()
	n.mesh = Drive3DVehicleModels.box_mesh(size_m)
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	n.material_override = m
	n.position = at
	add_child(n)

func _pad(size_m: Vector3, at: Vector3, color: Color, id: StringName) -> void:
	var body := StaticBody3D.new()
	body.position = at
	body.collision_layer = 1
	body.collision_mask = 0
	body.set_meta(&"drive3d_surface_id", id)
	var c := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size_m
	c.shape = shape
	body.add_child(c)
	add_child(body)
	_visual_box(size_m, at, color)

func _spawn_pose(index: int) -> Transform3D:
	return Transform3D(Basis.IDENTITY, Vector3((index-1)*7.0,0.90,8.0))

func _spawn(index: int) -> void:
	var m: Drive3DPresentationDefinition = models[index]
	var backend := Drive3DPhysicalDynamics.new()
	backend.host = host
	backend.surface_exists = func(id: StringName) -> bool: return _surface_catalog.has(id)
	backend.surface_properties = func(id: StringName) -> Drive3DSurfaceDefinition: return _surface_catalog.get(id) as Drive3DSurfaceDefinition
	backend.drivetrain_profile = m.drivetrain
	_serial += 1
	var controller: Drive3DDriverController = _driver if index == _selected else null
	var actor := host.clock.spawn(StringName("showcase_%d" % _serial), m.vehicle, backend, controller, _spawn_pose(index))
	if actor == null:
		push_error("Vehicle Showcase spawn failed")
		return
	var view := Drive3DVehiclePresentation.new()
	view.audio.spatial = true
	view.audio.muted = index != _selected or _mute.button_pressed
	view.audio.volume = float(_volume.value) if _volume.max_value == 1.0 else 0.7
	view.effects.enabled = true
	if not view.configure(m):
		view.free()
		host.clock.despawn(actor.actor_id())
		push_error("Invalid presentation model")
		return
	add_child(view)
	actors[index] = actor
	backends[index] = backend
	views[index] = view

func _select_camera(index: int) -> void:
	_mode = posmod(index, CAMERA_NAMES.size())
	var profile: Drive3DCameraProfile = models[_selected].camera_profile(_mode as Drive3DCameraProfile.Mode)
	profile.damping_seconds = 0.0
	profile.transition_seconds = 0.0
	profile.look_ahead_seconds = 0.0
	profile.speed_fov_deg_per_m_s = 0.0
	profile.avoid_collision = false
	camera.set_profile(profile)
	camera.clear_target()
	_camera_cut = true
	for i: int in range(views.size()):
		if views[i] != null:
			views[i].set_cockpit_view(i == _selected and _mode == Drive3DCameraProfile.Mode.COCKPIT)

func request_shutdown() -> void:
	_shutdown_requested = true

func _boundary(_tick: int, ok: bool) -> void:
	if _shutdown_requested:
		if host.shutdown():
			for view: Drive3DVehiclePresentation in views:
				if is_instance_valid(view):
					view.clear_target()
			camera.clear_target()
			shutdown_complete = true
			set_process(false)
		return
	if _pending_select >= 0 and _pending_select != _selected:
		var next: int = _pending_select
		if host.clock.transfer_controller(actors[_selected].actor_id(), null):
			if host.clock.transfer_controller(actors[next].actor_id(), _driver):
				_selected = next
				_sync_settings()
				_select_camera(_mode)
			else:
				host.clock.transfer_controller(actors[_selected].actor_id(), _driver)
	_pending_select = -1
	if _pending_source:
		var source: Drive3DInputController = _touch if _source.button_pressed else _keyboard
		if host.clock.transfer_controller(actors[_selected].actor_id(), source):
			_driver = source
			_router.bind(_driver)
			_touch_overlay.visible = _driver == _touch
		_pending_source = false
	if _pending_tuning:
		var model: Drive3DPresentationDefinition = models[_selected]
		var layout: Drive3DDrivetrainProfile.DriveLayout = model.drivetrain.layout
		model.drivetrain = Drive3DDrivetrainProfile.arcade() if _handling.selected == 0 else Drive3DDrivetrainProfile.stunt()
		model.drivetrain.layout = layout
		model.drivetrain.automatic = _transmission.button_pressed
		model.vehicle.handling.tire_grip = 1.25 if _handling.selected == 0 else 1.0
		host.clock.despawn(actors[_selected].actor_id())
		views[_selected].clear_target()
		views[_selected].queue_free()
		_spawn(_selected)
		_select_camera(_mode)
		_pending_tuning = false
	if _pending_reset:
		for i: int in range(actors.size()):
			host.clock.reset(actors[i].actor_id(), _spawn_pose(i))
			if actors[i].is_paused():
				host.clock.pause_actor(actors[i].actor_id(), false)
		_select_camera(_mode)
		_pending_reset = false
	if _pending_pause:
		host.clock.set_paused(not host.clock.is_paused())
		_pending_pause = false
	_present(ok)

func _present(ok: bool) -> void:
	if actors.size() != 3 or actors[_selected] == null:
		return
	for i: int in range(actors.size()):
		var actor: Drive3DVehicleActor = actors[i]
		var view: Drive3DVehiclePresentation = views[i]
		if actor == null or view == null:
			continue
		var state: Drive3DVehicleState = actor.get_state()
		var paused: bool = host.clock.is_paused() or actor.is_paused() or actor.is_faulted()
		var detail: Drive3DPresentationSample = null
		if ok and not paused:
			detail = Drive3DPresentationSample.from_diagnostic(state, backends[i].drivetrain_diagnostic(), models[i].vehicle.max_drive_torque_nm)
		view.audio.muted = _mute.button_pressed
		view.audio.volume = float(_volume.value)
		view.effects.enabled = _effects.button_pressed
		view.effects.observer_position_m = camera.global_position
		view.present(state, actor.get_capabilities(), detail, actor.drain_events(), paused)
	var selected_actor: Drive3DVehicleActor = actors[_selected]
	var selected_state: Drive3DVehicleState = selected_actor.get_state()
	var cut: bool = _camera_cut or _current_state == null
	if _current_state != null:
		cut = cut or _current_state.actor_id != selected_state.actor_id or _current_state.generation != selected_state.generation or selected_state.tick <= _current_state.tick
	if cut:
		camera.clear_target()
	camera.present(selected_state, selected_actor.get_capabilities(), Drive3DContract.DELTA_SECONDS)
	_previous_state = selected_state if cut else _current_state
	_current_state = selected_state
	_previous_camera = camera.global_transform if cut else _current_camera
	_current_camera = camera.global_transform
	_camera_cut = false
	_status.text = "%s  |  %s  |  %03.0f km/h\nGear %s   %4.0f RPM   %s\nImpacts / indicators: %s / N/A" % [
		_model_select.get_item_text(_selected), CAMERA_NAMES[_mode], selected_state.speed_m_s()*3.6,
		"R" if selected_state.gear < 0 else ("N" if selected_state.gear == 0 else str(selected_state.gear)), selected_state.engine_rpm,
		"PAUSED" if host.clock.is_paused() else "LIVE",
		"ON" if selected_actor.get_capabilities().supports(Drive3DBackendCapabilities.Feature.COLLISION_EVENTS) else "N/A"]

func _process(_delta: float) -> void:
	if _current_state == null or _previous_state == null:
		return
	var alpha: float = clampf(Engine.get_physics_interpolation_fraction(),0.0,1.0)
	for view: Drive3DVehiclePresentation in views:
		if view != null:
			view.render(alpha)
	if _mode == Drive3DCameraProfile.Mode.COCKPIT or _mode == Drive3DCameraProfile.Mode.HOOD:
		var p: Drive3DCameraProfile = camera.get_profile()
		var basis := Basis.looking_at((p.aim_m-p.mount_m).normalized(), Vector3.UP)
		camera.global_transform = views[_selected].global_transform * Transform3D(basis,p.mount_m)
	else:
		camera.global_transform = _previous_camera.interpolate_with(_current_camera,alpha)

func _button(parent: Control, caption: String, action: Callable) -> void:
	var b := Button.new()
	b.text = caption
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(40,32)
	parent.add_child(b)
	b.pressed.connect(action)

func _build_ui() -> void:
	_original_scale = get_window().content_scale_size
	_original_aspect = get_window().content_scale_aspect
	get_window().content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	get_window().size_changed.connect(_layout)
	var canvas := CanvasLayer.new()
	add_child(canvas)
	canvas.add_child(_panel)
	_panel.position = Vector2(6,6)
	var ui := VBoxContainer.new()
	_panel.add_child(ui)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.custom_minimum_size.x = 240
	ui.add_child(_status)
	_model_select.add_item("City hatchback")
	_model_select.add_item("Arcade stock")
	_model_select.add_item("Stunt coupe")
	_model_select.focus_mode = Control.FOCUS_NONE
	_model_select.item_selected.connect(func(i: int) -> void: _pending_select = i)
	var row := HBoxContainer.new()
	ui.add_child(row)
	row.add_child(_model_select)
	_button(row,"View",func() -> void: _select_camera(_mode+1))
	_button(row,"Reset",func() -> void: _pending_reset = true)
	var row2 := HBoxContainer.new()
	ui.add_child(row2)
	_button(row2,"Pause",func() -> void: _pending_pause = true)
	_button(row2,"Setup",func() -> void: _settings.visible = not _settings.visible)
	for item: Array in [["−",Drive3DDrivingCommand.GearRequest.SHIFT_DOWN],["+",Drive3DDrivingCommand.GearRequest.SHIFT_UP],["R",Drive3DDrivingCommand.GearRequest.REVERSE],["D",Drive3DDrivingCommand.GearRequest.DRIVE]]:
		_button(row2,item[0],_gear.bind(item[1]))
	ui.add_child(_settings)
	var setup_row := HBoxContainer.new()
	_settings.add_child(setup_row)
	_handling.add_item("Arcade")
	_handling.add_item("Stunt")
	setup_row.add_child(_handling)
	_transmission.text = "Auto"
	setup_row.add_child(_transmission)
	_paint.custom_minimum_size = Vector2(42,32)
	setup_row.add_child(_paint)
	_handling.item_selected.connect(func(_i: int) -> void: _pending_tuning = true)
	_transmission.toggled.connect(func(_value: bool) -> void: _pending_tuning = true)
	_paint.color_changed.connect(_repaint)
	var settings_row := HBoxContainer.new()
	_settings.add_child(settings_row)
	_mute.text = "Mute"
	_mute.button_pressed = true
	_effects.text = "FX"
	_effects.button_pressed = true
	_source.text = "Touch"
	_source.button_pressed = DisplayServer.is_touchscreen_available()
	for c: CheckButton in [_mute,_effects,_source]:
		c.focus_mode = Control.FOCUS_NONE
		settings_row.add_child(c)
	_source.toggled.connect(func(_value: bool) -> void: _pending_source = true)
	_volume.min_value = 0.0
	_volume.max_value = 1.0
	_volume.step = 0.05
	_volume.value = 0.6
	_volume.custom_minimum_size.x = 100
	var volume_row := HBoxContainer.new()
	_settings.add_child(volume_row)
	var label := Label.new()
	label.text = "Volume"
	volume_row.add_child(label)
	volume_row.add_child(_volume)
	_settings.visible = false
	_settings.visibility_changed.connect(_layout)
	_touch.regions.clear()
	for i: int in range(5):
		_touch.regions[[&"left",&"right",&"handbrake",&"brake",&"throttle"][i]] = Rect2(0.02+i*0.195,0.78,0.18,0.20)
	canvas.add_child(_touch_overlay)
	_touch_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_touch_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_touch_overlay.draw.connect(_draw_touch)
	_touch_overlay.visible = false
	_sync_settings()
	_pending_source = _source.button_pressed
	_layout()

func _gear(request: Drive3DDrivingCommand.GearRequest) -> void:
	_driver.request_gear(request)

func _repaint(color: Color) -> void:
	models[_selected].paint = color
	views[_selected].set_paint(color)

func _sync_settings() -> void:
	_model_select.select(_selected)
	_handling.select(1 if models[_selected].drivetrain.downshift_policy == Drive3DDrivetrainProfile.DownshiftPolicy.PROTECTED else 0)
	_transmission.set_pressed_no_signal(models[_selected].drivetrain.automatic)
	_paint.color = models[_selected].paint

func _layout() -> void:
	var target := Vector2i(390,640) if get_window().size.x < get_window().size.y else Vector2i(640,360)
	if get_window().content_scale_size != target:
		get_window().content_scale_size = target
	_panel.reset_size()
	_panel.size.x = maxf(_panel.get_combined_minimum_size().x, minf(350.0, get_viewport().get_visible_rect().size.x - 12.0))
	_touch_overlay.queue_redraw()

func _draw_touch() -> void:
	for action: StringName in _touch.regions:
		var r: Rect2 = _touch.regions[action]
		var rect := Rect2(r.position*_touch_overlay.size,r.size*_touch_overlay.size)
		_touch_overlay.draw_rect(rect,Color(0.1,0.2,0.3,0.75))
		_touch_overlay.draw_rect(rect,Color.WHITE,false,1.0)
		_touch_overlay.draw_string(ThemeDB.fallback_font,rect.position+Vector2(5,22),String(action),HORIZONTAL_ALIGNMENT_LEFT,-1,12)

func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_C: _select_camera(_mode+1)
			KEY_R: _pending_reset = true
			KEY_P: _pending_pause = true

func _exit_tree() -> void:
	if get_window().size_changed.is_connected(_layout):
		get_window().size_changed.disconnect(_layout)
	get_window().content_scale_size = _original_scale
	get_window().content_scale_aspect = _original_aspect
