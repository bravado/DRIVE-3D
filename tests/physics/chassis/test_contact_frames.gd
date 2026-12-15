extends SceneTree

const Car = preload("res://demos/driving_lab/lab_car.gd")

var _ok: bool = true
var _world := Node3D.new()
var _host := Drive3DPhysicsHost.new()


func _initialize() -> void:
	call_deferred("_run")


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_ok = false
		print("D3-04 FAIL: ", message)


func _pad(pose: Transform3D, size: Vector3, metadata: Variant) -> void:
	var body := StaticBody3D.new()
	body.transform = pose.translated_local(Vector3(0, -size.y / 2.0, 0))
	body.set_meta(&"drive3d_surface_id", metadata)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	_world.add_child(body)


func _known(id: StringName) -> bool:
	return id == &"slope"


func _wait(count: int) -> void:
	for i: int in range(count):
		await _host.tick_boundary


func _custom_collision() -> PackedScene:
	var group := Node3D.new()
	var offset := Node3D.new()
	group.add_child(offset)
	offset.owner = group
	offset.position.y = -0.30
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.95, 0.08, 3.2)
	shape.shape = box
	offset.add_child(shape)
	shape.owner = group
	var packed := PackedScene.new()
	var error: Error = packed.pack(group)
	group.free()
	return packed if error == OK else null


func _run() -> void:
	root.add_child(_world)
	var slope := Transform3D(Basis(Vector3.BACK, 0.20), Vector3(0, 2, 0))
	_pad(slope, Vector3(28, 0.7, 30), &"slope")
	# A ceiling with local +Y pointing down. A ray from an inverted
	# chassis must report the real normal, never synthesize global up.
	var ceiling := Transform3D(Basis(Vector3.FORWARD, PI), Vector3(40, 5, 0))
	_pad(ceiling, Vector3(12, 0.7, 12), &"unknown")
	_pad(Transform3D(Basis.IDENTITY, Vector3(-40, 0, 0)), Vector3(12, 0.7, 12), 123)
	_world.add_child(_host)
	var definition: Drive3DVehicleDefinition = Car.definition()
	definition.collision_scene = _custom_collision()
	_expect(definition.collision_scene != null, "custom collision scene packing failed")
	var backend := Drive3DPhysicalDynamics.new()
	backend.host = _host
	backend.surface_exists = _known
	backend.wheel_mask = 3 # Include chassis layer to exercise explicit self exclusion.
	var inverted := Drive3DPhysicalDynamics.new()
	inverted.host = _host
	inverted.surface_exists = _known
	var malformed := Drive3DPhysicalDynamics.new()
	malformed.host = _host
	malformed.surface_exists = _known
	var actor: Drive3DVehicleActor = _host.clock.spawn(&"slope", definition, backend, null,
		slope.translated_local(Vector3(0, 0.72, 0)))
	var upside: Drive3DVehicleActor = _host.clock.spawn(&"ceiling", definition, inverted, null,
		ceiling.translated_local(Vector3(0, 0.67, 0)))
	var unknown: Drive3DVehicleActor = _host.clock.spawn(&"unknown", definition, malformed, null,
		Transform3D(Basis.IDENTITY, Vector3(-40, 0.72, 0)))
	if actor == null or upside == null or unknown == null:
		_host.shutdown()
		push_error("Contact frame actor spawn failed")
		quit(1)
		return
	await _wait(2)
	var state: Drive3DVehicleState = upside.get_state()
	_expect(state.grounded and not upside.is_faulted(), "inverted local ray missed ceiling")
	for wheel: Drive3DWheelState in state.wheels:
		_expect(wheel.grounded and wheel.contact_normal.dot(Vector3.DOWN) > 0.99, "inverted contact normal incorrect")
		_expect(wheel.surface_id == &"", "unresolved surface ID leaked")
	for wheel: Drive3DWheelState in unknown.get_state().wheels:
		_expect(wheel.grounded and wheel.surface_id == &"", "malformed metadata not sanitized")
	await _wait(20)
	_expect(not upside.get_state().grounded, "inverted car did not naturally lose contact")
	var airborne_event: bool = false
	for event: Drive3DVehicleEvent in upside.drain_events():
		airborne_event = airborne_event or event.kind == Drive3DVehicleEvent.Kind.AIRBORNE
	_expect(airborne_event, "missing natural airborne transition")
	for sample: Dictionary in inverted.force_samples():
		_expect(not sample["grounded"] and sample["suspension_force_n"] == Vector3.ZERO
			and sample["tangent_force_n"] == Vector3.ZERO, "force persisted after natural contact loss")
	_expect(_host.clock.despawn(&"ceiling") and _host.clock.despawn(&"unknown"), "fixture despawn rejected")
	await _wait(90)
	state = actor.get_state()
	_expect(not actor.is_faulted() and state.grounded and state.tick == _host.clock.tick(), "slope lost all contacts or faulted")
	var count: int = 0
	var sum_load: float = 0.0
	for wheel: Drive3DWheelState in state.wheels:
		if wheel.grounded:
			count += 1
			_expect(wheel.contact_normal.dot(slope.basis.y) > 0.995, "slope normal not from actual plane")
			_expect(wheel.surface_id == &"slope", "slope metadata unresolved")
	for sample: Dictionary in backend.force_samples():
		var force: Vector3 = sample["suspension_force_n"]
		var tangent: Vector3 = sample["tangent_force_n"]
		_expect(force.is_finite() and tangent.is_finite(), "nonfinite force")
		if sample["grounded"]:
			var normal: Vector3 = sample["normal"]
			_expect(force.dot(normal) >= 0.0 and force.cross(normal).length() < 0.05, "suspension force not along contact normal")
			_expect(absf(tangent.dot(normal)) < 0.05, "traction not tangent")
			_expect(force.length() <= definition.mass_kg * 9.81 * 4.0 + 0.05, "force cap exceeded")
			sum_load += force.length()
	_expect(count >= 2 and sum_load > 0.0, "insufficient slope support")
	print("D3-04 SLOPE tick=%d contacts=%d load=%.2f speed=%.4f normal=%s" % [
		state.tick, count, sum_load, state.speed_m_s(), slope.basis.y])
	# Debug data must be detached; modifying it must not corrupt backend.
	var copy: Array[Dictionary] = backend.force_samples()
	if not copy.is_empty():
		copy[0]["normal"] = Vector3(NAN, 0, 0)
		var original: Vector3 = backend.force_samples()[0]["normal"]
		_expect(original.is_finite(), "debug data aliases internal state")
	_expect(_host.shutdown(), "shutdown rejected")
	if _ok:
		print("DRIVE3D_TEST_OK")
	else:
		push_error("Contact frame regression failed")
	quit(0 if _ok else 1)
