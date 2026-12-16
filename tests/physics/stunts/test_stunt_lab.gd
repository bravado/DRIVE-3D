extends SceneTree
const Lab = preload("res://demos/stunt_lab/main.tscn")
func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var lab = Lab.instantiate()
	root.add_child(lab)
	if lab.actor == null:
		quit(1)
		return
	for i: int in range(90):
		await lab.host.tick_boundary
	var ok: bool = lab.actor.get_state().grounded and not lab.actor.is_faulted() and lab._hud.text.contains("CONTACT")
	for index: int in range(12):
		lab._requested = index
		await lab.host.tick_boundary
		await lab.host.tick_boundary
		ok = lab._index == index and not lab.actor.is_faulted() and ok
		ok = lab._camera.global_position.is_finite() and ok
	ok = lab.host.shutdown() and ok
	if ok:
		print("DRIVE3D_TEST_OK")
	else:
		push_error("Stunt Lab scene or recovery failed")
	quit(0 if ok else 1)
