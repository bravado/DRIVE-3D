class_name Drive3DLogicalTraffic
extends RefCounted
## Conservative start-of-tick center-position occupancy. Host prepares from
## committed actor snapshots, once before clock.advance. Not a second clock.
## Fixed minimum center gap; authored conflict zones and red gates.
var minimum_center_gap_m: float = 6.0
var path_zones: Dictionary = {} # path ID -> exclusive zone ID
var red_gates: Dictionary = {} # [from path, to path] -> bool
var _tick: int = -1
var _states: Array[Drive3DVehicleState] = []
var _claims: Dictionary = {}
var _zone_claims: Dictionary = {}

func prepare(next_tick: int, actors: Array[Drive3DVehicleActor]) -> bool:
	if next_tick <= _tick or not Drive3DContract.finite_positive(minimum_center_gap_m):
		return false
	var states: Array[Drive3DVehicleState] = []
	var seen: Dictionary = {}
	for actor: Drive3DVehicleActor in actors:
		if actor == null or not actor.is_active() or seen.has(actor.actor_id()):
			return false
		if not actor.get_capabilities().supports(Drive3DBackendCapabilities.Feature.GRAPH_POSITION):
			return false
		var state: Drive3DVehicleState = actor.get_state()
		if state.tick >= next_tick or state.path_id == &"":
			return false
		seen[state.actor_id] = true
		states.append(state)
	_states = states
	_tick = next_tick
	_claims.clear()
	_zone_claims.clear()
	return true

func room(id: StringName, path: StringName, offset: float, tick: int) -> float:
	if tick != _tick:
		return 0.0
	var result: float = INF
	for state: Drive3DVehicleState in _states:
		if state.actor_id != id and state.path_id == path and state.path_distance_m >= offset:
			result = minf(result, maxf(0.0, state.path_distance_m - offset - minimum_center_gap_m))
	return result

func claim_entry(id: StringName, from_path: StringName, target: StringName, tick: int) -> bool:
	if tick != _tick or red_gates.get([from_path, target], false):
		return false
	if _claims.has(target) and _claims[target] != id:
		return false
	if room(id, target, 0.0, tick) <= 0.0:
		return false
	var zone: StringName = path_zones.get(target, &"")
	if zone != &"":
		if _zone_claims.has(zone) and _zone_claims[zone] != id:
			return false
		for state: Drive3DVehicleState in _states:
			if state.actor_id != id and path_zones.get(state.path_id, &"") == zone:
				return false
		_zone_claims[zone] = id
	_claims[target] = id
	return true
