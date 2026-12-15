class_name Drive3DDrivetrain
extends RefCounted
## Per-lease numerical state. No scene, body, input or clock access.
var profile: Drive3DDrivetrainProfile
var omega: PackedFloat64Array = PackedFloat64Array()
var gear: int = 1
var rpm: float = 0.0
var _shift_ticks: int = 0
var _shaft_rpm: float = 0.0
var _driven_count: int = 0
var _front_brakes: int = 0
var engine_torque_nm: float = 0.0
var propulsion_torque_nm: float = 0.0
var engine_braking_nm: float = 0.0
var shift_rejected: bool = false
var projected_shift_rpm: float = 0.0
var gear_speed_limit_m_s: float = 0.0
var overspeed_active: bool = false
var overspeed_braking_nm: float = 0.0
var limiter_active: bool = false
var previous_gear: int = 1
var effective_throttle: float = 0.0
var effective_brake: float = 0.0
var direction_blocked: bool = false
const DIRECTION_SPEED_M_S: float = 0.8
const PEDAL_DIRECTION_THRESHOLD: float = 0.1
var _rear_brakes: int = 0

func reset(definition: Drive3DVehicleDefinition) -> void:
	omega.resize(definition.wheels.size())
	omega.fill(0.0)
	gear = 1
	rpm = profile.idle_rpm
	_shift_ticks = 0
	_shaft_rpm = 0.0
	engine_torque_nm = 0.0
	propulsion_torque_nm = 0.0
	engine_braking_nm = 0.0
	shift_rejected = false
	projected_shift_rpm = 0.0
	overspeed_active = false
	overspeed_braking_nm = 0.0
	limiter_active = false
	previous_gear = 1
	effective_throttle = 0.0
	effective_brake = 0.0
	direction_blocked = false
	_driven_count = 0
	_front_brakes = 0
	_rear_brakes = 0
	for wheel: Drive3DWheelDefinition in definition.wheels:
		if driven(wheel):
			_driven_count += 1
		if wheel.braked:
			if front(wheel):
				_front_brakes += 1
			else:
				_rear_brakes += 1
	gear_speed_limit_m_s = speed_limit(definition)

static func front(wheel: Drive3DWheelDefinition) -> bool:
	return wheel.mount_position_m.z < 0.0

func driven(wheel: Drive3DWheelDefinition) -> bool:
	match profile.layout:
		Drive3DDrivetrainProfile.DriveLayout.FRONT: return front(wheel)
		Drive3DDrivetrainProfile.DriveLayout.REAR: return not front(wheel)
		Drive3DDrivetrainProfile.DriveLayout.ALL: return true
	return wheel.driven

func gear_ratio() -> float:
	if gear == 0:
		return 0.0
	return -profile.reverse_ratio if gear < 0 else profile.ratios[gear - 1]

func ratio() -> float:
	return gear_ratio() * profile.final_drive

func _shaft_speed(definition: Drive3DVehicleDefinition) -> float:
	var total: float = 0.0
	for i: int in range(omega.size()):
		if driven(definition.wheels[i]):
			total += omega[i]
	return absf(total / maxf(1.0, float(_driven_count)))

func shaft_rpm(definition: Drive3DVehicleDefinition) -> float:
	return _shaft_speed(definition) * absf(ratio()) * 60.0 / TAU

## Conservative lower-gear engagement guard: road speed also predicts
## shaft speed so wheel lock cannot make a dangerous shift look safe.
func _projected_rpm(definition: Drive3DVehicleDefinition, candidate: int, speed: float) -> float:
	var road_omega: float = 0.0
	for wheel: Drive3DWheelDefinition in definition.wheels:
		if driven(wheel):
			road_omega += absf(speed) / wheel.radius_m
	road_omega /= maxf(1.0, float(_driven_count))
	var candidate_ratio: float = profile.reverse_ratio if candidate < 0 else profile.ratios[candidate - 1]
	return maxf(_shaft_speed(definition), road_omega) * candidate_ratio * profile.final_drive * 60.0 / TAU

## Rolling redline speed; zero means no coupled driven wheels.
func speed_limit(definition: Drive3DVehicleDefinition) -> float:
	if gear == 0 or _driven_count == 0:
		return 0.0
	var reciprocal: float = 0.0
	for wheel: Drive3DWheelDefinition in definition.wheels:
		if driven(wheel):
			reciprocal += 1.0 / wheel.radius_m
	return profile.redline_rpm * TAU / 60.0 / absf(ratio()) * float(_driven_count) / reciprocal

