class_name Drive3DRaceSession
extends RefCounted
## Observe only the host's committed boundary.
enum Phase { PREPARATION, COUNTDOWN, RUNNING, PAUSED, FINISHED }

var _phase: Phase = Phase.PREPARATION
var _resume_phase: Phase = Phase.PREPARATION
var _clock: Drive3DSimulationClock
var _config: Drive3DRaceDefinition
var _gates: Array[Dictionary] = []
var _lines: Dictionary = {}
var _ids: Array[StringName] = []
var _entries: Dictionary = {}
var _events: Array[Drive3DRaceEvent] = []
var _sequence: int = 0
var _run: int = 0
var _last_tick: int = -1
var _elapsed: float = 0.0
var _countdown: int = 0
var _bests: Dictionary = {}

func phase() -> Phase:
	return _phase

func elapsed_seconds() -> float:
	return _elapsed

func countdown_remaining_ticks() -> int:
	return _countdown

func personal_best_seconds(id: StringName) -> float:
	return float(_bests.get(id, -1.0))

func drain_events() -> Array[Drive3DRaceEvent]:
	var result: Array[Drive3DRaceEvent] = _events
	_events = []
	return result

func _emit(kind: Drive3DRaceEvent.Kind, id: StringName = &"", gate: StringName = &"",
		at: float = -1.0, value: float = 0.0, lap: int = 0, reason: StringName = &"") -> void:
	var event := Drive3DRaceEvent.new()
	_sequence += 1
	event.sequence = _sequence
	event.run = _run
	event.tick = _clock.tick()
	event.kind = kind
	event.actor_id = id
	event.checkpoint_id = gate
	event.elapsed_seconds = _elapsed if at < 0.0 else at
	event.value_seconds = value
	event.lap = lap
	event.reason = reason
	_events.append(event)

## IDs are in grid order. The host spawns/resets at grid_pose first.
func prepare(clock: Drive3DSimulationClock, config: Drive3DRaceDefinition,
		ids: Array[StringName], root: Transform3D = Transform3D.IDENTITY) -> bool:
	if _clock != null and _phase != Phase.PREPARATION and _phase != Phase.FINISHED:
		return false
	if clock == null or clock.is_tick_pending() or clock.is_paused() or config == null or not config.validation_errors().is_empty():
		return false
	if not Drive3DContract.valid_pose(root) or ids.is_empty() or ids.size() > config.grid_spawn_ids.size() or (config.time_trial and ids.size() != 1):
		return false
	var entries: Dictionary = {}
	for i: int in range(ids.size()):
		var id: StringName = ids[i]
		var actor: Drive3DVehicleActor = clock.get_actor(id)
		if actor == null or actor.is_faulted() or entries.has(id):
			return false
		var state: Drive3DVehicleState = actor.get_state()
		if state.pose.origin.distance_to(config.grid_pose(i, root).origin) > 0.5:
			return false
		entries[id] = {"grid": i, "grid_origin": state.pose.origin, "previous": state, "generation": state.generation,
			"next": 0, "started": false, "laps": 0, "progress": 0,
			"sector_fraction": 0.0, "sector_distance": 0.0, "sector_trusted": true,
			"last_cross": 0.0, "lap_start": 0.0, "sector_start": 0.0,
			"last_sector": -1.0, "last_lap": -1.0, "best_lap": -1.0,
			"lap_times": [], "sector_times": [], "wrong_way": false,
			"deadline": config.initial_time_seconds, "finish": -1.0, "retired": false, "reason": &"", "retired_at": -1.0}
	if _config != config:
		_bests.clear()
	_config = config
	_clock = clock
	_ids = ids.duplicate()
	_entries = entries
	_gates.clear()
	_lines.clear()
	for i: int in range(config.stages.size()):
		var stage: Drive3DRaceStage = config.stages[i]
		if stage.progress_line_id != &"":
			var line: Drive3DRacingLine = config.progress_line(stage.progress_line_id)
			var frames: Array[Transform3D] = []
			for frame: Transform3D in line.spline.frames:
				frames.append(root * frame)
			_lines[i] = {"frames": frames, "width": stage.progress_half_width_m, "height": stage.progress_half_height_m, "path": line.path_id}
		for id: StringName in stage.checkpoint_ids:
			var gate: Drive3DTrackCheckpoint = config.checkpoint(id)
			_gates.append({"id": id, "stage": i, "frame": root * gate.frame,
				"width": gate.width_m, "height": gate.height_m, "path": gate.path_id,
				"extension": stage.extension_seconds})
	_last_tick = clock.tick()
	_elapsed = 0.0
	_countdown = config.countdown_ticks
	_phase = Phase.PREPARATION
	_run += 1
	_emit(Drive3DRaceEvent.Kind.PREPARED)
	return true

