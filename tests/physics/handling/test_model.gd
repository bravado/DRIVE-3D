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
	var bad := Drive3DDrivetrainProfile.new()
	bad.wheel_inertia_kg_m2 = NAN
	ok = ok and not bad.is_valid()
	ok = ok and Drive3DDrivetrainProfile.arcade().is_valid() and Drive3DDrivetrainProfile.stunt().is_valid()
	if ok:
		print("DRIVE3D_TEST_OK")
	else:
		push_error("D3-05 drivetrain/tire numerical regression failed")
	quit(0 if ok else 1)
