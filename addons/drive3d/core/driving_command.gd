class_name Drive3DDrivingCommand
extends RefCounted

enum GearRequest { NONE, REVERSE, NEUTRAL, DRIVE, SHIFT_UP, SHIFT_DOWN }
enum AssistedRequest { NONE, LEFT, RIGHT, STRAIGHT, U_TURN }

var throttle: float = 0.0
var brake: float = 0.0
var handbrake: float = 0.0
var steering: float = 0.0
var gear_request: GearRequest = GearRequest.NONE
var assisted_request: AssistedRequest = AssistedRequest.NONE
const MAX_ASSISTED_INTENTS: int = 64
var assisted_intents: Array[Drive3DAssistedIntent] = []


func _intents_valid() -> bool:
	if assisted_intents.size() > MAX_ASSISTED_INTENTS:
		return false
	for intent: Drive3DAssistedIntent in assisted_intents:
		if intent == null or not intent.is_valid():
			return false
	return true


## New consumers prefer the ordered list. Legacy producers still work.
func effective_assisted_intents() -> Array[Drive3DAssistedIntent]:
	var result: Array[Drive3DAssistedIntent] = []
	if not _intents_valid() or assisted_request < AssistedRequest.NONE or assisted_request > AssistedRequest.U_TURN:
		return result
	if not assisted_intents.is_empty():
		for intent: Drive3DAssistedIntent in assisted_intents:
			result.append(intent.snapshot())
	elif assisted_request != AssistedRequest.NONE:
		result.append(Drive3DAssistedIntent.new(assisted_request as Drive3DAssistedIntent.Kind))
	return result


func is_valid() -> bool:
	return (is_finite(throttle) and is_finite(brake) and is_finite(handbrake)
		and is_finite(steering) and throttle >= 0.0 and throttle <= 1.0
		and brake >= 0.0 and brake <= 1.0 and handbrake >= 0.0 and handbrake <= 1.0
		and steering >= -1.0 and steering <= 1.0
		and gear_request >= GearRequest.NONE and gear_request <= GearRequest.SHIFT_DOWN
		and assisted_request >= AssistedRequest.NONE and assisted_request <= AssistedRequest.U_TURN
		and _intents_valid())


## Finite analog overflow is clamped. Any nonfinite or invalid discrete input
## releases all controls, including one-shot requests.
func normalized() -> Drive3DDrivingCommand:
	var result := Drive3DDrivingCommand.new()
	if not (is_finite(throttle) and is_finite(brake) and is_finite(handbrake)
			and is_finite(steering)):
		return result
	if (gear_request < GearRequest.NONE or gear_request > GearRequest.SHIFT_DOWN
			or assisted_request < AssistedRequest.NONE or assisted_request > AssistedRequest.U_TURN
			or not _intents_valid()):
		return result
	result.throttle = clampf(throttle, 0.0, 1.0)
	result.brake = clampf(brake, 0.0, 1.0)
	result.handbrake = clampf(handbrake, 0.0, 1.0)
	result.steering = clampf(steering, -1.0, 1.0)
	result.gear_request = gear_request
	result.assisted_request = assisted_request
	for intent: Drive3DAssistedIntent in assisted_intents:
		result.assisted_intents.append(intent.snapshot())
	return result
