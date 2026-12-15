class_name Drive3DSimulationClock
extends RefCounted
## Session-owned, fixed 60 Hz clock. No autoload or automatic processing.
## The host alone calls begin_tick and finish_tick in its physics lifecycle.

var _tick: int = 0
var _paused: bool = false
var _busy: bool = false
var _pending: bool = false
var _actors: Dictionary = {}
var _used_ids: Dictionary = {}
var _order: Array[StringName] = []


func tick() -> int:
	return _tick


func is_paused() -> bool:
	return _paused


func is_tick_pending() -> bool:
	return _pending


func get_actor(id: StringName) -> Drive3DVehicleActor:
	return _actors.get(id) as Drive3DVehicleActor


func spawn(id: StringName, definition: Drive3DVehicleDefinition,
		backend: Drive3DVehicleDynamics, controller: Drive3DDriverController = null,
		pose: Transform3D = Transform3D.IDENTITY) -> Drive3DVehicleActor:
	if _busy or _pending or not Drive3DContract.valid_id(id) or _used_ids.has(id):
		return null
	_busy = true
	var actor := Drive3DVehicleActor.new()
	var ok: bool = actor._spawn(id, definition, backend, controller, pose, _tick)
	if ok:
		_actors[id] = actor
		_used_ids[id] = true
		_order.append(id)
		_order.sort()
		if _paused:
			actor._backend.set_paused(true)
	_busy = false
	return actor if ok else null


func reset(id: StringName, pose: Transform3D = Transform3D.IDENTITY) -> bool:
	var actor: Drive3DVehicleActor = get_actor(id)
	if _busy or _pending or actor == null:
		return false
	_busy = true
	var ok: bool = actor._reset(pose, _tick, _paused)
	_busy = false
	return ok


func pause_actor(id: StringName, value: bool) -> bool:
	var actor: Drive3DVehicleActor = get_actor(id)
	if _busy or _pending or actor == null or (_paused and not value):
		return false
	_busy = true
	var ok: bool = actor._set_paused(value, _tick)
	_busy = false
	return ok


func transfer_controller(id: StringName, controller: Drive3DDriverController) -> bool:
	var actor: Drive3DVehicleActor = get_actor(id)
	if _busy or _pending or actor == null:
		return false
	_busy = true
	var ok: bool = actor._transfer(controller, _tick)
	_busy = false
	return ok


func despawn(id: StringName) -> bool:
	var actor: Drive3DVehicleActor = get_actor(id)
	if _busy or _pending or actor == null:
		return false
	_busy = true
	var ok: bool = actor._despawn(_tick)
	if ok:
		_actors.erase(id)
		_order.erase(id)
	_busy = false
	return ok


## Global pause is independent of per-actor pause. Does not advance tick.
func set_paused(value: bool) -> bool:
	if _busy or _pending:
		return false
	if _paused == value:
		return true
	_busy = true
	_paused = value
	for id: StringName in _order:
		var actor: Drive3DVehicleActor = get_actor(id)
		actor._last_completed_tick = -1
		if actor._controller != null:
			actor._controller.release_inputs()
		actor._backend.set_paused(value or actor.is_paused())
	_busy = false
	return true


func begin_tick() -> bool:
	if _busy or _pending or _paused:
		return false
	_busy = true
	_pending = true
	for id: StringName in _order:
		get_actor(id)._begin(_tick + 1)
	_busy = false
	return true


## False if no tick is pending OR a backend faulted; a pending tick is
## consumed even on fault. Other actors still finish, and tick advances once.
func finish_tick() -> bool:
	if _busy or not _pending:
		return false
	_busy = true
	var ok: bool = true
	for id: StringName in _order:
		if not get_actor(id)._finish(_tick + 1):
			ok = false
	_tick += 1
	_pending = false
	_busy = false
	return ok


## For synchronous backends (mock/assisted). Physical hosts use split phases.
func advance() -> bool:
	if not begin_tick():
		return false
	return finish_tick()


## Trusted track/rule adapter observation, only after the current tick.
## No lap/checkpoint ordering or crossing geometry is implemented here.
func publish_checkpoint(id: StringName, checkpoint_id: StringName, observed_tick: int) -> bool:
	var actor: Drive3DVehicleActor = get_actor(id)
	if _busy or _pending or _paused or actor == null or observed_tick != _tick:
		return false
	return actor._checkpoint(checkpoint_id, observed_tick)


## Explicit teardown (call before dropping the session).
func shutdown() -> bool:
	if _busy or _pending:
		return false
	var ids: Array[StringName] = _order.duplicate()
	for id: StringName in ids:
		despawn(id)
	return true
