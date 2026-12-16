class_name Drive3DReplayCodec
extends RefCounted
## Data-only schemas 1 and 2. No object deserialization, paths, or resource loading.
const VERSION: int = 2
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
	var intents: Array = []
	for intent: Drive3DAssistedIntent in value.assisted_intents:
		intents.append(int(intent.kind))
	return [value.throttle, value.brake, value.handbrake, value.steering, int(value.gear_request), int(value.assisted_request), intents]

static func valid_command(value: Variant, version: int = VERSION) -> bool:
	if version not in [1, 2] or not value is Array or value.size() != (6 if version == 1 else 7):
		return false
	if not (number(value[0], 0, 1) and number(value[1], 0, 1) and number(value[2], 0, 1) and number(value[3], -1, 1) and integer(value[4], 0, 5) and integer(value[5], 0, 4)):
		return false
	if version == 2:
		if not value[6] is Array or value[6].size() > Drive3DDrivingCommand.MAX_ASSISTED_INTENTS:
			return false
		for intent: Variant in value[6]:
			if not integer(intent, 1, 9):
				return false
	return true

static func read_command(value: Array) -> Drive3DDrivingCommand:
	if not valid_command(value, 1 if value.size() == 6 else VERSION):
		return null
	var result := Drive3DDrivingCommand.new()
	result.throttle = float(value[0])
	result.brake = float(value[1])
	result.handbrake = float(value[2])
	result.steering = float(value[3])
	result.gear_request = int(value[4]) as Drive3DDrivingCommand.GearRequest
	result.assisted_request = int(value[5]) as Drive3DDrivingCommand.AssistedRequest
	if value.size() == 7:
		for intent: Variant in value[6]:
			result.assisted_intents.append(Drive3DAssistedIntent.new(int(intent) as Drive3DAssistedIntent.Kind))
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
	return [int(value.kind), String(value.actor_id), String(value.subject_id), value.tick, value.sequence, value.generation, vector(value.position_m), value.impulse_ns, String(value.previous_surface_id), String(value.surface_id), String(value.from_path_id), String(value.to_path_id), String(value.maneuver), String(value.indicator), value.indicator_since_tick, value.offset_s]

static func valid_event(value: Variant, version: int = VERSION) -> bool:
	if version not in [1, 2] or not value is Array or value.size() != (10 if version == 1 else 16):
		return false
	if not (integer(value[0], 0, 11 if version == 1 else 15) and identifier(value[1]) and identifier(value[2], true) and integer(value[3]) and integer(value[4], 1) and integer(value[5]) and valid_vector(value[6]) and number(value[7], 0) and identifier(value[8], true) and identifier(value[9], true)):
		return false
	if int(value[0]) in [7, 10, 11] and value[2] == "":
		return false
	if int(value[0]) != 7 and (value[7] != 0 or read_vector(value[6]) != Vector3.ZERO):
		return false
	if int(value[0]) != 10 and (value[8] != "" or value[9] != ""):
		return false
	if version == 2:
		if int(value[0]) < 12:
			return value[10] == "" and value[11] == "" and value[12] == "" and value[13] == "" and integer(value[14], -1, -1) and number(value[15], 0, 0)
		if not (identifier(value[2]) and identifier(value[10]) and identifier(value[11]) and value[12] in ["straight", "left", "right", "u_turn", "enter_roundabout", "continue_roundabout", "exit_roundabout", "lane_left", "lane_right", "indicator"] and value[13] in ["", "left", "right"] and integer(value[14], -1, int(value[3])) and number(value[15], 0, Drive3DContract.DELTA_SECONDS)):
			return false
		return (value[13] == "" and value[14] == -1) or (value[13] != "" and value[14] >= 0)
	return true

