class_name Drive3DVehicleDynamics
extends RefCounted
## Backend interface. No input polling, autonomous tick, or gameplay rules.
## Override hooks; a backend instance is exclusively leased to one actor.

var _owner_id: int = 0


func capabilities() -> Drive3DBackendCapabilities:
	return null


func configure(_definition: Drive3DVehicleDefinition, _actor_id: StringName) -> bool:
	return false


func reset_state(_pose: Transform3D) -> Drive3DVehicleState:
	return null


## Apply command/forces during the host's designated physics phase.
func begin_step(_command: Drive3DDrivingCommand, _previous: Drive3DVehicleState,
		_tick: int, _delta_seconds: float) -> bool:
	return false


## Observe motion after integration. Actor stamps identity, tick, generation.
func finish_step() -> Drive3DVehicleState:
	return null


## Optional observations since begin_step. COLLISION is accepted from capable
## physical backends; typed logical observations from assisted graph backends.
## Actor validates and stamps identity only after successful state commit.
func take_events() -> Array[Drive3DVehicleEvent]:
	return []


## Physical backends must stop autonomous motion while paused.
func set_paused(_paused: bool) -> void:
	pass


func on_despawn() -> void:
	pass


func _claim(owner_id: int) -> bool:
	if _owner_id != 0 or owner_id == 0:
		return false
	_owner_id = owner_id
	return true


func _release(owner_id: int) -> void:
	if _owner_id == owner_id:
		on_despawn()
		_owner_id = 0


static func initial_state(definition: Drive3DVehicleDefinition, pose: Transform3D) -> Drive3DVehicleState:
	var result := Drive3DVehicleState.new()
	result.pose = pose
	for wheel: Drive3DWheelDefinition in definition.wheels:
		var entry := Drive3DWheelState.new()
		entry.wheel_id = wheel.wheel_id
		result.wheels.append(entry)
	return result
