class_name Drive3DRaceStage
extends Resource
## A required stage, with explicitly authored equivalent branch gates.
@export var checkpoint_ids: Array[StringName] = []
@export var extension_seconds: float = 0.0

## Optional line from the preceding unique gate to this unique gate.
@export var progress_line_id: StringName = &""
@export var progress_half_width_m: float = 5.0
@export var progress_half_height_m: float = 2.0
