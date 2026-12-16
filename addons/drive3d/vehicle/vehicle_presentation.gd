class_name Drive3DVehiclePresentation
extends Node3D
## A view of one stream of committed snapshots. Never owns a dynamics body,
## controller, clock or gameplay event signal. Call clear_target on stream swap.
var audio := Drive3DVehicleAudio.new()
var effects := Drive3DVehicleEffects.new()
var _tuning: Drive3DPresentationDefinition
var _paint := StandardMaterial3D.new()
var _trim := StandardMaterial3D.new()
var _glass := StandardMaterial3D.new()
var _cabin := Node3D.new()
var _interior := Node3D.new()
var _steering := Node3D.new()
var _wheels: Array[Node3D] = []
var _spinners: Array[Node3D] = []
var _brake_lamps: Array[StandardMaterial3D] = []
var _reverse_lamps: Array[StandardMaterial3D] = []
var _indicator_lamps: Array[StandardMaterial3D] = []
var _previous: Drive3DVehicleState
var _current: Drive3DVehicleState
var _previous_spin: Array[float] = []
var _spin: Array[float] = []
var _event_sequence: int = -1
var _logical_indicator: Drive3DPresentationSample.Indicator = Drive3DPresentationSample.Indicator.OFF
var _logical_indicator_since: int = -1
var _paused: bool = false
var _caps: Drive3DBackendCapabilities

func _init() -> void:
	add_child(_cabin)
	add_child(_interior)
	_interior.add_child(_steering)
	add_child(audio)
	add_child(effects)

func configure(value: Drive3DPresentationDefinition) -> bool:
	if _tuning != null or value == null or not value.validation_errors().is_empty():
		return false
	_tuning = value.snapshot()
	_paint.albedo_color = _tuning.paint
	_trim.albedo_color = _tuning.trim
	_glass.albedo_color = _tuning.glass
	_glass.metallic = 0.18
	_paint.roughness = 0.68
	var size_m: Vector3 = _tuning.vehicle.chassis_size_m
	_mesh(self, _tuning.chassis_mesh, Vector3.ZERO, _paint)
	_cabin.name = "ExteriorCabin"
	_mesh(_cabin, _tuning.cabin_mesh, _tuning.cabin_position_m, _glass)
	_mesh(_cabin, _tuning.roof_mesh, _tuning.roof_position_m, _paint)
	_box(self, Vector3(size_m.x*0.98, 0.12, 0.12), Vector3(0,-0.13,-size_m.z/2), _trim)
	_box(self, Vector3(size_m.x*0.98, 0.12, 0.12), Vector3(0,-0.13,size_m.z/2), _trim)
	if _tuning.stripe:
		_box(self, Vector3(size_m.x*0.22, 0.012, size_m.z*0.30), Vector3(0,size_m.y/2+0.01,-size_m.z*0.29), _trim)
	if _tuning.spoiler:
		for side: float in [-1.0, 1.0]:
			_box(self, Vector3(0.09,0.20,0.16), Vector3(side*size_m.x*0.31, size_m.y/2+0.10, size_m.z*0.39), _trim)
		_box(self, Vector3(size_m.x*0.95,0.07,0.34), Vector3(0,size_m.y/2+0.22,size_m.z*0.39), _paint)
	_interior.name = "CockpitInterior"
	_box(_interior, Vector3(size_m.x*0.79,0.10,0.38), _tuning.dashboard_position_m, _trim)
	var binnacle: Vector3 = _tuning.dashboard_position_m + Vector3(_tuning.cockpit_eye_m.x,0.064,0)
	_box(_interior, Vector3(0.32,0.05,0.18), binnacle, _glass)
	_steering.position = _tuning.steering_position_m
	var rim := TorusMesh.new()
	rim.inner_radius = 0.095
	rim.outer_radius = 0.125
	rim.rings = 12
	rim.ring_segments = 6
	_mesh(_steering, rim, Vector3.ZERO, _trim).rotation.x = PI/2.0
	_box(_steering, Vector3(0.22,0.035,0.03), Vector3.ZERO, _trim)
	_interior.visible = false
	for side: float in [-1.0, 1.0]:
		var front: Vector3 = _tuning.front_lamp_m
		front.x *= side
		var rear: Vector3 = _tuning.rear_lamp_m
		rear.x *= side
		_box(self, Vector3(0.24,0.11,0.055), front, _lamp(Color("#fff0bf"), true))
		var brake := _lamp(Color("#e52a36"), false)
		_brake_lamps.append(brake)
		_box(self, Vector3(0.24,0.11,0.055), rear, brake)
		var reverse := _lamp(Color("#f6f3e4"), false)
		_reverse_lamps.append(reverse)
		_box(self, Vector3(0.10,0.08,0.055), rear - Vector3(side*0.19,0,0), reverse)
		var indicator := _lamp(Color("#ffb237"), false)
		_indicator_lamps.append(indicator)
		_box(self, Vector3(0.10,0.08,0.055), rear + Vector3(side*0.18,0,0), indicator)
		_box(self, Vector3(0.10,0.08,0.055), front + Vector3(side*0.18,0,0), indicator)
	for w: Drive3DWheelDefinition in _tuning.vehicle.wheels:
		var pivot := Node3D.new()
		pivot.name = w.wheel_id
		pivot.position = w.mount_position_m - Vector3.UP*w.suspension_travel_m
		add_child(pivot)
		var spinner := Node3D.new()
		pivot.add_child(spinner)
		_wheels.append(pivot)
		_spinners.append(spinner)
		_spin.append(0.0)
		_previous_spin.append(0.0)
		if _tuning.wheel_mesh != null:
			_mesh(spinner, _tuning.wheel_mesh, Vector3.ZERO, _trim)
		else:
			var tire := CylinderMesh.new()
			tire.top_radius = w.radius_m
			tire.bottom_radius = w.radius_m
			tire.height = w.width_m
			tire.radial_segments = 12
			tire.rings = 1
			_mesh(spinner, tire, Vector3.ZERO, _trim).rotation.z = PI/2.0
			var hub := CylinderMesh.new()
			hub.top_radius = w.radius_m*0.55
			hub.bottom_radius = w.radius_m*0.55
			hub.height = w.width_m+0.015
			hub.radial_segments = 8
			hub.rings = 1
			var metal := StandardMaterial3D.new()
			metal.albedo_color = Color("#aab8bd")
			_mesh(spinner, hub, Vector3.ZERO, metal).rotation.z = PI/2.0
			_box(spinner, Vector3(w.width_m+0.025,0.04,w.radius_m*0.75), Vector3.ZERO, _trim)
	audio.position = _tuning.engine_socket_m
	var exhaust := Marker3D.new()
	exhaust.name = "ExhaustSocket"
	exhaust.position = _tuning.exhaust_socket_m
	add_child(exhaust)
	return true

