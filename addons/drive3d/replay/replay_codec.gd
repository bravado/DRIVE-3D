class_name Drive3DReplayCodec
extends RefCounted
## Data-only schema 1. No object deserialization, paths, or resource loading.
const VERSION: int = 1
const MAX_BYTES: int = 16 * 1024 * 1024
const MAX_TICKS: int = 36000
const MAX_ACTORS: int = 8
const MAX_WHEELS: int = 16
const MAX_EVENTS: int = 256
const MAX_COUNTER: int = 2147483647

static func number(value: Variant, low: float = -1.0e9, high: float = 1.0e9) -> bool:
	return typeof(value) in [TYPE_FLOAT, TYPE_INT] and is_finite(float(value)) and float(value) >= low and float(value) <= high

static func integer(value: Variant, low: int = 0, high: int = MAX_COUNTER) -> bool:
	return number(value, low, high) and floor(float(value)) == float(value)

static func identifier(value: Variant, optional: bool = false) -> bool:
	return value is String and value.length() <= 128 and ((optional and value.is_empty()) or Drive3DContract.valid_id(StringName(value)))

static func keys(value: Variant, names: Array) -> bool:
	if not value is Dictionary or value.size() != names.size():
		return false
	for name: String in names:
		if not value.has(name):
			return false
	return true

static func vector(value: Vector3) -> Array:
	return [value.x, value.y, value.z]

static func valid_vector(value: Variant) -> bool:
	return value is Array and value.size() == 3 and number(value[0]) and number(value[1]) and number(value[2])

static func read_vector(value: Array) -> Vector3:
	return Vector3(float(value[0]), float(value[1]), float(value[2]))

static func pose(value: Transform3D) -> Array:
	return [vector(value.basis.x), vector(value.basis.y), vector(value.basis.z), vector(value.origin)]

static func valid_pose(value: Variant) -> bool:
	if not value is Array or value.size() != 4:
		return false
	for item: Variant in value:
		if not valid_vector(item):
			return false
	return Drive3DContract.valid_pose(read_pose(value))

static func read_pose(value: Array) -> Transform3D:
	return Transform3D(Basis(read_vector(value[0]), read_vector(value[1]), read_vector(value[2])), read_vector(value[3]))

static func command(value: Drive3DDrivingCommand) -> Array:
	return [value.throttle, value.brake, value.handbrake, value.steering, int(value.gear_request), int(value.assisted_request)]

static func valid_command(value: Variant) -> bool:
	return value is Array and value.size() == 6 and number(value[0], 0, 1) and number(value[1], 0, 1) and number(value[2], 0, 1) and number(value[3], -1, 1) and integer(value[4], 0, 5) and integer(value[5], 0, 4)

static func read_command(value: Array) -> Drive3DDrivingCommand:
	if not valid_command(value):
		return null
	var result := Drive3DDrivingCommand.new()
	result.throttle = float(value[0])
	result.brake = float(value[1])
	result.handbrake = float(value[2])
	result.steering = float(value[3])
	result.gear_request = int(value[4]) as Drive3DDrivingCommand.GearRequest
	result.assisted_request = int(value[5]) as Drive3DDrivingCommand.AssistedRequest
	return result

static func state(value: Drive3DVehicleState) -> Dictionary:
	var wheels: Array = []
	for wheel: Drive3DWheelState in value.wheels:
		wheels.append([String(wheel.wheel_id), wheel.grounded, vector(wheel.contact_position_m), vector(wheel.contact_normal), String(wheel.surface_id), wheel.angular_speed_rad_s, wheel.steering_angle_rad, wheel.longitudinal_slip, wheel.lateral_slip_rad, wheel.suspension_compression_m])
	return {"actor": String(value.actor_id), "tick": value.tick, "generation": value.generation, "pose": pose(value.pose), "linear": vector(value.linear_velocity_m_s), "angular": vector(value.angular_velocity_rad_s), "gear": value.gear, "rpm": value.engine_rpm, "grounded": value.grounded, "path": String(value.path_id), "distance": value.path_distance_m, "wheels": wheels}

