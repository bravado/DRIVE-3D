class_name Drive3DReplayRecording
extends RefCounted
## A bounded, fixed-roster recording. Caller owns lifecycle and event dispatch.
const Codec = preload("res://addons/drive3d/replay/replay_codec.gd")

var error: String = ""
var _document: Dictionary = {}
var _bindings: Dictionary = {}
var _definitions: Dictionary = {}
var _last_state: Dictionary = {}
var _last_sequence: Dictionary = {}
var _last_event_tick: Dictionary = {}
var _bytes: int = 0
var _stopped: bool = true

## Each binding: actor, controller (exclusive ReplayController), drivetrain
## signature, backend signature, ruleset signature, configuration signature,
## optional asset_signature, optional diagnostic Callable.
func start(session_id: String, seed: int, track_signature: String, bindings: Dictionary, metadata: Dictionary = {}) -> bool:
	if not _stopped:
		return false
	error = ""
	_document = {}
	_bindings = {}
	_definitions = {}
	_last_state = {}
	_last_sequence = {}
	_last_event_tick = {}
	if not Codec.identifier(session_id) or seed < 0 or not Codec.is_signature(track_signature) or not Codec.scalar_map(metadata) or bindings.is_empty() or bindings.size() > Codec.MAX_ACTORS:
		return _fail("Invalid recording header")
	var participants: Dictionary = {}
	for id: Variant in bindings:
		if not Codec.identifier(id) or not bindings[id] is Dictionary:
			return _fail("Invalid participant ID")
		var binding: Dictionary = bindings[id]
		var actor := binding.get("actor") as Drive3DVehicleActor
		var controller := binding.get("controller") as Drive3DReplayController
		if actor == null or not actor.is_active() or String(actor.actor_id()) != id or controller == null:
			return _fail("Invalid participant binding")
		var caps: Drive3DBackendCapabilities = actor.get_capabilities()
		var definition: Drive3DVehicleDefinition = actor.get_definition()
		if caps == null or not caps.is_valid() or controller.backend_kind != caps.kind or definition.wheels.size() > Codec.MAX_WHEELS:
			return _fail("Invalid participant capabilities")
		for key: String in ["drivetrain", "backend", "ruleset", "configuration"]:
			if not Codec.is_signature(binding.get(key)):
				return _fail("Missing participant signature: " + key)
		var asset: String = str(binding.get("asset_signature", ""))
		if (definition.model_scene != null or definition.collision_scene != null) and not Codec.is_signature(asset):
			return _fail("Asset fingerprint required")
		participants[id] = {
			"vehicle": Drive3DReplaySignatures.definition(definition, asset),
			"handling": Drive3DReplaySignatures.definition(definition.handling),
			"drivetrain": binding.drivetrain, "backend": binding.backend,
			"ruleset": binding.ruleset, "configuration": binding.configuration,
			"capabilities": [int(caps.kind), caps.features]
		}
		_definitions[id] = definition
		_bindings[id] = binding.duplicate()
	_document = {"version": Codec.VERSION, "tick_rate": Drive3DContract.TICKS_PER_SECOND,
		"session": session_id, "seed": str(seed), "metadata": metadata.duplicate(true),
		"compatibility": {"engine": Codec.engine(), "track": track_signature, "participants": participants},
		"frames": []}
	_bytes = JSON.stringify(JSON.stringify(Codec.wire_data(_document), "", true, true)).to_utf8_buffer().size() + 256
	_stopped = false
	return true

func _fail(reason: String) -> bool:
	error = reason
	_stopped = true
	return false

func stop() -> void:
	_stopped = true

func is_recording() -> bool:
	return not _stopped

func frame_count() -> int:
	return _document.get("frames", []).size()

func compatibility() -> Dictionary:
	return _document.get("compatibility", {}).duplicate(true)

func definitions() -> Dictionary:
	var result: Dictionary = {}
	for id: String in _definitions:
		var definition: Drive3DVehicleDefinition = _definitions[id]
		result[id] = definition.snapshot()
	return result

func document() -> Dictionary:
	return _document.duplicate(true)

