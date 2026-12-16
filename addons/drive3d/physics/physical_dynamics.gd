class_name Drive3DPhysicalDynamics
extends Drive3DVehicleDynamics
## Ray-wheel physical chassis. All writes through clock hooks on PhysicsHost.
## Host, layers and resolver are configured before spawn and captured per lease.

var host: Drive3DPhysicsHost
var chassis_layer: int = 2
var chassis_mask: int = 3
var wheel_mask: int = 1
## Captured at spawn. CCD reduces, but cannot eliminate, tunneling.
var continuous_collision: bool = true
var max_reported_contacts: int = 32
var _collision_events: Array[Drive3DVehicleEvent] = []
## Callable(StringName) -> bool, e.g. track.surface(id) != null.
## Absent/invalid/unresolved metadata is always reported as unknown.
var surface_exists: Callable
## Optional Callable(StringName) -> Drive3DSurfaceDefinition; known IDs only.
var surface_properties: Callable
var drivetrain_profile := Drive3DDrivetrainProfile.new()
var _surface_properties: Callable
var _drivetrain := Drive3DDrivetrain.new()

var _host: Drive3DPhysicsHost
var _body: Drive3DChassisBody
var _definition: Drive3DVehicleDefinition
var _wheel_mask: int
var _surface_exists: Callable
var _committed: Drive3DVehicleState
var _command: Drive3DDrivingCommand
var _paused: bool = true
var _pending: bool = false
var _begin_count: int = 0
var _completed_integrations: int = 0
var _samples: Array[Dictionary] = []
var _steering_speed: float = 0.0
var _drive_diagnostic: Dictionary = {}
var _wheel_torque_nm: float = 0.0
var _engine_brake_wheel_nm: float = 0.0
var _propulsion_wheel_nm: float = 0.0


func capabilities() -> Drive3DBackendCapabilities:
	var result := Drive3DBackendCapabilities.new()
	result.kind = Drive3DBackendCapabilities.Kind.PHYSICAL
	result.features = (Drive3DBackendCapabilities.Feature.WHEEL_CONTACT
		| Drive3DBackendCapabilities.Feature.SUSPENSION
		| Drive3DBackendCapabilities.Feature.AIRBORNE
		| Drive3DBackendCapabilities.Feature.WHEEL_KINEMATICS
		| Drive3DBackendCapabilities.Feature.DRIVETRAIN
		| Drive3DBackendCapabilities.Feature.TIRE_SLIP
		| Drive3DBackendCapabilities.Feature.COLLISION_EVENTS)
	return result


func configure(definition: Drive3DVehicleDefinition, actor_id: StringName) -> bool:
	if not is_instance_valid(host) or not host.is_inside_tree() or _body != null:
		return false
	if definition == null or not definition.validation_errors().is_empty():
		return false
	# Prototype supported numerical envelope; reject extreme engine inputs.
	if (definition.mass_kg < 1.0 or definition.mass_kg > 100000.0
			or definition.chassis_size_m.length() > 100.0
			or definition.chassis_size_m.length() < 0.01
			or definition.center_of_mass_m.length() > 100.0
			or definition.wheels.size() > 32
			or definition.max_drive_torque_nm > 1000000.0
			or definition.max_brake_torque_nm > 1000000.0):
		return false
	for wheel: Drive3DWheelDefinition in definition.wheels:
		if (wheel.mount_position_m.length() > 100.0 or wheel.radius_m < 0.01
				or wheel.radius_m > 10.0 or wheel.width_m > 10.0
				or wheel.suspension_travel_m > 10.0 or wheel.spring_rate_n_per_m > 10000000.0
				or wheel.damper_rate_ns_per_m > 1000000.0):
			return false
	if drivetrain_profile == null or not drivetrain_profile.is_valid() or definition.handling.tire_grip > 4.0:
		return false
	if max_reported_contacts < 1 or max_reported_contacts > 128:
		return false
	var body := Drive3DChassisBody.new()
	body.continuous_cd = continuous_collision
	body.max_contacts_reported = max_reported_contacts
	body.set_meta(&"drive3d_collision_id", actor_id)
	body.top_level = true
	body.freeze = true
	body.can_sleep = false
	body.mass = definition.mass_kg
	body.center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	body.center_of_mass = definition.center_of_mass_m
	body.collision_layer = chassis_layer
	body.collision_mask = chassis_mask
	body.linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	body.angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	body.linear_damp = 0.0
	body.angular_damp = 0.1
	if definition.collision_scene == null:
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = definition.chassis_size_m
		shape.shape = box
		body.add_child(shape)
	else:
		var authored: Node = definition.collision_scene.instantiate()
		var valid: bool = _copy_shapes(authored, Transform3D.IDENTITY, body)
		authored.free()
		if not valid or body.get_child_count() == 0:
			body.free()
			return false
	_definition = definition
	_host = host
	_wheel_mask = wheel_mask
	_surface_exists = surface_exists
	_surface_properties = surface_properties
	_drivetrain.profile = drivetrain_profile.duplicate(true) as Drive3DDrivetrainProfile
	_drivetrain.reset(definition)
	_body = body
	_host.add_child(_body)
	return true


