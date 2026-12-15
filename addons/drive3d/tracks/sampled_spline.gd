class_name Drive3DSampledSpline
extends Resource
## Authored frames in path order. Arc length is the sampled polyline length.
@export var frames: Array[Transform3D] = []

func valid() -> bool:
	if frames.size() < 2:
		return false
	for i: int in range(frames.size()):
		if not Drive3DTrackFrame.valid_pose(frames[i]):
			return false
		if i > 0:
			var delta: Vector3 = frames[i].origin - frames[i - 1].origin
			if delta.length() <= 0.00001 or not delta.is_finite():
				return false
			if delta.dot(-frames[i - 1].basis.z) <= 0.0 or delta.dot(-frames[i].basis.z) <= 0.0:
				return false
	return is_finite(length_m())

func length_m() -> float:
	var total: float = 0.0
	for i: int in range(1, frames.size()):
		total += frames[i - 1].origin.distance_to(frames[i].origin)
	return total

## Null for invalid/nonfinite query; otherwise a fresh frame in the same space.
func sample(distance_m: float) -> Drive3DTrackFrame:
	if not is_finite(distance_m) or not valid():
		return null
	var remaining: float = clampf(distance_m, 0.0, length_m())
	for i: int in range(1, frames.size()):
		var a: Transform3D = frames[i - 1]
		var b: Transform3D = frames[i]
		var segment: float = a.origin.distance_to(b.origin)
		if remaining <= segment or i == frames.size() - 1:
			var t: float = clampf(remaining / segment, 0.0, 1.0)
			var result := Drive3DTrackFrame.new()
			result.pose = Transform3D(Basis(a.basis.get_rotation_quaternion().slerp(b.basis.get_rotation_quaternion(), t)), a.origin.lerp(b.origin, t))
			return result
		remaining -= segment
	return null
