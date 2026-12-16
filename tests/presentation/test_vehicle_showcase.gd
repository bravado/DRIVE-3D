extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var scene := load("res://demos/vehicle_showcase/main.tscn") as PackedScene
	var demo: Node3D = scene.instantiate() as Node3D
	root.add_child(demo)
	var host: Drive3DPhysicsHost = demo.get("host") as Drive3DPhysicsHost
	var actors: Array = demo.get("actors")
	var views: Array = demo.get("views")
	var ok: bool = actors.size() == 3 and views.size() == 3
	for i: int in range(100):
		await host.tick_boundary
	for a: Drive3DVehicleActor in actors:
		ok = ok and a != null and not a.is_faulted() and a.get_state().grounded
	var camera: Camera3D = root.get_camera_3d()
	for viewport: Vector2i in [Vector2i(1280,720),Vector2i(390,844),Vector2i(844,390)]:
		root.size = viewport
		await process_frame
		demo.call("_layout")
		for mode: int in range(6):
			demo.call("_select_camera",mode)
			await host.tick_boundary
			await process_frame
			ok = ok and camera != null and camera.current and camera.global_transform.origin.is_finite()
			if mode == Drive3DCameraProfile.Mode.COCKPIT:
				var view: Drive3DVehiclePresentation = views[0]
				var profile: Drive3DCameraProfile = (camera as Drive3DVehicleCamera).get_profile()
				ok = ok and camera.global_position.distance_to(view.global_transform*profile.mount_m) < 0.03
	var panel: Control = demo.get("_panel") as Control
	ok = ok and panel != null and panel.size.x <= root.get_visible_rect().size.x
	ok = host.shutdown() and ok
	demo.queue_free()
	await process_frame
	if ok:
		print("DRIVE3D_TEST_OK")
	else:
		push_error("Vehicle Showcase lifecycle/camera/layout regression")
	quit(0 if ok else 1)