## Collision-only authored Node3D hierarchy; flatten rigid local frames into
## direct convex shape children of the one chassis. No nested bodies.
func _copy_shapes(node: Node, parent_pose: Transform3D, body: RigidBody3D) -> bool:
	if not node is Node3D or node is CollisionObject3D:
		return false
	var spatial := node as Node3D
	var pose: Transform3D = parent_pose * spatial.transform
	if not Drive3DContract.valid_pose(pose):
		return false
	if node is CollisionShape3D:
		var source := node as CollisionShape3D
		var shape: Shape3D = source.shape
		if (source.disabled or not (shape is BoxShape3D or shape is SphereShape3D
				or shape is CapsuleShape3D or shape is CylinderShape3D
				or shape is ConvexPolygonShape3D)):
			return false
		var child := CollisionShape3D.new()
		child.shape = shape.duplicate() as Shape3D
		child.transform = pose
		body.add_child(child)
	for child: Node in node.get_children():
		if not _copy_shapes(child, pose, body):
			return false
	return true


func reset_state(pose: Transform3D) -> Drive3DVehicleState:
	if not is_instance_valid(_body) or not Drive3DContract.valid_pose(pose):
		return null
	_body.freeze = true
	_collision_events.clear()
	_body.contacts.clear()
	_body.global_transform = pose
	_body.linear_velocity = Vector3.ZERO
	_body.angular_velocity = Vector3.ZERO
	_body.constant_force = Vector3.ZERO
	_body.constant_torque = Vector3.ZERO
	_pending = false
	_samples.clear()
	_command = null
	_steering_speed = 0.0
	_drivetrain.reset(_definition)
	_wheel_torque_nm = 0.0
	_engine_brake_wheel_nm = 0.0
	_propulsion_wheel_nm = 0.0
	_capture_drive_diagnostic()
	_committed = initial_state(_definition, pose)
	_committed.gear = _drivetrain.gear
	_committed.engine_rpm = _drivetrain.rpm
	return _committed.snapshot()


func set_paused(value: bool) -> void:
	_paused = value
	if value:
		_collision_events.clear()
		_pending = false
		_samples.clear()
		if is_instance_valid(_body):
			_body.freeze = true
			# Faults restore the last validated pose. Normal pause is already
			# at this pose. Preserve the committed velocity for resume.
			if _committed != null and _body.is_inside_tree():
				_body.global_transform = _committed.pose
			_body.linear_velocity = Vector3.ZERO
			_body.angular_velocity = Vector3.ZERO
	# Unfreeze only when a new authorized tick actually begins.


func on_despawn() -> void:
	set_paused(true)
	if is_instance_valid(_body):
		_body.collision_layer = 0
		_body.collision_mask = 0
		_body.queue_free()
	_body = null
	_host = null
	_definition = null
	_committed = null
	_command = null
	_surface_exists = Callable()
	_surface_properties = Callable()
	_drivetrain = Drive3DDrivetrain.new()
	_drive_diagnostic.clear()
	_completed_integrations = 0


func _surface_id(collider: Object) -> StringName:
	if not is_instance_valid(collider) or not collider.has_meta(&"drive3d_surface_id"):
		return &""
	var value: Variant = collider.get_meta(&"drive3d_surface_id")
	if not (value is String or value is StringName):
		return &""
	var id := StringName(value)
	if not Drive3DContract.valid_id(id) or not _surface_exists.is_valid():
		return &""
	var resolved: Variant = _surface_exists.call(id)
	return id if resolved is bool and resolved else &""


