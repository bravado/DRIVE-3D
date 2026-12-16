extends SceneTree
const Fixture = preload("res://tests/assisted/fixture.gd")

var _ok: bool = true

func _initialize() -> void:
	call_deferred("_run")

func _check(value: bool, message: String) -> void:
	if not value:
		_ok = false
		push_error(message)

func _run() -> void:
	var model := Drive3DVehicleModels.preset(Drive3DVehicleModels.Model.CITY)
	var view := Drive3DVehiclePresentation.new()
	view.audio.muted = true
	_check(view.configure(model), "configure city view")
	root.add_child(view)
	var graph := Drive3DTrackGraph.new()
	Fixture.line(graph, &"road", Vector3.ZERO, Vector3(0,0,-100))
	var traffic := Drive3DLogicalTraffic.new()
	var backend: Drive3DAssistedDynamics = Fixture.backend(graph, &"road", 0.0, traffic)
	var clock := Drive3DSimulationClock.new()
	var input := Drive3DInputController.new()
	var actor: Drive3DVehicleActor = clock.spawn(&"city", model.vehicle, backend, input, backend.spawn_pose())
	if actor == null:
		push_error("assisted presentation actor failed spawn")
		quit(1)
		return
	var actors: Array[Drive3DVehicleActor] = [actor]
	_check(view.present(actor.get_state(),actor.get_capabilities(),null,actor.drain_events()),"initial snapshot")
	# Arm at tick 25: absolute tick and event-relative phase differ.
	for i: int in range(24):
		_check(Fixture.tick(clock,traffic,actors),"advance before signal")
		_check(view.present(actor.get_state(),actor.get_capabilities(),null,actor.drain_events()),"present before signal")
	input.request_assisted_intent(Drive3DAssistedIntent.Kind.INDICATOR_LEFT)
	for i: int in range(61):
		_check(Fixture.tick(clock,traffic,actors),"advance signal")
		var state: Drive3DVehicleState = actor.get_state()
		var events: Array[Drive3DVehicleEvent] = actor.drain_events()
		_check(view.present(state,actor.get_capabilities(),null,events),"present committed signal")
		var expected: bool = (state.tick - 25) % 60 < 30
		_check(view._indicator_lamps[0].emission_enabled == expected,"left phase tick=%d" % state.tick)
		_check(not view._indicator_lamps[1].emission_enabled,"right lamp stays off")
		_check(view.present(state,actor.get_capabilities(),null,events),"duplicate snapshot")
		_check(view._indicator_lamps[0].emission_enabled == expected,"duplicate preserves phase")
	input.request_assisted_intent(Drive3DAssistedIntent.Kind.CANCEL)
	_check(Fixture.tick(clock,traffic,actors),"cancel tick")
	_check(view.present(actor.get_state(),actor.get_capabilities(),null,actor.drain_events()),"present cancel")
	_check(not view._indicator_lamps[0].emission_enabled and not view._indicator_lamps[1].emission_enabled,"cancel lamps off")
	_check(clock.shutdown(),"logical shutdown")
	view.queue_free()
	await process_frame
	if _ok:
		print("DRIVE3D_TEST_OK")
	quit(0 if _ok else 1)
