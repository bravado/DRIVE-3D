extends RefCounted
## Original procedural low-poly chassis fixture. No imported artwork.

static func definition() -> Drive3DVehicleDefinition:
	var result := Drive3DVehicleDefinition.new()
	result.definition_id = &"lab_coupe"
	result.mass_kg = 1050.0
	result.center_of_mass_m = Vector3(0, -0.10, 0)
	result.chassis_size_m = Vector3(1.65, 0.45, 3.4)
	result.max_drive_torque_nm = 260.0
	result.max_brake_torque_nm = 4200.0
	result.handling.max_steering_rad = 0.48
	for i: int in range(4):
		var wheel := Drive3DWheelDefinition.new()
		wheel.wheel_id = [&"front_left", &"front_right", &"rear_left", &"rear_right"][i]
		wheel.mount_position_m = Vector3(-0.86 if i % 2 == 0 else 0.86, -0.20,
			-1.18 if i < 2 else 1.18)
		wheel.radius_m = 0.33
		wheel.width_m = 0.24
		wheel.suspension_travel_m = 0.26
		wheel.spring_rate_n_per_m = 32000.0
		wheel.damper_rate_ns_per_m = 3500.0
		wheel.steerable = i < 2
		wheel.driven = i >= 2
		result.wheels.append(wheel)
	return result


# Presentation-only dimensions: the eye is comfortably below the roof
# underside (0.60 m) and behind the instrument panel.
const COCKPIT_EYE_M := Vector3(-0.30, 0.46, 0.34)
const COCKPIT_AIM_M := Vector3(-0.30, 0.20, -8.0)
const HOOD_EYE_M := Vector3(0.0, 0.38, -1.20)
const HOOD_AIM_M := Vector3(0.0, 0.20, -9.0)

static func material(color: Color) -> StandardMaterial3D:
	var result := StandardMaterial3D.new()
	result.albedo_color = color
	result.roughness = 0.8
	return result


static func box(parent: Node3D, size: Vector3, position: Vector3, color: Color) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	node.mesh = mesh
	node.position = position
	node.material_override = material(color)
	parent.add_child(node)
	return node


static func visual(value: Drive3DVehicleDefinition) -> Node3D:
	var car := Node3D.new()
	box(car, value.chassis_size_m, Vector3.ZERO, Color("#e25c36"))
	# The exterior cabin is opaque in this procedural fixture. Hide just
	# those meshes in cockpit view, retaining the hood and interior dash.
	var cabin := Node3D.new()
	cabin.name = "ExteriorCabin"
	car.add_child(cabin)
	box(cabin, Vector3(1.32, 0.42, 1.55), Vector3(0, 0.40, 0.20), Color("#324c62"))
	box(cabin, Vector3(1.38, 0.10, 1.60), Vector3(0, 0.65, 0.20), Color("#e25c36"))
	var interior := Node3D.new()
	interior.name = "CockpitInterior"
	car.add_child(interior)
	# Low dashboard, instrument binnacle and steering rim are visible
	# below the driver's forward sightline. No opaque windshield.
	box(interior, Vector3(1.32, 0.12, 0.42), Vector3(0, 0.27, -0.44), Color("#263039"))
	box(interior, Vector3(0.34, 0.08, 0.20), Vector3(-0.30, 0.34, -0.43), Color("#17212b"))
	var steering := MeshInstance3D.new()
	var rim := TorusMesh.new()
	rim.inner_radius = 0.095
	rim.outer_radius = 0.125
	steering.mesh = rim
	steering.rotation.x = PI / 2.0
	steering.position = Vector3(-0.30, 0.28, -0.12)
	steering.material_override = material(Color("#161a20"))
	interior.add_child(steering)
	interior.visible = false
	box(car, Vector3(1.70, 0.12, 0.18), Vector3(0, -0.10, -1.72), Color("#263039"))
	box(car, Vector3(1.70, 0.12, 0.18), Vector3(0, -0.10, 1.72), Color("#263039"))
	for side: float in [-1.0, 1.0]:
		box(car, Vector3(0.36, 0.13, 0.05), Vector3(side * 0.56, 0.06, -1.73), Color("#fff0be"))
		box(car, Vector3(0.36, 0.13, 0.05), Vector3(side * 0.56, 0.06, 1.73), Color("#a91d25"))
	for wheel: Drive3DWheelDefinition in value.wheels:
		var pivot := Node3D.new()
		pivot.name = wheel.wheel_id
		car.add_child(pivot)
		var tire := MeshInstance3D.new()
		var mesh := CylinderMesh.new()
		mesh.top_radius = wheel.radius_m
		mesh.bottom_radius = wheel.radius_m
		mesh.height = wheel.width_m
		mesh.radial_segments = 12
		mesh.rings = 1
		tire.mesh = mesh
		tire.rotation.z = PI / 2.0
		tire.material_override = material(Color("#20252b"))
		pivot.add_child(tire)
		var hub := MeshInstance3D.new()
		var hub_mesh := CylinderMesh.new()
		hub_mesh.top_radius = wheel.radius_m * 0.57
		hub_mesh.bottom_radius = wheel.radius_m * 0.57
		hub_mesh.height = wheel.width_m + 0.012
		hub_mesh.radial_segments = 8
		hub_mesh.rings = 1
		hub.mesh = hub_mesh
		hub.rotation.z = PI / 2.0
		hub.material_override = material(Color("#aab8bd"))
		pivot.add_child(hub)
	return car


static func set_cockpit_view(car: Node3D, enabled: bool) -> void:
	(car.get_node("ExteriorCabin") as Node3D).visible = not enabled
	(car.get_node("CockpitInterior") as Node3D).visible = enabled


static func update_visual(car: Node3D, value: Drive3DVehicleDefinition, state: Drive3DVehicleState) -> void:
	car.global_transform = state.pose
	for i: int in range(value.wheels.size()):
		var wheel: Drive3DWheelDefinition = value.wheels[i]
		var entry: Drive3DWheelState = state.wheels[i]
		var pivot := car.get_node(NodePath(String(wheel.wheel_id))) as Node3D
		pivot.position = wheel.mount_position_m - Vector3.UP * (wheel.suspension_travel_m - entry.suspension_compression_m)
		pivot.rotation.y = -entry.steering_angle_rad
