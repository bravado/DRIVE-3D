class_name Drive3DChassisBody
extends RigidBody3D
## Internal engine synchronization witness, not a second simulation writer.
## Godot's normal integrator owns gravity, inertia and collision response.

var integration_count: int = 0


func _integrate_forces(_state: PhysicsDirectBodyState3D) -> void:
	integration_count += 1
