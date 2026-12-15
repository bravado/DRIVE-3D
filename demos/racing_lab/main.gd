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
var driver := Drive3DKeyboardController.new()
var definition: Drive3DVehicleDefinition = Car.definition()
var ids: Array[StringName] = [&"player", &"pace"]
var visuals: Array[Node3D] = []
var hud := Label.new()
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
	_box(Vector3(100, 1, 100), Transform3D(Basis.IDENTITY, Vector3(0, -0.5, 0)), Color("#55755b"), true)
	for i: int in range(48):
		var angle: float = TAU * float(i) / 48.0
		_box(Vector3(12, 0.025, 4.3), _pose(angle, 30, 0.015), Color("#353e48"))
		_box(Vector3(0.22, 0.03, 1.6), _pose(angle, 30, 0.04), Color("#e3dfc9"))
		_box(Vector3(0.6, 0.6, 3.3), _pose(angle, 24, 0.3), Color("#d7d6cc") if i % 2 == 0 else Color("#bc423d"), true)
		_box(Vector3(0.6, 0.6, 4.9), _pose(angle, 36, 0.3), Color("#d7d6cc") if i % 2 == 0 else Color("#bc423d"), true)
	config.track = Drive3DTrackDefinition.new()
	config.track.id = &"ring_lab"
	var surface := Drive3DSurfaceDefinition.new()
	surface.id = &"race_asphalt"
	config.track.surfaces.append(surface)
	config.lap_count = 2
	for i: int in range(8):
		var angle: float = TAU * float(i) / 8.0
		var gate := Drive3DTrackCheckpoint.new()
		gate.id = StringName("gate%d" % i)
		gate.frame = _pose(angle, 30, 1.2)
		gate.width_m = 11.5
		gate.height_m = 4.0
		config.track.checkpoints.append(gate)
		var stage := Drive3DRaceStage.new()
		stage.checkpoint_ids.append(gate.id)
		config.stages.append(stage)
		var mark: Transform3D = _pose(angle, 30, 0.06)
		_box(Vector3(11.5, 0.035, 0.35), mark, Color.WHITE if i == 0 else Color("#eac14c"))
		var post: Transform3D = _pose(angle, 30, 2)
		for side: float in [-1.0, 1.0]:
			var p: Transform3D = post
			p.origin += p.basis.x * side * 5.75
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
		spawn.frame = _pose(-0.16 - 0.12 * i, 32.0 if i == 0 else 28.0, 0.9)
		config.track.spawns.append(spawn)
		config.grid_spawn_ids.append(spawn.id)
		var grid_mark: Transform3D = spawn.frame
		grid_mark.origin.y = 0.055
		_box(Vector3(2.4, 0.03, 3.8), grid_mark, Color("#a1adba"))
	add_child(host)
	var physical := Drive3DPhysicalDynamics.new()
	physical.host = host
	physical.surface_exists = func(id: StringName) -> bool: return config.track.surface(id) != null
	var player: Drive3DVehicleActor = host.clock.spawn(ids[0], definition, physical, driver, config.grid_pose(0))
	var pace: Drive3DVehicleActor = host.clock.spawn(ids[1], definition, PaceBackend.new(), null, config.grid_pose(1))
	if player == null or pace == null:
		push_error("Racing lab spawn failed")
		return
	for id: StringName in ids:
		var visual: Node3D = Car.visual(definition)
		add_child(visual)
		if id == &"pace":
			Car.box(visual, Vector3(1.45, 0.08, 1.6), Vector3(0, 0.74, 0.2), Color("#2b9ddd"))
		visuals.append(visual)
	var camera := Camera3D.new()
	add_child(camera)
	camera.position = Vector3(0, 108, 0)
	camera.look_at(Vector3.ZERO, Vector3.FORWARD)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 86
	camera.current = true
	var canvas := CanvasLayer.new()
	add_child(canvas)
	var panel := ColorRect.new()
	panel.color = Color(0.025, 0.04, 0.06, 0.88)
	panel.position = Vector2(12, 12)
	panel.size = Vector2(480, 185)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.add_child(panel)
	hud.position = Vector2(12, 8)
	hud.add_theme_font_size_override("font_size", 17)
	panel.add_child(hud)
	_ready_to_race = _restart()
	if not _ready_to_race:
		push_error("Racing lab setup failed")
		return
	host.tick_boundary.connect(_boundary)
	_present()

func _restart() -> bool:
	if race.phase() != Drive3DRaceSession.Phase.PREPARATION and not race.reset():
		return false
	for i: int in range(ids.size()):
		if not host.clock.reset(ids[i], config.grid_pose(i)) or not host.clock.pause_actor(ids[i], true):
			return false
	if not race.prepare(host.clock, config, ids) or not race.start():
		return false
	return true

func _boundary(_tick: int, _previous_ok: bool) -> void:
	if not _ready_to_race:
		return
	var before: Drive3DRaceSession.Phase = race.phase()
	race.observe()
	if before == Drive3DRaceSession.Phase.COUNTDOWN and race.phase() == Drive3DRaceSession.Phase.RUNNING:
		for id: StringName in ids:
			host.clock.pause_actor(id, false)
	if _reset_requested:
		_ready_to_race = _restart()
		_reset_requested = false
	elif _pause_requested:
		if race.phase() == Drive3DRaceSession.Phase.PAUSED:
			race.resume()
		else:
			race.pause()
	_pause_requested = false
	for row: Dictionary in race.classification():
		if (float(row.finish) >= 0.0 or bool(row.retired)) and not host.clock.is_paused():
			host.clock.pause_actor(row.actor_id, true)
	for id: StringName in ids:
		var actor: Drive3DVehicleActor = host.clock.get_actor(id)
		if actor != null:
			actor.drain_events()
	race.drain_events()
	_present()

func _present() -> void:
	for i: int in range(ids.size()):
		var actor: Drive3DVehicleActor = host.clock.get_actor(ids[i])
		if actor != null:
			Car.update_visual(visuals[i], definition, actor.get_state())
	var phase: Drive3DRaceSession.Phase = race.phase()
	var status: String = "GO!"
	match phase:
		Drive3DRaceSession.Phase.COUNTDOWN: status = "START IN %d" % ceili(float(race.countdown_remaining_ticks()) / 60.0)
		Drive3DRaceSession.Phase.PAUSED: status = "PAUSED"
		Drive3DRaceSession.Phase.FINISHED: status = "FINISH — RESULTS"
		Drive3DRaceSession.Phase.PREPARATION: status = "READY"
	var lines := PackedStringArray([status, "WASD / arrows • Space brake • P pause • R restart"])
	for row: Dictionary in race.classification():
		var result: String = "DNF" if row.retired else ("FINISHED %.2fs" % float(row.finish) if float(row.finish) >= 0.0 else "CP %d" % int(row.next))
		lines.append("%d. %s   LAP %d/%d   %s" % [row.position, row.actor_id, row.laps, config.lap_count, result])
		lines.append("Lap %.2fs | Sector %.2fs | Total %.2fs%s" % [row.current_lap_seconds, row.current_sector_seconds, row.total_seconds, "  WRONG WAY" if row.wrong_way else ""])
	hud.text = "\n".join(lines)

func _input(event: InputEvent) -> void:
	if event is InputEventKey:
		var key := event as InputEventKey
		if key.pressed and not key.echo:
			if key.physical_keycode == KEY_R:
				_reset_requested = true
				return
			if key.physical_keycode == KEY_P:
				_pause_requested = true
				return
	driver.handle_event(event)

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and driver != null:
		driver.release_inputs()
