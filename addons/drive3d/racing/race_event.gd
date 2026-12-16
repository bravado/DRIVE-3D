class_name Drive3DRaceEvent
extends RefCounted

enum Kind { PREPARED, COUNTDOWN, STARTED, PAUSED, RESUMED, CHECKPOINT,
	WRONG_WAY, WRONG_ORDER, LAP, TIME_EXTENDED, FINISHED, RETIRED, RACE_FINISHED, RESET, PERSONAL_BEST }

var kind: Kind
var tick: int
var sequence: int
var run: int
var actor_id: StringName = &""
var checkpoint_id: StringName = &""
var elapsed_seconds: float = 0.0
var value_seconds: float = 0.0
var lap: int = 0
var reason: StringName = &""
