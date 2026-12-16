class_name Drive3DReplayArchive
extends RefCounted
## Validate before playback or persistence. Expected compatibility and
## definitions come from trusted game configuration, not the imported file.
const Codec = preload("res://addons/drive3d/replay/replay_codec.gd")

static func failure(reason: String) -> Dictionary:
	return {"ok": false, "error": reason}

## Limit nesting before JSON.parse, including the inner payload.
static func _parse(raw: String) -> Variant:
	var depth: int = 0
	var quoted: bool = false
	var escaped: bool = false
	for i: int in range(raw.length()):
		var code: int = raw.unicode_at(i)
		if quoted:
			if escaped:
				escaped = false
			elif code == 92:
				escaped = true
			elif code == 34:
				quoted = false
		elif code == 34:
			quoted = true
		elif code == 123 or code == 91:
			depth += 1
			if depth > 24:
				return null
		elif code == 125 or code == 93:
			depth -= 1
			if depth < 0:
				return null
	if depth != 0 or quoted:
		return null
	var json := JSON.new()
	return json.data if json.parse(raw) == OK else null

static func encode(document: Dictionary, expected: Dictionary, definitions: Dictionary) -> String:
	var validation: Dictionary = validate(document, expected, definitions)
	if not validation.ok:
		return ""
	var payload: String = JSON.stringify(Codec.wire_data(document) if int(document.version) == 2 else document, "", true, true)
	var raw: String = JSON.stringify({"payload": payload, "sha256": payload.sha256_text()}, "", true)
	return raw if raw.to_utf8_buffer().size() <= Codec.MAX_BYTES else ""

static func decode(raw: String, expected: Dictionary, definitions: Dictionary) -> Dictionary:
	if raw.is_empty() or raw.length() > Codec.MAX_BYTES or raw.to_utf8_buffer().size() > Codec.MAX_BYTES:
		return failure("Replay exceeds byte limit or is empty")
	var envelope: Variant = _parse(raw)
	if not Codec.keys(envelope, ["payload", "sha256"]) or not envelope.payload is String or not Codec.is_signature(envelope.sha256):
		return failure("Invalid envelope")
	var payload: String = envelope.payload
	if payload.sha256_text() != envelope.sha256:
		return failure("Checksum mismatch")
	var parsed: Variant = _parse(payload)
	if parsed is Dictionary and parsed.get("version") == 2:
		var errors: Array = []
		parsed = Codec.unwire_data(parsed, errors)
		if not errors.is_empty():
			return failure(str(errors[0]))
	return validate(parsed, expected, definitions)

