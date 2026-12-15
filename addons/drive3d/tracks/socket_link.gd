class_name Drive3DSocketLink
extends Resource
## Explicit physical seam; does not imply navigation.
@export var from_piece: StringName
@export var from_socket: StringName
@export var to_piece: StringName
@export var to_socket: StringName

func valid(a: Drive3DTrackPiece, b: Drive3DTrackPiece) -> bool:
	if a == null or b == null:
		return false
	if not (Drive3DContract.valid_id(from_piece) and Drive3DContract.valid_id(from_socket) and Drive3DContract.valid_id(to_piece) and Drive3DContract.valid_id(to_socket)):
		return false
	if a.id != from_piece or b.id != to_piece:
		return false
	var exit_socket: Drive3DTrackSocket = a.socket(from_socket)
	var entry: Drive3DTrackSocket = b.socket(to_socket)
	if exit_socket == null or entry == null or exit_socket.is_entry or not entry.is_entry:
		return false
	if absf(exit_socket.width_m - entry.width_m) > Drive3DTrackFrame.SEAM_M:
		return false
	var x: Transform3D = a.placement * exit_socket.frame
	var y: Transform3D = b.placement * entry.frame
	if not Drive3DTrackFrame.continuous(x, y):
		return false
	for side: float in [-1.0, 1.0]:
		if (x.origin + x.basis.x * exit_socket.width_m * 0.5 * side).distance_to(y.origin + y.basis.x * entry.width_m * 0.5 * side) > Drive3DTrackFrame.SEAM_M:
			return false
	return true
