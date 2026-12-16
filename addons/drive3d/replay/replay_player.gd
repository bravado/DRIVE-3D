class_name Drive3DReplayPlayer
extends RefCounted
## Independent presentation timeline. Never drives a simulation clock.
const Codec = preload("res://addons/drive3d/replay/replay_codec.gd")
var _doc: Dictionary = {}
var _definitions: Dictionary = {}
var _caps: Dictionary = {}
var _cursor: float = 0.0
var _playing: bool = false
var _speed: float = 1.0

func load_document(doc: Dictionary, expected: Dictionary, definitions: Dictionary) -> bool:
	var validation: Dictionary = Drive3DReplayArchive.validate(doc, expected, definitions)
	if not validation.ok:
		return false
	_doc = validation.document
	_definitions = {}
	_caps = {}
	for id: String in definitions:
		var definition: Drive3DVehicleDefinition = definitions[id]
		_definitions[id] = definition.snapshot()
		_caps[id] = Codec.capabilities(expected.participants[id].capabilities)
	restart()
	return true

func participant_ids() -> Array:
	return _definitions.keys()

func capabilities(id: String) -> Drive3DBackendCapabilities:
	var caps: Drive3DBackendCapabilities = _caps.get(id)
	return caps.snapshot() if caps != null else null

func frame_count() -> int:
	return _doc.get("frames", []).size()

func cursor() -> float:
	return _cursor

func duration_seconds() -> float:
	return float(maxi(0, frame_count() - 1)) / 60.0

func is_playing() -> bool:
	return _playing

func play() -> void:
	_playing = frame_count() > 1 and _cursor < float(frame_count() - 1)

func pause() -> void:
	_playing = false

func restart() -> void:
	pause()
	_cursor = 0.0

func seek(frame: float) -> bool:
	if not is_finite(frame) or frame_count() == 0:
		return false
	_cursor = clampf(frame, 0.0, float(frame_count() - 1))
	if _cursor >= float(frame_count() - 1):
		pause()
	return true

func step(direction: int = 1) -> void:
	pause()
	if direction > 0:
		seek(floor(_cursor) + 1.0)
	elif direction < 0:
		seek(ceil(_cursor) - 1.0)

func set_speed(value: float) -> bool:
	if not Codec.number(value, 0.125, 8.0):
		return false
	_speed = value
	return true

func advance(delta: float) -> void:
	if _playing and is_finite(delta) and delta >= 0.0:
		seek(_cursor + delta * 60.0 * _speed)

func _entry(id: String, index: int) -> Dictionary:
	if not _definitions.has(id) or index < 0 or index >= frame_count():
		return {}
	return _doc.frames[index].actors[id]

func snapshot(id: String, interpolate_pose: bool = true) -> Drive3DVehicleState:
	var index: int = floori(_cursor)
	var entry: Dictionary = _entry(id, index)
	if entry.is_empty():
		return null
	var result: Drive3DVehicleState = Codec.read_state(entry.state, _definitions[id], _caps[id])
	if not interpolate_pose or index + 1 >= frame_count():
		return result
	var next: Drive3DVehicleState = Codec.read_state(_entry(id, index + 1).state, _definitions[id], _caps[id])
	if next.generation == result.generation and next.tick == result.tick + 1:
		result.pose = result.pose.interpolate_with(next.pose, _cursor - float(index))
	return result

## Telemetry is the exact lower committed frame (never invented interpolation).
func diagnostic(id: String) -> Dictionary:
	return _entry(id, floori(_cursor)).get("diagnostic", {}).duplicate(true)

func events(id: String) -> Array[Drive3DVehicleEvent]:
	var result: Array[Drive3DVehicleEvent] = []
	for row: Array in _entry(id, floori(_cursor)).get("events", []):
		result.append(Codec.read_event(row))
	return result
