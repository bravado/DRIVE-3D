class_name Drive3DDriverController
extends RefCounted
## One controller instance belongs to at most one actor. Override sample().
## The snapshot is detached; no input source may write simulation state.

var _owner_id: int = 0


func sample(_state: Drive3DVehicleState, _tick: int) -> Drive3DDrivingCommand:
	return Drive3DDrivingCommand.new()


## Override to discard held inputs and queued discrete actions on transitions.
func release_inputs() -> void:
	pass


func _claim(owner_id: int) -> bool:
	if _owner_id != 0 or owner_id == 0:
		return false
	_owner_id = owner_id
	release_inputs()
	return true


func _release(owner_id: int) -> void:
	if _owner_id == owner_id:
		release_inputs()
		_owner_id = 0
