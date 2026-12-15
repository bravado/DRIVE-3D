class_name Drive3DBackendCapabilities
extends RefCounted

enum Kind { MOCK, PHYSICAL, ASSISTED }
enum Feature {
	WHEEL_CONTACT = 1,
	TIRE_SLIP = 2,
	SUSPENSION = 4,
	DRIVETRAIN = 8,
	GRAPH_POSITION = 16,
	COLLISION_EVENTS = 32,
	AIRBORNE = 64,
	WHEEL_KINEMATICS = 128,
}

var kind: Kind = Kind.MOCK
var features: int = 0


func supports(feature: Feature) -> bool:
	return (features & int(feature)) != 0


func is_valid() -> bool:
	if kind < Kind.MOCK or kind > Kind.ASSISTED or features < 0 or (features & ~255) != 0:
		return false
	if kind == Kind.PHYSICAL and supports(Feature.GRAPH_POSITION):
		return false
	if kind == Kind.ASSISTED and (features & (Feature.WHEEL_CONTACT | Feature.TIRE_SLIP
			| Feature.SUSPENSION | Feature.AIRBORNE | Feature.COLLISION_EVENTS)) != 0:
		return false
	if supports(Feature.TIRE_SLIP) and not supports(Feature.WHEEL_CONTACT):
		return false
	if supports(Feature.AIRBORNE) and not supports(Feature.WHEEL_CONTACT):
		return false
	if supports(Feature.SUSPENSION) and not supports(Feature.WHEEL_CONTACT):
		return false
	return true


func snapshot() -> Drive3DBackendCapabilities:
	var result := Drive3DBackendCapabilities.new()
	result.kind = kind
	result.features = features
	return result
