class_name Drive3DRaceDefinition
extends Resource

@export var race_id: StringName = &"race"
@export var track: Drive3DTrackDefinition
@export var stages: Array[Drive3DRaceStage] = []
@export var grid_spawn_ids: Array[StringName] = []
@export_range(1, 1000) var lap_count: int = 3
@export_range(0, 3600) var countdown_ticks: int = 180
## Zero disables the per-driver arcade deadline.
@export var initial_time_seconds: float = 0.0
@export var time_trial: bool = false

func checkpoint(id: StringName) -> Drive3DTrackCheckpoint:
	if track != null:
		for gate: Drive3DTrackCheckpoint in track.checkpoints:
			if gate != null and gate.id == id:
				return gate
	return null

func grid_pose(index: int, root: Transform3D = Transform3D.IDENTITY) -> Transform3D:
	if track != null and index >= 0 and index < grid_spawn_ids.size():
		for spawn: Drive3DTrackSpawn in track.spawns:
			if spawn != null and spawn.id == grid_spawn_ids[index]:
				return root * spawn.frame
	return root

func validation_errors() -> PackedStringArray:
	var errors := PackedStringArray()
	if not Drive3DContract.valid_id(race_id) or lap_count < 1 or lap_count > 1000 or countdown_ticks < 0 or countdown_ticks > 3600:
		errors.append("invalid race parameters")
	if not is_finite(initial_time_seconds) or initial_time_seconds < 0.0:
		errors.append("invalid deadline")
	if track == null:
		errors.append("missing track")
		return errors
	errors.append_array(track.validate())
	if stages.size() < 2 or stages[0] == null or stages[0].checkpoint_ids.size() != 1:
		errors.append("require a unique start/finish and at least one other stage")
	var seen: Dictionary = {}
	for stage: Drive3DRaceStage in stages:
		if stage == null or stage.checkpoint_ids.is_empty() or not is_finite(stage.extension_seconds) or stage.extension_seconds < 0.0:
			errors.append("invalid stage")
			continue
		for id: StringName in stage.checkpoint_ids:
			if seen.has(id) or checkpoint(id) == null:
				errors.append("duplicate or unknown checkpoint")
			seen[id] = true
	seen.clear()
	if grid_spawn_ids.is_empty():
		errors.append("empty grid")
	for id: StringName in grid_spawn_ids:
		var found: bool = false
		for spawn: Drive3DTrackSpawn in track.spawns:
			if spawn != null and spawn.id == id:
				found = true
				if not stages.is_empty() and stages[0] != null and stages[0].checkpoint_ids.size() == 1:
					var start: Drive3DTrackCheckpoint = checkpoint(stages[0].checkpoint_ids[0])
					if start != null and (start.frame.affine_inverse() * spawn.frame.origin).z <= 0.0:
						errors.append("grid must be behind start")
		if not found or seen.has(id):
			errors.append("unknown or duplicate grid slot")
		seen[id] = true
	return errors
