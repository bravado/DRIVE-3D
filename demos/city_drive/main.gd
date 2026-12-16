extends Node3D
## Connected assisted-driving city; no game economy or physical dynamics.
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
var _indicator_meshes: Array = []
var _nav_goals: Array[StringName] = [&"destination", &"east_exit", &"return_north"]
var _nav_index: int = 0
var _last_event: String = "Ready"
var _ready_ok: bool = false
var _signal_red: bool = false
var _nav_cache: Dictionary = {}
var _committed_indicators: Dictionary = {}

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

func _arc(id: StringName, center: Vector3, radius: float, angle_start: float) -> void:
	var frames: Array[Transform3D] = []
	for i: int in range(17):
		var angle: float = angle_start + PI * 0.5 * float(i) / 16.0
		var tangent := Vector3(-sin(angle), 0, cos(angle))
		var point: Vector3 = center + Vector3(cos(angle), 0, sin(angle)) * radius
		frames.append(Drive3DTrackFrame.from_forward_normal(point, tangent, Vector3.UP))
	_path(id, frames)

func _merge_path(id: StringName, a: Vector3, b: Vector3) -> void:
	var frames: Array[Transform3D] = []
	for i: int in range(25):
		var t: float = float(i) / 24.0
		var point := Vector3(lerpf(a.x, b.x, smoothstep(0.0, 1.0, t)), 0, lerpf(a.z, b.z, t))
		var forward := Vector3((b.x - a.x) * 6.0 * t * (1.0 - t), 0, b.z - a.z)
		frames.append(Drive3DTrackFrame.from_forward_normal(point, forward, Vector3.UP))
	_path(id, frames)

