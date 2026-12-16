class_name Drive3DRaceProgress
extends RefCounted
## Optional, conservative sector-local ranking. Never validates a checkpoint.
## A projection must be unambiguous and within an authored 3D corridor.

static func project(frames: Array[Transform3D], point: Vector3, half_width: float, half_height: float) -> Dictionary:
	var candidates: Array[Dictionary] = []
	var along: float = 0.0
	for i: int in range(1, frames.size()):
		var a: Transform3D = frames[i - 1]
		var b: Transform3D = frames[i]
		var chord: Vector3 = b.origin - a.origin
		var length: float = chord.length()
		var t: float = clampf((point - a.origin).dot(chord) / (length * length), 0.0, 1.0)
		var offset: Vector3 = point - a.origin.lerp(b.origin, t)
		var basis := Basis(a.basis.get_rotation_quaternion().slerp(b.basis.get_rotation_quaternion(), t))
		if absf(offset.dot(basis.x)) <= half_width and absf(offset.dot(basis.y)) <= half_height and absf(offset.dot(-basis.z)) <= 1.0:
			candidates.append({"distance": along + t * length, "error": offset.length_squared(), "tangent": chord / length})
		along += length
	if candidates.is_empty():
		return {}
	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.error) < float(b.error))
	var best: Dictionary = candidates[0]
	for other: Dictionary in candidates:
		if absf(float(other.distance) - float(best.distance)) > 2.0 and float(other.error) <= float(best.error) + 0.25:
			return {}
	best["length"] = along
	return best
