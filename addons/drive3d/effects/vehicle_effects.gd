class_name Drive3DVehicleEffects
extends Node3D
## Bounded, per-view world-space pools. All emission is fixed-tick driven.
@export var enabled: bool = true
@export_range(0, 512) var skid_budget: int = 96
@export_range(0, 128) var particle_budget: int = 32
@export_range(0, 16) var emissions_per_tick: int = 4
@export var detail_distance_m: float = 45.0
var observer_position_m: Vector3 = Vector3.ZERO
var _marks: Array[MeshInstance3D] = []
var _puffs: Array[MeshInstance3D] = []
var _life: Array[int] = []
var _prior: Dictionary = {}
var _cursor: int = 0
var _puff_cursor: int = 0
var _remaining: int = 0
var _last_tick: int = -1
var _mark_mesh := BoxMesh.new()
var _puff_mesh := SphereMesh.new()
var _mark_material := StandardMaterial3D.new()
var _puff_materials: Dictionary = {}

func _ready() -> void:
	_mark_mesh.size = Vector3.ONE
	_puff_mesh.radial_segments = 6
	_puff_mesh.rings = 3
	_mark_material.albedo_color = Color("#343434")
	_mark_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	for tag: StringName in [&"smoke", &"dust", &"gravel", &"impact", &"landing"]:
		var mat := StandardMaterial3D.new()
		mat.albedo_color = {&"smoke": Color("#b8bec2"), &"dust": Color("#c8a67e"), &"gravel": Color("#968c7e"), &"impact": Color("#e3bc79"), &"landing": Color("#b4a58e")}[tag]
		_puff_materials[tag] = mat
	for i: int in range(clampi(skid_budget, 0, 512)):
		_marks.append(_pool_node(_mark_mesh))
	for i: int in range(clampi(particle_budget, 0, 128)):
		_puffs.append(_pool_node(_puff_mesh))
		_life.append(0)

func _pool_node(mesh: Mesh) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	n.mesh = mesh
	n.top_level = true
	n.visible = false
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(n)
	return n

func clear() -> void:
	_prior.clear()
	_cursor = 0
	_puff_cursor = 0
	_remaining = 0
	_last_tick = -1
	for n: MeshInstance3D in _marks:
		n.visible = false
	for i: int in range(_puffs.size()):
		_puffs[i].visible = false
		_life[i] = 0

func active_marks() -> int:
	var count: int = 0
	for n: MeshInstance3D in _marks:
		if n.visible:
			count += 1
	return count

func active_particles() -> int:
	var count: int = 0
	for n: MeshInstance3D in _puffs:
		if n.visible:
			count += 1
	return count

func _mark(a: Vector3, b: Vector3, normal: Vector3, width: float) -> void:
	if _marks.is_empty() or _remaining <= 0:
		return
	var along: Vector3 = b-a
	var length: float = along.length()
	if length < 0.045 or length > 3.0:
		return
	var z: Vector3 = along.slide(normal).normalized()
	if z.length_squared() < 0.5:
		return
	var x: Vector3 = normal.cross(z).normalized()
	var n: MeshInstance3D = _marks[_cursor]
	_cursor = (_cursor+1) % _marks.size()
	n.global_transform = Transform3D(Basis(x*width, normal*0.012, z*length), (a+b)*0.5+normal*0.012)
	n.material_override = _mark_material
	n.visible = true
	_remaining -= 1

func _puff(point: Vector3, tag: StringName) -> void:
	if _puffs.is_empty() or _remaining <= 0 or not _puff_materials.has(tag):
		return
	var i: int = _puff_cursor
	_puff_cursor = (_puff_cursor+1) % _puffs.size()
	var n: MeshInstance3D = _puffs[i]
	n.global_transform = Transform3D(Basis.IDENTITY.scaled(Vector3.ONE*0.23), point)
	n.material_override = _puff_materials[tag]
	n.visible = true
	_life[i] = 24
	_remaining -= 1

func update_sample(state: Drive3DVehicleState, caps: Drive3DBackendCapabilities,
		tuning: Drive3DPresentationDefinition, paused: bool) -> void:
	if not enabled:
		clear()
		return
	if paused or state.tick == _last_tick:
		return
	var elapsed: int = 1 if _last_tick < 0 else clampi(state.tick-_last_tick, 1, 24)
	_last_tick = state.tick
	for i: int in range(_puffs.size()):
		if _life[i] > 0:
			_life[i] = maxi(0, _life[i]-elapsed)
			var n: MeshInstance3D = _puffs[i]
			n.visible = _life[i] > 0
			if n.visible:
				n.global_position += Vector3.UP*0.015*elapsed
				n.scale = Vector3.ONE*(0.23 + (24-_life[i])*0.025)
	_remaining = clampi(emissions_per_tick, 0, 16)
	if state.pose.origin.distance_to(observer_position_m) > maxf(1.0, detail_distance_m):
		_prior.clear()
		_remaining = 0
		return
	if not caps.supports(Drive3DBackendCapabilities.Feature.WHEEL_CONTACT):
		_prior.clear()
		return
	for i: int in range(state.wheels.size()):
		var w: Drive3DWheelState = state.wheels[i]
		if not w.grounded:
			_prior.erase(w.wheel_id)
			continue
		var tag: StringName = StringName(tuning.surface_tags.get(w.surface_id, &""))
		var slip: bool = caps.supports(Drive3DBackendCapabilities.Feature.TIRE_SLIP) and (absf(w.longitudinal_slip) > 0.30 or absf(w.lateral_slip_rad) > 0.23)
		if slip and tag == &"asphalt":
			if _prior.has(w.wheel_id):
				var old: Vector3 = _prior[w.wheel_id]
				_mark(old, w.contact_position_m, w.contact_normal, tuning.vehicle.wheels[i].width_m*0.65)
			_prior[w.wheel_id] = w.contact_position_m
			if state.tick % 5 == i % 5:
				_puff(w.contact_position_m + w.contact_normal*0.13, &"smoke")
		else:
			_prior.erase(w.wheel_id)
			if tag in [&"gravel", &"dirt", &"grass", &"sand"] and state.speed_m_s() > 3.0 and state.tick % 6 == i % 6:
				_puff(w.contact_position_m + w.contact_normal*0.13, &"gravel" if tag == &"gravel" else &"dust")

## Called only for an identity-checked, nonduplicate typed event.
func consume_event(event: Drive3DVehicleEvent, state: Drive3DVehicleState, caps: Drive3DBackendCapabilities) -> void:
	if not enabled or _remaining <= 0:
		return
	if event.kind == Drive3DVehicleEvent.Kind.COLLISION and caps.supports(Drive3DBackendCapabilities.Feature.COLLISION_EVENTS):
		if event.position_m.is_finite() and is_finite(event.impulse_ns) and event.impulse_ns > 0.0:
			_puff(event.position_m, &"impact")
	elif event.kind == Drive3DVehicleEvent.Kind.LANDED and caps.supports(Drive3DBackendCapabilities.Feature.AIRBORNE):
		for w: Drive3DWheelState in state.wheels:
			if w.grounded:
				_puff(w.contact_position_m, &"landing")