func _build_graph() -> void:
	_line(&"approach", Vector3(0, 0, 18), Vector3(0, 0, -18))
	_line(&"parallel_approach", Vector3(-4, 0, 18), Vector3(-4, 0, -18))
	_line(&"cross", Vector3(0, 0, -18), Vector3(0, 0, -36))
	_merge_path(&"parallel_cross", Vector3(-4, 0, -18), Vector3(0, 0, -36))
	_line(&"destination", Vector3(0, 0, -36), Vector3(0, 0, -62))
	_arc(&"right_turn", Vector3(8, 0, -18), 8.0, PI)
	_line(&"east_exit", Vector3(8, 0, -26), Vector3(40, 0, -26))
	_line(&"side_approach", Vector3(-42, 0, -31), Vector3(-9, 0, -31))
	_line(&"side_cross", Vector3(-9, 0, -31), Vector3(9, 0, -31))
	_line(&"side_exit", Vector3(9, 0, -31), Vector3(42, 0, -31))
	_link(&"approach", &"cross")
	_link(&"cross", &"destination")
	_link(&"parallel_approach", &"parallel_cross")
	_link(&"parallel_cross", &"destination")
	_link(&"approach", &"right_turn", &"right")
	_link(&"right_turn", &"east_exit")
	_link(&"side_approach", &"side_cross")
	_link(&"side_cross", &"side_exit")

	_arc(&"return_south_turn", Vector3(8, 0, -62), 8.0, PI)
	_line(&"return_south", Vector3(8, 0, -70), Vector3(56, 0, -70))
	_arc(&"return_east_turn", Vector3(56, 0, -62), 8.0, -PI * 0.5)
	_line(&"return_east_south", Vector3(64, 0, -62), Vector3(64, 0, -6))
	_line(&"return_merge", Vector3(64, 0, -6), Vector3(64, 0, 6))
	_line(&"return_east_north", Vector3(64, 0, 6), Vector3(64, 0, 26))
	_arc(&"return_north_turn", Vector3(56, 0, 26), 8.0, 0.0)
	_line(&"return_north", Vector3(56, 0, 34), Vector3(8, 0, 34))
	_arc(&"return_west_turn", Vector3(8, 0, 26), 8.0, PI * 0.5)
	_line(&"return_home", Vector3(0, 0, 26), Vector3(0, 0, 18))
	var loop: Array[StringName] = [&"destination", &"return_south_turn", &"return_south",
		&"return_east_turn", &"return_east_south", &"return_merge", &"return_east_north",
		&"return_north_turn", &"return_north", &"return_west_turn", &"return_home", &"approach"]
	for i: int in range(loop.size() - 1):
		_link(loop[i], loop[i + 1])

	var center := Vector3(48, 0, -18)
	_line(&"round_entry", Vector3(40, 0, -26), Vector3(48, 0, -26))
	_arc(&"round_south_east", center, 8.0, -PI * 0.5)
	_arc(&"round_east_north", center, 8.0, 0.0)
	_arc(&"round_north_west", center, 8.0, PI * 0.5)
	_arc(&"round_west_south", center, 8.0, PI)
	_merge_path(&"round_exit", Vector3(56, 0, -18), Vector3(64, 0, 6))
	_link(&"east_exit", &"round_entry", &"enter_roundabout")
	_link(&"round_entry", &"round_south_east", &"continue_roundabout")
	_link(&"round_south_east", &"round_east_north", &"continue_roundabout")
	_link(&"round_east_north", &"round_north_west", &"continue_roundabout")
	_link(&"round_north_west", &"round_west_south", &"continue_roundabout")
	_link(&"round_west_south", &"round_south_east", &"continue_roundabout")
	_link(&"round_south_east", &"round_exit", &"exit_roundabout")
	_link(&"round_exit", &"return_east_north")
	_traffic.path_zones = {&"cross": &"junction", &"parallel_cross": &"junction",
		&"right_turn": &"junction", &"side_cross": &"junction",
		&"round_entry": &"roundabout", &"round_south_east": &"roundabout",
		&"round_east_north": &"roundabout", &"round_north_west": &"roundabout",
		&"round_west_south": &"roundabout",
		&"round_exit": &"merge", &"return_merge": &"merge"}
	_traffic.stop_gates = {[&"side_approach", &"side_cross"]: 60}
	_traffic.yield_gates = {[&"east_exit", &"round_entry"]: [
		&"round_south_east", &"round_east_north", &"round_north_west", &"round_west_south"]}
	_traffic.following_headway_s = 0.4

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
	_box(self, Vector3(11, -0.23, -20), Vector3(160, 0.3, 140), Color(0.24, 0.43, 0.25))
	for path: Drive3DTrackPath in _graph.paths:
		for i: int in range(1, path.spline.frames.size()):
			var a: Vector3 = path.spline.frames[i - 1].origin
			var b: Vector3 = path.spline.frames[i].origin
			var mesh: MeshInstance3D = _box(self, (a + b) * 0.5 - Vector3.UP * 0.08,
				Vector3(4, 0.10, a.distance_to(b) + 0.1), Color(0.20, 0.23, 0.26))
			mesh.basis = Drive3DTrackFrame.from_forward_normal(Vector3.ZERO, b - a, Vector3.UP).basis
	for x: int in [-17, 17, 33]:
		for z: int in [-4, -48]:
			_box(self, Vector3(x, 3, z), Vector3(8, 6, 9), Color(0.64, 0.57, 0.43))
	_box(self, Vector3(2.5, 1.4, -17), Vector3(0.2, 2.8, 0.2), Color.DIM_GRAY)
	_signal_mesh = _box(self, Vector3(2.5, 2.9, -17), Vector3(0.55, 0.55, 0.55), Color.GREEN)
	_box(self, Vector3(-9, 1.4, -33.5), Vector3(0.2, 2.8, 0.2), Color.DIM_GRAY)
	_side_signal_mesh = _box(self, Vector3(-9, 2.9, -33.5), Vector3(0.55, 0.55, 0.55), Color.RED)
	for i: int in range(9):
		_box(self, Vector3(-2, -0.015, 16 - 4 * i), Vector3(0.12, 0.035, 2), Color.WHITE)
	_box(self, Vector3(-2, -0.01, -17.5), Vector3(8, 0.045, 0.3), Color.WHITE)
	_box(self, Vector3(-9.5, -0.01, -31), Vector3(0.3, 0.045, 4), Color.WHITE)
	_box(self, Vector3(39.5, -0.01, -26), Vector3(0.3, 0.045, 4), Color.WHITE)
	var island := MeshInstance3D.new()
	var cylinder := CylinderMesh.new()
	cylinder.top_radius = 5.0
	cylinder.bottom_radius = 5.0
	cylinder.height = 0.35
	island.mesh = cylinder
	var green := StandardMaterial3D.new()
	green.albedo_color = Color(0.19, 0.52, 0.24)
	island.material_override = green
	add_child(island)
	island.position = Vector3(48, 0.1, -18)
	_sign("DOWNTOWN", Vector3(3, 2.4, -48))
	_sign("ROUNDABOUT · YIELD", Vector3(36, 2.4, -23))
	_sign("NORTH PARK", Vector3(30, 2.4, 37))

func _sign(caption: String, at: Vector3) -> void:
	var sign := Label3D.new()
	sign.text = caption
	sign.font_size = 44
	sign.pixel_size = 0.008
	sign.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sign.modulate = Color.WHITE
	sign.outline_size = 10
	add_child(sign)
	sign.position = at

