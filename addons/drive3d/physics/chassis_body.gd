class_name Drive3DChassisBody
extends RigidBody3D
## Engine synchronization witness; normal Godot integration owns motion.
var integration_count: int = 0
var contacts: Array[Drive3DVehicleEvent] = []

func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	integration_count += 1
	contacts.clear()
	var strongest: Dictionary = {}
	for i: int in range(state.get_contact_count()):
		var collider: Object = state.get_contact_collider_object(i)
		if not is_instance_valid(collider) or collider == self:
			continue
		var value: Variant = collider.get_meta(&"drive3d_collision_id", &"")
		if not (value is String or value is StringName):
			continue
		var subject := StringName(value)
		if not Drive3DContract.valid_id(subject):
			continue
		var point: Vector3 = state.get_contact_collider_position(i)
		var impulse: float = state.get_contact_impulse(i).length()
		if not point.is_finite() or not is_finite(impulse) or impulse <= 0.0:
			continue
		var previous: Drive3DVehicleEvent = strongest.get(subject)
		if previous != null and previous.impulse_ns >= impulse:
			continue
		var event := Drive3DVehicleEvent.new()
		event.kind = Drive3DVehicleEvent.Kind.COLLISION
		event.subject_id = subject
		event.position_m = point
		event.impulse_ns = impulse
		strongest[subject] = event
	var subjects: Array = strongest.keys()
	subjects.sort()
	for subject: StringName in subjects:
		contacts.append(strongest[subject])