func _mesh(parent: Node3D, mesh: Mesh, at: Vector3, material: Material) -> MeshInstance3D:
	var result := MeshInstance3D.new()
	result.mesh = mesh
	result.material_override = material
	result.position = at
	parent.add_child(result)
	return result

func _box(parent: Node3D, size_m: Vector3, at: Vector3, material: Material) -> MeshInstance3D:
	return _mesh(parent, Drive3DVehicleModels.box_mesh(size_m), at, material)

func _lamp(color: Color, active: bool) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color.darkened(0.40)
	m.emission = color
	m.emission_enabled = active
	return m

func set_paint(color: Color) -> void:
	if Vector4(color.r,color.g,color.b,color.a).is_finite():
		_paint.albedo_color = color

func paint_color() -> Color:
	return _paint.albedo_color

func set_cockpit_view(enabled: bool) -> void:
	_cabin.visible = not enabled
	_interior.visible = enabled

func wheel_pivot(index: int) -> Node3D:
	return _wheels[index] if index >= 0 and index < _wheels.size() else null

func wheel_spin_rad(index: int) -> float:
	return _spin[index] if index >= 0 and index < _spin.size() else 0.0

func clear_target() -> void:
	_current = null
	_previous = null
	_event_sequence = -1
	_logical_indicator = Drive3DPresentationSample.Indicator.OFF
	_logical_indicator_since = -1
	_spin.fill(0.0)
	_previous_spin.fill(0.0)
	audio.silence()
	effects.clear()
	visible = false
	_lights(null, null, null)

func _lights(state: Drive3DVehicleState, caps: Drive3DBackendCapabilities, detail: Drive3DPresentationSample) -> void:
	var brake: bool = detail != null and detail.has_brake and detail.brake_fraction > 0.01
	var reverse: bool = state != null and caps != null and caps.supports(Drive3DBackendCapabilities.Feature.DRIVETRAIN) and state.gear == -1
	var indicator: Drive3DPresentationSample.Indicator = _logical_indicator
	var since: int = _logical_indicator_since
	if detail != null and detail.has_indicator:
		indicator = detail.indicator
		since = detail.indicator_since_tick
	var blink: bool = state != null and indicator != Drive3DPresentationSample.Indicator.OFF and (state.tick - maxi(0, since)) % 60 < 30
	for i: int in range(_brake_lamps.size()):
		_brake_lamps[i].emission_enabled = brake
		_reverse_lamps[i].emission_enabled = reverse
		_indicator_lamps[i].emission_enabled = blink and (indicator == Drive3DPresentationSample.Indicator.HAZARD or (i == 0 and indicator == Drive3DPresentationSample.Indicator.LEFT) or (i == 1 and indicator == Drive3DPresentationSample.Indicator.RIGHT))

