class_name Drive3DTrackStrip
extends Resource
## Physical ribbon only; no graph links or gameplay.
@export var spline: Drive3DSampledSpline
@export var width_m: float = 8.0
@export var surface_id: StringName = &""

func valid() -> bool:
	return spline != null and spline.valid() and is_finite(width_m) and width_m > 0.0 and Drive3DContract.valid_id(surface_id)

func edge(index: int, side: float) -> Vector3:
	var frame: Transform3D = spline.frames[index]
	return frame.origin + frame.basis.x * width_m * 0.5 * side

func build_mesh() -> ArrayMesh:
	if not valid():
		return null
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	for i: int in range(spline.frames.size()):
		vertices.append(edge(i, -1.0))
		vertices.append(edge(i, 1.0))
		normals.append(spline.frames[i].basis.y)
		normals.append(spline.frames[i].basis.y)
		if i > 0:
			var n: int = 2 * i
			indices.append_array(PackedInt32Array([n-2, n, n-1, n-1, n, n+1]))
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
