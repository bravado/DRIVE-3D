class_name Drive3DTrackSpawn
extends Resource
@export var id: StringName = &""
@export var frame: Transform3D = Transform3D.IDENTITY
@export var path_id: StringName = &""

func valid() -> bool:
	return id != &"" and Drive3DTrackFrame.valid_pose(frame)
