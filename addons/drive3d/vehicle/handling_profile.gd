class_name Drive3DHandlingProfile
extends Resource

@export var profile_id: StringName = &"default"
@export var max_steering_rad: float = 0.6
@export var tire_grip: float = 1.0
@export var steering_assist: float = 0.0
@export var stability_assist: float = 0.0
@export var traction_assist: float = 0.0
@export var brake_assist: float = 0.0


func validation_errors() -> PackedStringArray:
	var errors := PackedStringArray()
	if not Drive3DContract.valid_id(profile_id):
		errors.append("profile_id must be nonempty and trimmed")
	if not is_finite(max_steering_rad) or max_steering_rad < 0.0 or max_steering_rad > PI / 2.0:
		errors.append("max_steering_rad must be in [0, PI/2]")
	if not Drive3DContract.finite_positive(tire_grip):
		errors.append("tire_grip must be finite and positive")
	for value: float in [steering_assist, stability_assist, traction_assist, brake_assist]:
		if not is_finite(value) or value < 0.0 or value > 1.0:
			errors.append("assist strengths must be finite in [0, 1]")
			break
	return errors
