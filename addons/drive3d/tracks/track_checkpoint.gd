class_name Drive3DTrackCheckpoint
extends Resource
## Plane centered at frame.origin, forward = -Z. No lap or crossing logic.
@export var id: StringName = &""
@export var frame: Transform3D = Transform3D.IDENTITY
@export var width_m: float = 8.0
@export var height_m: float = 4.0
@export var path_id: StringName = &""

func valid() -> bool:
	return Drive3DContract.valid_id(id) and (path_id == &"" or Drive3DContract.valid_id(path_id)) and Drive3DTrackFrame.valid_pose(frame) and is_finite(width_m) and width_m > 0.0 and is_finite(height_m) and height_m > 0.0
