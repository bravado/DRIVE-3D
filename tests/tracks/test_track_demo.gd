extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var scene := load("res://demos/track_lab/main.tscn") as PackedScene
	var instance: Node = scene.instantiate()
	root.add_child(instance)
	await process_frame
	var camera := instance.get_node_or_null("Camera3D") as Camera3D
	var ok: bool = camera != null and camera.current and instance.get_node_or_null("TrackGeometry") != null
	instance.queue_free()
	await process_frame
	if ok:
		print("DRIVE3D_TEST_OK")
	else:
		push_error("Track lab scene did not build")
	quit(0 if ok else 1)
