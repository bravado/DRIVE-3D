extends RefCounted

const Consumer = preload("res://demos/contracts/consumer.gd")


class Driver extends Drive3DDriverController:
	var calls: int = 0
	var releases: int = 0
	var command := Drive3DDrivingCommand.new()
	var last_tick: int = -1

	func sample(state: Drive3DVehicleState, tick: int) -> Drive3DDrivingCommand:
		calls += 1
		last_tick = tick
		# Deliberately mutate the detached snapshot.
		state.pose.origin.x = 999.0
		state.wheels[0].wheel_id = &"tampered"
		return command

	func release_inputs() -> void:
		releases += 1
		command = Drive3DDrivingCommand.new()


class OtherBackend extends Drive3DVehicleDynamics:
	var definition: Drive3DVehicleDefinition
	var candidate: Drive3DVehicleState
	var seen: Drive3DDrivingCommand
	var paused: bool = false
	var fail_next: bool = false
	var physical: bool = false
	var observations: Array[Drive3DVehicleEvent] = []
	var calls: int = 0

	func capabilities() -> Drive3DBackendCapabilities:
		var result := Drive3DBackendCapabilities.new()
		if physical:
			result.kind = Drive3DBackendCapabilities.Kind.PHYSICAL
			result.features = (Drive3DBackendCapabilities.Feature.WHEEL_CONTACT
				| Drive3DBackendCapabilities.Feature.AIRBORNE
				| Drive3DBackendCapabilities.Feature.COLLISION_EVENTS)
		else:
			result.kind = Drive3DBackendCapabilities.Kind.ASSISTED
			result.features = Drive3DBackendCapabilities.Feature.GRAPH_POSITION
		return result

	func configure(value: Drive3DVehicleDefinition, _id: StringName) -> bool:
		definition = value
		return true

	func reset_state(pose: Transform3D) -> Drive3DVehicleState:
		observations.clear()
		candidate = Drive3DVehicleDynamics.initial_state(definition, pose)
		return candidate

	func begin_step(command: Drive3DDrivingCommand, previous: Drive3DVehicleState,
			tick: int, _delta_seconds: float) -> bool:
		calls += 1
		seen = command
		candidate = previous
		candidate.actor_id = &"forged"
		candidate.tick = -999
		candidate.generation = 999
		candidate.pose.origin.z -= 1.0
		if physical:
			var wheel: Drive3DWheelState = candidate.wheels[0]
			wheel.grounded = tick % 2 == 1
			wheel.contact_normal = Vector3.UP if wheel.grounded else Vector3.ZERO
			wheel.contact_position_m = Vector3(0, 1, 0) if wheel.grounded else Vector3.ZERO
			wheel.surface_id = &"asphalt" if wheel.grounded else &""
			candidate.grounded = wheel.grounded
			var collision := Drive3DVehicleEvent.new()
			collision.kind = Drive3DVehicleEvent.Kind.COLLISION
			collision.subject_id = &"wall"
			collision.impulse_ns = 4.0
			observations = [collision, collision]
		else:
			candidate.path_id = &"lane"
			candidate.path_distance_m += 1.0
		if fail_next:
			candidate.pose.origin.x = NAN
			fail_next = false
		return true

	func finish_step() -> Drive3DVehicleState:
		return candidate

	func take_events() -> Array[Drive3DVehicleEvent]:
		var result: Array[Drive3DVehicleEvent] = observations
		observations = []
		return result

	func set_paused(value: bool) -> void:
		paused = value

	func on_despawn() -> void:
		candidate = null
		definition = null
		observations.clear()


static func definition() -> Drive3DVehicleDefinition:
	return Consumer.definition()
