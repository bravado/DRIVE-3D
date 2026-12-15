class_name Drive3DAssistedDynamics
extends Drive3DVehicleDynamics
## Logical graph motion. Configuration is immutable while leased.
var graph: Drive3DTrackGraph
var track_pose: Transform3D = Transform3D.IDENTITY
var start_path: StringName = &""
var start_distance_m: float = 0.0
var destination: StringName = &""
var follow_route: bool = false
var cruise_m_s: float = 10.0
var maximum_m_s: float = 18.0
var acceleration_m_s2: float = 3.0
var braking_m_s2: float = 10.0
var coast_m_s2: float = 2.0
var traffic: Drive3DLogicalTraffic
var _definition: Drive3DVehicleDefinition
var _id: StringName
var _next: Drive3DVehicleState
var _pending: Drive3DDrivingCommand.AssistedRequest = Drive3DDrivingCommand.AssistedRequest.NONE

func capabilities() -> Drive3DBackendCapabilities:
	var result := Drive3DBackendCapabilities.new()
	result.kind = Drive3DBackendCapabilities.Kind.ASSISTED
	result.features = Drive3DBackendCapabilities.Feature.GRAPH_POSITION
	return result

func configure(definition: Drive3DVehicleDefinition, actor_id: StringName) -> bool:
	if graph == null or not graph.validate().is_empty() or not Drive3DContract.valid_pose(track_pose):
		return false
	var path: Drive3DTrackPath = graph.path(start_path)
	if path == null or path.airborne or not is_finite(start_distance_m) or start_distance_m < 0.0 or start_distance_m > graph.length_m(start_path):
		return false
	if destination != &"" and (graph.path(destination) == null or graph.path(destination).airborne):
		return false
	for value: float in [cruise_m_s, maximum_m_s, acceleration_m_s2, braking_m_s2, coast_m_s2]:
		if not Drive3DContract.finite_positive(value):
			return false
	if maximum_m_s < cruise_m_s:
		return false
	_definition = definition
	_id = actor_id
	return true

## Caller supplies this exact pose to clock.spawn/reset; ambiguous spatial
## nearest-lane guesses (including overlapping levels) are not supported.
func spawn_pose() -> Transform3D:
	return track_pose * graph.sample(start_path, start_distance_m).pose

func reset_state(pose: Transform3D) -> Drive3DVehicleState:
	_next = null
	_pending = Drive3DDrivingCommand.AssistedRequest.NONE
	if not pose.is_equal_approx(spawn_pose()):
		return null
	var result: Drive3DVehicleState = initial_state(_definition, pose)
	result.path_id = start_path
	result.path_distance_m = start_distance_m
	return result

func route_from(state: Drive3DVehicleState) -> Array[StringName]:
	if state == null or destination == &"":
		return []
	return graph.route(state.path_id, destination)

func navigation_prompt(state: Drive3DVehicleState) -> String:
	var route: Array[StringName] = route_from(state)
	if route.is_empty():
		return "No route"
	if route.size() == 1:
		return "Destination ahead"
	return "%s → %s" % [graph.maneuver(route[0], route[1]), route[1]]

func _direction(request: Drive3DDrivingCommand.AssistedRequest) -> StringName:
	match request:
		Drive3DDrivingCommand.AssistedRequest.LEFT: return &"left"
		Drive3DDrivingCommand.AssistedRequest.RIGHT: return &"right"
		Drive3DDrivingCommand.AssistedRequest.STRAIGHT: return &"straight"
		Drive3DDrivingCommand.AssistedRequest.U_TURN: return &"u_turn"
	return &""

func _matches(maneuver: StringName, requested: StringName) -> bool:
	if maneuver == requested:
		return true
	if requested == &"right":
		return maneuver == &"exit_roundabout"
	if requested == &"straight":
		return maneuver == &"enter_roundabout" or maneuver == &"continue_roundabout"
	return false

func _successor(id: StringName) -> StringName:
	var options: Array[StringName] = []
	for candidate: StringName in graph.successors(id):
		if not graph.path(candidate).airborne:
			options.append(candidate)
	if _pending != Drive3DDrivingCommand.AssistedRequest.NONE:
		for candidate: StringName in options:
			if _matches(graph.maneuver(id, candidate), _direction(_pending)):
				return candidate
		# Unavailable explicit turn: stop at the seam, allow a new request.
		return &""
	if follow_route and destination != &"":
		var route: Array[StringName] = graph.route(id, destination)
		return route[1] if route.size() > 1 else &""
	for candidate: StringName in options:
		if _matches(graph.maneuver(id, candidate), &"straight"):
			return candidate
	return options[0] if options.size() == 1 else &""

func begin_step(command: Drive3DDrivingCommand, previous: Drive3DVehicleState,
		tick: int, delta_seconds: float) -> bool:
	if delta_seconds != Drive3DContract.DELTA_SECONDS or graph.path(previous.path_id) == null:
		return false
	if command.assisted_request != Drive3DDrivingCommand.AssistedRequest.NONE:
		_pending = command.assisted_request
	var braking: float = maxf(command.brake, command.handbrake)
	var target: float = 0.0 if braking > 0.0 else lerpf(cruise_m_s, maximum_m_s, command.throttle)
	var old_speed: float = previous.speed_m_s()
	var rate: float = braking_m_s2 * braking if braking > 0.0 else (acceleration_m_s2 if target > old_speed else coast_m_s2)
	if rate <= 0.0 or not is_finite(rate):
		return false
	var speed: float = move_toward(old_speed, target, rate * delta_seconds)
	var ramp: float = minf(delta_seconds, absf(target - old_speed) / rate)
	var remaining: float = (old_speed + speed) * 0.5 * ramp + speed * (delta_seconds - ramp)
	_next = previous.snapshot()
	var hops: int = 0
	while remaining > 0.0:
		var id: StringName = _next.path_id
		var offset: float = _next.path_distance_m
		var length: float = graph.length_m(id)
		if length <= 0.0 or offset > length or hops >= 128:
			return false
		var room: float = length - offset
		if traffic != null:
			room = minf(room, traffic.room(_id, id, offset, tick))
		var travel: float = minf(remaining, room)
		_next.path_distance_m += travel
		remaining -= travel
		if remaining <= 0.0:
			break
		if _next.path_distance_m < length:
			speed = 0.0
			break
		var successor: StringName = _successor(id)
		if successor == &"" or (traffic != null and not traffic.claim_entry(_id, id, successor, tick)):
			speed = 0.0
			break
		_next.path_id = successor
		_next.path_distance_m = 0.0
		_pending = Drive3DDrivingCommand.AssistedRequest.NONE
		hops += 1
	var frame: Drive3DTrackFrame = graph.sample(_next.path_id, _next.path_distance_m)
	if frame == null:
		return false
	_next.pose = track_pose * frame.pose
	_next.linear_velocity_m_s = -_next.pose.basis.z * speed
	return true

func finish_step() -> Drive3DVehicleState:
	var result: Drive3DVehicleState = _next
	_next = null
	return result

func set_paused(paused: bool) -> void:
	if paused:
		_pending = Drive3DDrivingCommand.AssistedRequest.NONE

func on_despawn() -> void:
	_next = null
	_definition = null
	_pending = Drive3DDrivingCommand.AssistedRequest.NONE
