class_name Drive3DVehicleAudio
extends Node3D
## Five bounded voices per vehicle; no external samples, buses or autoloads.
## Playback is presentation only, including recorded snapshots.
@export var spatial: bool = true
@export_range(0.0, 1.0) var volume: float = 0.7
@export var muted: bool = false
var _voices: Array[Node] = []
var _gain: Array[float] = [0.0, 0.0, 0.0, 0.0, 0.0]
var _pitch: Array[float] = [1.0, 1.0, 1.0, 1.0, 1.0]
var _enabled: bool = false
var _streams: Array[AudioStreamWAV] = []
var _squeal: float = 0.0

## Periodic procedural PCM. Seedless deterministic harmonics, no game audio.
static func synth(kind: int, looped: bool) -> AudioStreamWAV:
	const RATE: int = 22050
	var count: int = RATE if looped else 3308
	var bytes := PackedByteArray()
	bytes.resize(count * 2)
	for i: int in range(count):
		var t: float = float(i) / RATE
		var wave: float
		match kind:
			0: wave = 0.45*sin(TAU*32*t) + 0.24*sin(TAU*64*t) + 0.14*sin(TAU*96*t)
			1: wave = 0.35*sin(TAU*96*t) + 0.25*sin(TAU*192*t) + 0.12*sin(TAU*288*t)
			2: wave = 0.40*sin(TAU*731*t + 2.0*sin(TAU*19*t)) + 0.18*sin(TAU*997*t)
			3: wave = 0.26*sin(TAU*67*t + 3.0*sin(TAU*89*t)) + 0.25*sin(TAU*317*t + sin(TAU*113*t))
			4: wave = (0.5*sin(TAU*110*t) + 0.3*sin(TAU*83*t)) * exp(-24*t)
			_: wave = (0.5*sin(TAU*55*t + 4*sin(TAU*231*t)) + 0.2*sin(TAU*143*t)) * exp(-18*t)
		if not looped:
			wave *= minf(1.0, t*200.0) * minf(1.0, (float(count-i)/RATE)*100.0)
		bytes.encode_s16(i*2, int(clampf(wave, -1.0, 1.0)*30000))
	var result := AudioStreamWAV.new()
	result.format = AudioStreamWAV.FORMAT_16_BITS
	result.mix_rate = RATE
	result.stereo = false
	result.data = bytes
	if looped:
		result.loop_mode = AudioStreamWAV.LOOP_FORWARD
		result.loop_end = count
	return result

func _ready() -> void:
	for i: int in range(6):
		_streams.append(synth(i, i < 4))
	for i: int in range(5):
		var player: Node
		if spatial:
			var p := AudioStreamPlayer3D.new()
			p.max_distance = 65.0
			p.unit_size = 5.0
			player = p
		else:
			player = AudioStreamPlayer.new()
		player.set("stream", _streams[i])
		player.set("volume_db", -80.0)
		add_child(player)
		_voices.append(player)

func silence() -> void:
	_enabled = false
	_gain.fill(0.0)
	_squeal = 0.0
	for p: Node in _voices:
		p.call("stop")

func update_sample(state: Drive3DVehicleState, caps: Drive3DBackendCapabilities,
		detail: Drive3DPresentationSample, tuning: Drive3DPresentationDefinition,
		shifted: bool, paused: bool) -> void:
	if paused or state == null or muted or not is_finite(volume) or volume <= 0.0:
		silence()
		return
	_enabled = true
	# Preserve the gain of an in-flight one-shot across committed samples.
	for i: int in range(4):
		_gain[i] = 0.0
	if caps.supports(Drive3DBackendCapabilities.Feature.DRIVETRAIN) and state.engine_rpm > 0.0:
		var high: float = clampf((state.engine_rpm - tuning.drivetrain.idle_rpm) / maxf(1.0, tuning.drivetrain.redline_rpm - tuning.drivetrain.idle_rpm), 0.0, 1.0)
		var load_value: float = detail.load_fraction if detail != null and detail.has_drivetrain_detail else 0.0
		var amplitude: float = 0.16 + load_value * 0.26
		_gain[0] = amplitude * (1.0-high)
		_gain[1] = amplitude * high
		_pitch[0] = clampf(state.engine_rpm / tuning.drivetrain.idle_rpm, 0.5, 4.0)
		_pitch[1] = clampf(state.engine_rpm / 3100.0, 0.5, 3.0)
		if detail != null and detail.has_drivetrain_detail:
			if detail.engine_braking:
				_gain[1] += 0.12
			if detail.limiter:
				_gain[1] *= 0.3 if state.tick % 6 < 3 else 1.0
		if shifted:
			one_shot(false, 0.28)
	var slip: float = 0.0
	var rolling: float = 0.0
	var rough: float = 0.0
	for w: Drive3DWheelState in state.wheels:
		if not caps.supports(Drive3DBackendCapabilities.Feature.WHEEL_CONTACT) or not w.grounded:
			continue
		if caps.supports(Drive3DBackendCapabilities.Feature.TIRE_SLIP):
			slip = maxf(slip, maxf(absf(w.longitudinal_slip), absf(w.lateral_slip_rad)))
		var tag: StringName = StringName(tuning.surface_tags.get(w.surface_id, &""))
		if tag != &"":
			rolling = maxf(rolling, clampf(state.speed_m_s()/20.0, 0.0, 1.0))
			if tag in [&"gravel", &"dirt", &"grass", &"sand"]:
				rough += 0.25
	_squeal = clampf((slip-0.18)*1.4, 0.0, 0.6)
	_gain[2] = _squeal
	_pitch[2] = 0.8 + _squeal
	_gain[3] = rolling * (0.09 + minf(rough, 1.0)*0.19)
	_pitch[3] = 0.6 + rolling*0.9 + minf(rough, 1.0)*0.3
	_apply()

func one_shot(impact: bool, strength: float) -> void:
	if muted or not _enabled or _voices.size() != 5 or not is_finite(strength):
		return
	var p: Node = _voices[4]
	p.call("stop")
	p.set("stream", _streams[5 if impact else 4])
	_gain[4] = clampf(strength, 0.0, 1.0)
	p.set("volume_db", linear_to_db(maxf(0.0001, clampf(volume, 0.0, 1.0)*_gain[4])))
	p.call("play")

func _apply() -> void:
	if not _enabled or muted:
		silence()
		return
	for i: int in range(mini(4, _voices.size())):
		var p: Node = _voices[i]
		var gain: float = _gain[i] * clampf(volume, 0.0, 1.0)
		if gain <= 0.0001:
			p.call("stop")
		else:
			p.set("volume_db", linear_to_db(gain))
			p.set("pitch_scale", _pitch[i])
			if not bool(p.get("playing")):
				p.call("play")

func _process(_delta: float) -> void:
	if muted or volume <= 0.0 or not is_finite(volume):
		silence()
	else:
		_apply()
		if _voices.size() == 5:
			_voices[4].set("volume_db", linear_to_db(maxf(0.0001,clampf(volume,0.0,1.0)*_gain[4])))

func voice_count() -> int:
	return _voices.size()

func active_voice_count() -> int:
	var count: int = 0
	for p: Node in _voices:
		if bool(p.get("playing")):
			count += 1
	return count

func _exit_tree() -> void:
	silence()