func update_rpm(definition: Drive3DVehicleDefinition, throttle: float, dt: float) -> void:
	var target: float = maxf(profile.idle_rpm, shaft_rpm(definition))
	if gear == 0:
		target = lerpf(profile.idle_rpm, profile.redline_rpm, throttle)
	rpm = clampf(move_toward(rpm, target, 12000.0 * dt), profile.idle_rpm, profile.redline_rpm)

func prepare(definition: Drive3DVehicleDefinition, command: Drive3DDrivingCommand, speed: float, _dt: float) -> void:
	_shift_ticks = maxi(0, _shift_ticks - 1)
	previous_gear = gear
	shift_rejected = false
	projected_shift_rpm = 0.0
	direction_blocked = false
	var next: int = gear
	match command.gear_request:
		Drive3DDrivingCommand.GearRequest.NEUTRAL: next = 0
		Drive3DDrivingCommand.GearRequest.REVERSE:
			if gear == -1 or absf(speed) < DIRECTION_SPEED_M_S:
				next = -1
			else:
				direction_blocked = true
		Drive3DDrivingCommand.GearRequest.DRIVE:
			if speed > -DIRECTION_SPEED_M_S:
				next = maxi(1, gear)
				# Re-engage from neutral in the lowest safe forward ratio.
				if gear == 0:
					while next < profile.ratios.size() and _projected_rpm(definition, next, speed) > profile.redline_rpm:
						next += 1
			else:
				direction_blocked = true
		Drive3DDrivingCommand.GearRequest.SHIFT_UP:
			if gear > 0:
				next = mini(gear + 1, profile.ratios.size())
			elif gear < 0:
				if absf(speed) < DIRECTION_SPEED_M_S:
					next = 1
				else:
					direction_blocked = true
		Drive3DDrivingCommand.GearRequest.SHIFT_DOWN:
			if gear > 1:
				next = gear - 1
			elif gear == 1:
				if absf(speed) < DIRECTION_SPEED_M_S:
					next = -1
				else:
					direction_blocked = true
		Drive3DDrivingCommand.GearRequest.NONE:
			# Directional pedals request a direction only at near-rest, never
			# from neutral, and never when both pedals or handbrake are held.
			var reverse_intent: bool = command.brake >= PEDAL_DIRECTION_THRESHOLD and command.throttle <= 0.0 and command.handbrake <= 0.0
			var forward_intent: bool = command.throttle >= PEDAL_DIRECTION_THRESHOLD and command.brake <= 0.0 and command.handbrake <= 0.0
			if profile.brake_to_reverse and gear != 0 and absf(speed) < DIRECTION_SPEED_M_S and ((gear > 0 and reverse_intent) or (gear < 0 and forward_intent)):
				next = -1 if reverse_intent else 1
			elif profile.automatic and gear > 0 and _shift_ticks == 0:
				var shaft: float = shaft_rpm(definition)
				if shaft > profile.upshift_rpm and gear < profile.ratios.size():
					if shaft * profile.ratios[gear] / profile.ratios[gear - 1] > profile.downshift_rpm:
						next += 1
				elif shaft < profile.downshift_rpm and gear > 1:
					if shaft * profile.ratios[gear - 2] / profile.ratios[gear - 1] < profile.upshift_rpm:
						next -= 1
	if next != gear and next != 0 and (gear <= 0 or (next > 0 and next < gear) or next < 0):
		projected_shift_rpm = _projected_rpm(definition, next, speed)
		var arcade_downshift: bool = profile.downshift_policy == Drive3DDrivetrainProfile.DownshiftPolicy.ARCADE and gear > 1 and next > 0 and next < gear and command.gear_request == Drive3DDrivingCommand.GearRequest.SHIFT_DOWN
		if projected_shift_rpm > profile.redline_rpm and not arcade_downshift:
			shift_rejected = true
			next = gear
	if next != gear:
		gear = next
		_shift_ticks = 18
		if gear != 0:
			rpm = clampf(shaft_rpm(definition), profile.idle_rpm, profile.redline_rpm)
	# Resolve pedal intent only after gear selection. Never mutate the raw
	# DrivingCommand or bypass the physical brake solver.
	effective_throttle = command.throttle
	effective_brake = command.brake
	if profile.brake_to_reverse and gear != 0:
		if gear < 0:
			effective_throttle = command.brake
			effective_brake = command.throttle
		# Both pressed = brake only, in either direction.
		if command.throttle > 0.0 and command.brake > 0.0:
			effective_throttle = 0.0
			effective_brake = maxf(command.throttle, command.brake)
		# If rolling opposite to the selected gear, brake before propelling.
		if (gear < 0 and speed >= DIRECTION_SPEED_M_S) or (gear > 0 and speed <= -DIRECTION_SPEED_M_S):
			effective_brake = maxf(effective_brake, effective_throttle)
			effective_throttle = 0.0
	_shaft_rpm = shaft_rpm(definition)
	gear_speed_limit_m_s = speed_limit(definition)
	# Independent of shaft slip and accelerator demand.
	var road_fraction: float = absf(speed) / gear_speed_limit_m_s if gear_speed_limit_m_s > 0.0 else 0.0
	overspeed_active = profile.downshift_policy == Drive3DDrivetrainProfile.DownshiftPolicy.ARCADE and gear > 0 and road_fraction > 1.0
	overspeed_braking_nm = definition.max_drive_torque_nm * profile.overspeed_braking_strength * clampf((road_fraction - 1.0) / 0.08, 0.0, 1.0) if overspeed_active else 0.0
	var engine_speed: float = rpm if gear == 0 else maxf(rpm, _shaft_rpm)
	var limiter_band: float = minf(300.0, (profile.redline_rpm - profile.upshift_rpm) * 0.5)
	var limiter_factor: float = clampf((profile.redline_rpm - engine_speed) / limiter_band, 0.0, 1.0)
	if profile.downshift_policy == Drive3DDrivetrainProfile.DownshiftPolicy.ARCADE and gear > 0:
		limiter_factor = minf(limiter_factor, clampf((1.0 - road_fraction) / 0.025, 0.0, 1.0))
	limiter_active = effective_throttle > 0.0 and limiter_factor < 1.0
	propulsion_torque_nm = effective_throttle * (1.0 - effective_brake) * definition.max_drive_torque_nm * profile.torque_factor(rpm) * limiter_factor
	# Use actual coupled shaft speed, not idle-clamped or neutral RPM.
	# A disengaged or slow drivetrain cannot impose idle holding torque.
	engine_braking_nm = 0.0 if gear == 0 else (1.0 - effective_throttle) * definition.max_drive_torque_nm * profile.engine_braking_factor(_shaft_rpm)
	engine_torque_nm = propulsion_torque_nm - engine_braking_nm - overspeed_braking_nm

