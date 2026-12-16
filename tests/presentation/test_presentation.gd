extends SceneTree

var _ok: bool = true

func _initialize() -> void:
	call_deferred("_run")

func _check(value: bool, message: String) -> void:
	if not value:
		_ok = false
		push_error(message)

func _state(model: Drive3DPresentationDefinition, tick: int, physical: bool = true) -> Drive3DVehicleState:
	var s := Drive3DVehicleState.new()
	s.actor_id = &"test_car"
	s.tick = tick
	s.pose.origin = Vector3(0,0.9,-tick*0.18)
	if physical:
		s.engine_rpm = 2500.0
		s.gear = 2
		s.grounded = true
		s.linear_velocity_m_s = Vector3(0,0,-10.8)
	for w: Drive3DWheelDefinition in model.vehicle.wheels:
		var entry := Drive3DWheelState.new()
		entry.wheel_id = w.wheel_id
		if physical:
			entry.grounded = true
			entry.contact_position_m = Vector3(w.mount_position_m.x,0.0,s.pose.origin.z+w.mount_position_m.z)
			entry.contact_normal = Vector3.UP
			entry.surface_id = &"test_pad"
			entry.suspension_compression_m = 0.1
			entry.angular_speed_rad_s = 18.0
			entry.steering_angle_rad = 0.2 if w.steerable else 0.0
			entry.longitudinal_slip = 0.7
		s.wheels.append(entry)
	return s

func _run() -> void:
	var ids: Array[StringName] = []
	for i: int in range(3):
		var preset: Drive3DPresentationDefinition = Drive3DVehicleModels.preset(i as Drive3DVehicleModels.Model)
		_check(preset.validation_errors().is_empty(),"invalid model preset")
		_check(not ids.has(preset.vehicle.definition_id),"model IDs must differ")
		ids.append(preset.vehicle.definition_id)
		_check(preset.chassis_mesh.get_aabb().size.x > 1.0,"missing hull")
		_check(preset.cockpit_eye_m.y > preset.dashboard_position_m.y + 0.06,"cockpit eye below dash")
		_check(preset.camera_profile(Drive3DCameraProfile.Mode.COCKPIT).is_valid(),"invalid cockpit camera")
	var model: Drive3DPresentationDefinition = Drive3DVehicleModels.preset(Drive3DVehicleModels.Model.CITY)
	model.surface_tags = {&"test_pad": &"asphalt"}
	var first := Drive3DVehiclePresentation.new()
	var second := Drive3DVehiclePresentation.new()
	first.effects.skid_budget = 8
	first.effects.particle_budget = 3
	first.effects.emissions_per_tick = 4
	first.audio.spatial = false
	first.audio.muted = true
	second.audio.muted = true
	_check(first.configure(model) and second.configure(model),"configure views")
	root.add_child(first)
	root.add_child(second)
	first.set_paint(Color.PURPLE)
	_check(second.paint_color() == model.paint and first.paint_color() == Color.PURPLE,"paint isolation")
	_check(first.audio.voice_count() == 5 and second.audio.voice_count() == 5,"bounded independent voices")
	var caps := Drive3DBackendCapabilities.new()
	caps.kind = Drive3DBackendCapabilities.Kind.PHYSICAL
	caps.features = Drive3DBackendCapabilities.Feature.DRIVETRAIN | Drive3DBackendCapabilities.Feature.WHEEL_KINEMATICS | Drive3DBackendCapabilities.Feature.WHEEL_CONTACT | Drive3DBackendCapabilities.Feature.SUSPENSION | Drive3DBackendCapabilities.Feature.TIRE_SLIP
	var state: Drive3DVehicleState = _state(model,1)
	_check(first.present(state,caps),"first sample")
	state = _state(model,2)
	_check(first.present(state,caps),"second sample")
	var wheel: Node3D = first.wheel_pivot(0)
	_check(is_equal_approx(wheel.rotation.y,-0.2),"wheel steer axis")
	_check(is_equal_approx(wheel.position.y,model.vehicle.wheels[0].mount_position_m.y-model.vehicle.wheels[0].suspension_travel_m+0.1),"suspension visual")
	_check(is_equal_approx(first.wheel_spin_rad(0),fposmod(-18.0/60.0,TAU)),"wheel spin")
	var spin: float = first.wheel_spin_rad(0)
	first.present(state,caps)
	first.present(state,caps,null,[],true)
	_check(first.wheel_spin_rad(0) == spin and first.audio.active_voice_count() == 0,"duplicate/pause audio and wheel")
	for tick: int in range(3,110):
		state = _state(model,tick)
		_check(first.present(state,caps),"sample stream")
	_check(first.effects.active_marks() > 0 and first.effects.active_marks() <= 8,"skid pool")
	_check(first.effects.active_particles() <= 3,"particle pool")
	_check(second.effects.active_marks() == 0,"effects isolation")
	state.generation = 1
	first.present(state,caps)
	_check(first.effects.active_marks() == 0 and first.wheel_spin_rad(0) == 0.0,"reset discontinuity")
	var assisted := Drive3DBackendCapabilities.new()
	assisted.kind = Drive3DBackendCapabilities.Kind.ASSISTED
	var logical: Drive3DVehicleState = _state(model,1,false)
	var detail := Drive3DPresentationSample.for_state(logical)
	detail.has_indicator = true
	detail.indicator = Drive3DPresentationSample.Indicator.LEFT
	_check(first.present(logical,assisted,detail),"assisted/replay sample without drivetrain")
	_check(first.audio.active_voice_count() == 0 and first.effects.active_marks() == 0,"no invented physics")
	var wrong: Drive3DPresentationSample = Drive3DPresentationSample.for_state(logical)
	wrong.tick += 1
	_check(not wrong.matches(logical),"stale sidecar")
	first.clear_target()
	_check(not first.visible and first.effects.active_particles() == 0 and first.audio.active_voice_count() == 0,"target cleanup")
	first.queue_free()
	second.queue_free()
	await process_frame
	_check(not is_instance_valid(first) and not is_instance_valid(second),"despawn frees views")
	if _ok:
		print("DRIVE3D_TEST_OK")
	quit(0 if _ok else 1)
