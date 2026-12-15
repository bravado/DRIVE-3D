class_name Drive3DTrackDefinition
extends Resource
@export var id: StringName = &""
@export var schema_version: int = 1
@export var surfaces: Array[Drive3DSurfaceDefinition] = []
@export var pieces: Array[Drive3DTrackPiece] = []
@export var seams: Array[Drive3DSocketLink] = []
@export var graph: Drive3DTrackGraph
@export var checkpoints: Array[Drive3DTrackCheckpoint] = []
@export var spawns: Array[Drive3DTrackSpawn] = []
@export var racing_lines: Array[Drive3DRacingLine] = []

func piece(piece_id: StringName) -> Drive3DTrackPiece:
	for item: Drive3DTrackPiece in pieces:
		if item != null and item.id == piece_id:
			return item
	return null

func surface(surface_id: StringName) -> Drive3DSurfaceDefinition:
	for item: Drive3DSurfaceDefinition in surfaces:
		if item != null and item.id == surface_id:
			return item
	return null

func _path_exists(path_id: StringName) -> bool:
	return path_id == &"" or (Drive3DContract.valid_id(path_id) and graph != null and graph.path(path_id) != null)

func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	if not Drive3DContract.valid_id(id) or schema_version != 1:
		errors.append("invalid track ID or schema")
	var ids: Dictionary = {}
	for item: Drive3DSurfaceDefinition in surfaces:
		if item == null or not item.valid() or ids.has(item.id):
			errors.append("invalid or duplicate surface")
		else:
			ids[item.id] = true
	ids.clear()
	for item: Drive3DTrackPiece in pieces:
		if item == null or not item.valid() or ids.has(item.id):
			errors.append("invalid or duplicate piece")
			continue
		ids[item.id] = item
		for strip: Drive3DTrackStrip in item.strips:
			if surface(strip.surface_id) == null:
				errors.append("unknown strip surface")
		if item.imported_scene != null and surface(item.imported_surface_id) == null:
			errors.append("unknown imported surface")
	var linked: Dictionary = {}
	for seam: Drive3DSocketLink in seams:
		if seam == null:
			errors.append("null seam")
			continue
		var a: Array = [seam.from_piece, seam.from_socket]
		var b: Array = [seam.to_piece, seam.to_socket]
		if linked.has(a) or linked.has(b) or not seam.valid(ids.get(seam.from_piece), ids.get(seam.to_piece)):
			errors.append("invalid or reused physical socket seam")
		linked[a] = true
		linked[b] = true
	if graph != null:
		errors.append_array(graph.validate())
		for item: Drive3DTrackPath in graph.paths:
			if item != null and item.surface_id != &"" and surface(item.surface_id) == null:
				errors.append("unknown path surface hint")
	# Gameplay marker IDs are globally unique within this metadata layer.
	ids.clear()
	for item: Drive3DTrackCheckpoint in checkpoints:
		if item == null or not item.valid() or ids.has(item.id) or not _path_exists(item.path_id):
			errors.append("invalid or duplicate checkpoint")
		else:
			ids[item.id] = true
	for item: Drive3DTrackSpawn in spawns:
		if item == null or not item.valid() or ids.has(item.id) or not _path_exists(item.path_id):
			errors.append("invalid or duplicate spawn")
		else:
			ids[item.id] = true
	for item: Drive3DRacingLine in racing_lines:
		if item == null or not item.valid() or ids.has(item.id) or not _path_exists(item.path_id):
			errors.append("invalid or duplicate racing line")
		else:
			ids[item.id] = true
	return errors
