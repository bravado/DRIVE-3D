class_name Drive3DVehicleState
extends RefCounted

var actor_id: StringName = &""
var tick: int = 0
var generation: int = 0
var pose: Transform3D = Transform3D.IDENTITY
var linear_velocity_m_s: Vector3 = Vector3.ZERO
var angular_velocity_rad_s: Vector3 = Vector3.ZERO
var gear: int = 0
var engine_rpm: float = 0.0
var grounded: bool = false
var path_id: StringName = &""
var path_distance_m: float = 0.0
var wheels: Array[Drive3DWheelState] = []


func speed_m_s() -> float:
	return linear_velocity_m_s.length()


func signed_forward_speed_m_s() -> float:
	return linear_velocity_m_s.dot(-pose.basis.z)


func is_valid_for(definition: Drive3DVehicleDefinition, caps: Drive3DBackendCapabilities) -> bool:
	if not (Drive3DContract.valid_pose(pose) and linear_velocity_m_s.is_finite()
			and angular_velocity_rad_s.is_finite() and is_finite(speed_m_s())
			and is_finite(engine_rpm) and engine_rpm >= 0.0 and gear >= -1
			and is_finite(path_distance_m) and path_distance_m >= 0.0):
		return false
	if not caps.supports(Drive3DBackendCapabilities.Feature.DRIVETRAIN) and (gear != 0 or engine_rpm != 0.0):
		return false
	if not caps.supports(Drive3DBackendCapabilities.Feature.GRAPH_POSITION) and (path_id != &"" or path_distance_m != 0.0):
		return false
	if (path_id == &"" and path_distance_m != 0.0) or (path_id != &"" and not Drive3DContract.valid_id(path_id)):
		return false
	if wheels.size() != definition.wheels.size():
		return false
	var any_contact: bool = false
	for i: int in range(wheels.size()):
		var wheel: Drive3DWheelState = wheels[i]
		if wheel == null or wheel.wheel_id != definition.wheels[i].wheel_id or not wheel.is_valid():
			return false
		any_contact = any_contact or wheel.grounded
		if not caps.supports(Drive3DBackendCapabilities.Feature.WHEEL_CONTACT) and wheel.grounded:
			return false
		if not caps.supports(Drive3DBackendCapabilities.Feature.WHEEL_KINEMATICS) and (wheel.angular_speed_rad_s != 0.0 or wheel.steering_angle_rad != 0.0):
			return false
		if not caps.supports(Drive3DBackendCapabilities.Feature.TIRE_SLIP) and (wheel.longitudinal_slip != 0.0 or wheel.lateral_slip_rad != 0.0):
			return false
		if not caps.supports(Drive3DBackendCapabilities.Feature.SUSPENSION) and wheel.suspension_compression_m != 0.0:
			return false
		if wheel.suspension_compression_m > definition.wheels[i].suspension_travel_m:
			return false
	if caps.supports(Drive3DBackendCapabilities.Feature.WHEEL_CONTACT):
		return grounded == any_contact
	return not grounded


func snapshot() -> Drive3DVehicleState:
	var result := Drive3DVehicleState.new()
	result.actor_id = actor_id
	result.tick = tick
	result.generation = generation
	result.pose = pose
	result.linear_velocity_m_s = linear_velocity_m_s
	result.angular_velocity_rad_s = angular_velocity_rad_s
	result.gear = gear
	result.engine_rpm = engine_rpm
	result.grounded = grounded
	result.path_id = path_id
	result.path_distance_m = path_distance_m
	for wheel: Drive3DWheelState in wheels:
		result.wheels.append(wheel.snapshot() if wheel != null else null)
	return result
