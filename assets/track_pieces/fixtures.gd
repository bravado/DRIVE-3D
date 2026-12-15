extends RefCounted
## Original procedural authoring fixtures; no dependency from the addon to this file.

static func _frame(point: Vector3, tangent: Vector3, bank: float = 0.0) -> Transform3D:
	var forward: Vector3 = tangent.normalized()
	var normal: Vector3 = Vector3.UP.rotated(forward, bank)
	return Drive3DTrackFrame.from_forward_normal(point, forward, normal)

static func spline(kind: StringName) -> Drive3DSampledSpline:
	var result := Drive3DSampledSpline.new()
	var n: int = 32
	for i: int in range(n + 1):
		var t: float = float(i) / n
		var p := Vector3(0, 0, -32.0 * t)
		var d := Vector3(0, 0, -32)
		var bank: float = 0.0
		match kind:
			&"curve", &"hairpin":
				var turn: float = PI * (0.5 if kind == &"curve" else 1.0)
				var a: float = turn * t
				var radius: float = 20.0
				p = Vector3(radius * (1.0 - cos(a)), 0, -radius * sin(a))
				d = Vector3(sin(a), 0, -cos(a))
				bank = 0.25 * sin(PI * t)
			&"s_bend":
				p.x = 7.0 * (1.0 - cos(TAU * t))
				d.x = 7.0 * TAU * sin(TAU * t)
				bank = 0.15 * sin(TAU * t)
			&"hill":
				p.y = 5.0 * sin(PI * t) * sin(PI * t)
				d.y = 5.0 * PI * sin(TAU * t)
			&"bridge":
				p.y = 8.0
			&"inverted":
				bank = PI
		result.frames.append(_frame(p, d, bank))
	return result

static func strip(kind: StringName) -> Drive3DTrackStrip:
	var result := Drive3DTrackStrip.new()
	result.spline = spline(kind)
	result.surface_id = &"asphalt"
	return result

static func socket(id: StringName, frame: Transform3D, entry: bool) -> Drive3DTrackSocket:
	var result := Drive3DTrackSocket.new()
	result.id = id
	result.frame = frame
	result.is_entry = entry
	return result

static func piece(id: StringName, kind: StringName, placement: Transform3D = Transform3D.IDENTITY) -> Drive3DTrackPiece:
	var result := Drive3DTrackPiece.new()
	result.id = id
	result.placement = placement
	var road: Drive3DTrackStrip = strip(kind)
	result.strips.append(road)
	result.sockets.append(socket(&"entry", road.spline.frames[0], true))
	result.sockets.append(socket(&"exit", road.spline.frames[-1], false))
	if kind == &"intersection":
		var cross: Drive3DTrackStrip = strip(&"straight")
		var offset := Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3(16, 0, -16))
		for i: int in range(cross.spline.frames.size()):
			cross.spline.frames[i] = offset * cross.spline.frames[i]
		result.strips.append(cross)
		result.sockets.append(socket(&"cross_entry", cross.spline.frames[0], true))
		result.sockets.append(socket(&"cross_exit", cross.spline.frames[-1], false))
	return result

static func path(id: StringName, source: Drive3DSampledSpline, placement: Transform3D = Transform3D.IDENTITY) -> Drive3DTrackPath:
	var result := Drive3DTrackPath.new()
	result.id = id
	result.spline = Drive3DSampledSpline.new()
	for frame: Transform3D in source.frames:
		result.spline.frames.append(placement * frame)
	result.surface_id = &"asphalt"
	return result

static func link(a: StringName, b: StringName, maneuver: StringName = &"straight") -> Drive3DNavigationLink:
	var result := Drive3DNavigationLink.new()
	result.from_id = a
	result.to_id = b
	result.maneuver = maneuver
	return result

static func seam(a: StringName, b: StringName) -> Drive3DSocketLink:
	var result := Drive3DSocketLink.new()
	result.from_piece = a
	result.from_socket = &"exit"
	result.to_piece = b
	result.to_socket = &"entry"
	return result

