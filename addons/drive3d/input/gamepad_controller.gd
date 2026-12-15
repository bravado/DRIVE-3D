class_name Drive3DGamepadController
extends Drive3DInputController
## Only events for the explicitly selected joypad device are accepted.

var device_id: int = 0
var steering_axis: int = JOY_AXIS_LEFT_X
var throttle_axis: int = JOY_AXIS_TRIGGER_RIGHT
var brake_axis: int = JOY_AXIS_TRIGGER_LEFT
var invert_steering: bool = false
## Enable for a device that reports triggers in [-1,1] instead of [0,1].
var signed_triggers: bool = false
var steering_deadzone: float = 0.15
var pedal_deadzone: float = 0.05
var buttons: Dictionary = {
	JOY_BUTTON_A: &"handbrake", JOY_BUTTON_X: &"reverse",
	JOY_BUTTON_Y: &"neutral", JOY_BUTTON_B: &"drive",
	JOY_BUTTON_RIGHT_SHOULDER: &"shift_up", JOY_BUTTON_LEFT_SHOULDER: &"shift_down",
	JOY_BUTTON_DPAD_LEFT: &"maneuver_left", JOY_BUTTON_DPAD_RIGHT: &"maneuver_right",
	JOY_BUTTON_DPAD_UP: &"straight", JOY_BUTTON_DPAD_DOWN: &"u_turn"
}


func _init() -> void:
	steering_rate = 0.0


static func apply_deadzone(value: float, deadzone: float) -> float:
	if not is_finite(value):
		return 0.0
	var dz: float = clampf(deadzone, 0.0, 0.99) if is_finite(deadzone) else 0.0
	return clampf((absf(value) - dz) / (1.0 - dz), 0.0, 1.0) * signf(value)


func set_device(id: int) -> void:
	release_inputs()
	device_id = id


func handle_event(event: InputEvent, _viewport_size: Vector2 = Vector2.ZERO) -> bool:
	if event.device != device_id:
		return false
	if event is InputEventJoypadButton:
		var button := event as InputEventJoypadButton
		var token: String = "button:%d" % button.button_index
		if not button.pressed:
			var known: bool = _held.has(token) or buttons.has(button.button_index)
			_held.erase(token)
			return known
		if not buttons.has(button.button_index):
			return false
		_update_input(token, StringName(buttons[button.button_index]), 1.0)
		return true
	if not event is InputEventJoypadMotion:
		return false
	var axis := event as InputEventJoypadMotion
	var value: float = axis.axis_value
	if axis.axis == steering_axis:
		var steer: float = apply_deadzone(-value if invert_steering else value, steering_deadzone)
		_update_input("axis:left", &"left", maxf(0.0, -steer))
		_update_input("axis:right", &"right", maxf(0.0, steer))
		return true
	if axis.axis == throttle_axis or axis.axis == brake_axis:
		var action: StringName = &"throttle" if axis.axis == throttle_axis else &"brake"
		var pedal: float = (value + 1.0) * 0.5 if signed_triggers else value
		pedal = clampf(pedal, 0.0, 1.0) if is_finite(pedal) else 0.0
		_update_input("axis:" + String(action), action, apply_deadzone(pedal, pedal_deadzone))
		return true
	return false
