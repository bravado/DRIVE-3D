extends Node3D
## Bootstrap-only presentation. No simulation or gameplay is implemented.

func _ready() -> void:
	await get_tree().process_frame
	print("DRIVE3D_READY")
