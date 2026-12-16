class_name Drive3DVehicleModels
extends RefCounted
## Original 1990s-inspired procedural assets. No copied game geometry.
enum Model { CITY, STOCK, COUPE }

static func box_mesh(size: Vector3) -> BoxMesh:
	var mesh := BoxMesh.new()
	mesh.size = size
	return mesh

## Closed faceted hull: lower and upper rectangular sections, independently sized.
static func hull(bottom: Vector2, top: Vector2, height: float, top_offset: float = 0.0) -> ArrayMesh:
	var v: Array[Vector3] = [
		Vector3(-bottom.x/2, -height/2, -bottom.y/2), Vector3(bottom.x/2, -height/2, -bottom.y/2),
		Vector3(bottom.x/2, -height/2, bottom.y/2), Vector3(-bottom.x/2, -height/2, bottom.y/2),
		Vector3(-top.x/2, height/2, -top.y/2 + top_offset), Vector3(top.x/2, height/2, -top.y/2 + top_offset),
		Vector3(top.x/2, height/2, top.y/2 + top_offset), Vector3(-top.x/2, height/2, top.y/2 + top_offset)]
	# Godot front faces are clockwise; calculate explicit outward normals.
	var faces: Array[Vector4i] = [Vector4i(0,1,2,3), Vector4i(4,7,6,5),
		Vector4i(0,4,5,1), Vector4i(1,5,6,2), Vector4i(2,6,7,3), Vector4i(3,7,4,0)]
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for face: Vector4i in faces:
		var normal: Vector3 = (v[face.z] - v[face.x]).cross(v[face.y] - v[face.x]).normalized()
		for i: int in [face.x, face.y, face.z, face.x, face.z, face.w]:
			tool.set_normal(normal)
			tool.add_vertex(v[i])
	return tool.commit()

static func preset(model: Model) -> Drive3DPresentationDefinition:
	var result := Drive3DPresentationDefinition.new()
	var d := Drive3DVehicleDefinition.new()
	result.vehicle = d
	result.drivetrain = Drive3DDrivetrainProfile.arcade()
	d.center_of_mass_m = Vector3(0, -0.10, 0)
	d.max_brake_torque_nm = 4200.0
	d.handling.max_steering_rad = 0.48
	d.handling.tire_grip = 1.15
	d.handling.traction_assist = 0.5
	d.handling.brake_assist = 0.65
	var radius: float = 0.33
	var width: float = 0.24
	var travel: float = 0.26
	var wheelbase: float = 2.36
	var cabin_height: float = 0.42
	var cabin_length: float = 1.55
	var cabin_z: float = 0.20
	match model:
		Model.CITY:
			d.definition_id = &"city_hatch"
			d.mass_kg = 960.0
			d.chassis_size_m = Vector3(1.56, 0.46, 3.25)
			d.max_drive_torque_nm = 150.0
			result.paint = Color("#40a99a")
			result.drivetrain.layout = Drive3DDrivetrainProfile.DriveLayout.FRONT
			radius = 0.30
			width = 0.19
			wheelbase = 2.18
			cabin_height = 0.58
			cabin_length = 1.87
			cabin_z = 0.23
		Model.STOCK:
			d.definition_id = &"arcade_stock"
			d.mass_kg = 1380.0
			d.chassis_size_m = Vector3(1.94, 0.46, 4.35)
			d.max_drive_torque_nm = 420.0
			result.paint = Color("#ebad37")
			result.stripe = true
			result.spoiler = true
			result.drivetrain.layout = Drive3DDrivetrainProfile.DriveLayout.REAR
			width = 0.31
			radius = 0.36
			wheelbase = 2.78
			cabin_height = 0.43
			cabin_length = 1.68
			cabin_z = 0.30
		_:
			d.definition_id = &"stunt_coupe"
			d.mass_kg = 1050.0
			d.chassis_size_m = Vector3(1.75, 0.38, 3.85)
			d.max_drive_torque_nm = 280.0
			result.paint = Color("#d84b49")
			result.drivetrain = Drive3DDrivetrainProfile.stunt()
			result.drivetrain.layout = Drive3DDrivetrainProfile.DriveLayout.REAR
			width = 0.27
			wheelbase = 2.48
			cabin_height = 0.38
			cabin_length = 1.60
			cabin_z = 0.26
	for i: int in range(4):
		var w := Drive3DWheelDefinition.new()
		w.wheel_id = [&"front_left", &"front_right", &"rear_left", &"rear_right"][i]
		w.mount_position_m = Vector3((d.chassis_size_m.x/2 + 0.035) * (-1 if i % 2 == 0 else 1),
			-0.20, wheelbase/2 * (-1 if i < 2 else 1))
		w.radius_m = radius
		w.width_m = width
		w.suspension_travel_m = travel
		w.spring_rate_n_per_m = d.mass_kg * 30.0
		w.damper_rate_ns_per_m = d.mass_kg * 3.3
		w.steerable = i < 2
		w.driven = i < 2 if model == Model.CITY else i >= 2
		d.wheels.append(w)
	var s: Vector3 = d.chassis_size_m
	result.chassis_mesh = hull(Vector2(s.x * 0.97, s.z * 0.98), Vector2(s.x, s.z * (0.88 if model == Model.COUPE else 0.96)), s.y)
	var cabin_width: float = s.x * 0.80
	var cabin_top_length: float = cabin_length * (0.89 if model == Model.CITY else 0.65)
	result.cabin_mesh = hull(Vector2(cabin_width, cabin_length), Vector2(cabin_width * 0.90, cabin_top_length), cabin_height, 0.09)
	result.cabin_position_m = Vector3(0, s.y/2 + cabin_height/2, cabin_z)
	result.roof_mesh = box_mesh(Vector3(cabin_width * 0.91, 0.055, cabin_top_length + 0.03))
	result.roof_position_m = Vector3(0, s.y/2 + cabin_height + 0.025, cabin_z + 0.09)
	result.cockpit_eye_m = Vector3(-s.x * 0.18, s.y/2 + cabin_height * 0.65, cabin_z + 0.22)
	result.cockpit_aim_m = Vector3(result.cockpit_eye_m.x, s.y/2, -8.0)
	result.dashboard_position_m = Vector3(0, s.y/2 + 0.045, cabin_z - cabin_length * 0.42)
	result.steering_position_m = Vector3(result.cockpit_eye_m.x, s.y/2 + 0.07, result.dashboard_position_m.z + 0.23)
	result.hood_eye_m = Vector3(0, s.y/2 + 0.16, -s.z * 0.35)
	result.hood_aim_m = Vector3(0, s.y/2, -9.0)
	result.front_lamp_m = Vector3(s.x * 0.33, -0.02, -s.z * 0.49 - 0.025)
	result.rear_lamp_m = Vector3(s.x * 0.33, -0.02, s.z * 0.49 + 0.025)
	result.engine_socket_m = Vector3(0, 0.0, -s.z * 0.30)
	result.exhaust_socket_m = Vector3(s.x * 0.29, -s.y * 0.35, s.z/2)
	# Simulation uses the authored chassis box by default. No visual collider.
	return result