static func definition() -> Drive3DTrackDefinition:
	var result := Drive3DTrackDefinition.new()
	result.id = &"track_lab"
	var asphalt := Drive3DSurfaceDefinition.new()
	asphalt.id = &"asphalt"
	result.surfaces.append(asphalt)
	result.graph = Drive3DTrackGraph.new()
	var previous: Drive3DTrackPiece
	for kind: StringName in [&"straight", &"curve", &"s_bend", &"hairpin", &"hill"]:
		var current: Drive3DTrackPiece = piece(kind, kind)
		if previous != null:
			current.placement = Drive3DTrackSocket.placement(previous.placement * previous.socket(&"exit").frame, current.socket(&"entry").frame)
			result.seams.append(seam(previous.id, current.id))
			result.graph.links.append(link(previous.id, current.id))
		result.pieces.append(current)
		result.graph.paths.append(path(kind, current.strips[0].spline, current.placement))
		previous = current
	# Separate showcase: crossing decks share X/Z coordinates but never links.
	var junction: Drive3DTrackPiece = piece(&"intersection", &"intersection", Transform3D(Basis.IDENTITY, Vector3(-40, 0, 0)))
	var bridge: Drive3DTrackPiece = piece(&"bridge", &"bridge", junction.placement)
	result.pieces.append(junction)
	result.pieces.append(bridge)
	result.graph.paths.append(path(&"intersection", junction.strips[0].spline, junction.placement))
	result.graph.paths.append(path(&"cross", junction.strips[1].spline, junction.placement))
	result.graph.paths.append(path(&"bridge", bridge.strips[0].spline, bridge.placement))
	# Two authored outgoing routes; no automatic link to the crossing arm/deck.
	var fork_frame: Transform3D = junction.placement * junction.socket(&"exit").frame
	var fork: Drive3DTrackPiece = piece(&"fork", &"straight", fork_frame)
	var branch: Drive3DTrackPiece = piece(&"branch", &"curve", fork_frame)
	result.pieces.append(fork)
	result.pieces.append(branch)
	result.graph.paths.append(path(&"fork", fork.strips[0].spline, fork.placement))
	result.graph.paths.append(path(&"branch", branch.strips[0].spline, branch.placement))
	result.graph.links.append(link(&"intersection", &"fork"))
	result.graph.links.append(link(&"intersection", &"branch", &"right"))
	# Explicit jump guide, with no geometry in the gap.
	var takeoff: Drive3DTrackPiece = piece(&"takeoff", &"straight", Transform3D(Basis.IDENTITY, Vector3(-65, 0, 0)))
	var landing: Drive3DTrackPiece = piece(&"landing", &"straight", Transform3D(Basis.IDENTITY, Vector3(-65, 0, -44)))
	result.pieces.append(takeoff)
	result.pieces.append(landing)
	result.graph.paths.append(path(&"takeoff", takeoff.strips[0].spline, takeoff.placement))
	result.graph.paths.append(path(&"landing", landing.strips[0].spline, landing.placement))
	var air := Drive3DSampledSpline.new()
	air.frames.append(takeoff.placement * takeoff.socket(&"exit").frame)
	air.frames.append(landing.placement * landing.socket(&"entry").frame)
	var jump: Drive3DTrackPath = path(&"jump", air)
	jump.airborne = true
	jump.surface_id = &""
	result.graph.paths.append(jump)
	result.graph.links.append(link(&"takeoff", &"jump", &"jump"))
	result.graph.links.append(link(&"jump", &"landing", &"land"))
	var inverted: Drive3DTrackPiece = piece(&"inverted", &"inverted", Transform3D(Basis.IDENTITY, Vector3(-85, 6, 0)))
	result.pieces.append(inverted)
	result.graph.paths.append(path(&"inverted", inverted.strips[0].spline, inverted.placement))
	var checkpoint := Drive3DTrackCheckpoint.new()
	checkpoint.id = &"start_gate"
	checkpoint.frame = result.graph.sample(&"straight", 12.0).pose
	checkpoint.path_id = &"straight"
	result.checkpoints.append(checkpoint)
	var spawn := Drive3DTrackSpawn.new()
	spawn.id = &"grid_1"
	spawn.frame = result.graph.sample(&"straight", 3.0).pose.translated_local(Vector3(0, 0.5, 0))
	spawn.path_id = &"straight"
	result.spawns.append(spawn)
	var racing_line := Drive3DRacingLine.new()
	racing_line.id = &"ideal_start"
	racing_line.path_id = &"straight"
	racing_line.spline = result.graph.path(&"straight").spline
	result.racing_lines.append(racing_line)
	return result
