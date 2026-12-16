class_name Drive3DPresentationDefinition
extends Resource
## Definition only. Meshes are immutable; material state belongs to each view.
@export var vehicle: Drive3DVehicleDefinition
@export var drivetrain: Drive3DDrivetrainProfile
@export var chassis_mesh: Mesh
## Optional custom wheel mesh, axle along local +X, sized to the wheel definition.
@export var wheel_mesh: Mesh
@export var paint: Color = Color("#db6040")
@export var trim: Color = Color("#263039")
@export var glass: Color = Color("#344f63")
@export var cabin_mesh: Mesh
@export var cabin_position_m: Vector3
@export var roof_mesh: Mesh
@export var roof_position_m: Vector3
@export var spoiler: bool = false
@export var stripe: bool = false
@export var cockpit_eye_m: Vector3 = Vector3(-0.30, 0.46, 0.34)
@export var cockpit_aim_m: Vector3 = Vector3(-0.30, 0.20, -8)
@export var hood_eye_m: Vector3 = Vector3(0, 0.38, -1.2)
@export var hood_aim_m: Vector3 = Vector3(0, 0.20, -9)
@export var dashboard_position_m: Vector3 = Vector3(0, 0.27, -0.44)
@export var steering_position_m: Vector3 = Vector3(-0.30, 0.28, -0.12)
@export var engine_socket_m: Vector3 = Vector3(0, 0.05, -1)
@export var exhaust_socket_m: Vector3 = Vector3(0.5, -0.1, 1.5)
## Paired lamp centers; positive X is mirrored for the other side.
@export var front_lamp_m: Vector3 = Vector3(0.56, 0.06, -1.73)
@export var rear_lamp_m: Vector3 = Vector3(0.56, 0.06, 1.73)
## Surface ID -> explicitly authored effect tag (asphalt/gravel/dirt/grass/sand/low_grip).
## Unknown IDs never imply a particular material.
@export var surface_tags: Dictionary = {}

func validation_errors() -> PackedStringArray:
	var errors := PackedStringArray()
	if vehicle == null:
		errors.append("vehicle required")
	else:
		errors.append_array(vehicle.validation_errors())
	if drivetrain == null or not drivetrain.is_valid():
		errors.append("valid drivetrain required")
	if chassis_mesh == null or cabin_mesh == null or roof_mesh == null:
		errors.append("chassis, cabin and roof meshes required")
	for p: Vector3 in [cabin_position_m, roof_position_m, cockpit_eye_m, cockpit_aim_m,
		hood_eye_m, hood_aim_m, dashboard_position_m, steering_position_m,
		engine_socket_m, exhaust_socket_m, front_lamp_m, rear_lamp_m]:
		if not p.is_finite() or p.length() > 100.0:
			errors.append("invalid socket")
	if cockpit_eye_m.distance_squared_to(cockpit_aim_m) < 0.001 or hood_eye_m.distance_squared_to(hood_aim_m) < 0.001:
		errors.append("camera aim must differ from eye")
	for c: Color in [paint, trim, glass]:
		if not Vector4(c.r, c.g, c.b, c.a).is_finite():
			errors.append("invalid color")
	if surface_tags.size() > 256:
		errors.append("too many surface tags")
	for key: Variant in surface_tags:
		if not (key is String or key is StringName) or not Drive3DContract.valid_id(StringName(key)):
			errors.append("invalid surface ID")
		if not surface_tags[key] in [&"asphalt", &"gravel", &"dirt", &"grass", &"sand", &"low_grip"]:
			errors.append("unknown surface effect tag")
	return errors

func snapshot() -> Drive3DPresentationDefinition:
	var result := duplicate(false) as Drive3DPresentationDefinition
	result.vehicle = vehicle.snapshot()
	result.drivetrain = drivetrain.duplicate(true) as Drive3DDrivetrainProfile
	result.surface_tags = surface_tags.duplicate(true)
	return result

func camera_profile(mode: Drive3DCameraProfile.Mode) -> Drive3DCameraProfile:
	var result := Drive3DCameraProfile.preset(mode)
	if mode == Drive3DCameraProfile.Mode.COCKPIT:
		result.mount_m = cockpit_eye_m
		result.aim_m = cockpit_aim_m
		result.base_fov_deg = 75.0
	elif mode == Drive3DCameraProfile.Mode.HOOD:
		result.mount_m = hood_eye_m
		result.aim_m = hood_aim_m
	return result
