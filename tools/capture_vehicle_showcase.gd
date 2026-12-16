extends "res://tests/presentation/test_vehicle_showcase.gd"

func _marker() -> String:
	return "DRIVE3D_SHOWCASE_GRAPHICS_OK"

func _capture(name: String) -> bool:
	await _frames(4)
	await RenderingServer.frame_post_draw
	var image: Image = root.get_texture().get_image()
	if image == null or image.is_empty():
		return false
	var directory: String = ProjectSettings.globalize_path("res://build/evidence")
	DirAccess.make_dir_recursive_absolute(directory)
	var path: String = directory.path_join("showcase-" + name + ".png")
	if image.save_png(path) != OK:
		return false
	print("SHOWCASE GRAPHICAL ", name, " ", image.get_size())
	return true
