extends Node3D
## Mock motion only: no claim of measured tire, suspension or drivetrain data.
const Consumer = preload("res://demos/contracts/consumer.gd")
var _clock := Drive3DSimulationClock.new()
var _actor: Drive3DVehicleActor
var _camera := Drive3DVehicleCamera.new()
var _debug := Drive3DVehicleDebug.new()
var _panel := Drive3DTelemetryPanel.new()
var _car := Node3D.new()
var _mode: int = 0
var _status := Label.new()
var _cabin: MeshInstance3D
var _definition: Drive3DVehicleDefinition
var _names: PackedStringArray = ["Chase", "Cockpit", "Hood", "Top-down", "Isometric", "Trackside/replay"]

func _ready() -> void:
	_definition = Consumer.definition()
	var index: int = 0
	for wheel: Drive3DWheelDefinition in _definition.wheels:
		wheel.mount_position_m = Vector3(-0.95 if index % 2 == 0 else 0.95, 0.0,
			-1.3 if index < 2 else 1.3)
		index += 1
	_actor = _clock.spawn(&"camera_lab", _definition, Drive3DMockDynamics.new(), Consumer.ConstantDriver.new())
	if _actor == null:
		push_error("Camera lab spawn failed")
		return
	add_child(_car)
	_box(_car, Vector3(0, 0.35, 0), Vector3(1.8, 0.6, 3.8), Color(0.9, 0.24, 0.08))
	_cabin = _box(_car, Vector3(0, 0.85, 0.25), Vector3(1.45, 0.55, 1.7), Color(0.15, 0.25, 0.36))
	for wheel: Drive3DWheelDefinition in _definition.wheels:
		_box(_car, wheel.mount_position_m, Vector3(0.35, 0.64, 0.64), Color(0.08, 0.09, 0.12))
	_box(self, Vector3(0, -0.52, -25), Vector3(70, 0.4, 120), Color(0.18, 0.31, 0.19))
	_box(self, Vector3(0, -0.30, -25), Vector3(8, 0.05, 100), Color(0.22, 0.24, 0.28))
	for i: int in range(22):
		_box(self, Vector3(0, -0.26, -float(i) * 3.0 + 5), Vector3(0.12, 0.02, 1.5), Color.WHITE)
		_box(self, Vector3(-5, 0.5, -float(i) * 3.0 + 5), Vector3(0.3, 1.5, 0.3), Color(0.9, 0.75, 0.12))
	# A genuine camera occluder, not a physical vehicle obstacle.
	var wall := StaticBody3D.new()
	add_child(wall)
	wall.position = Vector3(0, 1.1, -10)
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(5, 2.8, 0.25)
	collision.shape = shape
	wall.add_child(collision)
	_box(wall, Vector3.ZERO, shape.size, Color(0.4, 0.5, 0.65))
	add_child(_camera)
	_camera.current = true
	_camera.far = 200.0
	add_child(_debug)
	var canvas := CanvasLayer.new()
	add_child(canvas)
	var ui := VBoxContainer.new()
	canvas.add_child(ui)
	ui.position = Vector2(12, 12)
	ui.add_child(_status)
	var buttons := HBoxContainer.new()
	ui.add_child(buttons)
	for i: int in range(_names.size()):
		var button := Button.new()
		button.text = str(i + 1) + " " + _names[i]
		button.pressed.connect(_select.bind(i))
		buttons.add_child(button)
	var actions := HBoxContainer.new()
	ui.add_child(actions)
	for action: String in ["Pause/resume", "Reset", "Debug", "Lose/reacquire target"]:
		var button := Button.new()
		button.text = action
		button.pressed.connect(_action.bind(action))
		actions.add_child(button)
	_panel.add_theme_font_size_override("font_size", 14)
	_panel.add_theme_color_override("font_outline_color", Color.BLACK)
	_panel.add_theme_constant_override("outline_size", 4)
	ui.add_child(_panel)
	_select(0)
	_present(0.0)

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

func _select(index: int) -> void:
	_mode = index
	var profile: Drive3DCameraProfile = Drive3DCameraProfile.preset(index as Drive3DCameraProfile.Mode)
	_camera.set_profile(profile)
	_cabin.visible = index != 1
	_status.text = "DRIVE-3D / CAMERA LAB | " + _names[index] + " | mock dynamics (no physical telemetry)"

var _tracking: bool = true

func _action(action: String) -> void:
	match action:
		"Pause/resume":
			_clock.set_paused(not _clock.is_paused())
		"Reset":
			_clock.reset(&"camera_lab")
		"Debug":
			_debug.visible = not _debug.visible
		"Lose/reacquire target":
			_tracking = not _tracking

func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode >= KEY_1 and event.keycode <= KEY_6:
			_select(event.keycode - KEY_1)
		elif event.keycode == KEY_SPACE:
			_action("Pause/resume")
		elif event.keycode == KEY_R:
			_action("Reset")
		elif event.keycode == KEY_D:
			_action("Debug")
		elif event.keycode == KEY_T:
			_action("Lose/reacquire target")

func _physics_process(delta: float) -> void:
	if _actor == null:
		return
	if not _clock.is_paused():
		_clock.advance()
		if _actor.get_state().pose.origin.z < -55.0:
			_clock.reset(&"camera_lab")
		_actor.drain_events()
	_present(delta, get_world_3d().direct_space_state)

func _present(delta: float, space: PhysicsDirectSpaceState3D = null) -> void:
	var state: Drive3DVehicleState = _actor.get_state()
	_car.global_transform = state.pose
	if not _tracking:
		_camera.clear_target()
		_panel.present(null, null)
		_debug.clear_target()
		return
	_camera.present_actor(_actor, delta, _clock.is_paused(), space)
	_panel.present_actor(_actor)
	_debug.present(state, _actor.get_capabilities(), _definition)

func _exit_tree() -> void:
	_clock.shutdown()
