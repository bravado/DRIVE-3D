extends SceneTree

func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var scene: PackedScene = load("res://demos/driving_lab/chassis.tscn") as PackedScene
	var lab: Node3D = scene.instantiate() as Node3D
	root.add_child(lab)
	var host: Drive3DPhysicsHost = lab.get("host") as Drive3DPhysicsHost
	var actor: Drive3DVehicleActor = lab.get("actor") as Drive3DVehicleActor
	if host == null or actor == null:
		push_error("Driving Lab failed to initialize")
		quit(1)
		return
	for i: int in range(100):
		await host.tick_boundary
	var camera: Camera3D = root.get_camera_3d()
	var hud: Label = lab.get("_hud") as Label
	var visual: Node3D = lab.get("_visual") as Node3D
	var debug: MeshInstance3D = lab.get("_debug") as MeshInstance3D
	var ok: bool = (not actor.is_faulted() and actor.get_state().grounded
		and actor.get_state().tick == host.clock.tick()
		and camera != null and camera.current and camera.global_position.is_finite()
		and hud != null and hud.text.contains("CONTACT") and visual != null
		and visual.get_child_count() >= 4 and debug != null and debug.mesh.get_surface_count() > 0)
	ok = host.shutdown() and ok
	if ok:
		print("DRIVE3D_TEST_OK")
	else:
		push_error("Driving Lab scene/physics regression failed")
	quit(0 if ok else 1)