static func validate(doc: Variant, expected: Dictionary, definitions: Dictionary) -> Dictionary:
	if not Codec.keys(doc, ["version", "tick_rate", "session", "seed", "metadata", "compatibility", "frames"]):
		return failure("Invalid replay header")
	if not Codec.integer(doc.version, 1, Codec.VERSION) or not Codec.integer(doc.tick_rate, 60, 60):
		return failure("Unsupported replay version or tick rate")
	if not Codec.identifier(doc.session) or not doc.seed is String or not doc.seed.is_valid_int() or doc.seed.to_int() < 0 or str(doc.seed.to_int()) != doc.seed or not Codec.scalar_map(doc.metadata):
		return failure("Invalid session, seed or metadata")
	var compatibility: Variant = doc.compatibility
	if not Codec.keys(compatibility, ["engine", "track", "participants"]) or compatibility.engine != Codec.engine() or not Codec.is_signature(compatibility.track) or not Codec.equal_data(compatibility, expected):
		return failure("Engine, track or participant signature mismatch")
	if not compatibility.participants is Dictionary or compatibility.participants.is_empty() or compatibility.participants.size() > Codec.MAX_ACTORS or compatibility.participants.size() != definitions.size():
		return failure("Invalid participant roster")
	var roster: Dictionary = compatibility.participants
	var capabilities: Dictionary = {}
	for id: Variant in roster:
		if not Codec.identifier(id) or not Codec.keys(roster[id], ["vehicle", "handling", "drivetrain", "backend", "ruleset", "configuration", "capabilities"]):
			return failure("Invalid participant metadata")
		for key: String in ["vehicle", "handling", "drivetrain", "backend", "ruleset", "configuration"]:
			if not Codec.is_signature(roster[id][key]):
				return failure("Invalid signature")
		var caps: Drive3DBackendCapabilities = Codec.capabilities(roster[id].capabilities)
		if caps == null or not definitions.get(id) is Drive3DVehicleDefinition:
			return failure("Unsupported capabilities or unknown vehicle")
		var definition: Drive3DVehicleDefinition = definitions[id]
		if not definition.validation_errors().is_empty() or definition.wheels.size() > Codec.MAX_WHEELS:
			return failure("Invalid trusted vehicle definition")
		capabilities[id] = caps
	if not doc.frames is Array or doc.frames.is_empty() or doc.frames.size() > Codec.MAX_TICKS:
		return failure("Invalid frame count")
	var last_tick: int = -1
	var previous: Dictionary = {}
	var sequences: Dictionary = {}
	var event_ticks: Dictionary = {}
	var event_generations: Dictionary = {}
	for frame: Variant in doc.frames:
		if not Codec.keys(frame, ["tick", "actors"] if int(doc.version) == 1 else ["tick", "actors", "operations"]) or not Codec.integer(frame.tick) or (last_tick >= 0 and int(frame.tick) != last_tick + 1) or not frame.actors is Dictionary or frame.actors.size() != roster.size():
			return failure("Invalid frame ordering or roster")
		var tick: int = int(frame.tick)
		if int(doc.version) == 2:
			if not frame.operations is Array or frame.operations.size() > Codec.MAX_EVENTS or (last_tick < 0 and not frame.operations.is_empty()):
				return failure("Invalid host operation count or initial frame")
			for operation: Variant in frame.operations:
				if not Codec.valid_operation(operation):
					return failure("Invalid host operation")
				if operation[0] in ["reset", "pause_actor"] and not roster.has(operation[1]):
					return failure("Unknown host operation actor")
				for caps_value: Drive3DBackendCapabilities in capabilities.values():
					if caps_value.kind != Drive3DBackendCapabilities.Kind.ASSISTED:
						return failure("Logical host operations require assisted participants")
		var event_count: int = 0
		for id: String in roster:
			var entry: Variant = frame.actors.get(id)
			if not Codec.keys(entry, ["state", "command", "diagnostic", "events"]):
				return failure("Invalid participant frame")
			var caps: Drive3DBackendCapabilities = capabilities[id]
			var state: Drive3DVehicleState = Codec.read_state(entry.state, definitions[id], caps)
			if state == null or String(state.actor_id) != id or state.tick > tick or not Codec.scalar_map(entry.diagnostic):
				return failure("Invalid vehicle snapshot")
			if last_tick < 0 and entry.command != null:
				return failure("Initial frame cannot have a command")
			if entry.command != null:
				if not Codec.valid_command(entry.command, int(doc.version)) or (caps.kind != Drive3DBackendCapabilities.Kind.ASSISTED and (entry.command[5] != 0 or (int(doc.version) == 2 and not entry.command[6].is_empty()))):
					return failure("Invalid command")
			if previous.has(id):
				var old: Dictionary = previous[id]
				if state.tick < int(old.tick) or state.generation < int(old.generation):
					return failure("Snapshot counter regression")
				if state.tick == int(old.tick) and state.generation == int(old.generation) and not Codec.equal_data(entry.state, old):
					return failure("Uncommitted snapshot mutation")
				if state.tick == tick and state.generation == int(old.generation) and entry.command == null:
					return failure("Missing committed command")
			if not entry.events is Array:
				return failure("Invalid events")
			event_count += entry.events.size()
			if event_count > Codec.MAX_EVENTS:
				return failure("Too many events")
			var logical_offset: float = -1.0
			var logical_tick: int = -1
			for event: Variant in entry.events:
				if not Codec.valid_event(event, int(doc.version)) or event[1] != id or int(event[3]) > tick or int(event[3]) < int(event_ticks.get(id, 0)) or int(event[5]) > state.generation or int(event[5]) < int(event_generations.get(id, 0)):
					return failure("Invalid event identity")
				if sequences.has(id) and int(event[4]) != int(sequences[id]) + 1:
					return failure("Duplicate or missing event sequence")
				if int(event[0]) >= 12:
					if caps.kind != Drive3DBackendCapabilities.Kind.ASSISTED or not caps.supports(Drive3DBackendCapabilities.Feature.GRAPH_POSITION) or int(event[3]) != state.tick:
						return failure("Logical event on incompatible participant or tick")
					if logical_tick == int(event[3]) and float(event[15]) < logical_offset:
						return failure("Logical event offset regression")
					logical_tick = int(event[3])
					logical_offset = float(event[15])
				sequences[id] = int(event[4])
				event_ticks[id] = int(event[3])
				event_generations[id] = int(event[5])
			previous[id] = entry.state
		last_tick = tick
	return {"ok": true, "document": doc.duplicate(true)}

static func save_local(path: String, raw: String, expected: Dictionary, definitions: Dictionary) -> Error:
	if not path.begins_with("user://") or not decode(raw, expected, definitions).ok:
		return ERR_INVALID_DATA
	var temporary: String = path + ".tmp"
	var file := FileAccess.open(temporary, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(raw)
	file.flush()
	var status: Error = file.get_error()
	file.close()
	if status == OK:
		status = DirAccess.rename_absolute(ProjectSettings.globalize_path(temporary), ProjectSettings.globalize_path(path))
	if status != OK:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(temporary))
	return status

static func load_local(path: String, expected: Dictionary, definitions: Dictionary) -> Dictionary:
	if not path.begins_with("user://"):
		return failure("Local replay path must be user://")
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return failure("Cannot open replay")
	if file.get_length() > Codec.MAX_BYTES:
		file.close()
		return failure("Replay exceeds byte limit")
	var bytes: PackedByteArray = file.get_buffer(file.get_length())
	file.close()
	var raw: String = bytes.get_string_from_utf8()
	if raw.to_utf8_buffer() != bytes:
		return failure("Invalid UTF-8")
	return decode(raw, expected, definitions)

## Trusted future assisted adapter must reproduce from commands, seed, initial
## state and exact manifest, in a detached session. No backend is instantiated
## by this module. Compare ALL reconstructed frames, not just a final pose.
static func verify_assisted(doc: Dictionary, expected: Dictionary, definitions: Dictionary, reproduce: Callable) -> bool:
	if not reproduce.is_valid() or not validate(doc, expected, definitions).ok:
		return false
	for participant: Dictionary in doc.compatibility.participants.values():
		if int(participant.capabilities[0]) != Drive3DBackendCapabilities.Kind.ASSISTED:
			return false
	var commands: Array = []
	for frame: Dictionary in doc.frames:
		var entries: Dictionary = {}
		for id: String in frame.actors:
			entries[id] = frame.actors[id].command
		commands.append({"tick": frame.tick, "actors": entries})
	var input: Dictionary = {"compatibility": expected.duplicate(true), "seed": doc.seed, "session": doc.session,
		"initial": doc.frames[0].duplicate(true), "commands": commands.duplicate(true)}
	var result: Variant = reproduce.call(input)
	return result is Array and Codec.equal_data(result, doc.frames)
