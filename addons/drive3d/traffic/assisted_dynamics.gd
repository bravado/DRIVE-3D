class_name Drive3DAssistedDynamics
extends Drive3DVehicleDynamics
## Logical graph motion. Configuration is immutable while leased.
var graph: Drive3DTrackGraph
var track_pose: Transform3D = Transform3D.IDENTITY
var start_path: StringName = &""
var start_distance_m: float = 0.0
var destination: StringName = &""
var follow_route: bool = false
## Optional repeating sequence of reachable path goals for deterministic NPCs.
var patrol_goals: Array[StringName] = []
var _patrol_index: int = 0
var _route_cache: Dictionary = {}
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
## Explicit same-station adjacency: [path ID, &"left"/&"right"] -> path ID.
## Configuration is read-only during a lease, like the track graph.
var lane_adjacency: Dictionary = {}
var lane_change_distance_m: float = 12.0
var _lane_request: StringName = &""
var _lane_start: float = 0.0
var _active: Drive3DVehicleEvent
var _indicator: StringName = &""
var _indicator_since: int = -1
var _events: Array[Drive3DVehicleEvent] = []

func indicator() -> StringName:
	return _indicator

func indicator_lit(tick: int) -> bool:
	return _indicator != &"" and tick >= _indicator_since and (tick - _indicator_since) % 60 < 30

func _valid_adjacency(chassis_width: float) -> bool:
	if not Drive3DContract.finite_positive(lane_change_distance_m):
		return false
	for key: Variant in lane_adjacency:
		if not key is Array or key.size() != 2 or not key[0] is StringName or key[1] not in [&"left", &"right"]:
			return false
		var target: Variant = lane_adjacency[key]
		if not target is StringName or target == key[0]:
			return false
		var source_path: Drive3DTrackPath = graph.path(key[0])
		var target_path: Drive3DTrackPath = graph.path(target)
		if source_path == null or target_path == null or source_path.airborne or target_path.airborne:
			return false
		var length: float = graph.length_m(key[0])
		if length < lane_change_distance_m or absf(length - graph.length_m(target)) > 0.001 or source_path.width_m < chassis_width or target_path.width_m < chassis_width:
			return false
		# Paired station geometry: same tangent and lateral separation. This
		# supports parallel authored lanes, not arbitrary nearest-path changes.
		for i: int in range(17):
			var a: Transform3D = graph.sample(key[0], length * float(i) / 16.0).pose
			var b: Transform3D = graph.sample(target, length * float(i) / 16.0).pose
			var separation: Vector3 = a.basis.inverse() * (b.origin - a.origin)
			if a.basis.z.dot(b.basis.z) < 0.999 or a.basis.y.dot(b.basis.y) < 0.999:
				return false
			if absf(separation.y) > 0.05 or absf(separation.z) > 0.05 or absf(separation.x) < maxf(chassis_width, (source_path.width_m + target_path.width_m) * 0.5 - 0.05):
				return false
			if (separation.x > 0.0) != (key[1] == &"right"):
				return false
	return true

func _observation(kind: Drive3DVehicleEvent.Kind, from: StringName, to: StringName,
		direction: StringName, offset: float, signal_side: StringName, since: int) -> Drive3DVehicleEvent:
	var event := Drive3DVehicleEvent.new()
	event.kind = kind
	event.subject_id = to
	event.from_path_id = from
	event.to_path_id = to
	event.maneuver = direction
	event.offset_s = clampf(offset, 0.0, Drive3DContract.DELTA_SECONDS)
	event.indicator = signal_side
	event.indicator_since_tick = since
	_events.append(event)
	return event

func _set_indicator(value: StringName, tick: int, path: StringName, offset: float) -> void:
	if value == _indicator:
		return
	_indicator = value
	_indicator_since = tick if value != &"" else -1
	_observation(Drive3DVehicleEvent.Kind.LOGICAL_INDICATOR_CHANGED, path, path, &"indicator", offset, _indicator, _indicator_since)

func _apply_intents(command: Drive3DDrivingCommand, previous: Drive3DVehicleState, tick: int) -> void:
	for intent: Drive3DAssistedIntent in command.effective_assisted_intents():
		match intent.kind:
			Drive3DAssistedIntent.Kind.INDICATOR_LEFT:
				_set_indicator(&"" if _indicator == &"left" else &"left", tick, previous.path_id, 0.0)
			Drive3DAssistedIntent.Kind.INDICATOR_RIGHT:
				_set_indicator(&"" if _indicator == &"right" else &"right", tick, previous.path_id, 0.0)
			Drive3DAssistedIntent.Kind.CANCEL:
				_pending = Drive3DDrivingCommand.AssistedRequest.NONE
				_lane_request = &""
				_set_indicator(&"", tick, previous.path_id, 0.0)
			Drive3DAssistedIntent.Kind.LANE_LEFT, Drive3DAssistedIntent.Kind.LANE_RIGHT:
				if _active == null:
					_pending = Drive3DDrivingCommand.AssistedRequest.NONE
					_lane_request = &"left" if intent.kind == Drive3DAssistedIntent.Kind.LANE_LEFT else &"right"
			_:
				if _active == null:
					_lane_request = &""
					_pending = intent.kind as Drive3DDrivingCommand.AssistedRequest