func start() -> bool:
	if _clock == null or _entries.is_empty() or _phase != Phase.PREPARATION or _clock.is_tick_pending() or _clock.is_paused() or _clock.tick() != _last_tick:
		return false
	_phase = Phase.COUNTDOWN
	_emit(Drive3DRaceEvent.Kind.COUNTDOWN, &"", &"", 0.0, float(_countdown) * Drive3DContract.DELTA_SECONDS)
	if _countdown == 0:
		_green()
	return true

func _green() -> void:
	_phase = Phase.RUNNING
	_emit(Drive3DRaceEvent.Kind.STARTED)

## Global pause is delegated explicitly by the host.
func pause() -> bool:
	if _clock == null or _phase not in [Phase.COUNTDOWN, Phase.RUNNING] or _clock.tick() != _last_tick or not _clock.set_paused(true):
		return false
	_resume_phase = _phase
	_phase = Phase.PAUSED
	_emit(Drive3DRaceEvent.Kind.PAUSED)
	return true

func resume() -> bool:
	if _phase != Phase.PAUSED or not _clock.set_paused(false):
		return false
	_phase = _resume_phase
	_emit(Drive3DRaceEvent.Kind.RESUMED)
	return true

## Host repositions via clock.reset, then calls prepare again.
func reset() -> bool:
	if _clock == null or _clock.is_tick_pending():
		return false
	if _phase == Phase.PAUSED and not _clock.set_paused(false):
		return false
	_phase = Phase.PREPARATION
	_entries.clear()
	_ids.clear()
	_elapsed = 0.0
	_countdown = 0
	_last_tick = _clock.tick()
	_emit(Drive3DRaceEvent.Kind.RESET)
	return true

func _retire(id: StringName, entry: Dictionary, reason: StringName) -> void:
	if entry.retired or float(entry.finish) >= 0.0:
		return
	entry.retired = true
	entry.reason = reason
	entry.retired_at = _elapsed
	entry.previous = null
	_invalidate_progress(entry)
	_emit(Drive3DRaceEvent.Kind.RETIRED, id, &"", -1.0, 0.0, int(entry.laps), reason)

## Call once per committed tick and after lifecycle operations.
func observe() -> bool:
	if _clock == null or _clock.is_tick_pending() or _entries.is_empty():
		return false
	if _phase == Phase.FINISHED:
		return true
	var tick: int = _clock.tick()
	var advanced: bool = tick == _last_tick + 1
	var missed: bool = tick > _last_tick + 1
	var running: bool = _phase == Phase.RUNNING
	var counting: bool = _phase == Phase.COUNTDOWN
	if missed:
		for id: StringName in _ids:
			_retire(id, _entries[id], &"missed_boundary")
	elif advanced and running:
		_elapsed += Drive3DContract.DELTA_SECONDS
	for id: StringName in _ids:
		var entry: Dictionary = _entries[id]
		if entry.retired or float(entry.finish) >= 0.0:
			continue
		var actor: Drive3DVehicleActor = _clock.get_actor(id)
		if actor == null or actor.is_faulted():
			_retire(id, entry, &"despawn_or_fault")
			continue
		var current: Drive3DVehicleState = actor.get_state()
		if current.generation != int(entry.generation):
			_retire(id, entry, &"vehicle_reset")
			continue
		if not advanced:
			continue
		var previous: Drive3DVehicleState = entry.previous
		if running and not actor.is_paused() and current.tick == tick and previous.tick <= tick - 1:
			_crossings(id, entry, previous, current)
		# During countdown the host must hold entrants on their grid.
		if counting and current.pose.origin.distance_to(entry.grid_origin) > 0.001:
			_retire(id, entry, &"false_start")
			continue
		entry.previous = current
		if running and _config.initial_time_seconds > 0.0 and float(entry.finish) < 0.0 and _elapsed >= float(entry.deadline):
			_retire(id, entry, &"timeout")
	_last_tick = tick
	if counting and advanced:
		_countdown -= 1
		if _countdown <= 0:
			_green()
	if running or counting:
		_check_finished()
	return not missed

