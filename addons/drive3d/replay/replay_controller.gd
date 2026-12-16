class_name Drive3DReplayController
extends Drive3DDriverController
## Exclusive decorator for the injected source. Router still binds the source.
## The actor samples exactly once; recorder never polls input.
var source: Drive3DDriverController
var backend_kind: Drive3DBackendCapabilities.Kind = Drive3DBackendCapabilities.Kind.PHYSICAL
var sampled_tick: int = -1
var sampled_actor: StringName = &""
var _command: Array = []

func sample(state: Drive3DVehicleState, tick: int) -> Drive3DDrivingCommand:
	var value: Drive3DDrivingCommand = source.sample(state, tick) if source != null else null
	var normalized := value.normalized() if value != null else Drive3DDrivingCommand.new()
	if backend_kind != Drive3DBackendCapabilities.Kind.ASSISTED:
		normalized.assisted_request = Drive3DDrivingCommand.AssistedRequest.NONE
		normalized.assisted_intents.clear()
	sampled_tick = tick
	sampled_actor = state.actor_id
	_command = Drive3DReplayCodec.command(normalized)
	return normalized

func command_at(actor_id: StringName, tick: int) -> Variant:
	if sampled_actor != actor_id or sampled_tick != tick:
		return null
	return _command.duplicate(true)

func release_inputs() -> void:
	if source != null:
		source.release_inputs()
	# Retain the last sampled command even when the actor faults/releases input.