func _contact(pose: Transform3D, wheel: Drive3DWheelDefinition) -> Dictionary:
	var mount: Vector3 = pose * wheel.mount_position_m
	var up: Vector3 = pose.basis.y.normalized()
	var length: float = wheel.radius_m + wheel.suspension_travel_m
	var query := PhysicsRayQueryParameters3D.create(mount, mount - up * length, _wheel_mask)
	query.exclude = [_body.get_rid()]
	query.collide_with_areas = false
	query.hit_from_inside = false
	var hit: Dictionary = _body.get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return {}
	var collider: Object = hit.get("collider")
	# Static support only for this milestone; no dynamic reaction force.
	if not is_instance_valid(collider) or collider == _body or not collider is StaticBody3D:
		return {}
	var point: Vector3 = hit["position"]
	var normal: Vector3 = hit["normal"]
	if not point.is_finite() or not normal.is_finite() or normal.length_squared() < 0.5:
		return {}
	normal = normal.normalized()
	if normal.dot(up) < 0.2:
		return {}
	var distance: float = (mount - point).dot(up)
	if not is_finite(distance) or distance < 0.0 or distance > length + 0.0001:
		return {}
	return {"mount": mount, "point": point, "normal": normal,
		"compression": clampf(length - distance, 0.0, wheel.suspension_travel_m),
		"surface_id": _surface_id(collider)}


func _point_velocity(pose: Transform3D, point: Vector3, linear: Vector3, angular: Vector3) -> Vector3:
	var com: Vector3 = pose * _definition.center_of_mass_m
	return linear + angular.cross(point - com)


func _steering(wheel: Drive3DWheelDefinition) -> float:
	return _drivetrain.steering(_definition, wheel, _command, _steering_speed)


func _material(id: StringName) -> Vector3:
	if id != &"" and _surface_properties.is_valid():
		var value: Variant = _surface_properties.call(id)
		if value is Drive3DSurfaceDefinition and value.id == id and value.valid():
			return Vector3(minf(value.grip_multiplier, 4.0), minf(value.lateral_grip(), 4.0), minf(value.rolling_resistance, 0.3))
	return Vector3(1.0, 1.0, _drivetrain.profile.rolling_resistance)


func _reject_step() -> bool:
	# A failed prepare must not leave an active rigid body integrating an
	# unowned tick before the clock publishes its fault at finish.
	set_paused(true)
	return false