static func read_state(value: Variant, definition: Drive3DVehicleDefinition, caps: Drive3DBackendCapabilities) -> Drive3DVehicleState:
	if definition == null or caps == null or not keys(value, ["actor", "tick", "generation", "pose", "linear", "angular", "gear", "rpm", "grounded", "path", "distance", "wheels"]):
		return null
	if not (identifier(value.actor) and integer(value.tick) and integer(value.generation) and valid_pose(value.pose) and valid_vector(value.linear) and valid_vector(value.angular) and integer(value.gear, -1, 64) and number(value.rpm, 0) and value.grounded is bool and identifier(value.path, true) and number(value.distance, 0)):
		return null
	if not value.wheels is Array or value.wheels.size() > MAX_WHEELS or value.wheels.size() != definition.wheels.size():
		return null
	var result := Drive3DVehicleState.new()
	result.actor_id = StringName(value.actor)
	result.tick = int(value.tick)
	result.generation = int(value.generation)
	result.pose = read_pose(value.pose)
	result.linear_velocity_m_s = read_vector(value.linear)
	result.angular_velocity_rad_s = read_vector(value.angular)
	result.gear = int(value.gear)
	result.engine_rpm = float(value.rpm)
	result.grounded = value.grounded
	result.path_id = StringName(value.path)
	result.path_distance_m = float(value.distance)
	for row: Variant in value.wheels:
		if not row is Array or row.size() != 10 or not (identifier(row[0]) and row[1] is bool and valid_vector(row[2]) and valid_vector(row[3]) and identifier(row[4], true)):
			return null
		for i: int in range(5, 10):
			if not number(row[i]):
				return null
		var wheel := Drive3DWheelState.new()
		wheel.wheel_id = StringName(row[0])
		wheel.grounded = row[1]
		wheel.contact_position_m = read_vector(row[2])
		wheel.contact_normal = read_vector(row[3])
		wheel.surface_id = StringName(row[4])
		wheel.angular_speed_rad_s = float(row[5])
		wheel.steering_angle_rad = float(row[6])
		wheel.longitudinal_slip = float(row[7])
		wheel.lateral_slip_rad = float(row[8])
		wheel.suspension_compression_m = float(row[9])
		result.wheels.append(wheel)
	return result if result.is_valid_for(definition, caps) else null

static func event(value: Drive3DVehicleEvent) -> Array:
	return [int(value.kind), String(value.actor_id), String(value.subject_id), value.tick, value.sequence, value.generation, vector(value.position_m), value.impulse_ns, String(value.previous_surface_id), String(value.surface_id)]

static func valid_event(value: Variant) -> bool:
	if not value is Array or value.size() != 10:
		return false
	if not (integer(value[0], 0, 11) and identifier(value[1]) and identifier(value[2], true) and integer(value[3]) and integer(value[4], 1) and integer(value[5]) and valid_vector(value[6]) and number(value[7], 0) and identifier(value[8], true) and identifier(value[9], true)):
		return false
	if int(value[0]) in [7, 10, 11] and value[2] == "":
		return false
	if int(value[0]) != 7 and (value[7] != 0 or read_vector(value[6]) != Vector3.ZERO):
		return false
	if int(value[0]) != 10 and (value[8] != "" or value[9] != ""):
		return false
	return true

static func read_event(value: Array) -> Drive3DVehicleEvent:
	if not valid_event(value):
		return null
	var result := Drive3DVehicleEvent.new()
	result.kind = int(value[0]) as Drive3DVehicleEvent.Kind
	result.actor_id = StringName(value[1])
	result.subject_id = StringName(value[2])
	result.tick = int(value[3])
	result.sequence = int(value[4])
	result.generation = int(value[5])
	result.position_m = read_vector(value[6])
	result.impulse_ns = float(value[7])
	result.previous_surface_id = StringName(value[8])
	result.surface_id = StringName(value[9])
	return result

static func capabilities(value: Variant) -> Drive3DBackendCapabilities:
	if not value is Array or value.size() != 2 or not integer(value[0], 0, 2) or not integer(value[1], 0, 255):
		return null
	var result := Drive3DBackendCapabilities.new()
	result.kind = int(value[0]) as Drive3DBackendCapabilities.Kind
	result.features = int(value[1])
	return result if result.is_valid() else null

static func engine() -> String:
	var info: Dictionary = Engine.get_version_info()
	return "%s/%s" % [info.get("string", ""), info.get("hash", "")]

## Hash trusted, explicit data descriptions, not resource paths or instance IDs.
static func signature(value: Variant) -> String:
	return JSON.stringify(value, "", true, true).sha256_text()

static func is_signature(value: Variant) -> bool:
	if not value is String or value.length() != 64:
		return false
	for i: int in range(64):
		if not value.substr(i, 1) in "0123456789abcdef":
			return false
	return true

## Bounds nested caller metadata and diagnostics. No objects or arbitrary variants.
static func scalar_map(value: Variant) -> bool:
	if not value is Dictionary or value.size() > 64:
		return false
	for key: Variant in value:
		if not identifier(key):
			return false
		var item: Variant = value[key]
		if not (item is bool or number(item) or identifier(item, true)):
			return false
	return true
