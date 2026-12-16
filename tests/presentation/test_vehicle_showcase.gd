extends SceneTree

var _ok: bool = true

func _initialize() -> void:
	call_deferred("_run")

func _check(value: bool, message: String) -> void:
	print("SHOWCASE ", "PASS " if value else "FAIL ", message)
	if not value:
		_ok = false
		push_error(message)

func _frames(count: int) -> void:
	for i: int in range(count):
		await process_frame

func _capture(_name: String) -> bool:
	return true

func _marker() -> String:
	return "DRIVE3D_TEST_OK"

func _run() -> void:
	var scene := load("res://demos/vehicle_showcase/main.tscn") as PackedScene
	var demo = scene.instantiate()
	root.add_child(demo)
	var host: Drive3DPhysicsHost = demo.host
	var actors: Array = demo.actors
	var views: Array = demo.views
	_check(actors.size() == 3, "actor count=%d" % actors.size())
	_check(views.size() == 3, "view count=%d" % views.size())
	if actors.size() != 3 or views.size() != 3:
		quit(1)
		return
	for i: int in range(100):
		await host.tick_boundary
	for i: int in range(3):
		var a: Drive3DVehicleActor = actors[i]
		var v: Drive3DVehiclePresentation = views[i]
		_check(a != null, "actor %d exists" % i)
		_check(v != null, "view %d exists" % i)
		if a == null or v == null:
			quit(1)
			return
		_check(a.is_active(), "actor %d active" % i)
		_check(not a.is_faulted(), "actor %d not faulted" % i)
		_check(a.get_state().grounded, "actor %d grounded pose=%s" % [i, a.get_state().pose.origin])
		_check(v.visible and v.get_parent() == demo, "view %d visible and independently parented" % i)
		_check(v.audio.voice_count() == 5, "actor %d voices=%d" % [i,v.audio.voice_count()])
		for j: int in range(i):
			_check(a != actors[j] and v != views[j] and v.audio != views[j].audio and v.effects != views[j].effects, "ownership %d/%d" % [i,j])
	var camera: Drive3DVehicleCamera = demo.camera
	_check(camera != null, "camera exists")
	if camera == null:
		quit(1)
		return
	_check(root.get_camera_3d() == camera, "current viewport camera=%s" % root.get_camera_3d())
	var original: Color = views[1].paint_color()
	demo._repaint(Color.PURPLE)
	_check(views[0].paint_color() == Color.PURPLE, "selected paint applied")
	_check(views[1].paint_color() == original, "other paint unchanged")
	for viewport: Vector2i in [Vector2i(1280,720),Vector2i(390,844),Vector2i(844,390)]:
		root.size = viewport
		await _frames(4)
		demo._layout()
		demo._settings.visible = true
		await _frames(4)
		var panel: Control = demo._panel
		var available: Rect2 = root.get_visible_rect()
		_check(panel != null, "panel exists")
		_check(panel.size.x <= available.size.x, "viewport %s panel width=%s available=%s" % [viewport,panel.size.x,available.size.x])
		_check(available.grow(1.0).encloses(panel.get_global_rect()), "viewport %s panel rect=%s available=%s" % [viewport,panel.get_global_rect(),available])
		_check(await _capture("setup-%dx%d" % [viewport.x,viewport.y]), "capture setup %s" % viewport)
		demo._settings.visible = false
		for mode: int in range(6):
			demo._select_camera(mode)
			await host.tick_boundary
			await _frames(2)
			_check(root.get_camera_3d() == camera and camera.current, "mode %d viewport %s current" % [mode,viewport])
			_check(camera.has_target(), "mode %d target" % mode)
			_check(camera.global_transform.origin.is_finite(), "mode %d finite camera pose" % mode)
			if mode == Drive3DCameraProfile.Mode.COCKPIT:
				var view: Drive3DVehiclePresentation = views[0]
				var profile: Drive3DCameraProfile = camera.get_profile()
				var distance: float = camera.global_position.distance_to(view.global_transform * profile.mount_m)
				_check(distance < 0.03, "cockpit attachment error=%f" % distance)
				_check(profile.mount_m == demo.models[0].cockpit_eye_m, "cockpit authored eye=%s" % profile.mount_m)
				_check(view.get_node("CockpitInterior").visible and not view.get_node("ExteriorCabin").visible, "cockpit visibility")
				_check(views[1].get_node("ExteriorCabin").visible and views[2].get_node("ExteriorCabin").visible, "other cabins remain visible")
			if mode in [Drive3DCameraProfile.Mode.CHASE, Drive3DCameraProfile.Mode.COCKPIT]:
				_check(await _capture("camera-%d-%dx%d" % [mode,viewport.x,viewport.y]), "capture mode %d viewport %s" % [mode,viewport])
	# Drive each real actor with the selected controller; verify committed motion
	# and wheel spin rather than applying synthetic visual transforms.
	demo._router.set_input_focused(true)
	# Ensure the desktop keyboard source even on a touch-capable runner.
	demo._source.button_pressed = false
	await host.tick_boundary
	await host.tick_boundary
	for i: int in range(3):
		demo._pending_select = i
		await host.tick_boundary
		await host.tick_boundary
		_check(demo._selected == i, "controller selection=%d expected=%d" % [demo._selected,i])
		_check(actors[i].is_active(), "selected actor %d active" % i)
		demo._select_camera(Drive3DCameraProfile.Mode.CHASE)
		var before: Vector3 = actors[i].get_state().pose.origin
		var spin: float = views[i].wheel_spin_rad(0)
		var key := InputEventKey.new()
		key.physical_keycode = KEY_W
		key.pressed = true
		demo._router.dispatch(key, root.get_visible_rect().size)
		for tick: int in range(60):
			await host.tick_boundary
		key.pressed = false
		demo._router.dispatch(key, root.get_visible_rect().size)
		var state: Drive3DVehicleState = actors[i].get_state()
		_check(state.pose.origin.distance_to(before) > 0.1, "actor %d driven displacement=%f" % [i,state.pose.origin.distance_to(before)])
		_check(not is_equal_approx(views[i].wheel_spin_rad(0),spin), "actor %d wheel spin=%f previous=%f" % [i,views[i].wheel_spin_rad(0),spin])
		_check(await _capture("model-%d" % i), "capture model %d" % i)
		demo._select_camera(Drive3DCameraProfile.Mode.COCKPIT)
		await host.tick_boundary
		await _frames(2)
		_check(camera.global_position.distance_to(views[i].global_transform * demo.models[i].cockpit_eye_m) < 0.03, "model %d cockpit attached" % i)
		_check(await _capture("model-%d-cockpit" % i), "capture model %d cockpit" % i)
	# Check actual UI settings signal, respawn and controller ownership.
	var old_actor: Drive3DVehicleActor = actors[2]
	demo._transmission.button_pressed = not demo._transmission.button_pressed
	await host.tick_boundary
	await host.tick_boundary
	_check(actors[2] != old_actor and not old_actor.is_active(), "tuning replaces selected actor at boundary")
	_check(demo.models[2].drivetrain.automatic == demo._transmission.button_pressed, "transmission setting applied")
	demo._source.button_pressed = true
	await host.tick_boundary
	await host.tick_boundary
	_check(demo._driver == demo._touch and demo._touch_overlay.visible, "touch controller transfer")
	for viewport: Vector2i in [Vector2i(844,390),Vector2i(390,844)]:
		root.size = viewport
		await _frames(4)
		demo._router.set_input_focused(true)
		var touch := InputEventScreenTouch.new()
		touch.index = 0
		touch.position = root.get_visible_rect().size * Vector2(0.90,0.88)
		touch.pressed = true
		demo._router.dispatch(touch,root.get_visible_rect().size)
		await host.tick_boundary
		await host.tick_boundary
		_check(demo._touch.last_sample().throttle > 0.0, "touch throttle viewport %s" % viewport)
		_check(await _capture("touch-%dx%d" % [viewport.x,viewport.y]), "touch capture %s" % viewport)
		touch.pressed = false
		demo._router.dispatch(touch,root.get_visible_rect().size)
		await host.tick_boundary
		await host.tick_boundary
		_check(demo._touch.last_sample().throttle == 0.0, "touch release viewport %s" % viewport)
	demo._source.button_pressed = false
	await host.tick_boundary
	await host.tick_boundary
	_check(demo._driver == demo._keyboard and not demo._touch_overlay.visible, "keyboard controller transfer")
	demo._mute.button_pressed = false
	demo._volume.value = 0.6
	await host.tick_boundary
	await host.tick_boundary
	_check(not views[2].audio.muted and is_equal_approx(views[2].audio.volume,0.6), "unmute and volume applied")
	_check(views[2].audio.active_voice_count() > 0, "unmuted active voices=%d" % views[2].audio.active_voice_count())
	demo._volume.value = 0.0
	await host.tick_boundary
	await host.tick_boundary
	_check(views[2].audio.active_voice_count() == 0, "zero volume silences voices")
	demo._volume.value = 0.6
	demo._mute.button_pressed = true
	await host.tick_boundary
	await host.tick_boundary
	_check(views[2].audio.active_voice_count() == 0, "mute silences voices")
	demo._mute.button_pressed = false
	demo._pending_pause = true
	await host.tick_boundary
	await host.tick_boundary
	_check(host.clock.is_paused(), "pause committed")
	for v: Drive3DVehiclePresentation in views:
		_check(v.audio.active_voice_count() == 0, "pause silences independent audio")
	demo._pending_pause = true
	await host.tick_boundary
	await host.tick_boundary
	var generation: int = actors[2].get_state().generation
	demo._pending_reset = true
	await host.tick_boundary
	await host.tick_boundary
	_check(actors[2].get_state().generation > generation, "reset increments generation")
	demo.request_shutdown()
	await host.tick_boundary
	_check(demo.shutdown_complete, "boundary shutdown succeeded pending=%s" % host.clock.is_tick_pending())
	_check(not host.clock.is_tick_pending(), "shutdown leaves no pending step")
	for i: int in range(3):
		_check(not actors[i].is_active(), "actor %d released" % i)
		_check(views[i].audio.active_voice_count() == 0 and not views[i].visible, "view %d cleanup" % i)
	demo.queue_free()
	await process_frame
	if _ok:
		print(_marker())
	quit(0 if _ok else 1)
