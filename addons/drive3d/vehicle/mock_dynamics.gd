class_name Drive3DMockDynamics
extends Drive3DVehicleDynamics
## Deterministic contract fixture, NOT a vehicle physics implementation.
## Directly maps throttle/brake to a configurable signed-forward test speed.

var speed_scale_m_s: float = 6.0
var _definition: Drive3DVehicleDefinition
var _next: Drive3DVehicleState


func capabilities() -> Drive3DBackendCapabilities:
	return Drive3DBackendCapabilities.new()


func configure(definition: Drive3DVehicleDefinition, _actor_id: StringName) -> bool:
	if not Drive3DContract.finite_positive(speed_scale_m_s):
		return false
	_definition = definition
	return true


func reset_state(pose: Transform3D) -> Drive3DVehicleState:
	_next = null
	return Drive3DVehicleDynamics.initial_state(_definition, pose)


func begin_step(command: Drive3DDrivingCommand, previous: Drive3DVehicleState,
		_tick: int, delta_seconds: float) -> bool:
	_next = previous.snapshot()
	var speed: float = maxf(0.0, command.throttle - maxf(command.brake, command.handbrake)) * speed_scale_m_s
	_next.linear_velocity_m_s = -previous.pose.basis.z * speed
	_next.pose.origin += _next.linear_velocity_m_s * delta_seconds
	return true


func finish_step() -> Drive3DVehicleState:
	var result: Drive3DVehicleState = _next
	_next = null
	return result


func on_despawn() -> void:
	_definition = null
	_next = null
