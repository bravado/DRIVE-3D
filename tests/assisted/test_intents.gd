extends SceneTree
const ContractFixture = preload("res://tests/contracts/fixture.gd")
const Intent = preload("res://addons/drive3d/core/assisted_intent.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var command := Drive3DDrivingCommand.new()
	command.assisted_request = Drive3DDrivingCommand.AssistedRequest.LEFT
	var legacy: Array[Drive3DAssistedIntent] = command.effective_assisted_intents()
	var ok: bool = legacy.size() == 1 and legacy[0].kind == Intent.Kind.TURN_LEFT
	command.assisted_intents = [Intent.new(Intent.Kind.INDICATOR_RIGHT), Intent.new(Intent.Kind.CANCEL)]
	command.throttle = 2.0
	var detached: Drive3DDrivingCommand = command.normalized()
	ok = ok and detached.is_valid() and detached.throttle == 1.0
	ok = ok and detached.effective_assisted_intents().size() == 2
	command.assisted_intents[0].kind = Intent.Kind.TURN_LEFT
	command.assisted_intents.clear()
	ok = ok and detached.assisted_intents[0].kind == Intent.Kind.INDICATOR_RIGHT
	var copy: Array[Drive3DAssistedIntent] = detached.effective_assisted_intents()
	copy[0].kind = Intent.Kind.TURN_RIGHT
	ok = ok and detached.assisted_intents[0].kind == Intent.Kind.INDICATOR_RIGHT
	command.assisted_intents.append(null)
	ok = ok and not command.is_valid() and command.normalized().throttle == 0.0
	command.assisted_intents.clear()
	for i: int in range(65):
		command.assisted_intents.append(Intent.new(Intent.Kind.CANCEL))
	ok = ok and command.normalized().assisted_intents.is_empty() and command.normalized().assisted_request == Drive3DDrivingCommand.AssistedRequest.NONE
	var controller := Drive3DInputController.new()
	controller.request_gear(Drive3DDrivingCommand.GearRequest.SHIFT_DOWN)
	controller.request_assisted_intent(Intent.Kind.TURN_RIGHT)
	controller.request_assisted_intent(Intent.Kind.INDICATOR_LEFT)
	controller.request_assisted_intent(Intent.Kind.CANCEL)
	var sampled: Drive3DDrivingCommand = controller.sample(Drive3DVehicleState.new(), 1)
	ok = ok and sampled.gear_request == Drive3DDrivingCommand.GearRequest.SHIFT_DOWN and sampled.assisted_intents.size() == 3
	ok = ok and sampled.assisted_intents[0].kind == Intent.Kind.TURN_RIGHT and sampled.assisted_intents[2].kind == Intent.Kind.CANCEL
	ok = ok and controller.sample(Drive3DVehicleState.new(), 2).assisted_intents.is_empty()
	controller.request_assisted_intent(Intent.Kind.LANE_LEFT)
	controller.release_inputs()
	ok = ok and controller.sample(Drive3DVehicleState.new(), 3).assisted_intents.is_empty()
	# Both command representations must be stripped before physical dispatch.
	var clock := Drive3DSimulationClock.new()
	var physical := ContractFixture.OtherBackend.new()
	physical.physical = true
	var driver := ContractFixture.Driver.new()
	var actor: Drive3DVehicleActor = clock.spawn(&"physical", ContractFixture.definition(), physical, driver)
	if actor == null:
		push_error("Physical filtering fixture failed to spawn")
		quit(1)
		return
	driver.command = sampled
	driver.command.assisted_request = Drive3DDrivingCommand.AssistedRequest.RIGHT
	ok = clock.advance() and ok
	ok = ok and physical.seen.assisted_intents.is_empty() and physical.seen.assisted_request == Drive3DDrivingCommand.AssistedRequest.NONE
	ok = ok and physical.seen.gear_request == Drive3DDrivingCommand.GearRequest.SHIFT_DOWN
	ok = clock.shutdown() and ok
	if ok:
		print("DRIVE3D_TEST_OK")
	else:
		push_error("Ordered command normalization, queue or physical isolation failed")
	quit(0 if ok else 1)