## Invoke at committed boundary only, or with a detached replay snapshot.
## Rewind, generation/actor change and skipped frames snap instead of inventing motion.
func present(state: Drive3DVehicleState, caps: Drive3DBackendCapabilities,
		detail: Drive3DPresentationSample = null, events: Array[Drive3DVehicleEvent] = [],
		paused: bool = false) -> bool:
	if _tuning == null or state == null or caps == null or not caps.is_valid() or not Drive3DContract.valid_id(state.actor_id) or state.tick < 0 or state.generation < 0 or not state.is_valid_for(_tuning.vehicle, caps):
		clear_target()
		return false
	if detail != null and not detail.matches(state):
		detail = null
	var identity_changed: bool = _current == null or state.actor_id != _current.actor_id or state.generation != _current.generation or state.tick < _current.tick
	var same_tick: bool = not identity_changed and state.tick == _current.tick
	var consecutive: bool = not identity_changed and state.tick == _current.tick+1
	var contiguous: bool = consecutive and not _paused and not paused
	if identity_changed:
		clear_target()
	if not same_tick:
		_previous = _current if contiguous else state.snapshot()
		_current = state.snapshot()
		_caps = caps.snapshot()
		_previous_spin.assign(_spin)
		if contiguous and caps.supports(Drive3DBackendCapabilities.Feature.WHEEL_KINEMATICS):
			for i: int in range(_spin.size()):
				_spin[i] = fposmod(_spin[i] - state.wheels[i].angular_speed_rad_s*Drive3DContract.DELTA_SECONDS, TAU)
		elif not contiguous:
			_previous_spin.assign(_spin)
			effects.clear()
	if same_tick and paused:
		_previous = _current.snapshot()
		_previous_spin.assign(_spin)
	visible = true
	_paused = paused
	if not consecutive and not same_tick:
		_logical_indicator = Drive3DPresentationSample.Indicator.OFF
		_logical_indicator_since = -1
	var shifted: bool = contiguous and caps.supports(Drive3DBackendCapabilities.Feature.DRIVETRAIN) and _previous.gear != state.gear
	audio.update_sample(state, caps, detail, _tuning, shifted, paused)
	effects.update_sample(state, caps, _tuning, paused)
	# No side effects on reset/rewind, repeated ticks or pause. Event order is
	# supplied by the host (single actor's drained events, ascending sequence).
	for event: Drive3DVehicleEvent in events:
		if event == null or event.actor_id != state.actor_id or event.generation != state.generation or event.tick != state.tick or event.sequence <= _event_sequence:
			continue
		_event_sequence = event.sequence
		if event.kind == Drive3DVehicleEvent.Kind.LOGICAL_INDICATOR_CHANGED and caps.kind == Drive3DBackendCapabilities.Kind.ASSISTED and event.is_valid_logical(state.tick):
			_logical_indicator = Drive3DPresentationSample.Indicator.LEFT if event.indicator == &"left" else (Drive3DPresentationSample.Indicator.RIGHT if event.indicator == &"right" else Drive3DPresentationSample.Indicator.OFF)
			_logical_indicator_since = event.indicator_since_tick
		if not contiguous:
			continue
		effects.consume_event(event, state, caps)
		if event.kind == Drive3DVehicleEvent.Kind.COLLISION and caps.supports(Drive3DBackendCapabilities.Feature.COLLISION_EVENTS) and event.position_m.is_finite() and is_finite(event.impulse_ns) and event.impulse_ns > 0.0:
			audio.one_shot(true, clampf(event.impulse_ns/2000.0,0.05,1.0))
	_lights(state, caps, detail)
	render(1.0)
	return true

## Render interpolation uses the same alpha as the host's camera. No events/audio.
func render(alpha: float) -> void:
	if _current == null or _previous == null or not is_finite(alpha):
		return
	var t: float = 1.0 if _paused else clampf(alpha,0.0,1.0)
	global_transform = _previous.pose.interpolate_with(_current.pose,t)
	var steering_angle: float = 0.0
	for i: int in range(_wheels.size()):
		var w: Drive3DWheelDefinition = _tuning.vehicle.wheels[i]
		var a: Drive3DWheelState = _previous.wheels[i]
		var b: Drive3DWheelState = _current.wheels[i]
		var compression: float = lerpf(a.suspension_compression_m,b.suspension_compression_m,t) if _caps.supports(Drive3DBackendCapabilities.Feature.SUSPENSION) else 0.0
		var angle: float = lerpf(a.steering_angle_rad,b.steering_angle_rad,t) if _caps.supports(Drive3DBackendCapabilities.Feature.WHEEL_KINEMATICS) else 0.0
		_wheels[i].position = w.mount_position_m - Vector3.UP*(w.suspension_travel_m-compression)
		_wheels[i].rotation.y = -angle
		_spinners[i].rotation.x = lerp_angle(_previous_spin[i],_spin[i],t)
		if w.steerable:
			steering_angle = angle
	_steering.rotation.z = -steering_angle*3.0
