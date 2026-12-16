class_name Drive3DReplayAssistedVerifier
extends RefCounted
## Reconstruct a fresh tick-zero fixed-roster session with the actual logical
## backend. Trusted callers provide fresh backend/traffic objects, not file data.
const Codec = preload("res://addons/drive3d/replay/replay_codec.gd")
const Archive = preload("res://addons/drive3d/replay/replay_archive.gd")
const BACKEND_BUILD: String = "abf3fda07834ee1affb9e52e4cbf70f6d3181211"

class CommandSource extends Drive3DDriverController:
	var command: Drive3DDrivingCommand
	func sample(_state: Drive3DVehicleState, _tick: int) -> Drive3DDrivingCommand:
		return command

static func _map_rows(map: Dictionary) -> Array:
	var rows: Array = []
	for key: Variant in map:
		rows.append([Drive3DReplaySignatures._project(key), Drive3DReplaySignatures._project(map[key])])
	rows.sort_custom(func(a: Array, b: Array) -> bool: return JSON.stringify(a[0]) < JSON.stringify(b[0]))
	return rows

static func track_signature(graph: Drive3DTrackGraph) -> String:
	return Drive3DReplaySignatures.definition(graph)

static func configuration(backend: Drive3DAssistedDynamics, traffic: Drive3DLogicalTraffic) -> String:
	return Codec.signature([track_signature(backend.graph), Codec.pose(backend.track_pose),
		String(backend.start_path), backend.start_distance_m, String(backend.destination),
		backend.follow_route, Drive3DReplaySignatures._project(backend.patrol_goals),
		backend.cruise_m_s, backend.maximum_m_s, backend.acceleration_m_s2, backend.braking_m_s2,
		backend.coast_m_s2, _map_rows(backend.lane_adjacency), backend.lane_change_distance_m,
		traffic.minimum_center_gap_m, traffic.following_headway_s, traffic.rear_clearance_m,
		_map_rows(traffic.path_zones), _map_rows(traffic.red_gates), _map_rows(traffic.stop_gates), _map_rows(traffic.yield_gates)])

static func binding(actor: Drive3DVehicleActor, controller: Drive3DReplayController,
		backend: Drive3DAssistedDynamics, traffic: Drive3DLogicalTraffic, ruleset: String) -> Dictionary:
	return {"actor": actor, "controller": controller, "drivetrain": Codec.signature("logical-no-drivetrain"),
		"backend": Codec.signature(BACKEND_BUILD), "ruleset": ruleset, "configuration": configuration(backend, traffic)}

## Apply and record each trusted host operation in order at a committed boundary.
## The same function is used in the detached verifier, not a shadow backend.
static func apply_operation(operation: Array, clock: Drive3DSimulationClock,
		graph: Drive3DTrackGraph, traffic: Drive3DLogicalTraffic, backends: Dictionary) -> bool:
	if not Codec.valid_operation(operation) or clock.is_tick_pending():
		return false
	match operation[0]:
		"reset":
			var backend := backends.get(operation[1]) as Drive3DAssistedDynamics
			return backend != null and clock.reset(StringName(operation[1]), backend.spawn_pose())
		"pause_actor":
			return clock.pause_actor(StringName(operation[1]), operation[2])
		"pause_clock":
			return clock.set_paused(operation[1])
		"red_gate":
			var from: StringName = StringName(operation[1])
			var to: StringName = StringName(operation[2])
			if to not in graph.successors(from):
				return false
			traffic.red_gates[[from, to]] = operation[3]
			return true
	return false

## Fresh tick-zero fixed-roster session. Initial graph/configuration is exact;
## ordered host operations reproduce global/local pause, resets and red gates.
## Controller transfers, despawn, external checkpoints and arbitrary mid-run
## state imports are intentionally unsupported and fail transcript comparison.
static func verify(doc: Dictionary, definitions: Dictionary, graph: Drive3DTrackGraph,
		traffic: Drive3DLogicalTraffic, backends: Dictionary, seed: int, ruleset: String) -> bool:
	if graph == null or traffic == null or not graph.validate().is_empty() or not Codec.is_signature(ruleset):
		return false
	if doc.get("version") != Codec.VERSION or doc.get("seed") != str(seed) or not doc.get("frames") is Array or doc.frames.is_empty():
		return false
	if not doc.frames[0] is Dictionary or doc.frames[0].get("tick") != 0 or definitions.size() != backends.size() or definitions.is_empty() or definitions.size() > Codec.MAX_ACTORS:
		return false
	var clock := Drive3DSimulationClock.new()
	var actors: Array[Drive3DVehicleActor] = []
	var sources: Dictionary = {}
	var bindings: Dictionary = {}
	var ids: Array = definitions.keys()
	ids.sort()
	var ok: bool = true
	for id: Variant in ids:
		var backend := backends.get(id) as Drive3DAssistedDynamics
		var definition := definitions.get(id) as Drive3DVehicleDefinition
		if not Codec.identifier(id) or backend == null or definition == null or backend.graph != graph or backend.traffic != traffic or graph.path(backend.start_path) == null:
			ok = false
			break
		var controller := Drive3DReplayController.new()
		controller.backend_kind = Drive3DBackendCapabilities.Kind.ASSISTED
		var source := CommandSource.new()
		controller.source = source
		var actor: Drive3DVehicleActor = clock.spawn(StringName(id), definition, backend, controller, backend.spawn_pose())
		if actor == null:
			ok = false
			break
		actors.append(actor)
		sources[id] = source
		bindings[id] = binding(actor, controller, backend, traffic, ruleset)
	var recorder := Drive3DReplayRecording.new()
	if ok:
		ok = recorder.start(str(doc.get("session", "")), seed, track_signature(graph), bindings)
	if ok:
		ok = Archive.validate(doc, recorder.compatibility(), recorder.definitions()).ok
	if ok:
		ok = _capture(clock, actors, recorder) and Codec.equal_data(recorder.document().frames[0], doc.frames[0])
	if ok:
		for index: int in range(1, doc.frames.size()):
			var frame: Dictionary = doc.frames[index]
			for operation: Array in frame.operations:
				if not apply_operation(operation, clock, graph, traffic, backends):
					ok = false
					break
			for id: String in ids:
				var entry: Dictionary = frame.actors[id]
				var source: CommandSource = sources[id]
				source.command = Codec.read_command(entry.command) if entry.command != null else null
			if not ok or not traffic.prepare(clock.tick() + 1, actors) or not clock.advance() or not _capture(clock, actors, recorder, frame.operations):
				ok = false
				break
		if ok:
			ok = Codec.equal_data(recorder.document().frames, doc.frames)
	return clock.shutdown() and ok

static func _capture(clock: Drive3DSimulationClock, actors: Array[Drive3DVehicleActor], recorder: Drive3DReplayRecording, operations: Array = []) -> bool:
	var batches: Dictionary = {}
	for actor: Drive3DVehicleActor in actors:
		batches[String(actor.actor_id())] = actor.drain_events()
	return recorder.capture(clock.tick(), batches, operations)
