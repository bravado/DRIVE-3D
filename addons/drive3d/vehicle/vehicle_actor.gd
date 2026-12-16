class_name Drive3DVehicleActor
extends RefCounted
## Public read-side handle. Lifecycle and tick mutation belong to the clock.

var _id: StringName = &""
var _definition: Drive3DVehicleDefinition
var _backend: Drive3DVehicleDynamics
var _controller: Drive3DDriverController
var _caps: Drive3DBackendCapabilities
var _state: Drive3DVehicleState
var _active: bool = false
var _paused: bool = false
var _faulted: bool = false
var _prepared: bool = false
var _attempted: bool = false
var _sequence: int = 0
var _last_completed_tick: int = -1
var _events: Array[Drive3DVehicleEvent] = []
var _observation_tick: int = -1
var _observation_keys: Dictionary = {}


func actor_id() -> StringName:
	return _id


func is_active() -> bool:
	return _active


func is_paused() -> bool:
	return _paused


func is_faulted() -> bool:
	return _faulted


func get_state() -> Drive3DVehicleState:
	return _state.snapshot() if _state != null else null


func get_definition() -> Drive3DVehicleDefinition:
	return _definition.snapshot() if _definition != null else null


func get_capabilities() -> Drive3DBackendCapabilities:
	return _caps.snapshot() if _caps != null else null


## Single destructive consumer; dispatch returned events to other observers.
func drain_events() -> Array[Drive3DVehicleEvent]:
	var result: Array[Drive3DVehicleEvent] = _events
	_events = []
	return result


func _spawn(id: StringName, definition: Drive3DVehicleDefinition,
		backend: Drive3DVehicleDynamics, controller: Drive3DDriverController,
		pose: Transform3D, tick: int) -> bool:
	if definition == null or backend == null or not Drive3DContract.valid_pose(pose):
		return false
	if not definition.validation_errors().is_empty():
		return false
	if not backend._claim(get_instance_id()):
		return false
	_backend = backend
	_id = id
	_definition = definition.snapshot()
	var caps: Drive3DBackendCapabilities = backend.capabilities()
	if caps == null or not caps.is_valid():
		_backend._release(get_instance_id())
		_backend = null
		return false
	_caps = caps.snapshot()
	if not backend.configure(_definition.snapshot(), id):
		_backend._release(get_instance_id())
		_backend = null
		return false
	if controller != null and not controller._claim(get_instance_id()):
		_backend._release(get_instance_id())
		_backend = null
		return false
	_controller = controller
	var initial: Drive3DVehicleState = backend.reset_state(pose)
	if not _valid_reset(initial, pose):
		_release_owners()
		return false
	_commit(initial, tick, 0)
	_active = true
	_backend.set_paused(false)
	_emit(Drive3DVehicleEvent.Kind.SPAWNED, tick)
	return true


func _valid_reset(candidate: Drive3DVehicleState, pose: Transform3D) -> bool:
	return (candidate != null and candidate.is_valid_for(_definition, _caps)
		and candidate.pose.is_equal_approx(pose)
		and candidate.linear_velocity_m_s == Vector3.ZERO
		and candidate.angular_velocity_rad_s == Vector3.ZERO)


func _commit(candidate: Drive3DVehicleState, tick: int, generation: int) -> void:
	_state = candidate.snapshot()
	_state.actor_id = _id
	_state.tick = tick
	_state.generation = generation


func _reset(pose: Transform3D, tick: int, globally_paused: bool) -> bool:
	if not _active or not Drive3DContract.valid_pose(pose):
		return false
	var initial: Drive3DVehicleState = _backend.reset_state(pose)
	if not _valid_reset(initial, pose):
		_fault(tick)
		return false
	if _controller != null:
		_controller.release_inputs()
	# Preserve explicit pause, including a fault-induced pause. Resume is explicit.
	_faulted = false
	_last_completed_tick = -1
	_commit(initial, tick, _state.generation + 1)
	_backend.set_paused(_paused or globally_paused)
	_emit(Drive3DVehicleEvent.Kind.RESET, tick)
	return true


func _set_paused(value: bool, tick: int) -> bool:
	if not _active or (_faulted and not value):
		return false
	if _paused == value:
		return true
	_paused = value
	_last_completed_tick = -1
	if _controller != null:
		_controller.release_inputs()
	_backend.set_paused(value)
	_emit(Drive3DVehicleEvent.Kind.PAUSED if value else Drive3DVehicleEvent.Kind.RESUMED, tick)
	return true


func _transfer(next: Drive3DDriverController, tick: int) -> bool:
	if not _active:
		return false
	if next == _controller:
		return true
	# Claim first; failed transfer preserves the current lease.
	if next != null and not next._claim(get_instance_id()):
		return false
	if _controller != null:
		_controller._release(get_instance_id())
	_controller = next
	_emit(Drive3DVehicleEvent.Kind.CONTROLLER_CHANGED, tick)
	return true


func _release_owners() -> void:
	if _controller != null:
		_controller._release(get_instance_id())
	_controller = null
	if _backend != null:
		_backend._release(get_instance_id())
	_backend = null


func _despawn(tick: int) -> bool:
	if not _active:
		return false
	_active = false
	_release_owners()
	_emit(Drive3DVehicleEvent.Kind.DESPAWNED, tick)
	return true