func _crossings(id: StringName, entry: Dictionary, previous: Drive3DVehicleState, current: Drive3DVehicleState) -> void:
	var hits: Array[Dictionary] = []
	for gate: Dictionary in _gates:
		var path: StringName = gate.path
		if path != &"" and previous.path_id != &"" and current.path_id != &"" and path != previous.path_id and path != current.path_id:
			continue
		var hit: Dictionary = Drive3DCheckpointSweep.intersect(gate.frame, gate.width, gate.height, previous.pose.origin, current.pose.origin)
		if not hit.is_empty():
			hit["gate"] = gate
			hits.append(hit)
	hits.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if float(a.fraction) == float(b.fraction):
			return String(a.gate.id) < String(b.gate.id)
		return float(a.fraction) < float(b.fraction))
	var last_accepted: float = -1.0
	var segment_origin: Vector3 = previous.pose.origin
	for hit: Dictionary in hits:
		var gate: Dictionary = hit.gate
		var fraction: float = hit.fraction
		var at: float = _elapsed - (1.0 - fraction) * Drive3DContract.DELTA_SECONDS
		if _config.initial_time_seconds > 0.0 and at > float(entry.deadline):
			break
		if int(hit.direction) < 0:
			entry.wrong_way = true
			_invalidate_progress(entry)
			_emit(Drive3DRaceEvent.Kind.WRONG_WAY, id, gate.id, at)
			continue
		if int(gate.stage) != int(entry.next) or fraction <= last_accepted:
			_invalidate_progress(entry)
			_emit(Drive3DRaceEvent.Kind.WRONG_ORDER, id, gate.id, at)
			continue
		if not _clock.publish_checkpoint(id, gate.id, current.tick):
			continue
		last_accepted = fraction
		segment_origin = hit.position_m
		entry.sector_fraction = 0.0
		entry.sector_distance = 0.0
		entry.sector_trusted = true
		entry.wrong_way = false
		entry.progress = int(entry.progress) + 1
		entry.last_cross = at
		_emit(Drive3DRaceEvent.Kind.CHECKPOINT, id, gate.id, at, 0.0, int(entry.laps))
		if bool(entry.started):
			entry.last_sector = at - float(entry.sector_start)
			entry.sector_times.append(entry.last_sector)
		entry.sector_start = at
		if int(gate.stage) == 0:
			if bool(entry.started):
				entry.laps = int(entry.laps) + 1
				entry.last_lap = at - float(entry.lap_start)
				entry.lap_times.append(entry.last_lap)
				if float(entry.best_lap) < 0.0 or float(entry.last_lap) < float(entry.best_lap):
					entry.best_lap = entry.last_lap
				_emit(Drive3DRaceEvent.Kind.LAP, id, gate.id, at, entry.last_lap, int(entry.laps))
				if int(entry.laps) >= _config.lap_count:
					entry.finish = at
					_emit(Drive3DRaceEvent.Kind.FINISHED, id, gate.id, at, at, int(entry.laps))
					if _config.time_trial and (personal_best_seconds(id) < 0.0 or at < personal_best_seconds(id)):
						_bests[id] = at
						_emit(Drive3DRaceEvent.Kind.PERSONAL_BEST, id, gate.id, at, at, int(entry.laps))
					break
			entry.started = true
			entry.lap_start = at
		entry.next = (int(gate.stage) + 1) % _config.stages.size()
		if _config.initial_time_seconds > 0.0 and float(gate.extension) > 0.0:
			entry.deadline = float(entry.deadline) + float(gate.extension)
			_emit(Drive3DRaceEvent.Kind.TIME_EXTENDED, id, gate.id, at, gate.extension)

	if float(entry.finish) < 0.0 and bool(entry.started):
		_update_progress(id, entry, segment_origin, current)

