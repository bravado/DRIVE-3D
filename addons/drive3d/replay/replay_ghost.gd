class_name Drive3DReplayGhost
extends Node3D
## Visual-only node: no CollisionObject3D, actor, controller, gameplay signal,
## clock reference, force application, or imported resource.
var _mesh: MeshInstance3D

func configure(definition: Drive3DVehicleDefinition, color: Color = Color(0.2, 0.85, 1.0, 0.38)) -> bool:
	if definition == null or not definition.validation_errors().is_empty():
		return false
	if is_instance_valid(_mesh):
		remove_child(_mesh)
		_mesh.queue_free()
	_mesh = MeshInstance3D.new()
	var geometry := BoxMesh.new()
	geometry.size = definition.chassis_size_m
	_mesh.mesh = geometry
	var material := StandardMaterial3D.new()
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = color
	_mesh.material_override = material
	_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_mesh)
	return true

func present(state: Drive3DVehicleState) -> void:
	visible = state != null and Drive3DContract.valid_pose(state.pose)
	if visible:
		global_transform = state.pose
