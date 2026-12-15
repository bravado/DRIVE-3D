extends Node3D
const Fixtures = preload("res://assets/track_pieces/fixtures.gd")

var _lines := ImmediateMesh.new()
var _camera: Camera3D
var _view: int = 0

func _ready() -> void:
	var definition: Drive3DTrackDefinition = Fixtures.definition()
	var builder := Drive3DTrackBuilder.new()
	var geometry: Node3D = builder.build(definition)
	builder.free()
	if geometry == null:
		push_error("Track fixture invalid: " + str(definition.validate()))
		return
	add_child(geometry)
	var debug := MeshInstance3D.new()
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.vertex_color_use_as_albedo = true
	debug.mesh = _lines
	debug.material_override = material
	add_child(debug)
	_lines.surface_begin(Mesh.PRIMITIVE_LINES)
	for piece: Drive3DTrackPiece in definition.pieces:
		for socket: Drive3DTrackSocket in piece.sockets:
			var frame: Transform3D = piece.placement * socket.frame
			_axes(frame)
			_line(frame.origin - frame.basis.x * socket.width_m / 2.0, frame.origin + frame.basis.x * socket.width_m / 2.0, Color.ORANGE)
	for path: Drive3DTrackPath in definition.graph.paths:
		for i: int in range(1, path.spline.frames.size()):
			var a: Transform3D = path.spline.frames[i - 1]
			var b: Transform3D = path.spline.frames[i]
			_line(a.origin + a.basis.y * 0.12, b.origin + b.basis.y * 0.12, Color.MAGENTA if path.airborne else Color.CYAN)
	for gate: Drive3DTrackCheckpoint in definition.checkpoints:
		var f: Transform3D = gate.frame
		var x: Vector3 = f.basis.x * gate.width_m / 2.0
		var y: Vector3 = f.basis.y * gate.height_m / 2.0
		_line(f.origin - x - y, f.origin - x + y, Color.YELLOW)
		_line(f.origin + x - y, f.origin + x + y, Color.YELLOW)
		_line(f.origin - x + y, f.origin + x + y, Color.YELLOW)
		_line(f.origin - x - y, f.origin + x - y, Color.YELLOW)
	_lines.surface_end()
	_camera = $Camera3D
	_set_view()
	print("DRIVE3D_TRACK_LAB_READY")

func _line(a: Vector3, b: Vector3, color: Color) -> void:
	_lines.surface_set_color(color)
	_lines.surface_add_vertex(a)
	_lines.surface_set_color(color)
	_lines.surface_add_vertex(b)

func _axes(f: Transform3D) -> void:
	_line(f.origin, f.origin + f.basis.x * 3.0, Color.RED)
	_line(f.origin, f.origin + f.basis.y * 3.0, Color.GREEN)
	_line(f.origin, f.origin - f.basis.z * 3.0, Color.BLUE)

func _set_view() -> void:
	match _view:
		0:
			_camera.position = Vector3(70, 135, 100)
			_camera.look_at(Vector3(-12, 0, -40))
		1:
			_camera.position = Vector3(-22, 45, 28)
			_camera.look_at(Vector3(-60, 3, -30))
		2:
			_camera.position = Vector3(-95, 1, 12)
			_camera.look_at(Vector3(-85, 6, -15))

func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_SPACE and _camera != null:
		_view = (_view + 1) % 3
		_set_view()
