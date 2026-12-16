class_name Drive3DAssistedIntent
extends RefCounted
## Ordered one-shot logical commands. Numeric values are stable wire IDs.
enum Kind {
	TURN_LEFT = 1, TURN_RIGHT = 2, TURN_STRAIGHT = 3, TURN_U_TURN = 4,
	LANE_LEFT = 5, LANE_RIGHT = 6, INDICATOR_LEFT = 7, INDICATOR_RIGHT = 8,
	CANCEL = 9,
}

var kind: Kind = Kind.CANCEL

func _init(value: Kind = Kind.CANCEL) -> void:
	kind = value

func is_valid() -> bool:
	return kind >= Kind.TURN_LEFT and kind <= Kind.CANCEL

func snapshot() -> Drive3DAssistedIntent:
	return Drive3DAssistedIntent.new(kind)
