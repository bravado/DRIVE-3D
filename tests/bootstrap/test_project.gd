extends SceneTree
## Independent bootstrap configuration regression.

var _failures: int = 0

func _initialize() -> void:
	call_deferred("_run")

func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		push_error(message)

func _run() -> void:
	var version: Dictionary = Engine.get_version_info()
	_check(version["major"] == 4 and version["minor"] == 7 and version["patch"] == 2 and version["status"] == "stable", "Pinned engine version")
	_check(Engine.physics_ticks_per_second == 60, "Fixed 60 Hz physics")
	_check(ProjectSettings.get_setting("rendering/renderer/rendering_method") == "gl_compatibility", "Compatibility renderer")
	_check(ProjectSettings.get_setting("rendering/renderer/rendering_method.mobile") == "gl_compatibility", "Mobile Compatibility renderer")
	_check(ResourceLoader.exists("res://demos/bootstrap/main.tscn", "PackedScene"), "Bootstrap scene exists")
	if _failures == 0:
		print("DRIVE3D_TEST_OK")
	quit(0 if _failures == 0 else 1)
