class_name Drive3DPhysicsHost
extends Node3D
## Sole engine-phase owner of this clock. Never call clock.advance().
## PhysicsServer steps AFTER _physics_process and synchronizes before the next.
## Lifecycle requests belong in tick_boundary (including while globally paused).

signal tick_boundary(tick: int, previous_step_ok: bool)
signal tick_prepared(tick: int)

var clock := Drive3DSimulationClock.new()
var _preparing: bool = false
var _finishing: bool = false
var _begin_frame: int = -1
var _stopped: bool = false


func is_preparing(tick: int) -> bool:
	return _preparing and clock.is_tick_pending() and tick == clock.tick() + 1


func is_finishing() -> bool:
	return _finishing and clock.is_tick_pending()


func _physics_process(delta: float) -> void:
	if _stopped:
		return
	var frame: int = Engine.get_physics_frames()
	var ok: bool = true
	if clock.is_tick_pending():
		_finishing = frame == _begin_frame + 1
		ok = clock.finish_tick()
		_finishing = false
	# The only mutation window between committed and next pending ticks.
	tick_boundary.emit(clock.tick(), ok)
	if _stopped:
		return
	if (Engine.physics_ticks_per_second != Drive3DContract.TICKS_PER_SECOND
			or not is_equal_approx(delta, Drive3DContract.DELTA_SECONDS)
			or not is_equal_approx(Engine.time_scale, 1.0)):
		clock.set_paused(true)
		return
	if clock.is_paused():
		return
	_begin_frame = frame
	_preparing = true
	var began: bool = clock.begin_tick()
	_preparing = false
	if began:
		tick_prepared.emit(clock.tick() + 1)


## Call at a boundary; no further integration or clock ticks after success.
func shutdown() -> bool:
	if not clock.shutdown():
		return false
	_stopped = true
	set_physics_process(false)
	return true


func _exit_tree() -> void:
	# During scene teardown a pending step cannot be published as proven.
	# Consume/fault it, release leases and disable all bodies.
	if clock.is_tick_pending():
		clock.finish_tick()
	clock.shutdown()
	_stopped = true
