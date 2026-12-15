extends SceneTree

const Consumer = preload("res://demos/contracts/consumer.gd")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var ok: bool = Consumer.run()
	if ok:
		print("DRIVE3D_TEST_OK")
	else:
		push_error("Contract consumer failed")
	quit(0 if ok else 1)
