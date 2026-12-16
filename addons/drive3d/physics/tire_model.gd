class_name Drive3DTireModel
extends RefCounted
## Local contact-plane, regularized slip and implicit wheel reaction.
static func forward_axis(pose: Transform3D, normal: Vector3, steering: float) -> Vector3:
	return (-pose.basis.z).slide(normal).normalized().rotated(normal, -steering).normalized()

static func slip(omega: float, radius: float, longitudinal: float, lateral: float) -> Vector2:
	var rolling: float = omega * radius
	# Normalize by motion in either direction; positive slip produces +forward force.
	return Vector2((rolling - longitudinal) / maxf(1.0, maxf(absf(rolling), absf(longitudinal))),
		atan2(lateral, maxf(1.0, absf(longitudinal))))

static func solve(profile: Drive3DDrivetrainProfile, radius: float, omega: float,
		drive: float, brake: float, velocity: Vector2, load: float, grip: float,
		rolling: float, lateral_scale: float, dt: float, lateral_grip: float = -1.0) -> Dictionary:
	var inertia: float = profile.wheel_inertia_kg_m2
	var free_omega: float = omega + drive * dt / inertia
	# Estimate the wheel speed after brake torque, then solve the implicit
	# linearized longitudinal slip reaction. The brake may hold a locked wheel.
	var brake_delta: float = brake * dt / inertia
	var predicted: float = move_toward(free_omega, 0.0, brake_delta)
	var limit: float = load * grip
	var stiffness: float = load * profile.longitudinal_stiffness / maxf(1.0, absf(velocity.x))
	var effective: float = stiffness / (1.0 + stiffness * radius * radius * dt / inertia)
	var longitudinal: float = effective * (predicted * radius - velocity.x)
	# If the brake can hold the wheel against road reaction, use locked slip.
	if absf(free_omega) <= brake_delta:
		longitudinal = clampf(-stiffness * velocity.x, -limit, limit)
		if absf(free_omega - longitudinal * radius * dt / inertia) > brake_delta:
			longitudinal = effective * (predicted * radius - velocity.x)
	var lateral: float = -load * profile.lateral_stiffness * atan2(velocity.y, maxf(1.0, absf(velocity.x))) * lateral_scale
	var lateral_limit: float = load * (grip if lateral_grip < 0.0 else lateral_grip)
	var force: Vector2 = _combined(Vector2(longitudinal, lateral), limit, lateral_limit)
	var next: float = move_toward(free_omega - force.x * radius * dt / inertia, 0.0, brake_delta)
	# Rolling resistance is an additional contact demand, sharing the same cap.
	var resistance: float = minf(load * rolling, absf(velocity.x) * load * 0.1)
	force = _combined(force + Vector2(-signf(velocity.x) * resistance, 0.0), limit, lateral_limit)
	return {"force": force, "omega": next}

## Preserve the original isotropic path exactly; otherwise clamp to the
## friction ellipse. A zero axis cannot contribute force.
static func _combined(force: Vector2, longitudinal: float, lateral: float) -> Vector2:
	if longitudinal == lateral:
		return force.limit_length(longitudinal)
	if longitudinal <= 0.0:
		return Vector2(0.0, clampf(force.y, -lateral, lateral))
	if lateral <= 0.0:
		return Vector2(clampf(force.x, -longitudinal, longitudinal), 0.0)
	var normalized := Vector2(force.x / longitudinal, force.y / lateral)
	normalized = normalized.limit_length(1.0)
	return Vector2(normalized.x * longitudinal, normalized.y * lateral)
