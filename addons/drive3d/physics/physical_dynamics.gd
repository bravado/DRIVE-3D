class_name Drive3DPhysicalDynamics
extends Drive3DVehicleDynamics
## Ray-wheel physical chassis. All writes through clock hooks on PhysicsHost.
## Host, layers and resolver are configured before spawn and captured per lease.

var host: Drive3DPhysicsHost
var chassis_layer: int = 2
var chassis_mask: int = 3
var wheel_mask: int = 1
## Callable(StringName) -> bool, e.g. track.surface(id) != null.
## Absent/invalid/unresolved metadata is always reported as unknown.
var surface_exists: Callable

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


func capabilities() -> Drive3DBackendCapabilities:
	var result := Drive3DBackendCapabilities.new()
	result.kind = Drive3DBackendCapabilities.Kind.PHYSICAL
	result.features = (Drive3DBackendCapabilities.Feature.WHEEL_CONTACT
		| Drive3DBackendCapabilities.Feature.SUSPENSION
		| Drive3DBackendCapabilities.Feature.AIRBORNE
		| Drive3DBackendCapabilities.Feature.WHEEL_KINEMATICS)
	return result


func configure(definition: Drive3DVehicleDefinition, _actor_id: StringName) -> bool:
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
	var body := Drive3DChassisBody.new()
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
	body.linear_damp = 0.05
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
	_body.global_transform = pose
	_body.linear_velocity = Vector3.ZERO
	_body.angular_velocity = Vector3.ZERO
	_body.constant_force = Vector3.ZERO
	_body.constant_torque = Vector3.ZERO
	_pending = false
	_samples.clear()
	_command = null
	_committed = initial_state(_definition, pose)
	return _committed.snapshot()


func set_paused(value: bool) -> void:
	_paused = value
	if value:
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
	return _command.steering * _definition.handling.max_steering_rad if wheel.steerable else 0.0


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
	_command = command
	_samples.clear()
	var pose: Transform3D = previous.pose
	var linear: Vector3 = previous.linear_velocity_m_s
	var angular: Vector3 = previous.angular_velocity_rad_s
	var load_limit: float = _definition.mass_kg * 9.81 * 4.0
	for wheel: Drive3DWheelDefinition in _definition.wheels:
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
			var forward: Vector3 = Drive3DProvisionalTraction.forward_axis(pose, normal, _steering(wheel))
			var tangent: Vector3 = Drive3DProvisionalTraction.force(_definition, wheel,
				command, forward, normal, velocity, load_n, dt)
			if not suspension.is_finite() or not tangent.is_finite() or not (suspension + tangent).is_finite():
				return _reject_step()
			sample.merge(contact, true)
			sample["grounded"] = true
			sample["suspension_force_n"] = suspension
			sample["tangent_force_n"] = tangent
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
	# Re-query at synchronized post-step pose for authoritative contact state.
	for i: int in range(_definition.wheels.size()):
		var wheel: Drive3DWheelDefinition = _definition.wheels[i]
		var entry: Drive3DWheelState = result.wheels[i]
		entry.steering_angle_rad = _steering(wheel)
		var hit: Dictionary = _contact(pose, wheel)
		if hit.is_empty():
			continue
		entry.grounded = true
		entry.contact_position_m = hit["point"]
		entry.contact_normal = hit["normal"]
		entry.surface_id = hit["surface_id"]
		entry.suspension_compression_m = hit["compression"]
		var forward: Vector3 = Drive3DProvisionalTraction.forward_axis(pose, entry.contact_normal, entry.steering_angle_rad)
		var velocity: Vector3 = _point_velocity(pose, entry.contact_position_m,
			result.linear_velocity_m_s, result.angular_velocity_rad_s)
		entry.angular_speed_rad_s = velocity.dot(forward) / wheel.radius_m
		result.grounded = true
	if not result.is_valid_for(_definition, capabilities()):
		return null
	_committed = result.snapshot()
	_completed_integrations += 1
	return result


## Read-only diagnostic snapshots. Forces correspond to the previous begin
## boundary; committed WheelState contacts are sampled at the finish boundary.
func force_samples() -> Array[Dictionary]:
	return _samples.duplicate(true)


func completed_integrations() -> int:
	return _completed_integrations
