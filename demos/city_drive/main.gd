extends Node3D
## Independent initial logical traffic fixture, not Good Driver gameplay.
const Consumer = preload("res://demos/contracts/consumer.gd")
var _clock := Drive3DSimulationClock.new()
var _graph := Drive3DTrackGraph.new()
var _traffic := Drive3DLogicalTraffic.new()
var _actors: Array[Drive3DVehicleActor] = []
var _models: Array[Node3D] = []
var _backends: Array[Drive3DAssistedDynamics] = []
var _keyboard := Drive3DKeyboardController.new()
var _touch := Drive3DTouchController.new()
var _router := Drive3DInputRouter.new()
var _camera := Drive3DVehicleCamera.new()
var _telemetry := Drive3DTelemetryPanel.new()
var _prompt := Label.new()
var _signal_mesh: MeshInstance3D
var _side_signal_mesh: MeshInstance3D
var _touch_labels := Control.new()
var _touch_mode: bool = false

func _path(id: StringName, frames: Array[Transform3D]) -> void:
	var path := Drive3DTrackPath.new()
	path.id = id
	path.width_m = 4.0
	path.spline = Drive3DSampledSpline.new()
	path.spline.frames = frames
	_graph.paths.append(path)

func _line(id: StringName, a: Vector3, b: Vector3) -> void:
	var forward: Vector3 = (b - a).normalized()
	_path(id, [Drive3DTrackFrame.from_forward_normal(a, forward, Vector3.UP), Drive3DTrackFrame.from_forward_normal(b, forward, Vector3.UP)])

func _link(a: StringName, b: StringName, maneuver: StringName = &"straight") -> void:
	var link := Drive3DNavigationLink.new()
	link.from_id = a
	link.to_id = b
	link.maneuver = maneuver
	_graph.links.append(link)

func _build_graph() -> void:
	_line(&"approach", Vector3(0, 0, 18), Vector3(0, 0, -18))
	_line(&"cross", Vector3(0, 0, -18), Vector3(0, 0, -36))
	_line(&"destination", Vector3(0, 0, -36), Vector3(0, 0, -62))
	var frames: Array[Transform3D] = []
	for i: int in range(17):
		var angle: float = float(i) * PI / 32.0
		frames.append(Drive3DTrackFrame.from_forward_normal(
			Vector3(8.0 * (1.0 - cos(angle)), 0, -18.0 - 8.0 * sin(angle)),
			Vector3(sin(angle), 0, -cos(angle)), Vector3.UP))
	_path(&"right_turn", frames)
	_line(&"east_exit", Vector3(8, 0, -26), Vector3(40, 0, -26))
	_line(&"side_approach", Vector3(-42, 0, -31), Vector3(-9, 0, -31))
	_line(&"side_cross", Vector3(-9, 0, -31), Vector3(9, 0, -31))
	_line(&"side_exit", Vector3(9, 0, -31), Vector3(42, 0, -31))
	_link(&"approach", &"cross")
	_link(&"cross", &"destination")
	_link(&"approach", &"right_turn", &"right")
	_link(&"right_turn", &"east_exit")
	_link(&"side_approach", &"side_cross")
	_link(&"side_cross", &"side_exit")
	_traffic.path_zones = {&"cross": &"junction", &"right_turn": &"junction", &"side_cross": &"junction"}

func _box(parent: Node3D, center: Vector3, size: Vector3, color: Color) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	instance.mesh = box
	instance.material_override = material
	parent.add_child(instance)
	instance.position = center
	return instance

func _road() -> void:
	_box(self, Vector3(0, -0.23, -22), Vector3(110, 0.3, 110), Color(0.24, 0.43, 0.25))
	for path: Drive3DTrackPath in _graph.paths:
		for i: int in range(1, path.spline.frames.size()):
			var a: Vector3 = path.spline.frames[i - 1].origin
			var b: Vector3 = path.spline.frames[i].origin
			var mesh: MeshInstance3D = _box(self, (a + b) * 0.5 - Vector3.UP * 0.08,
				Vector3(4, 0.10, a.distance_to(b) + 0.1), Color(0.20, 0.23, 0.26))
			mesh.basis = Drive3DTrackFrame.from_forward_normal(Vector3.ZERO, b - a, Vector3.UP).basis
	for x: int in [-17, 17]:
		for z: int in [-4, -48]:
			_box(self, Vector3(x, 3, z), Vector3(8, 6, 9), Color(0.64, 0.57, 0.43))
	_box(self, Vector3(2.5, 1.4, -17), Vector3(0.2, 2.8, 0.2), Color.DIM_GRAY)
	_signal_mesh = _box(self, Vector3(2.5, 2.9, -17), Vector3(0.55, 0.55, 0.55), Color.GREEN)
	_box(self, Vector3(-9, 1.4, -33.5), Vector3(0.2, 2.8, 0.2), Color.DIM_GRAY)
	_side_signal_mesh = _box(self, Vector3(-9, 2.9, -33.5), Vector3(0.55, 0.55, 0.55), Color.RED)