func _begin_maneuver(from: StringName, to: StringName, direction: StringName, offset: float) -> void:
	_active = _observation(Drive3DVehicleEvent.Kind.LOGICAL_MANEUVER_STARTED, from, to,
		direction, offset, _indicator, _indicator_since)
	_pending = Drive3DDrivingCommand.AssistedRequest.NONE
	_lane_request = &""

func _complete_maneuver(tick: int, path: StringName, offset: float) -> void:
	if _active == null:
		return
	_observation(Drive3DVehicleEvent.Kind.LOGICAL_MANEUVER_COMPLETED, _active.from_path_id,
		_active.to_path_id, _active.maneuver, offset, _active.indicator, _active.indicator_since_tick)
	var side: StringName = _active.maneuver
	if side in [&"lane_left", &"lane_right", &"exit_roundabout"]:
		side = &"left" if side == &"lane_left" else &"right"
	if _indicator == side and _indicator_since == _active.indicator_since_tick:
		_set_indicator(&"", tick, path, offset)
	_active = null

func _changing_lane() -> bool:
	return _active != null and _active.maneuver in [&"lane_left", &"lane_right"]

func _try_lane_change(previous: Drive3DVehicleState, tick: int) -> void:
	if _active != null or _lane_request == &"":
		return
	var target: StringName = lane_adjacency.get([previous.path_id, _lane_request], &"")
	if target == &"" or previous.path_distance_m + lane_change_distance_m > graph.length_m(previous.path_id):
		return
	if traffic != null and not traffic.claim_lane_change(_id, previous.path_id, target, tick):
		return
	_lane_start = previous.path_distance_m
	_begin_maneuver(previous.path_id, target, &"lane_left" if _lane_request == &"left" else &"lane_right", 0.0)

func _time_at_distance(distance: float, initial: float, final_speed: float, ramp: float) -> float:
	var ramp_distance: float = (initial + final_speed) * 0.5 * ramp
	if ramp > 0.0 and distance <= ramp_distance:
		var acceleration: float = (final_speed - initial) / ramp
		var instantaneous: float = sqrt(maxf(0.0, initial * initial + 2.0 * acceleration * distance))
		return 2.0 * distance / (initial + instantaneous) if initial + instantaneous > 0.0 else 0.0
	return ramp + (distance - ramp_distance) / final_speed if final_speed > 0.0 else ramp

func take_events() -> Array[Drive3DVehicleEvent]:
	var result: Array[Drive3DVehicleEvent] = _events
	_events = []
	return result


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
	if not patrol_goals.is_empty():
		if not follow_route or patrol_goals.size() < 2 or graph.route(start_path, patrol_goals[0]).is_empty():
			return false
		for i: int in range(patrol_goals.size()):
			var current: StringName = patrol_goals[i]
			var next: StringName = patrol_goals[(i + 1) % patrol_goals.size()]
			if current == next or graph.route(current, next).is_empty():
				return false
	for value: float in [cruise_m_s, maximum_m_s, acceleration_m_s2, braking_m_s2, coast_m_s2]:
		if not Drive3DContract.finite_positive(value):
			return false
	if maximum_m_s < cruise_m_s or not _valid_adjacency(definition.chassis_size_m.x):
		return false
	if traffic != null and not traffic.bind_graph(graph):
		return false
	_route_cache.clear()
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
	_lane_request = &""
	_active = null
	_indicator = &""
	_indicator_since = -1
	_events.clear()
	_patrol_index = 0
	_advance_patrol(start_path)
	if not pose.is_equal_approx(spawn_pose()):
		return null
	var result: Drive3DVehicleState = initial_state(_definition, pose)
	result.path_id = start_path
	result.path_distance_m = start_distance_m
	return result

func _goal() -> StringName:
	return patrol_goals[_patrol_index] if not patrol_goals.is_empty() else destination

func _advance_patrol(path: StringName) -> void:
	if not patrol_goals.is_empty() and path == _goal():
		_patrol_index = (_patrol_index + 1) % patrol_goals.size()

func _route(start: StringName, goal: StringName) -> Array[StringName]:
	var key: Array = [start, goal]
	if not _route_cache.has(key):
		_route_cache[key] = graph.route(start, goal)
	var result: Array[StringName] = _route_cache[key]
	return result.duplicate()

