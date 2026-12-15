extends SceneTree

const Lab = preload("res://demos/driving_lab/chassis.tscn")

func _initialize() -> void:
	call_deferred("_run")

func frames(count: int) -> void:
	for n: int in range(count):
		await process_frame

func capture(name: String) -> bool:
	await frames(4)
	await RenderingServer.frame_post_draw
	var image: Image = root.get_texture().get_image()
	if image == null or image.is_empty():
		return false
	var path: String = ProjectSettings.globalize_path("res://build/evidence/" + name + ".png")
	if image.save_png(path) != OK:
		return false
	print("D3-05 GRAPHICAL ", name, " ", image.get_size())
	return true

func click(button: Control) -> void:
	var point: Vector2 = button.get_global_transform_with_canvas() * (button.size * 0.5)
	var motion := InputEventMouseMotion.new()
	motion.position = point
	motion.global_position = point
	root.push_input(motion, true)
	await process_frame
	for down: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = point
		event.global_position = point
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		root.push_input(event, true)
		await process_frame

func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://build/evidence"))
	root.size = Vector2i(1280, 720)
	var lab = Lab.instantiate()
	root.add_child(lab)
	await frames(8)
	var ok: bool = await capture("transmission-desktop-setup")
	lab._setup_scroll.ensure_control_visible(lab._automatic)
	await frames(4)
	print("D3-05 GRAPHICAL automatic rect=", lab._automatic.get_global_rect(), " scroll=", lab._setup_scroll.get_global_rect())
	await click(lab._automatic)
	await lab.host.tick_boundary
	await lab.host.tick_boundary
	var manual_ok: bool = not bool(lab.backend.drivetrain_diagnostic()["automatic"])
	print("D3-05 GRAPHICAL manual click=", manual_ok)
	ok = ok and manual_ok
	var button := lab.find_child("GearRequest4", true, false) as Button
	if button == null:
		quit(1)
		return
	await click(button)
	await lab.host.tick_boundary
	await lab.host.tick_boundary
	var shift_ok: bool = lab.actor.get_state().gear == 2
	print("D3-05 GRAPHICAL shift click=", shift_ok, " gear=", lab.actor.get_state().gear)
	ok = ok and shift_ok
	ok = (await capture("transmission-manual-shift")) and ok
	lab._select_camera(1)
	await lab.host.tick_boundary
	ok = (await capture("transmission-cockpit")) and ok
	var cockpit_ok: bool = lab._camera_label.text == "Camera: Cockpit" and lab._camera.global_position.distance_to(lab._visual.global_transform * lab._camera.get_profile().mount_m) < 0.001
	print("D3-05 GRAPHICAL cockpit=", cockpit_ok)
	ok = ok and cockpit_ok
	for mode: int in [2, 3, 4, 0]:
		lab._select_camera(mode)
		await lab.host.tick_boundary
		ok = (await capture("transmission-camera-%d" % mode)) and ok
	lab._open_assists()
	await frames(4)
	lab._assists_scroll.ensure_control_visible(lab._tc)
	await frames(4)
	await click(lab._tc)
	await lab.host.tick_boundary
	await lab.host.tick_boundary
	var assists_ok: bool = lab.definition.handling.traction_assist == 0.0 and lab._assists_status.text.contains("TC OFF")
	print("D3-05 GRAPHICAL assistance click=", assists_ok)
	ok = ok and assists_ok
	ok = (await capture("transmission-assists")) and ok
	root.size = Vector2i(844, 390)
	await frames(8)
	ok = (await capture("transmission-landscape")) and ok
	root.size = Vector2i(390, 844)
	await frames(8)
	ok = (await capture("transmission-portrait")) and ok
	# Shutdown is a clock mutation, so use the host boundary instead of
	# an arbitrary render frame with a pending physics step.
	await lab.host.tick_boundary
	var shutdown_ok: bool = lab.host.shutdown()
	print("D3-05 GRAPHICAL shutdown=", shutdown_ok)
	ok = shutdown_ok and ok
	if ok:
		print("DRIVE3D_TRANSMISSION_GRAPHICS_OK")
	else:
		push_error("Transmission rendering or GUI input acceptance failed")
	quit(0 if ok else 1)