static func read_event(value: Array) -> Drive3DVehicleEvent:
	if not valid_event(value, 1 if value.size() == 10 else VERSION):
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
	if value.size() == 16:
		result.from_path_id = StringName(value[10])
		result.to_path_id = StringName(value[11])
		result.maneuver = StringName(value[12])
		result.indicator = StringName(value[13])
		result.indicator_since_tick = int(value[14])
		result.offset_s = float(value[15])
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

## JSON decodes numbers as floats. Compare data recursively without confusing
## a numeric value with a string/bool or accepting approximate state changes.
static func equal_data(a: Variant, b: Variant) -> bool:
	if typeof(a) in [TYPE_FLOAT, TYPE_INT] and typeof(b) in [TYPE_FLOAT, TYPE_INT]:
		return float(a) == float(b)
	if typeof(a) != typeof(b):
		return false
	if a is Array:
		if a.size() != b.size():
			return false
		for i: int in range(a.size()):
			if not equal_data(a[i], b[i]):
				return false
		return true
	if a is Dictionary:
		if a.size() != b.size():
			return false
		for key: Variant in a:
			if not b.has(key) or not equal_data(a[key], b[key]):
				return false
		return true
	return a == b

## Schema 2 stores fractional binary64 values exactly. Godot JSON's
## decimal parser is not guaranteed to recover identical binary bits.
## String values beginning with the reserved prefix are escaped; dictionary
## keys are unchanged. Integers in the bounded domain remain JSON numbers.
const WIRE_PREFIX: String = "~d3"

static func wire_data(value: Variant) -> Variant:
	if value is float and floor(value) != value:
		var bytes := PackedByteArray()
		bytes.resize(8)
		bytes.encode_double(0, value)
		return "~d3f:" + bytes.hex_encode()
	if value is String and value.begins_with(WIRE_PREFIX):
		return "~d3s:" + value
	if value is Array:
		var result: Array = []
		for item: Variant in value:
			result.append(wire_data(item))
		return result
	if value is Dictionary:
		var result: Dictionary = {}
		for key: Variant in value:
			result[key] = wire_data(value[key])
		return result
	return value

static func unwire_data(value: Variant, errors: Array) -> Variant:
	if value is String and value.begins_with(WIRE_PREFIX):
		if value.begins_with("~d3s:") and value.substr(5).begins_with(WIRE_PREFIX):
			return value.substr(5)
		if value.begins_with("~d3f:"):
			var hex: String = value.substr(5)
			if hex.length() == 16:
				var valid: bool = true
				for i: int in range(16):
					if not hex.substr(i, 1) in "0123456789abcdef":
						valid = false
				if valid:
					var bytes: PackedByteArray = hex.hex_decode()
					var decoded: float = bytes.decode_double(0)
					if is_finite(decoded) and floor(decoded) != decoded:
						return decoded
		errors.append("Invalid schema 2 numeric/string tag")
		return null
	if value is float and (not is_finite(value) or floor(value) != value):
		errors.append("Fractional schema 2 number must use lossless tag")
		return null
	if value is Array:
		var result: Array = []
		for item: Variant in value:
			result.append(unwire_data(item, errors))
			if not errors.is_empty():
				return null
		return result
	if value is Dictionary:
		var result: Dictionary = {}
		for key: Variant in value:
			result[key] = unwire_data(value[key], errors)
			if not errors.is_empty():
				return null
		return result
	return value

## Explicit trusted host operations at the boundary BEFORE each frame's tick.
## The fixed-roster logical verifier owns their application order.
static func valid_operation(row: Variant) -> bool:
	if not row is Array or row.is_empty() or not row[0] is String:
		return false
	match row[0]:
		"reset":
			return row.size() == 2 and identifier(row[1])
		"pause_actor":
			return row.size() == 3 and identifier(row[1]) and row[2] is bool
		"pause_clock":
			return row.size() == 2 and row[1] is bool
		"red_gate":
			return row.size() == 4 and identifier(row[1]) and identifier(row[2]) and row[3] is bool
	return false
