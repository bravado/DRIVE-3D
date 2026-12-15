extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var scene := load("res://demos/camera_lab/main.tscn") as PackedScene
	var instance: Node = scene.instantiate()
	root.add_child(instance)
	await physics_frame
	await process_frame
	var camera: Camera3D = root.get_camera_3d()
	var ok: bool = camera is Drive3DVehicleCamera and camera.current
	if camera is Drive3DVehicleCamera:
		ok = ok and camera.has_target()
	instance.queue_free()
	await process_frame
	if ok:
		print("DRIVE3D_TEST_OK")
	else:
		push_error("Camera lab startup failed")
	quit(0 if ok else 1)