func begin_step(command: Drive3DDrivingCommand, previous: Drive3DVehicleState,
		tick: int, dt: float) -> bool:
	if (not is_instance_valid(_host) or not _host.is_preparing(tick)
			or not is_instance_valid(_body) or _paused or _pending
			or not is_equal_approx(dt, Drive3DContract.DELTA_SECONDS)
			or command == null or not command.is_valid()):
		return _reject_step()
	_collision_events.clear()
	_body.contacts.clear()
	_command = command
	_steering_speed = previous.speed_m_s()
	_samples.clear()
	var pose: Transform3D = previous.pose
	var linear: Vector3 = previous.linear_velocity_m_s
	var angular: Vector3 = previous.angular_velocity_rad_s
	var load_limit: float = _definition.mass_kg * 9.81 * 4.0
	_drivetrain.prepare(_definition, command, previous.signed_forward_speed_m_s(), dt)
	_wheel_torque_nm = 0.0
	_engine_brake_wheel_nm = 0.0
	_propulsion_wheel_nm = 0.0
	var drag: Vector3 = -linear * linear.length() * _drivetrain.profile.drag_n_per_speed_squared
	if not drag.is_finite():
		return _reject_step()
	# Bound drag so a single step cannot reverse translational motion.
	drag = drag.limit_length(linear.length() * _definition.mass_kg / dt)
	for i: int in range(_definition.wheels.size()):
		var wheel: Drive3DWheelDefinition = _definition.wheels[i]
		var drive: float = _drivetrain.drive_torque(_definition, wheel, command, previous.wheels[i].longitudinal_slip)
		var engine_brake: float = _drivetrain.engine_brake_torque(wheel)
		var rotation_sign: float = signf(_drivetrain.omega[i])
		if is_zero_approx(_drivetrain.omega[i]):
			rotation_sign = signf(previous.signed_forward_speed_m_s())
		_propulsion_wheel_nm += drive
		_engine_brake_wheel_nm -= rotation_sign * engine_brake
		_wheel_torque_nm += drive - rotation_sign * engine_brake
		var brake: float = _drivetrain.brake_torque(_definition, wheel, command, previous.wheels[i].longitudinal_slip) + engine_brake
		var contact: Dictionary = _contact(pose, wheel)
		var sample: Dictionary = {"wheel_id": wheel.wheel_id,
			"mount": pose * wheel.mount_position_m, "grounded": false,
			"point": Vector3.ZERO, "normal": Vector3.ZERO, "compression": 0.0,
			"suspension_force_n": Vector3.ZERO, "tangent_force_n": Vector3.ZERO}
		if not contact.is_empty():
			var point: Vector3 = contact["point"]
			var normal: Vector3 = contact["normal"]
			var compression: float = contact["compression"]
			var velocity: Vector3 = _point_velocity(pose, point, linear, angular)
			var mount_velocity: Vector3 = _point_velocity(pose, contact["mount"], linear, angular)
			# Ray compression rate on the local contact plane, not world Y.
			var rate: float = -mount_velocity.dot(normal) / normal.dot(pose.basis.y)
			var raw_load: float = wheel.spring_rate_n_per_m * compression + wheel.damper_rate_ns_per_m * rate
			if not is_finite(raw_load) or not velocity.is_finite():
				return _reject_step()
			var load_n: float = clampf(raw_load, 0.0, load_limit)
			var suspension: Vector3 = normal * load_n
			var forward: Vector3 = Drive3DTireModel.forward_axis(pose, normal, _steering(wheel))
			var right: Vector3 = forward.cross(normal).normalized()
			var material: Vector3 = _material(contact["surface_id"])
			var grip: float = minf(4.0, _definition.handling.tire_grip * material.x)
			var lateral_grip: float = minf(4.0, _definition.handling.tire_grip * material.y)
			var lateral_scale: float = 1.0 + _definition.handling.stability_assist * 0.8
			if not Drive3DDrivetrain.front(wheel):
				lateral_scale *= 1.0 - _drivetrain.profile.drift_assist * command.handbrake * 0.75
			var solved: Dictionary = Drive3DTireModel.solve(_drivetrain.profile, wheel.radius_m, _drivetrain.omega[i], drive, brake,
				Vector2(velocity.dot(forward), velocity.dot(right)), load_n, grip, material.z, lateral_scale, dt, lateral_grip)
			var force_2d: Vector2 = solved["force"]
			_drivetrain.omega[i] = solved["omega"]
			var tangent: Vector3 = forward * force_2d.x + right * force_2d.y
			# Legacy scalar cap remains an upper bound for the ellipse.
			sample["grip_limit_n"] = load_n * maxf(grip, lateral_grip)
			sample["longitudinal_grip"] = grip
			sample["lateral_grip"] = lateral_grip
			sample["rolling_resistance"] = material.z
			if not suspension.is_finite() or not tangent.is_finite() or not (suspension + tangent).is_finite():
				return _reject_step()
			sample.merge(contact, true)
			sample["grounded"] = true
			sample["suspension_force_n"] = suspension
			sample["tangent_force_n"] = tangent
		else:
			_drivetrain.omega[i] = move_toward(_drivetrain.omega[i] + drive * dt / _drivetrain.profile.wheel_inertia_kg_m2,
				0.0, brake * dt / _drivetrain.profile.wheel_inertia_kg_m2)
		if not is_finite(_drivetrain.omega[i]):
			return _reject_step()
		_samples.append(sample)
	# Validate all forces before any are applied. Resume only here.
	if _body.freeze:
		_body.freeze = false
		_body.linear_velocity = linear
		_body.angular_velocity = angular
		_body.sleeping = false
	_begin_count = _body.integration_count
	for sample: Dictionary in _samples:
		if sample["grounded"]:
			var force: Vector3 = sample["suspension_force_n"] + sample["tangent_force_n"]
			var point: Vector3 = sample["point"]
			_body.apply_force(force, point - pose.origin)
	_body.apply_central_force(drag)
	_pending = true
	return true


func finish_step() -> Drive3DVehicleState:
	if (not _pending or not is_instance_valid(_host) or not _host.is_finishing()
			or not is_instance_valid(_body) or _body.integration_count != _begin_count + 1):
		return null
	_pending = false
	var pose: Transform3D = _body.global_transform
	var result: Drive3DVehicleState = initial_state(_definition, pose)
	result.linear_velocity_m_s = _body.linear_velocity
	result.angular_velocity_rad_s = _body.angular_velocity
	if not Drive3DContract.valid_pose(pose) or not result.linear_velocity_m_s.is_finite() or not result.angular_velocity_rad_s.is_finite():
		return null
	_drivetrain.update_rpm(_definition, _drivetrain.effective_throttle, Drive3DContract.DELTA_SECONDS)
	result.gear = _drivetrain.gear
	result.engine_rpm = _drivetrain.rpm
	# Re-query at synchronized post-step pose for authoritative contact state.
	for i: int in range(_definition.wheels.size()):
		var wheel: Drive3DWheelDefinition = _definition.wheels[i]
		var entry: Drive3DWheelState = result.wheels[i]
		entry.steering_angle_rad = _steering(wheel)
		entry.angular_speed_rad_s = _drivetrain.omega[i]
		var hit: Dictionary = _contact(pose, wheel)
		if hit.is_empty():
			continue
		entry.grounded = true
		entry.contact_position_m = hit["point"]
		entry.contact_normal = hit["normal"]
		entry.surface_id = hit["surface_id"]
		entry.suspension_compression_m = hit["compression"]
		var forward: Vector3 = Drive3DTireModel.forward_axis(pose, entry.contact_normal, entry.steering_angle_rad)
		var velocity: Vector3 = _point_velocity(pose, entry.contact_position_m,
			result.linear_velocity_m_s, result.angular_velocity_rad_s)
		var slip: Vector2 = Drive3DTireModel.slip(entry.angular_speed_rad_s, wheel.radius_m, velocity.dot(forward), velocity.dot(forward.cross(entry.contact_normal)))
		entry.longitudinal_slip = slip.x
		entry.lateral_slip_rad = slip.y
		result.grounded = true
	if not result.is_valid_for(_definition, capabilities()):
		return null
	_committed = result.snapshot()
	_collision_events.assign(_body.contacts)
	_body.contacts.clear()
	_capture_drive_diagnostic()
	_completed_integrations += 1
	return result


