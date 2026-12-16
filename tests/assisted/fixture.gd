extends RefCounted

const Consumer = preload("res://demos/contracts/consumer.gd")

static func line(graph: Drive3DTrackGraph, id: StringName, a: Vector3, b: Vector3) -> void:
	var path := Drive3DTrackPath.new()
	path.id = id
	path.width_m = 4.0
	path.spline = Drive3DSampledSpline.new()
	var forward: Vector3 = (b - a).normalized()
	path.spline.frames = [Drive3DTrackFrame.from_forward_normal(a, forward, Vector3.UP),
		Drive3DTrackFrame.from_forward_normal(b, forward, Vector3.UP)]
	graph.paths.append(path)

static func link(graph: Drive3DTrackGraph, a: StringName, b: StringName, direction: StringName = &"straight") -> void:
	var edge := Drive3DNavigationLink.new()
	edge.from_id = a
	edge.to_id = b
	edge.maneuver = direction
	graph.links.append(edge)

static func backend(graph: Drive3DTrackGraph, path: StringName, offset: float, traffic: Drive3DLogicalTraffic = null) -> Drive3DAssistedDynamics:
	var result := Drive3DAssistedDynamics.new()
	result.graph = graph
	result.start_path = path
	result.start_distance_m = offset
	result.traffic = traffic
	return result

static func tick(clock: Drive3DSimulationClock, traffic: Drive3DLogicalTraffic, actors: Array[Drive3DVehicleActor]) -> bool:
	return traffic.prepare(clock.tick() + 1, actors) and clock.advance()

static func definition() -> Drive3DVehicleDefinition:
	return Consumer.definition()
