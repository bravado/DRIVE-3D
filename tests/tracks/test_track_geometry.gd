extends SceneTree
const Fixtures = preload("res://assets/track_pieces/fixtures.gd")
const VehicleFixture = preload("res://tests/contracts/fixture.gd")
var failures: int = 0

func expect(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var track: Drive3DTrackDefinition = Fixtures.definition()
	var imported := Drive3DTrackPiece.new()
	imported.id = &"imported"
	imported.placement.origin = Vector3(100, 0, 0)
	imported.imported_scene = load("res://assets/track_pieces/imported_pad.tscn") as PackedScene
	imported.imported_surface_id = &"asphalt"
	track.pieces.append(imported)
	var builder := Drive3DTrackBuilder.new()
	builder.collision_layer = 4
	var geometry: Node3D = builder.build(track)
	if geometry == null:
		expect(false, "geometry build failed")
		builder.free()
		quit(1)
		return
	root.add_child(geometry)
	# Each procedural strip owns a static mesh and collision with surface metadata.
	for group: Node in geometry.get_children():
		var piece: Drive3DTrackPiece = track.piece(group.get_meta(&"drive3d_piece_id"))
		if piece.imported_scene != null:
			var body: StaticBody3D = group.get_child(0).get_node("AuthoredCollider") as StaticBody3D
			expect(body != null and body.collision_layer == 4 and Drive3DTrackBuilder.surface_id(body) == &"asphalt", "imported collision metadata")
			expect(group.get_child(0).get_node_or_null("Visual") != null, "GLB visual")
			continue
		expect(group.get_child_count() == piece.strips.size(), "strip count")
		for node: Node in group.get_children():
			var body := node as StaticBody3D
			expect(body != null and body.collision_layer == 4 and Drive3DTrackBuilder.surface_id(body) == &"asphalt", "surface metadata")
			if body != null:
				var visual := body.get_child(0) as MeshInstance3D
				var collision := body.get_child(1) as CollisionShape3D
				expect(visual != null and visual.mesh != null and collision != null and collision.shape is ConcavePolygonShape3D, "mesh and collision")
	# Physics server readback: top surface, inverted underside, jump gap, imported collider.
	await physics_frame
	await physics_frame
	var world: PhysicsDirectSpaceState3D = root.world_3d.direct_space_state
	_ray(world, Vector3(0, 3, -10), Vector3(0, -3, -10), true, "straight collision")
	_ray(world, Vector3(-85, 3, -10), Vector3(-85, 9, -10), true, "inverted collision")
	_ray(world, Vector3(-65, 3, -38), Vector3(-65, -3, -38), false, "jump gap")
	_ray(world, Vector3(100, 3, -4), Vector3(100, -3, -4), true, "GLB authored collision")
	geometry.queue_free()
	await process_frame
	imported.imported_surface_id = &"unknown"
	expect(builder.build(track) == null, "unknown imported material rejected")
	builder.free()
	if failures == 0:
		print("DRIVE3D_TEST_OK")
	quit(0 if failures == 0 else 1)

func _ray(world: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3, hit: bool, message: String) -> void:
	var query := PhysicsRayQueryParameters3D.create(from, to, 4)
	var result: Dictionary = world.intersect_ray(query)
	expect((not result.is_empty()) == hit, message)
	if hit and not result.is_empty():
		var surface: StringName = Drive3DTrackBuilder.surface_id(result["collider"])
		expect(surface == &"asphalt", message + " surface")
		var clock := Drive3DSimulationClock.new()
		var backend := VehicleFixture.OtherBackend.new()
		backend.physical = true
		var actor: Drive3DVehicleActor = clock.spawn(&"contact_car", VehicleFixture.definition(), backend)
		if actor == null:
			expect(false, message + " actor spawn")
			return
		if not clock.begin_tick():
			expect(false, message + " begin tick")
			clock.shutdown()
			return
		var wheel: Drive3DWheelState = backend.candidate.wheels[0]
		wheel.surface_id = surface
		wheel.contact_position_m = result["position"]
		wheel.contact_normal = result["normal"]
		expect(wheel.is_valid(), message + " wheel contract")
		expect(clock.finish_tick(), message + " publish contact")
		var published: Drive3DWheelState = actor.get_state().wheels[0]
		expect(published.surface_id == surface and published.grounded and published.contact_normal.is_equal_approx(result["normal"]) and published.contact_position_m.is_equal_approx(result["position"]), message + " published world contact")
		var saw_surface: bool = false
		for event: Drive3DVehicleEvent in actor.drain_events():
			if event.kind == Drive3DVehicleEvent.Kind.SURFACE_CHANGED and event.surface_id == surface:
				saw_surface = true
		expect(saw_surface, message + " surface event")
		expect(clock.shutdown(), message + " shutdown")