## Call once at each committed boundary, including the initial state.
## Pass the same drained event batches that are dispatched to gameplay.
## A paused/faulted actor retains its last committed snapshot.
func capture(tick: int, event_batches: Dictionary = {}, operations: Array = []) -> bool:
	if _stopped:
		return false
	var frames: Array = _document.frames
	if frames.size() >= Codec.MAX_TICKS or not Codec.integer(tick):
		return _fail("Recording tick limit reached")
	if not frames.is_empty() and tick != int(frames.back().tick) + 1:
		return _fail("Missing or duplicate recording boundary")
	if operations.size() > Codec.MAX_EVENTS or (frames.is_empty() and not operations.is_empty()):
		return _fail("Invalid host operation count or initial frame")
	for operation: Variant in operations:
		if not Codec.valid_operation(operation):
			return _fail("Invalid host operation")
		if operation[0] in ["reset", "pause_actor"] and not _bindings.has(operation[1]):
			return _fail("Unknown host operation actor")
		for binding: Dictionary in _bindings.values():
			var actor: Drive3DVehicleActor = binding.actor
			if actor.get_capabilities().kind != Drive3DBackendCapabilities.Kind.ASSISTED:
				return _fail("Logical operations require assisted roster")
	for id: Variant in event_batches:
		if not _bindings.has(id):
			return _fail("Unknown event participant")
	var entries: Dictionary = {}
	var count: int = 0
	for id: String in _bindings:
		var binding: Dictionary = _bindings[id]
		var actor: Drive3DVehicleActor = binding.actor
		var controller: Drive3DReplayController = binding.controller
		var snapshot: Drive3DVehicleState = actor.get_state()
		if snapshot == null:
			return _fail("Missing committed snapshot")
		var caps: Drive3DBackendCapabilities = actor.get_capabilities()
		var encoded: Dictionary = Codec.state(snapshot)
		if Codec.read_state(encoded, _definitions[id], caps) == null or snapshot.tick > tick:
			return _fail("Invalid committed state")
		var command: Variant = null if frames.is_empty() else controller.command_at(actor.actor_id(), tick)
		if not frames.is_empty() and snapshot.tick == tick and snapshot.generation == int(_last_state[id].generation) and command == null:
			return _fail("Missing sampled command")
		var diagnostics: Dictionary = {}
		var provider: Variant = binding.get("diagnostic")
		if provider is Callable and provider.is_valid():
			var supplied: Variant = provider.call()
			if not Codec.scalar_map(supplied):
				return _fail("Unsupported drivetrain diagnostic")
			diagnostics = supplied.duplicate(true)
		var events: Array = []
		var batch: Variant = event_batches.get(id, [])
		if not batch is Array:
			return _fail("Invalid event batch")
		for event: Variant in batch:
			if not event is Drive3DVehicleEvent:
				return _fail("Invalid typed event")
			var row: Array = Codec.event(event)
			if not Codec.valid_event(row) or row[1] != id or event.tick > tick or event.tick < int(_last_event_tick.get(id, 0)) or event.sequence <= int(_last_sequence.get(id, 0)):
				return _fail("Invalid event identity or ordering")
			if _last_sequence.has(id) and event.sequence != int(_last_sequence[id]) + 1:
				return _fail("Event sequence gap")
			_last_sequence[id] = event.sequence
			_last_event_tick[id] = event.tick
			events.append(row)
			count += 1
			if count > Codec.MAX_EVENTS:
				return _fail("Event limit reached")
		entries[id] = {"state": encoded, "command": command, "diagnostic": diagnostics, "events": events}
		_last_state[id] = encoded
	var frame: Dictionary = {"tick": tick, "actors": entries, "operations": operations.duplicate(true)}
	# Account for JSON escaping in the outer checksummed envelope; bounded
	# incrementally rather than serializing the entire run on every tick.
	var size: int = JSON.stringify(JSON.stringify(Codec.wire_data(frame), "", true, true)).to_utf8_buffer().size() + 1
	if _bytes + size > Codec.MAX_BYTES:
		return _fail("Recording byte limit reached")
	_bytes += size
	frames.append(frame)
	return true
