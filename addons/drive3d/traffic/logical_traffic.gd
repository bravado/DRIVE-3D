class_name Drive3DLogicalTraffic
extends RefCounted
## Conservative logical occupancy using only committed snapshots and the
## authoritative next tick. No engine physics, timers or second clock.
var minimum_center_gap_m: float = 6.0
var following_headway_s: float = 0.0
var rear_clearance_m: float = 3.0
var path_zones: Dictionary = {} # path ID -> exclusive zone ID
var red_gates: Dictionary = {} # [from path, to path] -> bool
var stop_gates: Dictionary = {} # [from path, to path] -> integer stopped ticks
var yield_gates: Dictionary = {} # [from path, to path] -> array of priority path IDs
var _graph: Drive3DTrackGraph
var _tick: int = -1
var _states: Array[Drive3DVehicleState] = []
var _claims: Dictionary = {}
var _zone_claims: Dictionary = {}
var _rear: Dictionary = {} # zone -> owner, generation, remaining clearance
var _exits: Dictionary = {} # zone -> owner, reserved downstream paths
var _lane_claims: Dictionary = {}
var _dwell: Dictionary = {} # actor -> generation, path, complete stopped ticks

func bind_graph(value: Drive3DTrackGraph) -> bool:
	if value == null or (_graph != null and _graph != value):
		return false
	_graph = value
	return true

func _state(id: StringName, states: Array[Drive3DVehicleState]) -> Drive3DVehicleState:
	for state: Drive3DVehicleState in states:
		if state.actor_id == id:
			return state
	return null

func _zone(path: StringName) -> StringName:
	return path_zones.get(path, &"")

func _valid_config() -> bool:
	if _graph == null or not Drive3DContract.finite_positive(minimum_center_gap_m):
		return false
	if not is_finite(following_headway_s) or following_headway_s < 0.0 or not is_finite(rear_clearance_m) or rear_clearance_m < 0.0:
		return false
	for path: Variant in path_zones:
		if not path is StringName or _graph.path(path) == null or not path_zones[path] is StringName or not Drive3DContract.valid_id(path_zones[path]):
			return false
	for gate_map: Dictionary in [red_gates, stop_gates, yield_gates]:
		for key: Variant in gate_map:
			if not key is Array or key.size() != 2 or not key[0] is StringName or not key[1] is StringName:
				return false
			if key[1] not in _graph.successors(key[0]):
				return false
	for value: Variant in red_gates.values():
		if not value is bool:
			return false
	for value: Variant in stop_gates.values():
		if not value is int or value < 0:
			return false
	for value: Variant in yield_gates.values():
		if not value is Array:
			return false
		for path: Variant in value:
			if not path is StringName or _graph.path(path) == null:
				return false
	return true

func _at_stop(state: Drive3DVehicleState) -> bool:
	return state != null and state.speed_m_s() <= 0.0001 and absf(_graph.length_m(state.path_id) - state.path_distance_m) <= 0.0001

func _distance_lower_bound(before: Drive3DVehicleState, after: Drive3DVehicleState) -> float:
	if before.path_id == after.path_id:
		return maxf(0.0, after.path_distance_m - before.path_distance_m)
	if _lane_claims.has(after.actor_id) and _lane_claims[after.actor_id]["target"] == after.path_id:
		return maxf(0.0, after.path_distance_m - before.path_distance_m)
	# Across one or many seams, the final offset is a conservative lower bound.
	return maxf(0.0, _graph.length_m(before.path_id) - before.path_distance_m) + after.path_distance_m

func _remember_departure(zone: StringName, id: StringName, states: Array[Drive3DVehicleState], next_tick: int) -> void:
	if zone == &"":
		return
	var before: Drive3DVehicleState = _state(id, _states)
	var after: Drive3DVehicleState = _state(id, states)
	if before == null or after == null or before.generation != after.generation or after.tick != next_tick - 1 or _zone(after.path_id) == zone:
		return
	var remaining: float = maxf(0.0, rear_clearance_m - after.path_distance_m)
	if remaining > 0.0:
		_rear[zone] = {"owner": id, "generation": after.generation, "remaining": remaining}

