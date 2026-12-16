extends SceneTree
const Lab = preload("res://demos/replay_lab/main.tscn")
var failures: int = 0

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)

func frames(count: int) -> void:
	for i: int in range(count):
		await process_frame

func button_named(node: Node, label: String) -> Button:
	if node is Button and node.text == label:
		return node as Button
	for child: Node in node.get_children():
		var result: Button = button_named(child, label)
		if result != null:
			return result
	return null

func click(node: Control) -> void:
	if node == null:
		check(false, "Missing graphical UI control")
		return
	var point: Vector2 = node.get_global_transform_with_canvas() * (node.size * 0.5)
	for down: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = point
		event.global_position = point
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		root.push_input(event, true)
		await process_frame

func key(code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = down
	root.push_input(event, true)

func capture(label: String) -> void:
	await frames(4)
	await RenderingServer.frame_post_draw
	var image: Image = root.get_texture().get_image()
	check(image != null and not image.is_empty(), "Missing rendered image: " + label)
	if image != null and not image.is_empty():
		check(image.save_png("res://build/evidence/replay-" + label + ".png") == OK, "Save rendered screenshot: " + label)

func collision_free(node: Node) -> bool:
	if node is CollisionObject3D or node is CollisionShape3D or node is CollisionPolygon3D:
		return false
	for child: Node in node.get_children(true):
		if not collision_free(child):
			return false
	return true

func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://build/evidence"))
	root.size = Vector2i(1280, 720)
	var lab = Lab.instantiate()
	root.add_child(lab)
	await frames(8)
	if lab.actor == null or lab.live_visual == null:
		push_error("Replay Lab graphical initialization")
		quit(1)
		return
	lab.router.set_input_focused(true)
	await click(button_named(lab, "Record / Stop"))
	await frames(6)
	check(lab.recorder.is_recording(), "Record button did not start recorder")
	key(KEY_W, true)
	await frames(100)
	await capture("recording")
	key(KEY_W, false)
	await click(button_named(lab, "Record / Stop"))
	await frames(6)
	var player: Drive3DReplayPlayer = lab.player
	check(player.frame_count() >= 80, "Recorded frames: %d" % player.frame_count())
	if player.frame_count() < 80:
		quit(1)
		return
	player.seek(float(player.frame_count() - 1))
	var final_state: Drive3DVehicleState = player.snapshot("coupe", false)
	check(final_state != null and final_state.pose.origin.z < 19.5, "Physical movement during graphical recording")
	await click(button_named(lab, "Replay"))
	await frames(8)
	check(lab.host.clock.is_paused() and player.is_playing(), "Replay must play independently of paused live clock")
	var live_tick: int = lab.host.clock.tick()
	await click(button_named(lab, "Play / Pause"))
	var cursor: float = player.cursor()
	await frames(10)
	check(not player.is_playing() and is_equal_approx(player.cursor(), cursor), "Play/pause did not freeze cursor")
	await click(lab.timeline)
	await frames(3)
	cursor = player.cursor()
	check(cursor > 0.0 and cursor < float(player.frame_count() - 1), "Seek cursor: %f" % cursor)
	await click(button_named(lab, "Frame >"))
	check(is_equal_approx(player.cursor(), floor(cursor) + 1.0), "Forward step: %f from %f" % [player.cursor(), cursor])
	await click(button_named(lab, "< Frame"))
	check(is_equal_approx(player.cursor(), floor(cursor)), "Backward step")
	var speed := lab.find_children("*", "OptionButton", true, false)[0] as OptionButton
	speed.select(3)
	speed.item_selected.emit(3)
	await click(button_named(lab, "Restart"))
	await click(button_named(lab, "Play / Pause"))
	var start: float = player.cursor()
	await frames(12)
	check(player.cursor() - start >= 20.0, "2x speed cursor delta: %f" % (player.cursor() - start))
	await click(button_named(lab, "Play / Pause"))
	for i: int in range(6):
		await click(button_named(lab, "Camera"))
		check(lab.camera.current and lab.camera.global_position.is_finite(), "Camera %d" % i)
	check(lab.host.clock.tick() == live_tick, "Playback advanced live clock")
	await capture("playback")
	await click(button_named(lab, "Race ghost"))
	await frames(10)
	check(not lab.host.clock.is_paused() and lab.host.clock.tick() > live_tick and lab.ghost.visible, "Ghost challenge not active")
	check(collision_free(lab.ghost), "Ghost contains collision objects/shapes")
	check(lab.host.clock.get_actor(&"ghost") == null, "Ghost registered as live actor")
	await capture("ghost")
	lab.free()
	if failures == 0:
		print("DRIVE3D_REPLAY_GRAPHICS_OK")
	quit(0 if failures == 0 else 1)
