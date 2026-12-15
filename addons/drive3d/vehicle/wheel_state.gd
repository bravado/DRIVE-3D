class_name Drive3DWheelState
extends RefCounted

var wheel_id: StringName = &""
var grounded: bool = false
var contact_position_m: Vector3 = Vector3.ZERO
var contact_normal: Vector3 = Vector3.ZERO
var surface_id: StringName = &""
var angular_speed_rad_s: float = 0.0
var steering_angle_rad: float = 0.0
var longitudinal_slip: float = 0.0
var lateral_slip_rad: float = 0.0
var suspension_compression_m: float = 0.0


func is_valid() -> bool:
	return (Drive3DContract.valid_id(wheel_id) and contact_position_m.is_finite()
		and contact_normal.is_finite()
		and (surface_id == &"" or Drive3DContract.valid_id(surface_id))
		and (not grounded or is_equal_approx(contact_normal.length_squared(), 1.0))
		and (grounded or (surface_id == &"" and contact_normal == Vector3.ZERO
			and contact_position_m == Vector3.ZERO))
		and is_finite(angular_speed_rad_s) and is_finite(steering_angle_rad)
		and is_finite(longitudinal_slip) and is_finite(lateral_slip_rad)
		and is_finite(suspension_compression_m) and suspension_compression_m >= 0.0)


func snapshot() -> Drive3DWheelState:
	var result := Drive3DWheelState.new()
	result.wheel_id = wheel_id
	result.grounded = grounded
	result.contact_position_m = contact_position_m
	result.contact_normal = contact_normal
	result.surface_id = surface_id
	result.angular_speed_rad_s = angular_speed_rad_s
	result.steering_angle_rad = steering_angle_rad
	result.longitudinal_slip = longitudinal_slip
	result.lateral_slip_rad = lateral_slip_rad
	result.suspension_compression_m = suspension_compression_m
	return result