func _invalidate_progress(entry: Dictionary) -> void:
	entry.sector_trusted = false
	entry.sector_fraction = 0.0

func _update_progress(id: StringName, entry: Dictionary, origin: Vector3, current: Drive3DVehicleState) -> void:
	if not bool(entry.sector_trusted) or not _lines.has(int(entry.next)):
		return
	var line: Dictionary = _lines[int(entry.next)]
	if line.path != &"" and current.path_id != &"" and line.path != current.path_id:
		_invalidate_progress(entry)
		return
	var a: Dictionary = Drive3DRaceProgress.project(line.frames, origin, line.width, line.height)
	var b: Dictionary = Drive3DRaceProgress.project(line.frames, current.pose.origin, line.width, line.height)
	if a.is_empty() or b.is_empty():
		_invalidate_progress(entry)
		return
	var motion: Vector3 = current.pose.origin - origin
	var delta: float = float(b.distance) - float(a.distance)
	# A shortcut/re-entry or ambiguous projection loses fractional ranking
	# until the next authoritative gate. It can never award a stage.
	if absf(float(a.distance) - float(entry.sector_distance)) > 1.0 or absf(delta) > motion.length() * 1.5 + 0.05:
		_invalidate_progress(entry)
		return
	if delta > 0.00001 and motion.dot(b.tangent) <= 0.0:
		_invalidate_progress(entry)
		return
	if delta < -0.025 and not bool(entry.wrong_way):
		entry.wrong_way = true
		_emit(Drive3DRaceEvent.Kind.WRONG_WAY, id, &"", -1.0, 0.0, int(entry.laps), &"sector_reverse")
	elif delta > 0.025:
		entry.wrong_way = false
	entry.sector_distance = float(b.distance)
	entry.sector_fraction = clampf(float(b.distance) / float(b.length), 0.0, 0.999999)

func _check_finished() -> void:
	for id: StringName in _ids:
		var entry: Dictionary = _entries[id]
		if not entry.retired and float(entry.finish) < 0.0:
			return
	_phase = Phase.FINISHED
	_emit(Drive3DRaceEvent.Kind.RACE_FINISHED)

## Detached rows, finished first, then active, then retired.
func classification() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for id: StringName in _ids:
		var row: Dictionary = _entries[id].duplicate(true)
		row.erase("previous")
		row.erase("grid_origin")
		row.erase("sector_distance")
		row.erase("sector_trusted")
		row["actor_id"] = id
		var at: float = float(row.finish) if float(row.finish) >= 0.0 else _elapsed
		if bool(row.retired):
			at = float(row.retired_at)
		row["total_seconds"] = at
		row["current_lap_seconds"] = at - float(row.lap_start) if row.started else 0.0
		row["current_sector_seconds"] = at - float(row.sector_start) if row.started else 0.0
		row["remaining_seconds"] = maxf(0.0, float(row.deadline) - at) if _config.initial_time_seconds > 0.0 else -1.0
		rows.append(row)
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var a_finished: bool = float(a.finish) >= 0.0
		var b_finished: bool = float(b.finish) >= 0.0
		if a_finished != b_finished:
			return a_finished
		if a_finished and float(a.finish) != float(b.finish):
			return float(a.finish) < float(b.finish)
		if bool(a.retired) != bool(b.retired):
			return not bool(a.retired)
		if int(a.progress) != int(b.progress):
			return int(a.progress) > int(b.progress)
		if float(a.sector_fraction) != float(b.sector_fraction):
			return float(a.sector_fraction) > float(b.sector_fraction)
		if float(a.last_cross) != float(b.last_cross):
			return float(a.last_cross) < float(b.last_cross)
		return int(a.grid) < int(b.grid))
	for i: int in range(rows.size()):
		rows[i]["position"] = i + 1
	return rows
