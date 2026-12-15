extends SceneTree
const Fixtures = preload("res://assets/track_pieces/fixtures.gd")
const VehicleFixture = preload("res://tests/contracts/fixture.gd")
var failures: int = 0

func expect(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var track: Drive3DTrackDefinition = Fixtures.definition()
	var builder := Drive3DTrackBuilder.new()
	expect(track.validate().is_empty(), "valid baseline")
	var required: Array = [[track, &"id"], [track.surfaces[0], &"id"],
		[track.pieces[0], &"id"], [track.pieces[0].sockets[0], &"id"],
		[track.pieces[0].strips[0], &"surface_id"], [track.graph.paths[0], &"id"],
		[track.graph.links[0], &"from_id"], [track.graph.links[0], &"to_id"],
		[track.graph.links[0], &"maneuver"], [track.seams[0], &"from_piece"],
		[track.seams[0], &"from_socket"], [track.seams[0], &"to_piece"],
		[track.seams[0], &"to_socket"], [track.checkpoints[0], &"id"],
		[track.spawns[0], &"id"], [track.racing_lines[0], &"id"]]
	var optional: Array = [[track.graph.paths[0], &"surface_id"], [track.checkpoints[0], &"path_id"],
		[track.spawns[0], &"path_id"], [track.racing_lines[0], &"path_id"],
		[track.pieces[0], &"imported_surface_id"]]
	for field: Array in required + optional:
		var obj: Object = field[0]
		var property: StringName = field[1]
		var old: StringName = obj.get(property)
		var bad_values: Array[StringName] = [&" bad", &"bad ", &" ", &"\tbad", &"bad\n"]
		if required.has(field):
			bad_values.append(&"")
		for bad: StringName in bad_values:
			obj.set(property, bad)
			expect(not track.validate().is_empty(), "reject %s = %s" % [property, str(bad)])
			var unexpected: Node3D = builder.build(track)
			expect(unexpected == null, "reject before geometry publication")
			if unexpected != null:
				unexpected.free()
		if optional.has(field):
			obj.set(property, &"")
			expect(track.validate().is_empty(), "allow empty optional " + String(property))
		obj.set(property, old)
		expect(track.validate().is_empty(), "restored " + String(property))
	# Standalone resources reject malformed optional hints even without a graph.
	track.graph.paths[0].surface_id = &" asphalt"
	expect(not track.graph.paths[0].valid(), "standalone path validation")
	track.graph.paths[0].surface_id = &"asphalt"
	track.surfaces[0].effects_tags.append(&" dust")
	expect(not track.surfaces[0].valid(), "invalid surface effect tag")
	track.surfaces[0].effects_tags.clear()
	# Matching malformed definitions/references cannot bypass validation.
	track.surfaces[0].id = &" asphalt"
	track.pieces[0].strips[0].surface_id = &" asphalt"
	expect(not track.validate().is_empty(), "matching invalid surface ID")
	track.surfaces[0].id = &"asphalt"
	track.pieces[0].strips[0].surface_id = &"asphalt"
	# Imported collider override must be valid, not merely present.
	var imported := Drive3DTrackPiece.new()
	imported.id = &"imported_test"
	var body := StaticBody3D.new()
	body.set_meta(Drive3DTrackBuilder.SURFACE_META, "asphalt ")
	expect(Drive3DTrackBuilder.surface_id(body) == &"", "malformed collider lookup")
	var packed := PackedScene.new()
	expect(packed.pack(body) == OK, "pack trusted static body")
	body.free()
	imported.imported_scene = packed
	expect(not imported.valid(), "import requires surface ID")
	imported.imported_surface_id = &"asphalt"
	track.pieces.append(imported)
	expect(track.validate().is_empty(), "valid import reference")
	var unexpected_import: Node3D = builder.build(track)
	expect(unexpected_import == null, "reject malformed imported collider")
	if unexpected_import != null:
		unexpected_import.free()
	track.pieces.pop_back()
	# Both modules accept proper rotation (including inversion), reject scale/shear/reflection.
	var inverted: Transform3D = track.graph.sample(&"inverted", 5.0).pose
	var shear := Transform3D.IDENTITY
	shear.basis.y.x = 0.00005
	for pose: Transform3D in [inverted, shear, Transform3D(Basis.from_scale(Vector3(1, -1, 1)), Vector3.ZERO), Transform3D(Basis.from_scale(Vector3(2, 1, 1)), Vector3.ZERO)]:
		expect(Drive3DTrackFrame.valid_pose(pose) == Drive3DContract.valid_pose(pose), "shared rigid validation")
	expect(Drive3DContract.valid_pose(inverted) and inverted.basis.y.dot(Vector3.DOWN) > 0.999, "inverted proper pose")
	expect(not Drive3DTrackFrame.valid_pose(shear), "reject subtle shear")
	# Valid directed path and checkpoint IDs cross the vehicle API without remapping.
	var clock := Drive3DSimulationClock.new()
	var backend := VehicleFixture.OtherBackend.new()
	var actor: Drive3DVehicleActor = clock.spawn(&"assisted_car", VehicleFixture.definition(), backend, null, inverted)
	if actor != null and clock.begin_tick():
		backend.candidate.path_id = track.graph.path(&"inverted").id
		expect(clock.finish_tick(), "publish directed path")
		expect(actor.get_state().path_id == &"inverted", "directed ID unchanged")
		expect(clock.publish_checkpoint(&"assisted_car", track.checkpoints[0].id, 1), "publish checkpoint ID")
		expect(not clock.publish_checkpoint(&"assisted_car", &"invalid ", 1), "reject invalid checkpoint")
		var seen: bool = false
		for event: Drive3DVehicleEvent in actor.drain_events():
			if event.kind == Drive3DVehicleEvent.Kind.CHECKPOINT and event.subject_id == track.checkpoints[0].id:
				seen = true
		expect(seen, "checkpoint event preserves ID")
	else:
		expect(false, "assisted contract setup")
	expect(clock.shutdown(), "shutdown")
	var wheel := Drive3DWheelState.new()
	wheel.wheel_id = &"wheel"
	wheel.grounded = true
	wheel.contact_normal = Vector3.DOWN
	wheel.surface_id = &"asphalt "
	expect(not wheel.is_valid(), "invalid wheel surface rejected")
	wheel.surface_id = &""
	expect(wheel.is_valid(), "unknown grounded surface remains optional")
	builder.free()
	if failures == 0:
		print("DRIVE3D_TEST_OK")
	quit(0 if failures == 0 else 1)
