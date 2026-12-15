extends SceneTree
const Fixtures = preload("res://assets/track_pieces/fixtures.gd")
var failures: int = 0

func expect(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var track: Drive3DTrackDefinition = Fixtures.definition()
	expect(track.validate().is_empty(), str(track.validate()))
	if not track.validate().is_empty():
		quit(1)
		return
	for seam: Drive3DSocketLink in track.seams:
		var a: Drive3DTrackPiece = track.piece(seam.from_piece)
		var b: Drive3DTrackPiece = track.piece(seam.to_piece)
		for side: float in [-1.0, 1.0]:
			var end: Vector3 = a.placement * a.strips[0].edge(-1, side)
			var start: Vector3 = b.placement * b.strips[0].edge(0, side)
			expect(end.distance_to(start) < 0.001, "mesh seam")
		expect(seam.valid(a, b), "full socket continuity")
	_circuit()
	var graph: Drive3DTrackGraph = track.graph
	expect(graph.route(&"straight", &"hill") == [&"straight", &"curve", &"s_bend", &"hairpin", &"hill"], "route")
	expect(graph.route(&"hill", &"straight").is_empty(), "no implicit reverse")
	expect(graph.successors(&"intersection") == [&"branch", &"fork"], "sorted branching")
	expect(graph.route(&"intersection", &"branch") == [&"intersection", &"branch"], "branch route")
	expect(graph.maneuver(&"intersection", &"branch") == &"right", "maneuver metadata")
	expect(graph.route(&"intersection", &"bridge").is_empty(), "no implicit overpass connection")
	expect(graph.route(&"cross", &"bridge").is_empty(), "no implicit crossing connection")
	var cross: Drive3DTrackFrame = graph.sample(&"cross", 16.0)
	var bridge: Drive3DTrackFrame = graph.sample(&"bridge", 16.0)
	expect(Vector2(cross.pose.origin.x, cross.pose.origin.z).distance_to(Vector2(bridge.pose.origin.x, bridge.pose.origin.z)) < 0.001, "crossing X/Z")
	expect(absf(cross.pose.origin.y - bridge.pose.origin.y - (-8.0)) < 0.001, "crossing vertical separation")
	expect(graph.route(&"takeoff", &"landing").is_empty(), "default route excludes air")
	expect(graph.route(&"takeoff", &"landing", true) == [&"takeoff", &"jump", &"landing"], "explicit jump route")
	expect(track.piece(&"jump") == null, "jump is not geometry")
	expect(graph.sample(&"jump", 6.0).pose.origin.is_equal_approx(Vector3(-65, 0, -38)), "jump sample")
	expect(graph.sample(&"inverted", 5.0).pose.basis.y.dot(Vector3.DOWN) > 0.999, "inverted normal")
	expect(graph.sample(&"curve", graph.length_m(&"curve") / 2.0).pose.basis.y.dot(Vector3.UP) < 0.99, "banked normal")
	expect(graph.sample(&"hill", graph.length_m(&"hill") / 2.0).pose.origin.y > 4.9, "elevation")
	expect(graph.sample(&"missing", 0.0) == null and graph.sample(&"straight", NAN) == null, "invalid samples")
	expect(graph.sample(&"straight", -1.0).pose.origin.is_equal_approx(Vector3.ZERO), "clamp start")
	expect(graph.sample(&"straight", INF) == null, "nonfinite")
	var snapshot: Drive3DTrackFrame = graph.sample(&"straight", 0)
	snapshot.pose = Transform3D(Basis.IDENTITY, Vector3.ONE)
	expect(graph.sample(&"straight", 0).pose.origin == Vector3.ZERO, "fresh snapshot")
	var piece: Drive3DTrackPiece = track.piece(&"curve")
	var original: Transform3D = piece.placement
	piece.placement = original.rotated_local(Vector3.BACK, 0.5)
	expect(not track.validate().is_empty(), "reject rolled socket mismatch")
	piece.placement = original
	graph.links.append(Fixtures.link(&"cross", &"bridge"))
	expect(not track.validate().is_empty(), "reject discontinuous authored connection")
	graph.links.pop_back()
	graph.links.append(graph.links[0])
	expect(not track.validate().is_empty(), "reject duplicate connection")
	graph.links.pop_back()
	track.pieces.append(track.pieces[0])
	expect(not track.validate().is_empty(), "reject duplicate piece")
	track.pieces.pop_back()
	var strip: Drive3DTrackStrip = track.pieces[0].strips[0]
	strip.surface_id = &"unknown"
	expect(not track.validate().is_empty(), "reject unknown surface")
	strip.surface_id = &"asphalt"
	strip.width_m = NAN
	expect(not track.validate().is_empty(), "reject nonfinite width")
	strip.width_m = 8.0
	var frame: Transform3D = strip.spline.frames[0]
	strip.spline.frames[0] = Transform3D(Basis.from_scale(Vector3(1, -1, 1)), Vector3.ZERO)
	expect(not track.validate().is_empty(), "reject reflected basis")
	strip.spline.frames[0] = frame
	track.spawns[0].path_id = &"missing"
	expect(not track.validate().is_empty(), "reject invalid metadata reference")
	track.spawns[0].path_id = &"straight"
	expect(track.validate().is_empty(), "restored fixture")
	var filename: String = "user://d3_track_contract_test.tres"
	var saved: Error = ResourceSaver.save(track, filename)
	expect(saved == OK, "resource save")
	if saved == OK:
		var restored: Drive3DTrackDefinition = ResourceLoader.load(filename, "", ResourceLoader.CACHE_MODE_IGNORE) as Drive3DTrackDefinition
		expect(restored != null and restored.validate().is_empty(), "resource reload")
		if restored != null and restored.validate().is_empty():
			expect(restored.id == track.id and restored.checkpoints[0].id == &"start_gate" and restored.spawns[0].id == &"grid_1" and restored.racing_lines[0].id == &"ideal_start", "stable gameplay IDs")
			expect(restored.graph.route(&"intersection", &"branch") == graph.route(&"intersection", &"branch"), "stable route IDs")
		DirAccess.remove_absolute(ProjectSettings.globalize_path(filename))
	if failures == 0:
		print("DRIVE3D_TEST_OK")
	quit(0 if failures == 0 else 1)

func _circuit() -> void:
	var circuit := Drive3DTrackDefinition.new()
	circuit.id = &"closed_circuit"
	var surface := Drive3DSurfaceDefinition.new()
	surface.id = &"asphalt"
	circuit.surfaces.append(surface)
	circuit.graph = Drive3DTrackGraph.new()
	var placement := Transform3D.IDENTITY
	for i: int in range(4):
		var id := StringName("quarter_%d" % i)
		var piece: Drive3DTrackPiece = Fixtures.piece(id, &"curve", placement)
		circuit.pieces.append(piece)
		circuit.graph.paths.append(Fixtures.path(id, piece.strips[0].spline, placement))
		var next_id := StringName("quarter_%d" % ((i + 1) % 4))
		circuit.seams.append(Fixtures.seam(id, next_id))
		circuit.graph.links.append(Fixtures.link(id, next_id))
		placement = piece.placement * piece.socket(&"exit").frame
	expect(circuit.validate().is_empty(), "four quarters close in full 3D")
	expect(circuit.graph.route(&"quarter_3", &"quarter_1") == [&"quarter_3", &"quarter_0", &"quarter_1"], "closed circuit traversal")
