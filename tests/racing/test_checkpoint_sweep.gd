extends SceneTree

func _initialize() -> void:
	var frame := Transform3D.IDENTITY
	var hit: Dictionary = Drive3DCheckpointSweep.intersect(frame, 8.0, 4.0, Vector3(0, 0, 80), Vector3(0, 0, -20))
	var ok: bool = not hit.is_empty() and hit.get("direction") == 1 and is_equal_approx(float(hit.get("fraction", 0.0)), 0.8)
	hit = Drive3DCheckpointSweep.intersect(frame, 8.0, 4.0, Vector3(0, 0, -2), Vector3(0, 0, 2))
	ok = ok and hit.get("direction") == -1
	ok = ok and Drive3DCheckpointSweep.intersect(frame, 8.0, 4.0, Vector3(0, 6, 2), Vector3(0, 6, -2)).is_empty()
	ok = ok and Drive3DCheckpointSweep.intersect(frame, 8.0, 4.0, Vector3(5, 0, 2), Vector3(5, 0, -2)).is_empty()
	ok = ok and Drive3DCheckpointSweep.intersect(frame, 8.0, 4.0, Vector3.ZERO, Vector3.FORWARD).is_empty()
	ok = ok and not Drive3DCheckpointSweep.intersect(frame, 8.0, 4.0, Vector3.BACK, Vector3.ZERO).is_empty()
	frame = Transform3D(Basis(Vector3.RIGHT, PI * 0.75), Vector3(4, 20, -7))
	hit = Drive3DCheckpointSweep.intersect(frame, 8.0, 4.0, frame * Vector3(2, 1, 3), frame * Vector3(2, 1, -3))
	ok = ok and hit.get("direction") == 1 and is_equal_approx(float(hit.get("fraction", 0.0)), 0.5)
	ok = ok and Drive3DCheckpointSweep.intersect(frame, 8.0, 4.0, frame * Vector3(0, 3, 3), frame * Vector3(0, 3, -3)).is_empty()
	if ok:
		print("DRIVE3D_TEST_OK")
	else:
		push_error("3D directional sweep failed")
	quit(0 if ok else 1)
