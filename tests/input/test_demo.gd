extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var scene := load("res://demos/input_lab/main.tscn") as PackedScene
	var instance: Node = scene.instantiate()
	root.add_child(instance)
	await process_frame
	var router := instance.get_node_or_null("InputRouter") as Drive3DInputRouter
	var ok: bool = router != null
	instance.queue_free()
	await process_frame
	if ok:
		print("DRIVE3D_TEST_OK")
	else:
		push_error("Input lab did not initialize")
	quit(0 if ok else 1)
