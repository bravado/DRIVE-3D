class_name Drive3DContract
extends RefCounted
## Shared validation and fixed simulation units.

const API_VERSION: int = 1
const TICKS_PER_SECOND: int = 60
const DELTA_SECONDS: float = 1.0 / 60.0


static func valid_id(value: StringName) -> bool:
	var s: String = String(value)
	return not s.is_empty() and s == s.strip_edges()


static func finite_positive(value: float) -> bool:
	return is_finite(value) and value > 0.0


static func valid_pose(value: Transform3D) -> bool:
	if not value.is_finite():
		return false
	var b: Basis = value.basis
	return (is_equal_approx(b.x.length_squared(), 1.0)
		and is_equal_approx(b.y.length_squared(), 1.0)
		and is_equal_approx(b.z.length_squared(), 1.0)
		and is_zero_approx(b.x.dot(b.y))
		and is_zero_approx(b.x.dot(b.z))
		and is_zero_approx(b.y.dot(b.z))
		and is_equal_approx(b.determinant(), 1.0))
