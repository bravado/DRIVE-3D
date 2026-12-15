class_name Drive3DTrackPath
extends Resource
## Directed navigation path in track-local coordinates, independent of geometry.
@export var id: StringName = &""
@export var spline: Drive3DSampledSpline
@export var width_m: float = 4.0
@export var surface_id: StringName = &"" # Optional hint, never a physics contact.
@export var airborne: bool = false

func valid() -> bool:
	return Drive3DContract.valid_id(id) and (surface_id == &"" or Drive3DContract.valid_id(surface_id)) and spline != null and spline.valid() and is_finite(width_m) and width_m > 0.0