func _spawn(id: StringName, path: StringName, goal: StringName, offset: float, npc: bool) -> bool:
	var backend := Drive3DAssistedDynamics.new()
	backend.graph = _graph
	backend.start_path = path
	backend.start_distance_m = offset
	backend.destination = goal
	backend.follow_route = npc
	backend.cruise_m_s = 6.0 if npc else 10.0
	backend.traffic = _traffic
	var actor: Drive3DVehicleActor = _clock.spawn(id, Consumer.definition(), backend,
		null if npc else _keyboard, backend.spawn_pose())
	if actor == null:
		return false
	_actors.append(actor)
	_backends.append(backend)
	var car := Node3D.new()
	add_child(car)
	_box(car, Vector3(0, 0.45, 0), Vector3(1.7, 0.65, 3.4), Color.CORAL if npc else Color.DODGER_BLUE)
	_box(car, Vector3(0, 0.95, 0.15), Vector3(1.35, 0.55, 1.55), Color(0.16, 0.24, 0.32))
	for x: float in [-0.84, 0.84]:
		for z: float in [-1.1, 1.1]:
			_box(car, Vector3(x, 0.30, z), Vector3(0.30, 0.60, 0.60), Color(0.08, 0.08, 0.09))
	_models.append(car)
	return true

func _ready() -> void:
	_build_graph()
	if not _graph.validate().is_empty():
		push_error("Invalid City Drive graph")
		return
	_road()
	if not _spawn(&"player", &"approach", &"destination", 0.0, false) or not _spawn(&"npc", &"side_approach", &"side_exit", 0.0, true):
		push_error("City Drive spawn failed")
		return
	add_child(_router)
	_router.bind(_keyboard)
	add_child(_camera)
	_camera.current = true
	_camera.set_profile(Drive3DCameraProfile.preset(Drive3DCameraProfile.Mode.CHASE))
	var canvas := CanvasLayer.new()
	add_child(canvas)
	var ui := VBoxContainer.new()
	canvas.add_child(ui)
	ui.position = Vector2(12, 10)
	ui.add_child(_prompt)
	var controls := HBoxContainer.new()
	ui.add_child(controls)
	for label: String in ["Keyboard / touch", "Pause / resume", "Reset"]:
		var button := Button.new()
		button.text = label
		button.pressed.connect(_action.bind(label))
		controls.add_child(button)
	ui.add_child(_telemetry)
	_telemetry.add_theme_font_size_override("font_size", 12)
	canvas.add_child(_touch_labels)
	_touch_labels.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_touch_labels.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_touch.regions = {&"maneuver_left": Rect2(0.02, 0.79, 0.18, 0.18),
		&"straight": Rect2(0.22, 0.79, 0.18, 0.18),
		&"maneuver_right": Rect2(0.42, 0.79, 0.18, 0.18),
		&"brake": Rect2(0.62, 0.79, 0.17, 0.18),
		&"throttle": Rect2(0.81, 0.79, 0.17, 0.18)}
	for action: StringName in _touch.regions:
		var region: Rect2 = _touch.regions[action]
		var label := Label.new()
		_touch_labels.add_child(label)
		label.anchor_left = region.position.x
		label.anchor_top = region.position.y
		label.anchor_right = region.end.x
		label.anchor_bottom = region.end.y
		label.text = String(action).replace("maneuver_", "").capitalize()
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.add_theme_color_override("font_outline_color", Color.BLACK)
		label.add_theme_constant_override("outline_size", 5)
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_touch_labels.hide()
	_present(0.0)

func _action(action: String) -> void:
	match action:
		"Keyboard / touch":
			var next: Drive3DInputController = _keyboard if _touch_mode else _touch
			if _clock.transfer_controller(&"player", next):
				_router.bind(next)
				_touch_mode = not _touch_mode
				_touch_labels.visible = _touch_mode
		"Pause / resume":
			_clock.set_paused(not _clock.is_paused())
		"Reset":
			for i: int in range(_actors.size()):
				_clock.reset(_actors[i].actor_id(), _backends[i].spawn_pose())

func _physics_process(delta: float) -> void:
	if _actors.size() != 2:
		return
	if not _clock.is_paused():
		var tick: int = _clock.tick() + 1
		var red: bool = tick % 720 < 360
		_traffic.red_gates = { [&"approach", &"cross"]: red, [&"approach", &"right_turn"]: red,
			[&"side_approach", &"side_cross"]: not red }
		(_signal_mesh.material_override as StandardMaterial3D).albedo_color = Color.RED if red else Color.GREEN
		(_side_signal_mesh.material_override as StandardMaterial3D).albedo_color = Color.GREEN if red else Color.RED
		if _traffic.prepare(tick, _actors):
			if not _clock.advance():
				_clock.set_paused(true)
		for actor: Drive3DVehicleActor in _actors:
			actor.drain_events()
	_present(delta)

func _present(delta: float) -> void:
	for i: int in range(_actors.size()):
		_models[i].global_transform = _actors[i].get_state().pose
	var state: Drive3DVehicleState = _actors[0].get_state()
	_prompt.text = "CITY DRIVE (draft) | J/L/K turn, W/S pedals | %s\n%s  %.1f m" % [
		_backends[0].navigation_prompt(state), state.path_id, state.path_distance_m]
	_camera.present_actor(_actors[0], delta, _clock.is_paused())
	_telemetry.present_actor(_actors[0])

func _exit_tree() -> void:
	_clock.shutdown()
