class_name Drive3DVehicleEvent
extends RefCounted

enum Kind {
	SPAWNED, RESET, PAUSED, RESUMED, CONTROLLER_CHANGED, DESPAWNED,
	FAULTED, COLLISION, AIRBORNE, LANDED, SURFACE_CHANGED, CHECKPOINT,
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


func event_id() -> String:
	return "%s:%d" % [String(actor_id), sequence]
