extends SceneTree

const Car = preload("res://demos/driving_lab/lab_car.gd")

class Driver extends Drive3DDriverController:
	var calls: int = 0
	var throttle: float = 0.0
	var steer: float = 0.0
	func sample(_state: Drive3DVehicleState, _tick: int) -> Drive3DDrivingCommand:
		calls += 1
		var command := Drive3DDrivingCommand.new()
		command.throttle = throttle
		command.steering = steer
		return command
	func release_inputs() -> void:
		throttle = 0.0
		steer = 0.0

var _ok: bool = true
var _world := Node3D.new()
var _host := Drive3DPhysicsHost.new()
var _backend := Drive3DPhysicalDynamics.new()
var _other_backend := Drive3DPhysicalDynamics.new()
var _driver := Driver.new()
var _other_driver := Driver.new()
var _actor: Drive3DVehicleActor
var _other: Drive3DVehicleActor
var _prepared: int = 0
var _observed: int = 0
var _allow_fault: bool = false


func _initialize() -> void:
	call_deferred("_run")


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_ok = false
		print("D3-04 FAIL: ", message)


func _ground() -> void:
	var body := StaticBody3D.new()
	body.position.y = -0.5
	body.set_meta(&"drive3d_surface_id", &"asphalt")
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(45, 1, 60)
	shape.shape = box
	body.add_child(shape)
	_world.add_child(body)


func _known(id: StringName) -> bool:
	return id == &"asphalt"


func _boundary(_tick: int, step_ok: bool) -> void:
	if not _allow_fault:
		_expect(step_ok, "host finish failed")
	_observed += 1


func _on_prepared(tick: int) -> void:
	_prepared += 1
	_expect(_host.clock.is_tick_pending(), "prepare must leave pending tick")
	_expect(_host.clock.tick() == tick - 1, "clock committed prematurely")
	_expect(not _host.clock.begin_tick(), "double begin accepted")
	_expect(not _host.clock.reset(&"one"), "pending reset accepted")
	if _actor != null and _actor.is_active() and not _actor.is_paused():
		_expect(_actor.get_state().tick == tick - 1, "actor changed before engine step")
	if _other != null and _other.is_active() and not _other.is_paused():
		_expect(_other.get_state().tick == tick - 1, "second actor changed before engine step")


func _wait(count: int) -> void:
	for i: int in range(count):
		await _host.tick_boundary


