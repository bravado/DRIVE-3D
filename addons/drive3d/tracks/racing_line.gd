class_name Drive3DRacingLine
extends Resource
## Optional authored ideal line; not a constraint on motion or a graph edge.
@export var id: StringName = &""
@export var spline: Drive3DSampledSpline
@export var path_id: StringName = &""

func valid() -> bool:
	return id != &"" and spline != null and spline.valid()
