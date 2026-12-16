class_name Drive3DCheckpointSweep
extends RefCounted
## Point sweep in a rigid world checkpoint frame. -Z is forward.

static func intersect(frame: Transform3D, width_m: float, height_m: float,
		from: Vector3, to: Vector3) -> Dictionary:
	if not Drive3DContract.valid_pose(frame) or not from.is_finite() or not to.is_finite():
		return {}
	if not Drive3DContract.finite_positive(width_m) or not Drive3DContract.finite_positive(height_m):
		return {}
	var inverse: Transform3D = frame.affine_inverse()
	var a: Vector3 = inverse * from
	var b: Vector3 = inverse * to
	var direction: int = 0
	# Arrival at the plane counts, departure from the plane does not.
	if a.z > 0.0 and b.z <= 0.0:
		direction = 1
	elif a.z < 0.0 and b.z >= 0.0:
		direction = -1
	if direction == 0:
		return {}
	var fraction: float = a.z / (a.z - b.z)
	var hit: Vector3 = a.lerp(b, fraction)
	if not hit.is_finite() or absf(hit.x) > width_m * 0.5 or absf(hit.y) > height_m * 0.5:
		return {}
	return {"direction": direction, "fraction": fraction, "position_m": frame * hit}
