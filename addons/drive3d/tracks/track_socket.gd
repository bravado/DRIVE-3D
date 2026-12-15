class_name Drive3DTrackSocket
extends Resource
## Entry/exit both point in the authored direction of travel, not outward.
@export var id: StringName = &""
@export var frame: Transform3D = Transform3D.IDENTITY
@export var width_m: float = 8.0
@export var is_entry: bool = true

func valid() -> bool:
	return Drive3DContract.valid_id(id) and Drive3DTrackFrame.valid_pose(frame) and is_finite(width_m) and width_m > 0.0

static func placement(exit_world: Transform3D, entry_local: Transform3D) -> Transform3D:
	return exit_world * entry_local.affine_inverse()
