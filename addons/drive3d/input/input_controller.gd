class_name Drive3DInputController
extends Drive3DDriverController
## Event-driven action accumulator; no polling or global InputMap changes.
## Tokens belong to one adapter. Discrete requests are last rising edge wins.

var steering_sensitivity: float = 1.0
## Normalized steering units per second; zero means immediate response.
var steering_rate: float = 8.0
var _held: Dictionary = {}
var _steering: float = 0.0
var _gear: Drive3DDrivingCommand.GearRequest = Drive3DDrivingCommand.GearRequest.NONE
var _maneuver: Drive3DDrivingCommand.AssistedRequest = Drive3DDrivingCommand.AssistedRequest.NONE
var _last := Drive3DDrivingCommand.new()


func handle_event(_event: InputEvent, _viewport_size: Vector2 = Vector2.ZERO) -> bool:
	return false


func active_inputs() -> PackedStringArray:
	var result := PackedStringArray()
	for token: String in _held:
		result.append(token + ":" + String(_held[token][0]))
	result.sort()
	return result


func last_sample() -> Drive3DDrivingCommand:
	return _last.normalized()


func _strength(action: StringName) -> float:
	var result: float = 0.0
	for entry: Array in _held.values():
		if entry[0] == action:
			result = maxf(result, float(entry[1]))
	return result


func _update_input(token: String, action: StringName, value: float) -> void:
	if not is_finite(value) or value <= 0.0:
		_held.erase(token)
		return
	var was_held: bool = _strength(action) > 0.0
	_held[token] = [action, clampf(value, 0.0, 1.0)]
	if was_held:
		return
	match action:
		&"reverse": _gear = Drive3DDrivingCommand.GearRequest.REVERSE
		&"neutral": _gear = Drive3DDrivingCommand.GearRequest.NEUTRAL
		&"drive": _gear = Drive3DDrivingCommand.GearRequest.DRIVE
		&"shift_up": _gear = Drive3DDrivingCommand.GearRequest.SHIFT_UP
		&"shift_down": _gear = Drive3DDrivingCommand.GearRequest.SHIFT_DOWN
		&"maneuver_left": _maneuver = Drive3DDrivingCommand.AssistedRequest.LEFT
		&"maneuver_right": _maneuver = Drive3DDrivingCommand.AssistedRequest.RIGHT
		&"straight": _maneuver = Drive3DDrivingCommand.AssistedRequest.STRAIGHT
		&"u_turn": _maneuver = Drive3DDrivingCommand.AssistedRequest.U_TURN


func sample(_state: Drive3DVehicleState, _tick: int) -> Drive3DDrivingCommand:
	var command := Drive3DDrivingCommand.new()
	var sensitivity: float = maxf(0.0, steering_sensitivity) if is_finite(steering_sensitivity) else 1.0
	var target: float = clampf((_strength(&"right") - _strength(&"left")) * sensitivity, -1.0, 1.0)
	if is_finite(steering_rate) and steering_rate > 0.0:
		_steering = move_toward(_steering, target, steering_rate * Drive3DContract.DELTA_SECONDS)
	else:
		_steering = target
	command.steering = _steering
	command.throttle = _strength(&"throttle")
	command.brake = _strength(&"brake")
	command.handbrake = _strength(&"handbrake")
	command.gear_request = _gear
	command.assisted_request = _maneuver
	_gear = Drive3DDrivingCommand.GearRequest.NONE
	_maneuver = Drive3DDrivingCommand.AssistedRequest.NONE
	_last = command.normalized()
	return command


func release_inputs() -> void:
	_held.clear()
	_steering = 0.0
	_gear = Drive3DDrivingCommand.GearRequest.NONE
	_maneuver = Drive3DDrivingCommand.AssistedRequest.NONE
	_last = Drive3DDrivingCommand.new()

## Host UI uses the same one-shot accumulator as hardware adapters.
func request_gear(value: Drive3DDrivingCommand.GearRequest) -> void:
	if value >= Drive3DDrivingCommand.GearRequest.REVERSE and value <= Drive3DDrivingCommand.GearRequest.SHIFT_DOWN:
		_gear = value
