class_name Drive3DInputRouter
extends Node
## Optional host bridge. One selected source; host owns device assignment and
## must coordinate this selection with clock.spawn/transfer_controller.

var _controller: Drive3DInputController
var _focused: bool = true
var _suspended: bool = false


func bind(controller: Drive3DInputController) -> void:
	if controller == _controller:
		return
	release_inputs()
	_controller = controller
	release_inputs()


func release_inputs() -> void:
	if _controller != null:
		_controller.release_inputs()


func set_input_focused(value: bool) -> void:
	_focused = value
	release_inputs()


func dispatch(event: InputEvent, viewport_size: Vector2) -> bool:
	if not _focused or _suspended or _controller == null:
		return false
	return _controller.handle_event(event, viewport_size)


func _ready() -> void:
	Input.joy_connection_changed.connect(_joy_connection_changed)


func _exit_tree() -> void:
	if Input.joy_connection_changed.is_connected(_joy_connection_changed):
		Input.joy_connection_changed.disconnect(_joy_connection_changed)
	release_inputs()


func _input(event: InputEvent) -> void:
	if dispatch(event, get_viewport().get_visible_rect().size):
		get_viewport().set_input_as_handled()


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_FOCUS_OUT:
			set_input_focused(false)
		NOTIFICATION_APPLICATION_FOCUS_IN:
			set_input_focused(true)
		NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_PAUSED:
			_suspended = true
			release_inputs()
		NOTIFICATION_APPLICATION_RESUMED, NOTIFICATION_UNPAUSED:
			_suspended = false
			release_inputs()


func _joy_connection_changed(device: int, connected: bool) -> void:
	if not connected and _controller is Drive3DGamepadController:
		var pad := _controller as Drive3DGamepadController
		if pad.device_id == device:
			pad.release_inputs()
