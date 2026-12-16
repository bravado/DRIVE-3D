extends Drive3DDriverController
var command := Drive3DDrivingCommand.new()
func sample(_state: Drive3DVehicleState, _tick: int) -> Drive3DDrivingCommand:
	var result: Drive3DDrivingCommand = command.normalized()
	command.gear_request = Drive3DDrivingCommand.GearRequest.NONE
	return result
func release_inputs() -> void:
	command = Drive3DDrivingCommand.new()
