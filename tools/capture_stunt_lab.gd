extends SceneTree

const Lab = preload("res://demos/stunt_lab/main.tscn")

func _initialize() -> void:
	call_deferred("_run")

func frames(count: int) -> void:
	for i: int in range(count):
		await process_frame

func capture(name_text: String) -> bool:
	await frames(3)
	await RenderingServer.frame_post_draw
	var image: Image = root.get_texture().get_image()
	if image == null or image.is_empty():
		return false
	# A uniform/blank framebuffer is not evidence of a rendered lab.
	var first: Color = image.get_pixel(0, 0)
	var changed: int = 0
	for y: int in range(0, image.get_height(), 32):
		for x: int in range(0, image.get_width(), 32):
			var c: Color = image.get_pixel(x, y)
			if absf(c.r - first.r) + absf(c.g - first.g) + absf(c.b - first.b) > 0.08:
				changed += 1
	var path: String = ProjectSettings.globalize_path("res://build/evidence/" + name_text + ".png")
	print("D3-08 GRAPHICS ", name_text, " nonuniform_samples=", changed)
	return changed > 20 and image.save_png(path) == OK

func key(code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.pressed = down
	root.push_input(event, true)

func click(button: Control) -> void:
	var p: Vector2 = button.get_global_transform_with_canvas() * (button.size * 0.5)
	for down: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = p
		event.global_position = p
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		root.push_input(event, true)
		await process_frame

func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://build/evidence"))
	root.size = Vector2i(1280, 720)
	var lab = Lab.instantiate()
	root.add_child(lab)
	if lab.actor == null:
		quit(1)
		return
	for i: int in range(90):
		await lab.host.tick_boundary
	var ok: bool = await capture("stunt-asphalt")
	key(KEY_W, true)
	for i: int in range(90):
		await lab.host.tick_boundary
	key(KEY_W, false)
	ok = lab.actor.get_state().speed_m_s() > 1.0 and ok
	ok = (await capture("stunt-driving")) and ok
	await click(lab._automatic)
	await lab.host.tick_boundary
	await lab.host.tick_boundary
	ok = not bool(lab.backend.drivetrain_diagnostic()["automatic"]) and ok
	key(KEY_E, true)
	key(KEY_E, false)
	await lab.host.tick_boundary
	await lab.host.tick_boundary
	ok = lab.actor.get_state().gear == 2 and ok
	for index: int in [6, 7, 8, 9, 10, 11]:
		lab._requested = index
		await lab.host.tick_boundary
		await lab.host.tick_boundary
		ok = lab._index == index and lab._hud.text.contains("CONTACT") and ok
		ok = (await capture("stunt-location-%d" % index)) and ok
	for mode: int in range(1, 5):
		await click(lab._camera_button)
		await lab.host.tick_boundary
		ok = lab._mode == mode and ok
		ok = (await capture("stunt-camera-%d" % mode)) and ok
	await click(lab._pause)
	await lab.host.tick_boundary
	await lab.host.tick_boundary
	ok = lab.actor.is_paused() and ok
	await lab.host.tick_boundary
	ok = lab.host.shutdown() and ok
	if ok:
		print("DRIVE3D_STUNT_GRAPHICS_OK")
	else:
		push_error("Stunt Lab graphical input / render gate failed")
	quit(0 if ok else 1)
