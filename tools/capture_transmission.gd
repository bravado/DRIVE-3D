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
	root.size = Vector2i(844, 390)
	await frames(8)
	ok = (await capture("transmission-landscape")) and ok
	root.size = Vector2i(390, 844)
	await frames(8)
	ok = (await capture("transmission-portrait")) and ok
	ok = lab.host.shutdown() and ok
	if ok:
		print("DRIVE3D_TRANSMISSION_GRAPHICS_OK")
	else:
		push_error("Transmission rendering or GUI input acceptance failed")
	quit(0 if ok else 1)
