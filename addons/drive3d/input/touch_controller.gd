class_name Drive3DTouchController
extends Drive3DInputController
## Each finger owns its initial region until release/cancel; dragging never
## transfers ownership to another control. Coordinates are viewport fractions.

var regions: Dictionary = {
	&"left": Rect2(0.02, 0.72, 0.15, 0.25),
	&"right": Rect2(0.19, 0.72, 0.15, 0.25),
	&"brake": Rect2(0.65, 0.72, 0.15, 0.25),
	&"throttle": Rect2(0.82, 0.72, 0.16, 0.25),
	&"handbrake": Rect2(0.42, 0.72, 0.16, 0.25),
	&"reverse": Rect2(0.02, 0.49, 0.15, 0.09),
	&"neutral": Rect2(0.19, 0.49, 0.15, 0.09),
	&"drive": Rect2(0.36, 0.49, 0.15, 0.09),
	&"shift_down": Rect2(0.53, 0.49, 0.15, 0.09),
	&"shift_up": Rect2(0.70, 0.49, 0.15, 0.09),
	&"maneuver_left": Rect2(0.02, 0.60, 0.22, 0.09),
	&"straight": Rect2(0.26, 0.60, 0.22, 0.09),
	&"maneuver_right": Rect2(0.50, 0.60, 0.22, 0.09),
	&"u_turn": Rect2(0.74, 0.60, 0.24, 0.09)
}


func handle_event(event: InputEvent, viewport_size: Vector2 = Vector2.ZERO) -> bool:
	if event is InputEventScreenDrag:
		var drag := event as InputEventScreenDrag
		return _held.has("finger:%d:%d" % [drag.device, drag.index])
	if not event is InputEventScreenTouch:
		return false
	var touch := event as InputEventScreenTouch
	var token: String = "finger:%d:%d" % [touch.device, touch.index]
	if not touch.pressed or touch.canceled:
		return _held.erase(token)
	if _held.has(token):
		return true
	if not viewport_size.is_finite() or viewport_size.x <= 0.0 or viewport_size.y <= 0.0:
		return false
	var point: Vector2 = touch.position / viewport_size
	for action: StringName in regions:
		var region: Rect2 = regions[action]
		if region.has_point(point):
			_update_input(token, action, 1.0)
			return true
	return false
