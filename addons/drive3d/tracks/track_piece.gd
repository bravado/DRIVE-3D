class_name Drive3DTrackPiece
extends Resource
## An authored placement. Geometry uses local coordinates; ID is instance ID.
@export var id: StringName = &""
@export var placement: Transform3D = Transform3D.IDENTITY
@export var strips: Array[Drive3DTrackStrip] = []
@export var imported_scene: PackedScene
@export var imported_surface_id: StringName = &""
@export var sockets: Array[Drive3DTrackSocket] = []

func socket(socket_id: StringName) -> Drive3DTrackSocket:
	for item: Drive3DTrackSocket in sockets:
		if item != null and item.id == socket_id:
			return item
	return null

func valid() -> bool:
	if not Drive3DContract.valid_id(id) or not Drive3DTrackFrame.valid_pose(placement):
		return false
	if strips.is_empty() and imported_scene == null:
		return false
	if not (imported_surface_id == &"" or Drive3DContract.valid_id(imported_surface_id)) or (imported_scene != null and not Drive3DContract.valid_id(imported_surface_id)):
		return false
	var ids: Dictionary = {}
	for item: Drive3DTrackSocket in sockets:
		if item == null or not item.valid() or ids.has(item.id):
			return false
		ids[item.id] = true
	for strip: Drive3DTrackStrip in strips:
		if strip == null or not strip.valid():
			return false
	# Procedural sockets must match at least one actual strip endpoint.
	if imported_scene == null:
		for item: Drive3DTrackSocket in sockets:
			var found: bool = false
			for strip: Drive3DTrackStrip in strips:
				var endpoint: Transform3D = strip.spline.frames[0 if item.is_entry else -1]
				if Drive3DTrackFrame.continuous(item.frame, endpoint) and absf(item.width_m - strip.width_m) <= Drive3DTrackFrame.SEAM_M:
					found = true
			if not found:
				return false
	return true