func prepare(next_tick: int, actors: Array[Drive3DVehicleActor]) -> bool:
	if next_tick <= _tick or not _valid_config():
		return false
	var states: Array[Drive3DVehicleState] = []
	var seen: Dictionary = {}
	for actor: Drive3DVehicleActor in actors:
		if actor == null or not actor.is_active() or seen.has(actor.actor_id()):
			return false
		if not actor.get_capabilities().supports(Drive3DBackendCapabilities.Feature.GRAPH_POSITION):
			return false
		var state: Drive3DVehicleState = actor.get_state()
		if state.tick >= next_tick or _graph.path(state.path_id) == null or state.path_distance_m > _graph.length_m(state.path_id) + 0.0001:
			return false
		# Invalid initial/reset occupancy fails closed; never silently teleport.
		for other: Drive3DVehicleState in states:
			if other.path_id == state.path_id and absf(other.path_distance_m - state.path_distance_m) < minimum_center_gap_m - 0.0001:
				return false
			if _zone(state.path_id) != &"" and _zone(other.path_id) == _zone(state.path_id):
				return false
		seen[state.actor_id] = true
		states.append(state)
	states.sort_custom(func(a: Drive3DVehicleState, b: Drive3DVehicleState) -> bool: return String(a.actor_id) < String(b.actor_id))
	# Reconcile persistent claims only with actual committed poses/generations.
	for zone: Variant in _rear.keys():
		var claim: Dictionary = _rear[zone]
		var before: Drive3DVehicleState = _state(claim["owner"], _states)
		var after: Drive3DVehicleState = _state(claim["owner"], states)
		if before == null or after == null or after.generation != claim["generation"] or _zone(after.path_id) == zone:
			_rear.erase(zone)
			continue
		if after.tick > before.tick:
			claim["remaining"] = maxf(0.0, float(claim["remaining"]) - _distance_lower_bound(before, after))
		if float(claim["remaining"]) <= 0.000001:
			_rear.erase(zone)
	for before: Drive3DVehicleState in _states:
		_remember_departure(_zone(before.path_id), before.actor_id, states, next_tick)
	for zone: Variant in _zone_claims:
		_remember_departure(zone, _zone_claims[zone], states, next_tick)
	for zone: Variant in _exits.keys():
		var owner: StringName = _exits[zone]["owner"]
		var state: Drive3DVehicleState = _state(owner, states)
		if state == null or state.generation != _exits[zone]["generation"] or (_zone(state.path_id) != zone and not _rear.has(zone)):
			_exits.erase(zone)
	for id: Variant in _lane_claims.keys():
		var claim: Dictionary = _lane_claims[id]
		var state: Drive3DVehicleState = _state(id, states)
		if state == null or state.generation != claim["generation"] or state.path_id != claim["source"]:
			_lane_claims.erase(id)
	var dwell: Dictionary = {}
	for state: Drive3DVehicleState in states:
		if not _at_stop(state):
			continue
		var before: Drive3DVehicleState = _state(state.actor_id, _states)
		var count: int = 0
		var old: Dictionary = _dwell.get(state.actor_id, {})
		if before != null and before.generation == state.generation and before.path_id == state.path_id and _at_stop(before):
			count = int(old.get("count", 0))
			if state.tick == next_tick - 1 and state.tick == before.tick + 1:
				count += 1
		dwell[state.actor_id] = {"count": count, "generation": state.generation, "path": state.path_id}
	_dwell = dwell
	_states = states
	_tick = next_tick
	_claims.clear()
	_zone_claims.clear()
	return true

func _gap(id: StringName) -> float:
	var own: Drive3DVehicleState = _state(id, _states)
	return minimum_center_gap_m + (own.speed_m_s() * following_headway_s if own != null else 0.0)

func room(id: StringName, path: StringName, offset: float, tick: int) -> float:
	if tick != _tick:
		return 0.0
	var result: float = INF
	for state: Drive3DVehicleState in _states:
		if state.actor_id != id and state.path_id == path and state.path_distance_m >= offset:
			result = minf(result, maxf(0.0, state.path_distance_m - offset - _gap(id)))
	return result

