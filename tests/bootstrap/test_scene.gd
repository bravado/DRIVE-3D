extends SceneTree
## Instantiate the bootstrap scene and verify its readiness without gameplay.

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var scene: PackedScene = load("res://demos/bootstrap/main.tscn")
	var instance: Node = scene.instantiate()
	root.add_child(instance)
	await process_frame
	var camera: Camera3D = instance.get_node_or_null("Camera3D") as Camera3D
	var label: Label = instance.get_node_or_null("CanvasLayer/Title") as Label
	var ok: bool = camera != null and camera.current and label != null and label.text == "DRIVE-3D"
	instance.queue_free()
	await process_frame
	if ok:
		print("DRIVE3D_TEST_OK")
	else:
		push_error("Bootstrap scene missing camera or title")
	quit(0 if ok else 1)