func _spawn(id: StringName, path: StringName, goal: StringName, offset: float, npc: bool,
		patrol: Array[StringName] = []) -> bool:
	var backend := Drive3DAssistedDynamics.new()
	backend.graph = _graph
	backend.start_path = path
	backend.start_distance_m = offset
	backend.destination = goal
	backend.follow_route = npc
	backend.patrol_goals = patrol
	backend.cruise_m_s = 6.0 if npc else 10.0
	backend.traffic = _traffic
	backend.lane_adjacency = {[&"approach", &"left"]: &"parallel_approach", [&"parallel_approach", &"right"]: &"approach"}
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
	_indicator_meshes.append([_box(car, Vector3(-0.62, 0.5, 1.73), Vector3(0.32, 0.18, 0.06), Color.DIM_GRAY),
		_box(car, Vector3(0.62, 0.5, 1.73), Vector3(0.32, 0.18, 0.06), Color.DIM_GRAY)])
	return true

func _ready() -> void:
	_build_graph()
	if not _graph.validate().is_empty():
		push_error("Invalid City Drive graph: " + str(_graph.validate()))
		return
	_road()
	if (not _spawn(&"player", &"approach", &"destination", 0.0, false)
		or not _spawn(&"npc_crossing", &"side_approach", &"side_exit", 0.0, true)
		or not _spawn(&"npc_loop", &"return_south", &"", 15.0, true)
		or not _spawn(&"npc_roundabout", &"round_north_west", &"", 3.0, true,
			[&"round_south_east", &"return_north"])):
		push_error("City Drive spawn failed")
		return
	_keyboard.bindings = {KEY_W: &"throttle", KEY_UP: &"throttle", KEY_S: &"brake", KEY_DOWN: &"brake",
		KEY_A: &"maneuver_left", KEY_J: &"maneuver_left", KEY_D: &"maneuver_right", KEY_L: &"maneuver_right",
		KEY_K: &"straight", KEY_Z: &"lane_left", KEY_C: &"lane_right", KEY_Q: &"indicator_left",
		KEY_E: &"indicator_right", KEY_BACKSPACE: &"cancel_maneuver"}
	add_child(_router)
	_router.bind(_keyboard)
	add_child(_camera)
	_camera.current = true
	_camera.set_profile(Drive3DCameraProfile.preset(Drive3DCameraProfile.Mode.CHASE))
	var canvas := CanvasLayer.new()
	add_child(canvas)
	var ui := VBoxContainer.new()
	canvas.add_child(ui)
	ui.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	ui.offset_left = 12
	ui.offset_right = -12
	ui.offset_top = 10
	ui.add_child(_prompt)
	_prompt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_prompt.add_theme_constant_override("outline_size", 5)
	var controls := HFlowContainer.new()
	ui.add_child(controls)
	for label: String in ["Keyboard / touch", "Pause / resume", "Reset", "Next destination"]:
		var button := Button.new()
		button.text = label
		button.name = label.replace(" / ", "_").replace(" ", "_")
		button.pressed.connect(_action.bind(label))
		controls.add_child(button)
	ui.add_child(_telemetry)
	_telemetry.add_theme_font_size_override("font_size", 12)
	canvas.add_child(_touch_labels)
	_touch_labels.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_touch_labels.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_touch.regions = {&"lane_left": Rect2(0.02, 0.70, 0.18, 0.10),
		&"lane_right": Rect2(0.22, 0.70, 0.18, 0.10),
		&"indicator_left": Rect2(0.42, 0.70, 0.18, 0.10),
		&"indicator_right": Rect2(0.62, 0.70, 0.17, 0.10),
		&"cancel_maneuver": Rect2(0.81, 0.70, 0.17, 0.10),
		&"maneuver_left": Rect2(0.02, 0.82, 0.18, 0.16),
		&"straight": Rect2(0.22, 0.82, 0.18, 0.16),
		&"maneuver_right": Rect2(0.42, 0.82, 0.18, 0.16),
		&"brake": Rect2(0.62, 0.82, 0.17, 0.16),
		&"throttle": Rect2(0.81, 0.82, 0.17, 0.16)}
	for action: StringName in _touch.regions:
		var region: Rect2 = _touch.regions[action]
		var tile := ColorRect.new()
		_touch_labels.add_child(tile)
		tile.anchor_left = region.position.x
		tile.anchor_top = region.position.y
		tile.anchor_right = region.end.x
		tile.anchor_bottom = region.end.y
		tile.color = Color(0.08, 0.14, 0.23, 0.82) if action != &"brake" else Color(0.52, 0.14, 0.12, 0.85)
		tile.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var label := Label.new()
		tile.add_child(label)
		label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		var captions: Dictionary = {&"lane_left": "Lane L", &"lane_right": "Lane R", &"indicator_left": "Sig L", &"indicator_right": "Sig R", &"cancel_maneuver": "Cancel", &"maneuver_left": "Turn L", &"maneuver_right": "Turn R", &"straight": "Straight", &"throttle": "Gas", &"brake": "Brake"}
		label.text = captions[action]
		label.add_theme_font_size_override("font_size", 13)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_touch_labels.hide()
	_ready_ok = true
	_present(0.0)
	print("DRIVE3D_CITY_READY")

