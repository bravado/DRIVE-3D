class_name Drive3DWheelDefinition
extends Resource

@export var wheel_id: StringName = &""
@export var mount_position_m: Vector3 = Vector3.ZERO
@export var radius_m: float = 0.33
@export var width_m: float = 0.2
@export var suspension_travel_m: float = 0.2
@export var spring_rate_n_per_m: float = 30000.0
@export var damper_rate_ns_per_m: float = 3000.0
@export var steerable: bool = false
@export var driven: bool = false
@export var braked: bool = true


func validation_errors() -> PackedStringArray:
	var errors := PackedStringArray()
	if not Drive3DContract.valid_id(wheel_id):
		errors.append("wheel_id must be nonempty and trimmed")
	if not mount_position_m.is_finite():
		errors.append("mount_position_m must be finite")
	if not Drive3DContract.finite_positive(radius_m) or not Drive3DContract.finite_positive(width_m):
		errors.append("wheel dimensions must be finite and positive")
	if not is_finite(suspension_travel_m) or suspension_travel_m < 0.0:
		errors.append("suspension_travel_m must be finite and nonnegative")
	if not is_finite(spring_rate_n_per_m) or spring_rate_n_per_m < 0.0:
		errors.append("spring_rate_n_per_m must be finite and nonnegative")
	if not is_finite(damper_rate_ns_per_m) or damper_rate_ns_per_m < 0.0:
		errors.append("damper_rate_ns_per_m must be finite and nonnegative")
	return errors
