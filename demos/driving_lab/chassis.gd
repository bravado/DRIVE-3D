extends Node3D

const Car = preload("res://demos/driving_lab/lab_car.gd")

class LabDriver extends Drive3DDriverController:
	var _blocked: bool = true

	func release_inputs() -> void:
		_blocked = true

	func sample(_state: Drive3DVehicleState, _tick: int) -> Drive3DDrivingCommand:
		var command := Drive3DDrivingCommand.new()
		var throttle: bool = Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP)
		var brake: bool = Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN)
		var left: bool = Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT)
		var right: bool = Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT)
		var handbrake: bool = Input.is_physical_key_pressed(KEY_SPACE)
		if _blocked:
			_blocked = throttle or brake or left or right or handbrake
			return command
		command.throttle = 1.0 if throttle else 0.0
		command.brake = 1.0 if brake else 0.0
		command.steering = float(int(right) - int(left))
		command.handbrake = 1.0 if handbrake else 0.0
		return command

var host := Drive3DPhysicsHost.new()
var backend := Drive3DPhysicalDynamics.new()
var actor: Drive3DVehicleActor
var definition: Drive3DVehicleDefinition = Car.definition()
var _driver := LabDriver.new()
var _visual: Node3D
var _camera := Camera3D.new()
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
	Transform3D(Basis.IDENTITY, Vector3(11, 0.9, 2))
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
	add_child(host)
	backend.host = host
	backend.surface_exists = _surface_exists
	actor = host.clock.spawn(&"coupe", definition, backend, _driver, _spawn_poses[0])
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
	_camera.fov = 62.0
	var canvas := CanvasLayer.new()
	add_child(canvas)
	var panel := ColorRect.new()
	panel.color = Color(0.025, 0.04, 0.06, 0.88)
	panel.position = Vector2(12, 12)
	panel.size = Vector2(650, 220)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.add_child(panel)
	_hud.position = Vector2(12, 8)
	_hud.add_theme_font_size_override("font_size", 17)
	panel.add_child(_hud)
	host.tick_boundary.connect(_boundary)
	_present()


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
		KEY_R, KEY_1: _reset_slot = 0
		KEY_2: _reset_slot = 1
		KEY_3: _reset_slot = 2
		KEY_P: _toggle_pause = true
		KEY_V: _toggle_debug = true


func _boundary(_tick: int, _ok: bool) -> void:
	if _reset_slot >= 0:
		host.clock.reset(&"coupe", _spawn_poses[_reset_slot])
		if actor.is_paused():
			host.clock.pause_actor(&"coupe", false)
		_reset_slot = -1
	if _toggle_pause:
		host.clock.pause_actor(&"coupe", not actor.is_paused())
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
	var target: Vector3 = state.pose.origin
	_camera.global_position = target + Vector3(7, 6, 10)
	_camera.look_at(target + Vector3(0, 0.2, -2), Vector3.UP)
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
	text += "WASD / arrows: drive   Space: brake   P: pause   V: debug\n1/R: flat pad   2: slope lane   3: bump / split-wheel lane\n"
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