func _action(action: String) -> void:
	match action:
		"Keyboard / touch":
			var next: Drive3DInputController = _keyboard if _touch_mode else _touch
			if _clock.transfer_controller(&"player", next):
				_router.bind(next)
				_touch_mode = not _touch_mode
				_touch_labels.visible = _touch_mode
				_telemetry.visible = not _touch_mode
		"Pause / resume":
			_clock.set_paused(not _clock.is_paused())
		"Next destination":
			_nav_index = (_nav_index + 1) % _nav_goals.size()
		"Reset":
			for i: int in range(_actors.size()):
				_clock.reset(_actors[i].actor_id(), _backends[i].spawn_pose())
			_committed_indicators.clear()
			_last_event = "Reset"

func _physics_process(delta: float) -> void:
	_step()
	if _ready_ok:
		_present(delta)

func _step() -> void:
	if not _ready_ok:
		return
	if not _clock.is_paused():
		var tick: int = _clock.tick() + 1
		var red: bool = tick % 720 < 360
		_signal_red = red
		_traffic.red_gates = { [&"approach", &"cross"]: red, [&"approach", &"right_turn"]: red,
			[&"parallel_approach", &"parallel_cross"]: red, [&"side_approach", &"side_cross"]: not red }
		(_signal_mesh.material_override as StandardMaterial3D).albedo_color = Color.RED if red else Color.GREEN
		(_side_signal_mesh.material_override as StandardMaterial3D).albedo_color = Color.GREEN if red else Color.RED
		if not _traffic.prepare(tick, _actors) or not _clock.advance():
			_last_event = "Traffic invariant failed; paused"
			_clock.set_paused(true)
		for actor: Drive3DVehicleActor in _actors:
			for event: Drive3DVehicleEvent in actor.drain_events():
				if event.kind in [Drive3DVehicleEvent.Kind.RESET, Drive3DVehicleEvent.Kind.SPAWNED]:
					_committed_indicators.erase(actor.actor_id())
				elif event.kind == Drive3DVehicleEvent.Kind.LOGICAL_INDICATOR_CHANGED:
					_committed_indicators[actor.actor_id()] = [event.indicator, event.indicator_since_tick]
				if actor == _actors[0] and event.kind == Drive3DVehicleEvent.Kind.LOGICAL_MANEUVER_COMPLETED:
					_last_event = "Completed: " + String(event.maneuver)

func _present(delta: float) -> void:
	for i: int in range(_actors.size()):
		_models[i].global_transform = _actors[i].get_state().pose
		for side: int in range(2):
			var light: MeshInstance3D = _indicator_meshes[i][side]
			var signal_state: Array = _committed_indicators.get(_actors[i].actor_id(), [&"", -1])
			var active: bool = signal_state[0] == (&"left" if side == 0 else &"right") and (_clock.tick() - int(signal_state[1])) % 60 < 30
			(light.material_override as StandardMaterial3D).albedo_color = Color.ORANGE if active else Color.DIM_GRAY
	var state: Drive3DVehicleState = _actors[0].get_state()
	var goal: StringName = _nav_goals[_nav_index]
	var route_key: Array = [state.path_id, goal]
	if not _nav_cache.has(route_key):
		_nav_cache[route_key] = _graph.route(state.path_id, goal)
	var route: Array[StringName] = _nav_cache[route_key]
	var nav: String = "No route"
	if route.size() == 1:
		nav = "Destination reached: " + String(goal)
	elif route.size() > 1:
		nav = "%s → %s" % [_graph.maneuver(route[0], route[1]), route[1]]
	_prompt.text = "CITY DRIVE | %s | Goal: %s\n%s  %.1f km/h | Signal %s | Indicator %s\n%s\nW/S pedals · J/L/K turn · Z/C lane · Q/E signal · Backspace cancel" % [
		nav, goal, state.path_id, state.speed_m_s() * 3.6, "RED" if _signal_red else "GREEN",
		_committed_indicators.get(&"player", [&"", -1])[0], _last_event]
	_camera.present_actor(_actors[0], delta, _clock.is_paused())
	_telemetry.present_actor(_actors[0])

func _notification(what: int) -> void:
	if _ready_ok and what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED]:
		_clock.set_paused(true)

func _exit_tree() -> void:
	_clock.shutdown()