## Read-only diagnostic snapshots. Forces correspond to the previous begin
## boundary; committed WheelState contacts are sampled at the finish boundary.
func force_samples() -> Array[Dictionary]:
	return _samples.duplicate(true)


func completed_integrations() -> int:
	return _completed_integrations

## Detached data from the last successful physical integration or reset.
## Wheel torque is signed net drivetrain demand (propulsion after TC plus
## passive engine drag), before tire reaction; excludes service/handbrake.
func drivetrain_diagnostic() -> Dictionary:
	return _drive_diagnostic.duplicate(true)

func _capture_drive_diagnostic() -> void:
	_drive_diagnostic = {
		"gear": _drivetrain.gear,
		"previous_gear": _drivetrain.previous_gear,
		"rpm": _drivetrain.rpm,
		"redline_rpm": _drivetrain.profile.redline_rpm,
		"automatic": _drivetrain.profile.automatic,
		"brake_to_reverse": _drivetrain.profile.brake_to_reverse,
		"effective_throttle": _drivetrain.effective_throttle,
		"effective_brake": _drivetrain.effective_brake,
		"direction_blocked": _drivetrain.direction_blocked,
		"gear_ratio": _drivetrain.gear_ratio(),
		"final_drive": _drivetrain.profile.final_drive,
		"engine_torque_nm": _drivetrain.engine_torque_nm,
		"propulsion_engine_nm": _drivetrain.propulsion_torque_nm,
		"engine_braking_nm": _drivetrain.engine_braking_nm,
		"wheel_torque_nm": _wheel_torque_nm,
		"propulsion_wheel_nm": _propulsion_wheel_nm,
		"engine_brake_wheel_nm": _engine_brake_wheel_nm,
		"downshift_policy": _drivetrain.profile.downshift_policy,
		"gear_speed_limit_m_s": _drivetrain.gear_speed_limit_m_s,
		"overspeed_active": _drivetrain.overspeed_active,
		"overspeed_braking_nm": _drivetrain.overspeed_braking_nm,
		"shift_rejected": _drivetrain.shift_rejected,
		"projected_shift_rpm": _drivetrain.projected_shift_rpm,
		"limiter_active": _drivetrain.limiter_active,
		"throttle": _command.throttle if _command != null else 0.0,
		"brake": _command.brake if _command != null else 0.0,
	}


## Observations are transferred only after a validated engine completion.
func take_events() -> Array[Drive3DVehicleEvent]:
	var events: Array[Drive3DVehicleEvent] = _collision_events
	_collision_events = []
	return events

## Optional safe reset preflight, called at tick_boundary. Uses the actual
## convex chassis shapes and the wheel rays; does not modify motion.
## Caller still owns clock.reset and checkpoint selection.
func can_recover_at(pose: Transform3D) -> bool:
	if not is_instance_valid(_body) or _pending or not Drive3DContract.valid_pose(pose):
		return false
	var space: PhysicsDirectSpaceState3D = _body.get_world_3d().direct_space_state
	for child: Node in _body.get_children():
		if not child is CollisionShape3D:
			continue
		var shape := child as CollisionShape3D
		var query := PhysicsShapeQueryParameters3D.new()
		query.shape = shape.shape
		query.transform = pose * shape.transform
		query.collision_mask = _body.collision_mask
		query.exclude = [_body.get_rid()]
		if not space.intersect_shape(query, 1).is_empty():
			return false
	# All wheels must see static support at the candidate checkpoint.
	for wheel: Drive3DWheelDefinition in _definition.wheels:
		if _contact(pose, wheel).is_empty():
			return false
	return true
