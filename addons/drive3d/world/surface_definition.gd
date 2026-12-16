class_name Drive3DSurfaceDefinition
extends Resource
## Shared contact material descriptor; no physics implementation.
@export var id: StringName = &""
@export var grip_multiplier: float = 1.0
## -1 inherits grip_multiplier for existing isotropic resources.
@export var lateral_grip_multiplier: float = -1.0
@export var rolling_resistance: float = 0.015
@export var effects_tags: Array[StringName] = []

func lateral_grip() -> float:
	return grip_multiplier if lateral_grip_multiplier == -1.0 else lateral_grip_multiplier

func valid() -> bool:
	if not is_finite(lateral_grip_multiplier) or (lateral_grip_multiplier < 0.0 and lateral_grip_multiplier != -1.0):
		return false
	for tag: StringName in effects_tags:
		if not Drive3DContract.valid_id(tag):
			return false
	return Drive3DContract.valid_id(id) and is_finite(grip_multiplier) and grip_multiplier >= 0.0 and is_finite(rolling_resistance) and rolling_resistance >= 0.0
