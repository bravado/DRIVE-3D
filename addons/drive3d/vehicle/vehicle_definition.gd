class_name Drive3DVehicleDefinition
extends Resource

@export var definition_id: StringName = &""
@export var mass_kg: float = 1200.0
@export var center_of_mass_m: Vector3 = Vector3.ZERO
@export var chassis_size_m: Vector3 = Vector3(1.8, 1.3, 4.0)
@export var max_drive_torque_nm: float = 300.0
@export var max_brake_torque_nm: float = 1500.0
@export var wheels: Array[Drive3DWheelDefinition] = []
@export var handling: Drive3DHandlingProfile = Drive3DHandlingProfile.new()
## Optional authored visual/collision scene assets; never instantiated by the actor.
@export var model_scene: PackedScene
@export var collision_scene: PackedScene


func validation_errors() -> PackedStringArray:
	var errors := PackedStringArray()
	if not Drive3DContract.valid_id(definition_id):
		errors.append("definition_id must be nonempty and trimmed")
	if not Drive3DContract.finite_positive(mass_kg):
		errors.append("mass_kg must be finite and positive")
	if not center_of_mass_m.is_finite():
		errors.append("center_of_mass_m must be finite")
	if (not chassis_size_m.is_finite() or chassis_size_m.x <= 0.0
			or chassis_size_m.y <= 0.0 or chassis_size_m.z <= 0.0):
		errors.append("chassis_size_m must be finite and positive")
	if not is_finite(max_drive_torque_nm) or max_drive_torque_nm < 0.0:
		errors.append("max_drive_torque_nm must be finite and nonnegative")
	if not is_finite(max_brake_torque_nm) or max_brake_torque_nm < 0.0:
		errors.append("max_brake_torque_nm must be finite and nonnegative")
	if handling == null:
		errors.append("handling is required")
	else:
		errors.append_array(handling.validation_errors())
	if wheels.is_empty():
		errors.append("at least one wheel is required")
	var ids: Dictionary = {}
	for wheel: Drive3DWheelDefinition in wheels:
		if wheel == null:
			errors.append("null wheel")
			continue
		errors.append_array(wheel.validation_errors())
		if ids.has(wheel.wheel_id):
			errors.append("duplicate wheel_id: " + String(wheel.wheel_id))
		ids[wheel.wheel_id] = true
	return errors


## Detach nested numeric definitions even on Godot versions where duplicate()
## does not recurse through resource arrays. PackedScenes are immutable assets.
func snapshot() -> Drive3DVehicleDefinition:
	var result: Drive3DVehicleDefinition = duplicate(false) as Drive3DVehicleDefinition
	result.wheels = []
	for wheel: Drive3DWheelDefinition in wheels:
		result.wheels.append(wheel.duplicate(false) as Drive3DWheelDefinition if wheel != null else null)
	result.handling = handling.duplicate(false) as Drive3DHandlingProfile if handling != null else null
	return result
