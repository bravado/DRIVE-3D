class_name Drive3DTrackBuilder
extends Node3D
## Builds static geometry only. Graph and gameplay resources remain untouched.
@export_flags_3d_physics var collision_layer: int = 1
@export_flags_3d_physics var collision_mask: int = 0
const SURFACE_META: StringName = &"drive3d_surface_id"

## Returns null on validation or import failure. Caller owns the detached root.
func build(definition: Drive3DTrackDefinition) -> Node3D:
	if definition == null or not definition.validate().is_empty():
		return null
	var result := Node3D.new()
	result.name = "TrackGeometry"
	for piece: Drive3DTrackPiece in definition.pieces:
		var group := Node3D.new()
		group.transform = piece.placement
		group.set_meta(&"drive3d_piece_id", piece.id)
		result.add_child(group)
		for strip_index: int in range(piece.strips.size()):
			var strip: Drive3DTrackStrip = piece.strips[strip_index]
			var mesh: ArrayMesh = strip.build_mesh()
			var body := StaticBody3D.new()
			body.collision_layer = collision_layer
			body.collision_mask = collision_mask
			body.set_meta(SURFACE_META, strip.surface_id)
			body.set_meta(&"drive3d_collision_id", StringName("%s:strip:%d" % [_collision_prefix(definition.id, piece.id), strip_index]))
			group.add_child(body)
			var visual := MeshInstance3D.new()
			visual.mesh = mesh
			var material := StandardMaterial3D.new()
			material.albedo_color = Color(0.28, 0.32, 0.38)
			visual.material_override = material
			body.add_child(visual)
			var collision := CollisionShape3D.new()
			collision.shape = mesh.create_trimesh_shape()
			body.add_child(collision)
		if piece.imported_scene != null:
			var imported: Node = piece.imported_scene.instantiate()
			if not imported is Node3D:
				imported.free()
				result.free()
				return null
			if not _configure_import(imported, piece.imported_surface_id, definition, _collision_prefix(definition.id, piece.id) + ":import:0"):
				imported.free()
				result.free()
				return null
			group.add_child(imported)
	return result

## Imported scenes are trusted, authored static scenes (GLB wrapper is recommended).
## A StaticBody3D may explicitly override the piece surface with a known ID.
func _configure_import(node: Node, default_surface: StringName, definition: Drive3DTrackDefinition, collision_id: String) -> bool:
	if node is CollisionObject3D and not node is StaticBody3D:
		return false
	if node is StaticBody3D:
		var body := node as StaticBody3D
		var value: Variant = body.get_meta(SURFACE_META, default_surface)
		if not (value is StringName or value is String):
			return false
		var id := StringName(value)
		if not Drive3DContract.valid_id(id) or definition.surface(id) == null:
			return false
		body.set_meta(SURFACE_META, id)
		body.set_meta(&"drive3d_collision_id", StringName(collision_id))
		body.collision_layer = collision_layer
		body.collision_mask = collision_mask
	for index: int in range(node.get_child_count()):
		if not _configure_import(node.get_child(index), default_surface, definition, collision_id + ":%d" % index):
			return false
	return true

static func surface_id(collider: Object) -> StringName:
	if not is_instance_valid(collider) or not collider.has_meta(SURFACE_META):
		return &""
	var value: Variant = collider.get_meta(SURFACE_META)
	if not (value is StringName or value is String):
		return &""
	var id := StringName(value)
	return id if Drive3DContract.valid_id(id) else &""

## Length prefixes avoid ambiguity for IDs containing delimiters.
static func _collision_prefix(track_id: StringName, piece_id: StringName) -> String:
	return "track:%d:%s:%d:%s" % [String(track_id).length(), track_id, String(piece_id).length(), piece_id]
