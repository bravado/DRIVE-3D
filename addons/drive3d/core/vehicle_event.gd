class_name Drive3DVehicleEvent
extends RefCounted

enum Kind {
	SPAWNED, RESET, PAUSED, RESUMED, CONTROLLER_CHANGED, DESPAWNED,
	FAULTED, COLLISION, AIRBORNE, LANDED, SURFACE_CHANGED, CHECKPOINT,
	LOGICAL_MANEUVER_STARTED, LOGICAL_MANEUVER_COMPLETED, LOGICAL_PATH_CHANGED,
	LOGICAL_INDICATOR_CHANGED,
}

var kind: Kind = Kind.SPAWNED
var actor_id: StringName = &""
var subject_id: StringName = &""
var tick: int = 0
var sequence: int = 0
var generation: int = 0
## Typed payload: world contact point and impulse (N s) for COLLISION.
var position_m: Vector3 = Vector3.ZERO
var impulse_ns: float = 0.0
## SURFACE_CHANGED only: wheel subject and old/new surface IDs.
var previous_surface_id: StringName = &""
var surface_id: StringName = &""

## Logical events only. Offset within the fixed committed tick.
var offset_s: float = 0.0
var from_path_id: StringName = &""
var to_path_id: StringName = &""
var maneuver: StringName = &""
var indicator: StringName = &""
var indicator_since_tick: int = -1

func is_valid_logical(at_tick: int) -> bool:
	return (kind >= Kind.LOGICAL_MANEUVER_STARTED and kind <= Kind.LOGICAL_INDICATOR_CHANGED
		and Drive3DContract.valid_id(subject_id)
		and Drive3DContract.valid_id(from_path_id) and Drive3DContract.valid_id(to_path_id)
		and is_finite(offset_s) and offset_s >= 0.0 and offset_s <= Drive3DContract.DELTA_SECONDS
		and maneuver in [&"straight", &"left", &"right", &"u_turn", &"enter_roundabout",
			&"continue_roundabout", &"exit_roundabout", &"lane_left", &"lane_right", &"indicator"]
		and ((indicator == &"" and indicator_since_tick == -1)
			or (indicator in [&"left", &"right"] and indicator_since_tick >= 0 and indicator_since_tick <= at_tick)))


func event_id() -> String:
	return "%s:%d" % [String(actor_id), sequence]
