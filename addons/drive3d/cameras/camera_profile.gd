class_name Drive3DCameraProfile
extends Resource
## Offsets are vehicle-local metres; trackside_position_m is world space.

enum Mode { CHASE, COCKPIT, HOOD, TOP_DOWN, ISOMETRIC, TRACKSIDE }

@export var mode: Mode = Mode.CHASE
@export var mount_m: Vector3 = Vector3(0, 3, 7)
@export var aim_m: Vector3 = Vector3(0, 1, -3)
@export var trackside_position_m: Vector3 = Vector3(12, 4, -18)
@export var damping_seconds: float = 0.18
@export var transition_seconds: float = 0.45
@export var look_ahead_seconds: float = 0.12
@export var base_fov_deg: float = 65.0
@export var speed_fov_deg_per_m_s: float = 0.35
@export var max_fov_deg: float = 90.0
@export_range(0.0, 1.0) var airborne_horizon: float = 0.8
@export var avoid_collision: bool = true
@export_flags_3d_physics var collision_mask: int = 1
@export var collision_margin_m: float = 0.3

func is_valid() -> bool:
	return (mode >= Mode.CHASE and mode <= Mode.TRACKSIDE
		and mount_m.is_finite() and aim_m.is_finite()
		and trackside_position_m.is_finite()
		and is_finite(damping_seconds) and damping_seconds >= 0.0
		and is_finite(transition_seconds) and transition_seconds >= 0.0
		and is_finite(look_ahead_seconds) and look_ahead_seconds >= 0.0
		and is_finite(base_fov_deg) and base_fov_deg >= 1.0
		and is_finite(max_fov_deg) and max_fov_deg >= base_fov_deg and max_fov_deg <= 179.0
		and is_finite(speed_fov_deg_per_m_s) and speed_fov_deg_per_m_s >= 0.0
		and is_finite(airborne_horizon) and airborne_horizon >= 0.0 and airborne_horizon <= 1.0
		and collision_mask >= 0 and is_finite(collision_margin_m) and collision_margin_m >= 0.0
		and (mode == Mode.TRACKSIDE or mount_m.distance_squared_to(aim_m) > 0.000001))

static func preset(value: Mode) -> Drive3DCameraProfile:
	var result := Drive3DCameraProfile.new()
	result.mode = value
	match value:
		Mode.COCKPIT:
			result.mount_m = Vector3(0, 1.25, 0.1)
			result.aim_m = Vector3(0, 1.25, -8)
			result.avoid_collision = false
			result.airborne_horizon = 0.0
			result.look_ahead_seconds = 0.0
		Mode.HOOD:
			result.mount_m = Vector3(0, 1.05, -1.7)
			result.aim_m = Vector3(0, 1.05, -10)
			result.avoid_collision = false
			result.airborne_horizon = 0.0
		Mode.TOP_DOWN:
			result.mount_m = Vector3(0, 18, 0)
			result.aim_m = Vector3.ZERO
			result.look_ahead_seconds = 0.0
		Mode.ISOMETRIC:
			result.mount_m = Vector3(12, 13, 12)
			result.aim_m = Vector3.ZERO
		Mode.TRACKSIDE:
			result.look_ahead_seconds = 0.05
			result.avoid_collision = false
	return result