func _run() -> void:
	root.add_child(_world)
	_ground()
	_world.add_child(_host)
	_host.tick_boundary.connect(_boundary)
	_host.tick_prepared.connect(_on_prepared)
	_backend.host = _host
	_backend.surface_exists = _known
	_other_backend.host = _host
	_other_backend.surface_exists = _known
	var definition: Drive3DVehicleDefinition = Car.definition()
	var start := Transform3D(Basis.IDENTITY, Vector3(-4, 1.2, 0))
	var other_start := Transform3D(Basis.IDENTITY, Vector3(4, 0.9, 0))
	_actor = _host.clock.spawn(&"one", definition, _backend, _driver, start)
	_other = _host.clock.spawn(&"two", definition, _other_backend, _other_driver, other_start)
	if _actor == null or _other == null:
		_host.shutdown()
		push_error("Physical actor spawn failed")
		quit(1)
		return
	await _wait(2)
	_expect(_host.clock.tick() == 1, "first tick must commit after one engine step")
	_expect(_actor.get_state().pose.origin.y < start.origin.y, "no gravity motion between phases")
	_expect(_actor.get_state().linear_velocity_m_s.y < 0.0, "missing integrated velocity")
	_expect(_backend.completed_integrations() == 1 and _driver.calls == 1, "first tick integrated or sampled more than once")
	await _wait(179)
	var state: Drive3DVehicleState = _actor.get_state()
	var other_state: Drive3DVehicleState = _other.get_state()
	var expected_compression: float = definition.mass_kg * 9.8 / (4.0 * 32000.0)
	var expected_height: float = 0.20 + 0.33 + 0.26 - expected_compression
	_expect(state.tick == 180 and other_state.tick == 180, "both actors must advance exactly 180 ticks")
	_expect(_prepared == 180 and _driver.calls == 180 and _other_driver.calls == 180, "one sample per actor/tick")
	_expect(_backend.completed_integrations() == 180 and _other_backend.completed_integrations() == 180, "one engine integration per active actor/tick")
	_expect(state.grounded and other_state.grounded, "resting vehicles not grounded")
	_expect(absf(state.pose.origin.y - expected_height) < 0.055, "resting height outside tolerance")
	_expect(state.speed_m_s() < 0.12 and other_state.speed_m_s() < 0.12, "suspension did not settle")
	var sum_load: float = 0.0
	for wheel: Drive3DWheelState in state.wheels:
		_expect(wheel.grounded and wheel.surface_id == &"asphalt", "missing rest contact or resolved surface")
		_expect(absf(wheel.suspension_compression_m - expected_compression) < 0.035, "compression outside tolerance")
	for sample: Dictionary in _backend.force_samples():
		var force: Vector3 = sample["suspension_force_n"]
		sum_load += force.length()
		_expect(force.is_finite() and force.y >= 0.0, "invalid rest force")
	_expect(absf(sum_load - definition.mass_kg * 9.8) < definition.mass_kg * 9.8 * 0.18, "support load outside 18% of weight")
	print("D3-04 REST tick=%d height=%.5f speed=%.5f load=%.2f expected_height=%.5f" % [
		state.tick, state.pose.origin.y, state.speed_m_s(), sum_load, expected_height])
	_expect(absf(other_state.pose.origin.x - 4.0) < 0.2, "other actor moved horizontally")
	_driver.throttle = 1.0
	_driver.steer = 0.25
	await _wait(60)
	state = _actor.get_state()
	_expect(state.pose.origin.z < -0.5 and state.speed_m_s() > 0.5, "provisional propulsion did not move chassis")
	_expect(state.pose.origin.x > -4.0, "positive steering did not turn right")
	_expect(absf(_other.get_state().pose.origin.z) < 0.15, "input leaked to other actor")
	_expect(_host.clock.pause_actor(&"one", true), "pause rejected")
	var paused_state: Drive3DVehicleState = _actor.get_state()
	var paused_count: int = _backend.completed_integrations()
	var paused_calls: int = _driver.calls
	await _wait(20)
	_expect(_actor.get_state().pose == paused_state.pose and _actor.get_state().tick == paused_state.tick, "paused actor changed")
	_expect(_backend.completed_integrations() == paused_count and _driver.calls == paused_calls, "paused actor advanced")
	_expect(_other.get_state().tick == _host.clock.tick(), "per-actor pause stalled other actor")
	_expect(_host.clock.set_paused(true), "global pause rejected")
	var global_tick: int = _host.clock.tick()
	await _wait(10)
	_expect(_host.clock.tick() == global_tick and not _host.clock.is_tick_pending(), "global pause advanced clock")
	_expect(_host.clock.set_paused(false), "global resume rejected")
	_expect(_host.clock.pause_actor(&"one", false), "actor resume rejected")
	await _wait(1)
	_expect(_backend.completed_integrations() == paused_count + 1 and _driver.calls == paused_calls + 1, "resume failed")
	# Airborne reset clears wheel state and all pending force samples.
	var air := Transform3D(Basis.IDENTITY, Vector3(-4, 4, 0))
	var generation: int = _actor.get_state().generation
	_expect(_host.clock.reset(&"one", air), "air reset rejected")
	_expect(_actor.get_state().generation == generation + 1 and _actor.get_state().speed_m_s() == 0.0, "reset did not clear state")
	_expect(_backend.force_samples().is_empty(), "reset retained force samples")
	_driver.throttle = 1.0
	await _wait(4)
	state = _actor.get_state()
	_expect(not state.grounded and state.pose.origin.y < 4.0, "airborne body did not fall")
	_expect(absf(state.linear_velocity_m_s.z) < 0.001, "airborne traction")
	for sample: Dictionary in _backend.force_samples():
		_expect(not sample["grounded"] and sample["suspension_force_n"] == Vector3.ZERO
			and sample["tangent_force_n"] == Vector3.ZERO, "airborne force")
	await _wait(100)
	_expect(_actor.get_state().grounded, "vehicle failed to land")
	var landed: bool = false
	for event: Drive3DVehicleEvent in _actor.drain_events():
		landed = landed or event.kind == Drive3DVehicleEvent.Kind.LANDED
	_expect(landed, "missing landed event")
	_expect(_host.clock.despawn(&"two") and not _other.is_active(), "despawn failed")
	# Deliberately misuse the synchronous path at a safe boundary. Backend
	# must reject it (no engine integration) and require reset + resume.
	_allow_fault = true
	var before_fault: Drive3DVehicleState = _actor.get_state()
	var integration_before: int = _backend.completed_integrations()
	_expect(not _host.clock.advance(), "physical clock.advance unexpectedly succeeded")
	_expect(_actor.is_faulted() and _actor.is_paused(), "phase violation did not fault actor")
	_expect(_actor.get_state().pose == before_fault.pose and _backend.completed_integrations() == integration_before,
		"phase violation published or integrated motion")
	_expect(not _host.clock.pause_actor(&"one", false), "fault resume without reset accepted")
	_expect(_host.clock.reset(&"one", start) and _host.clock.pause_actor(&"one", false), "fault recovery rejected")
	_allow_fault = false
	# Reset publishes the current clock tick (including the consumed fault).
	await _wait(2)
	_expect(not _actor.is_faulted() and _backend.completed_integrations() == integration_before + 2, "recovered backend did not integrate")
	_expect(_host.shutdown(), "shutdown rejected at boundary")
	_expect(not _actor.is_active(), "shutdown left active actor")
	if _ok:
		print("DRIVE3D_TEST_OK")
	else:
		push_error("Physical chassis lifecycle regression failed")
	quit(0 if _ok else 1)
