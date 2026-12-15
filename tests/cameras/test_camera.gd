extends SceneTree

const Fixture = preload("res://tests/contracts/fixture.gd")
var _ok: bool = true

func _initialize() -> void:
	call_deferred("_run")

func _check(condition: bool, message: String) -> void:
	if not condition:
		push_error(message)
		_ok = false

func _run() -> void:
	var clock := Drive3DSimulationClock.new()
	var driver := Fixture.Driver.new()
	var actor: Drive3DVehicleActor = clock.spawn(&"car", Fixture.definition(), Drive3DMockDynamics.new(), driver)
	if actor == null:
		quit(1)
		return
	var camera := Drive3DVehicleCamera.new()
	root.add_child(camera)
	driver.command.throttle = 1.0
	clock.advance()
	var original: Drive3DVehicleState = actor.get_state()
	_check(camera.present_actor(actor, 0.016), "initial target")
	_check(camera.has_target(), "target retained")
	var previous: Transform3D = camera.global_transform
	var profile := Drive3DCameraProfile.preset(Drive3DCameraProfile.Mode.COCKPIT)
	_check(camera.set_profile(profile), "valid profile")
	profile.mount_m = Vector3(999, 999, 999)
	_check(camera.get_profile().mount_m.x == 0.0, "detached tuning")
	camera.present_actor(actor, 0.1)
	var target: Vector3 = original.pose * camera.get_profile().mount_m
	_check(camera.global_position.distance_to(target) < previous.origin.distance_to(target)
		and camera.global_position.distance_to(target) > 0.001, "smooth transition")
	camera.present_actor(actor, 1.0)
	_check(camera.global_position.is_equal_approx(target), "transition completed")
	for mode: int in range(6):
		camera.set_profile(Drive3DCameraProfile.preset(mode as Drive3DCameraProfile.Mode))
		camera.present_actor(actor, 1.0)
		_check(Drive3DContract.valid_pose(camera.global_transform), "finite profile %d" % mode)
	_check(clock.tick() == 1 and driver.calls == 1 and actor.get_state().pose == original.pose, "presentation changed simulation")
	clock.pause_actor(&"car", true)
	previous = camera.global_transform
	camera.set_profile(Drive3DCameraProfile.preset(Drive3DCameraProfile.Mode.CHASE))
	camera.present_actor(actor, 1.0)
	_check(camera.global_transform == previous, "paused camera moved")
	clock.reset(&"car", Transform3D(Basis.IDENTITY, Vector3(100, 2, 3)))
	camera.present_actor(actor, 0.0)
	_check(camera.global_position.is_equal_approx(Vector3(100, 5, 10)), "reset did not snap while paused")
	clock.despawn(&"car")
	_check(not camera.present_actor(actor, 0.1) and not camera.has_target(), "despawn target loss")
	# A mock's false grounded value is not an airborne observation.
	var state: Drive3DVehicleState = original.snapshot()
	state.pose = Transform3D(Basis(Vector3.FORWARD, 0.7), Vector3.ZERO)
	var caps := Drive3DBackendCapabilities.new()
	camera.clear_target()
	camera.present(state, caps, 0.0)
	var tilted: Basis = camera.global_transform.basis
	caps.features = Drive3DBackendCapabilities.Feature.WHEEL_CONTACT | Drive3DBackendCapabilities.Feature.AIRBORNE
	camera.clear_target()
	camera.present(state, caps, 0.0)
	_check(not camera.global_transform.basis.is_equal_approx(tilted), "airborne stabilization missing")
	# Real static collision and explicit self RID exclusion.
	var wall := StaticBody3D.new()
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(4, 4, 1)
	collision.shape = shape
	wall.add_child(collision)
	root.add_child(wall)
	wall.position = Vector3(0, 0, 4)
	await physics_frame
	await physics_frame
	var space: PhysicsDirectSpaceState3D = root.world_3d.direct_space_state
	var excluded: Array[RID] = []
	var clipped: Vector3 = Drive3DVehicleCamera.avoid_occlusion(space, Vector3.ZERO, Vector3(0, 0, 8), 1, 0.25, excluded)
	_check(absf(clipped.z - 3.25) < 0.05, "wall clipping")
	excluded.append(wall.get_rid())
	_check(Drive3DVehicleCamera.avoid_occlusion(space, Vector3.ZERO, Vector3(0, 0, 8), 1, 0.25, excluded).z == 8.0, "RID exclusion")
	camera.free()
	wall.free()
	clock.shutdown()
	if _ok:
		print("DRIVE3D_TEST_OK")
	quit(0 if _ok else 1)
