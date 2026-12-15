class_name Drive3DKeyboardController
extends Drive3DInputController
## Physical keycodes are configurable per instance. Echo never creates edges.

var bindings: Dictionary = {
	KEY_A: &"left", KEY_LEFT: &"left", KEY_D: &"right", KEY_RIGHT: &"right",
	KEY_W: &"throttle", KEY_UP: &"throttle", KEY_S: &"brake", KEY_DOWN: &"brake",
	KEY_SPACE: &"handbrake", KEY_1: &"reverse", KEY_2: &"neutral", KEY_3: &"drive",
	KEY_E: &"shift_up", KEY_Q: &"shift_down", KEY_J: &"maneuver_left",
	KEY_L: &"maneuver_right", KEY_K: &"straight", KEY_U: &"u_turn"
}


func handle_event(event: InputEvent, _viewport_size: Vector2 = Vector2.ZERO) -> bool:
	if not event is InputEventKey:
		return false
	var key := event as InputEventKey
	var code: int = key.physical_keycode
	if code == 0:
		code = key.keycode
	var token: String = "key:%d" % code
	if not key.pressed:
		var known: bool = _held.has(token) or bindings.has(code)
		_held.erase(token)
		return known
	if not bindings.has(code):
		return false
	if not key.echo:
		_update_input(token, StringName(bindings[code]), 1.0)
	return true