func _begin(tick: int) -> void:
	_attempted = _active and not _paused and not _faulted
	_prepared = false
	if not _attempted:
		return
	var command := Drive3DDrivingCommand.new()
	if _controller != null:
		var sampled: Drive3DDrivingCommand = _controller.sample(get_state(), tick)
		if sampled != null:
			command = sampled.normalized()
	if _caps.kind != Drive3DBackendCapabilities.Kind.ASSISTED:
		command.assisted_request = Drive3DDrivingCommand.AssistedRequest.NONE
		command.assisted_intents.clear()
	_prepared = _backend.begin_step(command, get_state(), tick, Drive3DContract.DELTA_SECONDS)


func _finish(tick: int) -> bool:
	if not _attempted:
		return true
	_attempted = false
	if not _prepared:
		_fault(tick)
		return false
	_prepared = false
	var candidate: Drive3DVehicleState = _backend.finish_step()
	if candidate == null or not candidate.is_valid_for(_definition, _caps):
		_fault(tick)
		return false
	var previous: Drive3DVehicleState = _state
	_commit(candidate, tick, previous.generation)
	_last_completed_tick = tick
	if _caps.supports(Drive3DBackendCapabilities.Feature.WHEEL_CONTACT):
		for i: int in range(_state.wheels.size()):
			var before: Drive3DWheelState = previous.wheels[i]
			var after: Drive3DWheelState = _state.wheels[i]
			if before.surface_id != after.surface_id:
				var surface_event: Drive3DVehicleEvent = _emit(
					Drive3DVehicleEvent.Kind.SURFACE_CHANGED, tick, after.wheel_id)
				surface_event.previous_surface_id = before.surface_id
				surface_event.surface_id = after.surface_id
	if _caps.supports(Drive3DBackendCapabilities.Feature.AIRBORNE) and previous.grounded != _state.grounded:
		_emit(Drive3DVehicleEvent.Kind.LANDED if _state.grounded else Drive3DVehicleEvent.Kind.AIRBORNE, tick)
	var observations: Array[Drive3DVehicleEvent] = _backend.take_events()
	# Preserve backend order; coalesce repeated same-subject collision reports.
	if _caps.supports(Drive3DBackendCapabilities.Feature.COLLISION_EVENTS):
		for observation: Drive3DVehicleEvent in observations:
			if (observation == null or observation.kind != Drive3DVehicleEvent.Kind.COLLISION
					or not Drive3DContract.valid_id(observation.subject_id)
					or not observation.position_m.is_finite()
					or not is_finite(observation.impulse_ns) or observation.impulse_ns < 0.0):
				continue
			if not _first_observation(tick, observation.kind, observation.subject_id):
				continue
			var event: Drive3DVehicleEvent = _emit(observation.kind, tick, observation.subject_id)
			event.position_m = observation.position_m
			event.impulse_ns = observation.impulse_ns
	if _caps.kind == Drive3DBackendCapabilities.Kind.ASSISTED and _caps.supports(Drive3DBackendCapabilities.Feature.GRAPH_POSITION):
		var last_offset: float = 0.0
		for observation: Drive3DVehicleEvent in observations:
			if observation == null or not observation.is_valid_logical(tick) or observation.offset_s < last_offset:
				continue
			last_offset = observation.offset_s
			var logical: Drive3DVehicleEvent = _emit(observation.kind, tick, observation.subject_id)
			logical.offset_s = observation.offset_s
			logical.from_path_id = observation.from_path_id
			logical.to_path_id = observation.to_path_id
			logical.maneuver = observation.maneuver
			logical.indicator = observation.indicator
			logical.indicator_since_tick = observation.indicator_since_tick
	return true


func _first_observation(tick: int, kind: Drive3DVehicleEvent.Kind, subject: StringName) -> bool:
	if _observation_tick != tick:
		_observation_tick = tick
		_observation_keys.clear()
	var key: String = "%d:%s" % [kind, String(subject)]
	if _observation_keys.has(key):
		return false
	_observation_keys[key] = true
	return true


func _checkpoint(checkpoint_id: StringName, tick: int) -> bool:
	if not _active or _paused or _faulted or _last_completed_tick != tick or tick == 0:
		return false
	if not Drive3DContract.valid_id(checkpoint_id):
		return false
	if not _first_observation(tick, Drive3DVehicleEvent.Kind.CHECKPOINT, checkpoint_id):
		return false
	_emit(Drive3DVehicleEvent.Kind.CHECKPOINT, tick, checkpoint_id)
	return true


func _fault(tick: int) -> void:
	_faulted = true
	_last_completed_tick = -1
	_paused = true
	if _controller != null:
		_controller.release_inputs()
	_backend.set_paused(true)
	_emit(Drive3DVehicleEvent.Kind.FAULTED, tick)


func _emit(kind: Drive3DVehicleEvent.Kind, tick: int,
		subject: StringName = &"") -> Drive3DVehicleEvent:
	_sequence += 1
	var event := Drive3DVehicleEvent.new()
	event.kind = kind
	event.actor_id = _id
	event.subject_id = subject
	event.tick = tick
	event.sequence = _sequence
	event.generation = _state.generation
	_events.append(event)
	return event