func route_from(state: Drive3DVehicleState) -> Array[StringName]:
	if state == null or _goal() == &"":
		return []
	return _route(state.path_id, _goal())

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
	if follow_route and _goal() != &"":
		var route: Array[StringName] = _route(id, _goal())
		return route[1] if route.size() > 1 else &""
	for candidate: StringName in options:
		if _matches(graph.maneuver(id, candidate), &"straight"):
			return candidate
	return options[0] if options.size() == 1 else &""

func begin_step(command: Drive3DDrivingCommand, previous: Drive3DVehicleState,
		tick: int, delta_seconds: float) -> bool:
	if delta_seconds != Drive3DContract.DELTA_SECONDS or graph.path(previous.path_id) == null:
		return false
	_events.clear()
	_apply_intents(command, previous, tick)
	_try_lane_change(previous, tick)
	var braking: float = maxf(command.brake, command.handbrake)
	var target: float = 0.0 if braking > 0.0 else lerpf(cruise_m_s, maximum_m_s, command.throttle)
	var old_speed: float = previous.speed_m_s()
	var rate: float = braking_m_s2 * braking if braking > 0.0 else (acceleration_m_s2 if target > old_speed else coast_m_s2)
	if rate <= 0.0 or not is_finite(rate):
		return false
	var speed: float = move_toward(old_speed, target, rate * delta_seconds)
	var ramp: float = minf(delta_seconds, absf(target - old_speed) / rate)
	var remaining: float = (old_speed + speed) * 0.5 * ramp + speed * (delta_seconds - ramp)
	var planned: float = remaining
	var planned_speed: float = speed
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
			if not _changing_lane():
				var intended: StringName = _successor(id)
				if intended != &"":
					room = minf(room, traffic.approach_room(_id, id, intended, offset, tick))
		if _changing_lane():
			room = minf(room, maxf(0.0, _lane_start + lane_change_distance_m - offset))
			if traffic != null:
				room = minf(room, traffic.room(_id, _active.to_path_id, offset, tick))
		var travel: float = minf(remaining, room)
		_next.path_distance_m += travel
		remaining -= travel
		var event_offset: float = _time_at_distance(planned - remaining, old_speed, planned_speed, ramp)
		if _changing_lane() and _next.path_distance_m >= _lane_start + lane_change_distance_m - 0.000001:
			var target_path: StringName = _active.to_path_id
			_observation(Drive3DVehicleEvent.Kind.LOGICAL_PATH_CHANGED, id, target_path, _active.maneuver,
				event_offset, _indicator, _indicator_since)
			_next.path_id = target_path
			_advance_patrol(target_path)
			_complete_maneuver(tick, target_path, event_offset)
			hops += 1
			continue
		if _active != null and not _changing_lane() and _next.path_distance_m >= length:
			_complete_maneuver(tick, id, event_offset)
		if remaining <= 0.0:
			break
		if _next.path_distance_m < length:
			speed = 0.0
			break
		var successor: StringName = _successor(id)
		if successor == &"" or (traffic != null and not traffic.claim_entry(_id, id, successor, tick)):
			speed = 0.0
			break
		var direction: StringName = graph.maneuver(id, successor)
		if direction not in [&"straight", &"left", &"right", &"u_turn", &"enter_roundabout", &"continue_roundabout", &"exit_roundabout"]:
			direction = &"straight"
		if direction not in [&"straight", &"continue_roundabout"] or _pending != Drive3DDrivingCommand.AssistedRequest.NONE:
			_begin_maneuver(id, successor, direction, event_offset)
		_observation(Drive3DVehicleEvent.Kind.LOGICAL_PATH_CHANGED, id, successor, direction, event_offset, _indicator, _indicator_since)
		_next.path_id = successor
		_advance_patrol(successor)
		_next.path_distance_m = 0.0
		_pending = Drive3DDrivingCommand.AssistedRequest.NONE
		hops += 1
	var frame: Drive3DTrackFrame = graph.sample(_next.path_id, _next.path_distance_m)
	if frame == null:
		return false
	_next.pose = track_pose * frame.pose
	if _changing_lane():
		var target_frame: Drive3DTrackFrame = graph.sample(_active.to_path_id, _next.path_distance_m)
		if target_frame == null:
			return false
		var fraction: float = clampf((_next.path_distance_m - _lane_start) / lane_change_distance_m, 0.0, 1.0)
		_next.pose = track_pose * frame.pose.interpolate_with(target_frame.pose, smoothstep(0.0, 1.0, fraction))
	_next.linear_velocity_m_s = -_next.pose.basis.z * speed
	return true

func finish_step() -> Drive3DVehicleState:
	var result: Drive3DVehicleState = _next
	_next = null
	return result

func set_paused(paused: bool) -> void:
	if paused:
		_pending = Drive3DDrivingCommand.AssistedRequest.NONE
		_lane_request = &""

func on_despawn() -> void:
	_next = null
	_definition = null
	_pending = Drive3DDrivingCommand.AssistedRequest.NONE
	_lane_request = &""
	_active = null
	_events.clear()
	_indicator = &""
	_indicator_since = -1
