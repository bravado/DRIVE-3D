extends SceneTree

const Car = preload("res://demos/driving_lab/lab_car.gd")

func _initialize() -> void:
	var ok: bool = true
	var definition: Drive3DVehicleDefinition = Car.definition()
	var model := Drive3DDrivetrain.new()
	model.profile = Drive3DDrivetrainProfile.arcade()
	model.reset(definition)
	var command := Drive3DDrivingCommand.new()
	command.steering = 1.0
	ok = ok and model.steering(definition, definition.wheels[0], command, 40.0) < model.steering(definition, definition.wheels[0], command, 0.0)
	for layout: int in range(1, 4):
		model.profile.layout = layout as Drive3DDrivetrainProfile.DriveLayout
		model.reset(definition)
		ok = ok and model.driven(definition.wheels[0]) == (layout != 2)
		ok = ok and model.driven(definition.wheels[2]) == (layout != 1)
	model.omega.fill(100.0)
	model.prepare(definition, command, 30.0, 1.0 / 60.0)
	ok = ok and model.gear == 2
	var result: Dictionary = Drive3DTireModel.solve(model.profile, 0.33, 100.0, 300.0, 0.0, Vector2(10, 10), 2500.0, 0.8, 0.015, 1.0, 1.0 / 60.0)
	var force: Vector2 = result["force"]
	ok = ok and force.is_finite() and force.length() <= 2000.01 and force.y < 0.0
	var omega: float = 100.0
	var initial_slip: float = absf(Drive3DTireModel.slip(omega, 0.33, 10, 0).x)
	for i: int in range(120):
		result = Drive3DTireModel.solve(model.profile, 0.33, omega, 0.0, 0.0, Vector2(10, 0), 2500, 1.0, 0.0, 1.0, 1.0 / 60.0)
		omega = result["omega"]
	ok = ok and absf(Drive3DTireModel.slip(omega, 0.33, 10, 0).x) < initial_slip * 0.1
	# Passive drag is zero at idle, grows with RPM, and varies by
	# handling preset independently of transmission selection.
	var arcade := Drive3DDrivetrainProfile.arcade()
	var stunt := Drive3DDrivetrainProfile.stunt()
	ok = ok and arcade.engine_braking_factor(arcade.idle_rpm) == 0.0
	ok = ok and arcade.engine_braking_factor(3000.0) < arcade.engine_braking_factor(6000.0)
	ok = ok and stunt.engine_braking_factor(6000.0) > arcade.engine_braking_factor(6000.0)
	stunt.automatic = true
	ok = ok and stunt.engine_braking_factor(6000.0) > arcade.engine_braking_factor(6000.0)
	stunt.engine_braking_strength = NAN
	ok = ok and not stunt.is_valid()
	# Directional controls are opt-in and do not mutate raw commands.
	model.profile = Drive3DDrivetrainProfile.new()
	model.profile.automatic = false
	model.reset(definition)
	command = Drive3DDrivingCommand.new()
	command.gear_request = Drive3DDrivingCommand.GearRequest.SHIFT_DOWN
	model.prepare(definition, command, 5.0, 1.0 / 60.0)
	ok = ok and model.gear == 1 and model.direction_blocked
	model.prepare(definition, command, 0.0, 1.0 / 60.0)
	ok = ok and model.gear == -1
	command.gear_request = Drive3DDrivingCommand.GearRequest.NONE
	command.brake = 0.5
	model.prepare(definition, command, 0.0, 1.0 / 60.0)
	ok = ok and model.effective_brake == 0.5 and model.effective_throttle == 0.0
	model.profile.brake_to_reverse = true
	model.prepare(definition, command, 0.0, 1.0 / 60.0)
	ok = ok and model.effective_throttle == 0.5 and model.effective_brake == 0.0 and command.brake == 0.5 and command.throttle == 0.0
	var bad := Drive3DDrivetrainProfile.new()
	bad.wheel_inertia_kg_m2 = NAN
	ok = ok and not bad.is_valid()
	ok = ok and Drive3DDrivetrainProfile.arcade().is_valid() and Drive3DDrivetrainProfile.stunt().is_valid()
	if ok:
		print("DRIVE3D_TEST_OK")
	else:
		push_error("D3-05 drivetrain/tire numerical regression failed")
	quit(0 if ok else 1)
