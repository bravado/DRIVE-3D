extends SceneTree
const City = preload("res://demos/city_drive/main.tscn")

func _initialize() -> void:
	call_deferred("_run")

func frames(count: int) -> void:
	for i: int in range(count):
		await process_frame

func capture(name: String) -> bool:
	await frames(4)
	await RenderingServer.frame_post_draw
	var image: Image = root.get_texture().get_image()
	if image == null or image.is_empty():
		return false
	var path: String = ProjectSettings.globalize_path("res://build/evidence/city-" + name + ".png")
	if image.save_png(path) != OK:
		return false
	print("D3-14 GRAPHICAL ", name, " ", image.get_size())
	return true

func key(code: Key) -> void:
	for down: bool in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = code
		event.pressed = down
		root.push_input(event, true)

func touch(index: int, point: Vector2, down: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.position = point * root.get_visible_rect().size
	event.pressed = down
	root.push_input(event, true)

func click(button: Control) -> void:
	var point: Vector2 = button.get_global_transform_with_canvas() * (button.size * 0.5)
	for down: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = point
		event.global_position = point
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		root.push_input(event, true)
		await process_frame

func resume(city: Node) -> void:
	city._router.set_input_focused(true)
	if city._clock.is_paused():
		city._action("Pause / resume")

func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://build/evidence"))
	root.size = Vector2i(1280, 720)
	var city = City.instantiate()
	root.add_child(city)
	await frames(8)
	if not city._ready_ok:
		quit(1)
		return
	resume(city)
	var ok: bool = await capture("desktop")
	key(KEY_Q)
	key(KEY_Z)
	await frames(95)
	var state: Drive3DVehicleState = city._actors[0].get_state()
	ok = ok and state.pose.origin.x < -0.05 and city._backends[0].indicator() == &"left"
	ok = (await capture("lane-transition")) and ok
	for i: int in range(180):
		if city._actors[0].get_state().path_id == &"parallel_approach":
			break
		await process_frame
	ok = ok and city._actors[0].get_state().path_id == &"parallel_approach"
	ok = ok and city._last_event.contains("lane_left") and city._backends[0].indicator() == &""
	var button := city.find_child("Keyboard_touch", true, false) as Button
	if button == null:
		quit(1)
		return
	await click(button)
	ok = ok and city._touch_mode
	root.size = Vector2i(844, 390)
	await frames(8)
	resume(city)
	ok = (await capture("touch-landscape")) and ok
	touch(0, Vector2(0.70, 0.90), true)
	touch(1, Vector2(0.90, 0.90), true)
	await frames(4)
	var cmd: Drive3DDrivingCommand = city._touch.last_sample()
	ok = ok and cmd.brake > 0.0 and cmd.throttle > 0.0
	await frames(65)
	ok = ok and city._actors[0].get_state().speed_m_s() <= 0.001
	touch(0, Vector2(0.1, 0.1), false)
	await frames(4)
	cmd = city._touch.last_sample()
	ok = ok and cmd.brake == 0.0 and cmd.throttle > 0.0
	touch(1, Vector2(0.1, 0.1), false)
	await frames(4)
	ok = ok and city._touch.last_sample().throttle == 0.0
	root.size = Vector2i(390, 844)
	await frames(8)
	resume(city)
	ok = (await capture("touch-portrait")) and ok
	city.free()
	if ok:
		print("DRIVE3D_CITY_GRAPHICS_OK")
	else:
		push_error("City graphical, keyboard or touch acceptance failed")
	quit(0 if ok else 1)
