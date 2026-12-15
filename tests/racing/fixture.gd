extends RefCounted

const VehicleFixture = preload("res://tests/contracts/fixture.gd")

class ScriptedBackend extends Drive3DVehicleDynamics:
	var target: Vector3
	var definition: Drive3DVehicleDefinition
	var candidate: Drive3DVehicleState

	func capabilities() -> Drive3DBackendCapabilities:
		return Drive3DBackendCapabilities.new()

	func configure(value: Drive3DVehicleDefinition, _id: StringName) -> bool:
		definition = value
		return true

	func reset_state(pose: Transform3D) -> Drive3DVehicleState:
		target = pose.origin
		return Drive3DVehicleDynamics.initial_state(definition, pose)

	func begin_step(_command: Drive3DDrivingCommand, previous: Drive3DVehicleState, _tick: int, delta: float) -> bool:
		candidate = previous
		candidate.linear_velocity_m_s = (target - previous.pose.origin) / delta
		candidate.pose.origin = target
		return true

	func finish_step() -> Drive3DVehicleState:
		return candidate

static func config() -> Drive3DRaceDefinition:
	var result := Drive3DRaceDefinition.new()
	result.track = Drive3DTrackDefinition.new()
	result.track.id = &"test_track"
	result.lap_count = 2
	result.countdown_ticks = 2
	for i: int in range(3):
		var gate := Drive3DTrackCheckpoint.new()
		gate.id = StringName("gate%d" % i)
		gate.frame.origin.z = -10.0 * i
		result.track.checkpoints.append(gate)
		var stage := Drive3DRaceStage.new()
		stage.checkpoint_ids.append(gate.id)
		result.stages.append(stage)
	for i: int in range(2):
		var spawn := Drive3DTrackSpawn.new()
		spawn.id = StringName("grid%d" % i)
		spawn.frame.origin = Vector3(float(i), 0, 5)
		result.track.spawns.append(spawn)
		result.grid_spawn_ids.append(spawn.id)
	return result

static func spawn(clock: Drive3DSimulationClock, config_value: Drive3DRaceDefinition, index: int, backend: ScriptedBackend) -> Drive3DVehicleActor:
	return clock.spawn(StringName("car%d" % index), VehicleFixture.definition(), backend, null, config_value.grid_pose(index))