func steering(definition: Drive3DVehicleDefinition, wheel: Drive3DWheelDefinition, command: Drive3DDrivingCommand, speed: float) -> float:
	var limit: float = profile.steering_speed_m_s / (1.0 + definition.handling.steering_assist)
	return command.steering * definition.handling.max_steering_rad / (1.0 + absf(speed) / limit) if wheel.steerable else 0.0

func drive_torque(definition: Drive3DVehicleDefinition, wheel: Drive3DWheelDefinition, _command: Drive3DDrivingCommand, slip: float) -> float:
	if not driven(wheel):
		return 0.0
	var tc: float = 1.0 - definition.handling.traction_assist * clampf((absf(slip) - 0.12) / 0.7, 0.0, 1.0)
	return propulsion_torque_nm * ratio() * tc / maxf(1.0, float(_driven_count))

## Magnitude of drag reflected through the selected ratio. The tire solver
## applies it as passive opposing torque, not a reverse propulsion command.
func engine_brake_torque(wheel: Drive3DWheelDefinition) -> float:
	if not driven(wheel):
		return 0.0
	return (engine_braking_nm + overspeed_braking_nm) * absf(ratio()) / maxf(1.0, float(_driven_count))

func brake_torque(definition: Drive3DVehicleDefinition, wheel: Drive3DWheelDefinition, command: Drive3DDrivingCommand, slip: float) -> float:
	if not wheel.braked:
		return 0.0
	var fraction: float = profile.front_brake_fraction
	if _front_brakes == 0: fraction = 0.0
	if _rear_brakes == 0: fraction = 1.0
	var share: float = fraction / maxf(1.0, float(_front_brakes)) if front(wheel) else (1.0 - fraction) / maxf(1.0, float(_rear_brakes))
	var abs_factor: float = 1.0 - definition.handling.brake_assist * 0.8 * clampf((absf(slip) - 0.15) / 0.65, 0.0, 1.0)
	var hand: float = 0.0 if front(wheel) else command.handbrake * profile.handbrake_torque_nm
	return effective_brake * definition.max_brake_torque_nm * share * abs_factor + hand
