class_name Drive3DProvisionalTraction
extends RefCounted
## Temporary contact-plane force for the chassis lab. D3-05 replaces this
## policy; no engine RPM, wheel inertia, tire slip or gearbox simulation.

static func forward_axis(pose: Transform3D, normal: Vector3, steering: float) -> Vector3:
	var forward: Vector3 = (-pose.basis.z).slide(normal).normalized()
	if forward.length_squared() < 0.5:
		return Vector3.ZERO
	# Right-handed rotation about +up: negative angle turns -Z toward +X.
	return forward.rotated(normal, -steering).normalized()


static func force(definition: Drive3DVehicleDefinition, wheel: Drive3DWheelDefinition,
		command: Drive3DDrivingCommand, forward: Vector3, normal: Vector3,
		velocity: Vector3, load_n: float, dt: float) -> Vector3:
	if load_n <= 0.0 or forward == Vector3.ZERO:
		return Vector3.ZERO
	var right: Vector3 = forward.cross(normal).normalized()
	var per_wheel_mass: float = definition.mass_kg / float(definition.wheels.size())
	var longitudinal_speed: float = velocity.dot(forward)
	var lateral_speed: float = velocity.dot(right)
	var drive: float = command.throttle * definition.max_drive_torque_nm / wheel.radius_m if wheel.driven else 0.0
	var brake: float = maxf(command.brake, command.handbrake) if wheel.braked else 0.0
	var braking: float = minf(absf(longitudinal_speed) * per_wheel_mass / dt,
		brake * definition.max_brake_torque_nm / wheel.radius_m)
	var longitudinal: float = drive * (1.0 - brake) - signf(longitudinal_speed) * braking
	# Low-speed damping (not a tire model); cap combined tangent force.
	longitudinal -= longitudinal_speed * per_wheel_mass * 0.4
	var lateral: float = -lateral_speed * per_wheel_mass * 5.0
	var result: Vector3 = forward * longitudinal + right * lateral
	var limit: float = load_n * minf(definition.handling.tire_grip, 2.0)
	if not result.is_finite() or not is_finite(limit):
		return Vector3(NAN, NAN, NAN)
	return result.limit_length(limit)
