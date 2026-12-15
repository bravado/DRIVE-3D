class_name Drive3DSurfaceDefinition
extends Resource
## Shared contact material descriptor; no physics implementation.
@export var id: StringName = &""
@export var grip_multiplier: float = 1.0
@export var rolling_resistance: float = 0.015
@export var effects_tags: Array[StringName] = []

func valid() -> bool:
	return id != &"" and is_finite(grip_multiplier) and grip_multiplier >= 0.0 and is_finite(rolling_resistance) and rolling_resistance >= 0.0