## Maintain the center gap even when the leader is just beyond a seam.
func approach_room(id: StringName, source: StringName, target: StringName, offset: float, tick: int) -> float:
	if tick != _tick:
		return 0.0
	var distance: float = maxf(0.0, _graph.length_m(source) - offset)
	var result: float = INF
	for state: Drive3DVehicleState in _states:
		if state.actor_id != id and state.path_id == target:
			result = minf(result, maxf(0.0, distance + state.path_distance_m - _gap(id)))
	if _claims.has(target) and _claims[target] != id:
		result = minf(result, maxf(0.0, distance - minimum_center_gap_m))
	return result

func _target_available(id: StringName, target: StringName) -> bool:
	if _claims.has(target) and _claims[target] != id:
		return false
	for other: Variant in _lane_claims:
		if other != id and _lane_claims[other]["target"] == target:
			return false
	for reservation: Dictionary in _exits.values():
		if reservation["owner"] != id and target in reservation["targets"]:
			return false
	return true

func _zone_available(id: StringName, zone: StringName) -> bool:
	if zone == &"":
		return true
	if _zone_claims.has(zone) and _zone_claims[zone] != id:
		return false
	if _rear.has(zone) and _rear[zone]["owner"] != id:
		return false
	for reservation: Dictionary in _exits.values():
		if reservation["owner"] != id:
			for target: StringName in reservation["targets"]:
				if _zone(target) == zone:
					return false
	for state: Drive3DVehicleState in _states:
		if state.actor_id != id and _zone(state.path_id) == zone:
			return false
	return true

func _zone_exits(start: StringName, zone: StringName) -> Array[StringName]:
	var pending: Array[StringName] = [start]
	var seen: Dictionary = {start: true}
	var result: Array[StringName] = []
	while not pending.is_empty():
		var path: StringName = pending.pop_front()
		for target: StringName in _graph.successors(path):
			if _graph.path(target).airborne or seen.has(target):
				continue
			seen[target] = true
			if _zone(target) == zone:
				pending.append(target)
			else:
				result.append(target)
	result.sort()
	return result

func claim_entry(id: StringName, from_path: StringName, target: StringName, tick: int) -> bool:
	if tick != _tick or target not in _graph.successors(from_path) or red_gates.get([from_path, target], false):
		return false
	var own: Drive3DVehicleState = _state(id, _states)
	if own == null or not _target_available(id, target) or room(id, target, 0.0, tick) <= 0.0:
		return false
	var required: int = stop_gates.get([from_path, target], 0)
	var dwell: Dictionary = _dwell.get(id, {})
	if required > 0 and (dwell.get("path", &"") != from_path or int(dwell.get("count", 0)) < required):
		return false
	for priority: StringName in yield_gates.get([from_path, target], []):
		if _claims.has(priority) and _claims[priority] != id:
			return false
		for state: Drive3DVehicleState in _states:
			if state.actor_id != id and state.path_id == priority:
				return false
	var zone: StringName = _zone(target)
	if not _zone_available(id, zone):
		return false
	if zone != &"" and zone != _zone(from_path) and not _exits.has(zone):
		# Do not enter an intersection unless its authored exits have room
		# for the rear to clear. Reserve exits until committed clearance.
		var exits: Array[StringName] = _zone_exits(target, zone)
		if exits.is_empty():
			return false
		for exit_path: StringName in exits:
			if not _target_available(id, exit_path) or not _zone_available(id, _zone(exit_path)) or room(id, exit_path, 0.0, tick) < rear_clearance_m:
				return false
		_exits[zone] = {"owner": id, "generation": own.generation, "targets": exits}
	if zone != &"":
		_zone_claims[zone] = id
	_claims[target] = id
	return true

## Conservative lane admission: empty target path and no conflicting
## same-tick entry/transition. This intentionally rejects some safe gaps.
func claim_lane_change(id: StringName, source: StringName, target: StringName, tick: int) -> bool:
	if tick != _tick or source == target or _lane_claims.has(id):
		return false
	if path_zones.has(source) or path_zones.has(target) or not _target_available(id, target):
		return false
	for other: Variant in _lane_claims:
		if _lane_claims[other]["source"] == target or _lane_claims[other]["target"] == target:
			return false
	var own: Drive3DVehicleState
	for state: Drive3DVehicleState in _states:
		if state.actor_id == id and state.path_id == source:
			own = state
		elif state.path_id == target:
			return false
	if own == null:
		return false
	_lane_claims[id] = {"source": source, "target": target, "generation": own.generation}
	return true
