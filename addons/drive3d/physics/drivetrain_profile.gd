class_name Drive3DDrivetrainProfile
extends Resource
## Numeric physical tuning. The backend copies this resource on acquisition.
enum DriveLayout { AUTHORED, FRONT, REAR, ALL }
enum DownshiftPolicy { PROTECTED, ARCADE }
@export var downshift_policy: DownshiftPolicy = DownshiftPolicy.PROTECTED
## Peak overspeed drag as fraction of peak engine torque.
@export var overspeed_braking_strength: float = 0.75
@export var layout: DriveLayout = DriveLayout.AUTHORED
@export var automatic: bool = true
## Optional directional pedals: brake becomes reverse demand at a stop;
## throttle becomes forward demand. Neutral remains explicitly selected.
@export var brake_to_reverse: bool = false
@export var ratios: PackedFloat32Array = PackedFloat32Array([3.2, 2.1, 1.45, 1.0, 0.78])
@export var reverse_ratio: float = 3.0
@export var final_drive: float = 3.4
@export var idle_rpm: float = 850.0
@export var redline_rpm: float = 6800.0
@export var upshift_rpm: float = 6000.0
@export var downshift_rpm: float = 2200.0
## Piecewise-linear normalized RPM/torque pairs, multiplied by definition torque.
@export var torque_curve: PackedVector2Array = PackedVector2Array([Vector2(0, 0.65), Vector2(0.45, 1), Vector2(0.8, 0.85), Vector2(1, 0.5)])
## Closed-throttle drag as a fraction of peak engine torque. Curve domain
## spans idle (0) to redline (1), with zero drag at the idle boundary.
@export var engine_braking_strength: float = 0.30
@export var engine_braking_curve: PackedVector2Array = PackedVector2Array([Vector2(0, 0), Vector2(0.35, 0.5), Vector2(0.7, 0.8), Vector2(1, 1)])
@export var wheel_inertia_kg_m2: float = 1.6
@export var longitudinal_stiffness: float = 9.0
@export var lateral_stiffness: float = 5.0
@export var steering_speed_m_s: float = 18.0
@export var front_brake_fraction: float = 0.65
@export var handbrake_torque_nm: float = 1600.0
@export var drag_n_per_speed_squared: float = 0.42
@export var rolling_resistance: float = 0.015
@export var drift_assist: float = 0.0

func is_valid() -> bool:
	if downshift_policy < DownshiftPolicy.PROTECTED or downshift_policy > DownshiftPolicy.ARCADE or not _bounded(overspeed_braking_strength, 0.0, 1.5):
		return false
	if layout < 0 or layout > DriveLayout.ALL or ratios.is_empty() or ratios.size() > 12:
		return false
	for i: int in range(ratios.size()):
		if not _bounded(ratios[i], 0.1, 10.0) or (i > 0 and ratios[i] >= ratios[i - 1]):
			return false
	if torque_curve.size() < 2 or torque_curve.size() > 64:
		return false
	for i: int in range(torque_curve.size()):
		var p: Vector2 = torque_curve[i]
		if not _bounded(p.x, 0.0, 1.0) or not _bounded(p.y, 0.0, 1.5) or (i > 0 and p.x <= torque_curve[i - 1].x):
			return false
	if engine_braking_curve.size() < 2 or engine_braking_curve.size() > 64:
		return false
	for i: int in range(engine_braking_curve.size()):
		var point: Vector2 = engine_braking_curve[i]
		if not _bounded(point.x, 0.0, 1.0) or not _bounded(point.y, 0.0, 1.0) or (i > 0 and point.x <= engine_braking_curve[i - 1].x):
			return false
	if engine_braking_curve[0] != Vector2.ZERO or engine_braking_curve[-1].x != 1.0 or not _bounded(engine_braking_strength, 0.0, 1.0):
		return false
	return (torque_curve[0].x == 0.0 and torque_curve[-1].x == 1.0
		and _bounded(reverse_ratio, 0.1, 10.0) and _bounded(final_drive, 0.1, 10.0)
		and _bounded(idle_rpm, 100.0, 3000.0) and _bounded(redline_rpm, 2000.0, 20000.0)
		and idle_rpm < downshift_rpm and downshift_rpm < upshift_rpm and upshift_rpm < redline_rpm
		and _bounded(wheel_inertia_kg_m2, 0.1, 100.0)
		and _bounded(longitudinal_stiffness, 0.1, 30.0) and _bounded(lateral_stiffness, 0.1, 30.0)
		and _bounded(steering_speed_m_s, 1.0, 100.0) and _bounded(front_brake_fraction, 0.0, 1.0)
		and _bounded(handbrake_torque_nm, 0.0, 100000.0) and _bounded(drag_n_per_speed_squared, 0.0, 10.0)
		and _bounded(rolling_resistance, 0.0, 0.3) and _bounded(drift_assist, 0.0, 1.0))

static func _bounded(value: float, low: float, high: float) -> bool:
	return is_finite(value) and value >= low and value <= high

func torque_factor(rpm: float) -> float:
	var x: float = clampf(rpm / redline_rpm, 0.0, 1.0)
	for i: int in range(1, torque_curve.size()):
		var a: Vector2 = torque_curve[i - 1]
		var b: Vector2 = torque_curve[i]
		if x <= b.x:
			return lerpf(a.y, b.y, (x - a.x) / (b.x - a.x))
	return 0.0

func engine_braking_factor(shaft_speed_rpm: float) -> float:
	var x: float = clampf((shaft_speed_rpm - idle_rpm) / (redline_rpm - idle_rpm), 0.0, 1.0)
	for i: int in range(1, engine_braking_curve.size()):
		var a: Vector2 = engine_braking_curve[i - 1]
		var b: Vector2 = engine_braking_curve[i]
		if x <= b.x:
			return engine_braking_strength * lerpf(a.y, b.y, (x - a.x) / (b.x - a.x))
	return 0.0

static func arcade() -> Drive3DDrivetrainProfile:
	var p := Drive3DDrivetrainProfile.new()
	p.downshift_policy = DownshiftPolicy.ARCADE
	p.drift_assist = 0.7
	p.steering_speed_m_s = 14.0
	return p

static func stunt() -> Drive3DDrivetrainProfile:
	var p := Drive3DDrivetrainProfile.new()
	p.automatic = false
	p.engine_braking_strength = 0.45
	p.steering_speed_m_s = 25.0
	p.lateral_stiffness = 4.0
	return p
