class_name Drive3DTrackSpawn
extends Resource
@export var id: StringName = &""
@export var frame: Transform3D = Transform3D.IDENTITY
@export var path_id: StringName = &""

func valid() -> bool:
	return Drive3DContract.valid_id(id) and (path_id == &"" or Drive3DContract.valid_id(path_id)) and Drive3DTrackFrame.valid_pose(frame)
