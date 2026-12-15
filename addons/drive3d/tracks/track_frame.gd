class_name Drive3DTrackFrame
extends Resource
## Rigid travel frame: +X right, +Y normal, -Z forward (metres).
const SEAM_M: float = 0.001
const AXIS_DOT: float = 0.999
@export var pose: Transform3D = Transform3D.IDENTITY

static func valid_pose(value: Transform3D) -> bool:
	if not value.is_finite():
		return false
	var b: Basis = value.basis
	return absf(b.x.length_squared() - 1.0) < 0.0001 and absf(b.y.length_squared() - 1.0) < 0.0001 and absf(b.z.length_squared() - 1.0) < 0.0001 and absf(b.x.dot(b.y)) < 0.0001 and absf(b.x.dot(b.z)) < 0.0001 and absf(b.y.dot(b.z)) < 0.0001 and absf(b.determinant() - 1.0) < 0.0001

static func continuous(a: Transform3D, b: Transform3D) -> bool:
	return valid_pose(a) and valid_pose(b) and a.origin.distance_to(b.origin) <= SEAM_M and a.basis.x.dot(b.basis.x) >= AXIS_DOT and a.basis.y.dot(b.basis.y) >= AXIS_DOT and a.basis.z.dot(b.basis.z) >= AXIS_DOT

static func from_forward_normal(point: Vector3, forward: Vector3, normal: Vector3) -> Transform3D:
	# Caller must supply finite nonparallel nonzero vectors.
	var z: Vector3 = -forward.normalized()
	var x: Vector3 = normal.cross(z).normalized()
	return Transform3D(Basis(x, z.cross(x).normalized(), z), point)
