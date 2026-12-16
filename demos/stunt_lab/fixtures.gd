extends RefCounted
## Original physical test course. Ribbons are built by the existing track builder.
const Car = preload("res://demos/driving_lab/lab_car.gd")
const IDS: Array[StringName] = [&"asphalt", &"gravel", &"dirt", &"grass", &"sand", &"low_grip"]
const NAMES: Array[String] = ["Asphalt", "Gravel", "Dirt", "Grass", "Sand", "Low grip", "Split grip", "Barrier", "Jump", "Banked bend", "Loop", "Twist / hill"]
const COLORS: Array[Color] = [Color("#52616a"), Color("#a9947b"), Color("#8e6248"), Color("#58845a"), Color("#d5b17d"), Color("#8aa7c6")]
const LOOP_RADIUS_M: float = 10.0
const LOOP_ENTRY := Vector3(130, 0, -125)
const LOOP_OFFSET_M: float = 8.0
const LOOP_WIDTH_M: float = 7.0
const LOOP_APPROACH_M: float = 80.0
const TWIST_START_Z: float = -30.0
const TWIST_LENGTH_M: float = 90.0
const TWIST_END_Z: float = TWIST_START_Z - TWIST_LENGTH_M

static func loop_frame(angle: float) -> Transform3D:
	var p: Vector3 = LOOP_ENTRY + Vector3(LOOP_OFFSET_M * angle / TAU, LOOP_RADIUS_M * (1.0 - cos(angle)), -LOOP_RADIUS_M * sin(angle))
	var tangent := Vector3(LOOP_OFFSET_M / (TAU * LOOP_RADIUS_M), sin(angle), -cos(angle))
	return frame(p, tangent, Vector3(0, cos(angle), sin(angle)))

static func loop_start(approach_m: float) -> Transform3D:
	var pose: Transform3D = loop_frame(0.0)
	pose.origin += pose.basis.z * approach_m + pose.basis.y * 0.72
	return pose

## Explicit high-load coilover setup for the loop fixture only. No extra force
## source, contact attraction, steering assistance, or pose correction.
static func loop_definition() -> Drive3DVehicleDefinition:
	var value: Drive3DVehicleDefinition = Car.definition()
	value.definition_id = &"lab_loop_coupe"
	for wheel: Drive3DWheelDefinition in value.wheels:
		wheel.spring_rate_n_per_m = 130000.0
		wheel.damper_rate_ns_per_m = 9000.0
	return value

static func spawn_pose(index: int) -> Transform3D:
	var x: float = -60.0 + index * 12.0
	match index:
		6: x = 12.0
		7: x = 28.0
		8: x = 44.0
		9: x = 68.0
		10: return loop_start(LOOP_APPROACH_M)
		11: x = 155.0
	return Transform3D(Basis.IDENTITY, Vector3(x, 0.72, 5))

static func box(parent: Node3D, id: StringName, surface: StringName, size: Vector3, pose: Transform3D, color: Color, layer: int = 1) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.transform = pose
	body.collision_layer = layer
	body.collision_mask = 0
	body.set_meta(&"drive3d_collision_id", id)
	if surface != &"":
		body.set_meta(&"drive3d_surface_id", surface)
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collision.shape = shape
	body.add_child(collision)
	Car.box(body, size, Vector3.ZERO, color)
	parent.add_child(body)
	return body

static func lane(parent: Node3D, id: StringName, surface: StringName, x: float, width: float, start_z: float, end_z: float, height: float = 0.0) -> void:
	var color_index: int = IDS.find(surface)
	var color: Color = COLORS[maxi(0, color_index)]
	box(parent, id, surface, Vector3(width, 1.0, start_z - end_z),
		Transform3D(Basis.IDENTITY, Vector3(x, height - 0.5, (start_z + end_z) * 0.5)), color)

static func frame(point: Vector3, tangent: Vector3, normal: Vector3) -> Transform3D:
	return Drive3DTrackFrame.from_forward_normal(point, tangent, normal)

static func ribbon(parent: Node3D, id: StringName, frames: Array[Transform3D], width: float) -> bool:
	var track := Drive3DTrackDefinition.new()
	track.id = id
	var surface := Drive3DSurfaceDefinition.new()
	surface.id = &"asphalt"
	track.surfaces.append(surface)
	var piece := Drive3DTrackPiece.new()
	piece.id = &"ribbon"
	var strip := Drive3DTrackStrip.new()
	strip.surface_id = surface.id
	strip.width_m = width
	strip.spline = Drive3DSampledSpline.new()
	strip.spline.frames = frames
	piece.strips.append(strip)
	track.pieces.append(piece)
	var builder := Drive3DTrackBuilder.new()
	var geometry: Node3D = builder.build(track)
	builder.free()
	if geometry == null:
		return false
	parent.add_child(geometry)
	return true

static func build(parent: Node3D) -> bool:
	for i: int in range(IDS.size()):
		var x: float = spawn_pose(i).origin.x
		lane(parent, StringName("lane_%s" % IDS[i]), IDS[i], x, 9.0, 12, -190)
	lane(parent, &"split_asphalt", &"asphalt", 9.75, 4.5, 12, -190)
	lane(parent, &"split_ice", &"low_grip", 14.25, 4.5, 12, -190)
	lane(parent, &"impact_runway", &"asphalt", 28, 10, 12, -190)
	box(parent, &"barrier", &"", Vector3(10, 3, 0.6),
		Transform3D(Basis.IDENTITY, Vector3(28, 1.5, -110)), Color("#db764b"), 4)
	lane(parent, &"jump_runway", &"asphalt", 44, 10, 12, -65)
	var ramp: Array[Transform3D] = []
	for i: int in range(41):
		var t: float = float(i) / 40.0
		ramp.append(frame(Vector3(44, 3.0 * t * t, -65 - 20 * t),
			Vector3(0, 6 * t, -20), Vector3.UP))
	var ok: bool = ribbon(parent, &"takeoff", ramp, 10)
	lane(parent, &"landing", &"asphalt", 44, 12, -96, -180, 2.0)
	lane(parent, &"bank_runway", &"asphalt", 68, 10, 12, -30)
	var bank: Array[Transform3D] = []
	for i: int in range(81):
		var t: float = float(i) / 80.0
		var angle: float = t * PI * 0.5
		var forward := Vector3(sin(angle), 0, -cos(angle))
		# Bank inward, with a smooth entry/exit roll.
		var normal: Vector3 = Vector3.UP.rotated(forward, 0.42 * sin(PI * t))
		bank.append(frame(Vector3(68 + 25 * (1 - cos(angle)), 0, -30 - 25 * sin(angle)), forward, normal))
	ok = ribbon(parent, &"bank", bank, 10) and ok
	box(parent, &"bank_exit", &"asphalt", Vector3(24, 1, 10),
		Transform3D(Basis.IDENTITY, Vector3(105, -0.5, -55)), COLORS[0])
	var entry: Transform3D = loop_frame(0.0)
	var approach: Transform3D = entry
	approach.origin += entry.basis.z * 140.0
	var entry_frames: Array[Transform3D] = [approach, entry]
	ok = ribbon(parent, &"loop_runway", entry_frames, LOOP_WIDTH_M) and ok
	var loop: Array[Transform3D] = []
	for i: int in range(241):
		loop.append(loop_frame(TAU * float(i) / 240.0))
	ok = ribbon(parent, &"vertical_loop", loop, LOOP_WIDTH_M) and ok
	var departure: Transform3D = loop_frame(TAU)
	var finish: Transform3D = departure
	finish.origin -= departure.basis.z * 70.0
	var exit_frames: Array[Transform3D] = [departure, finish]
	ok = ribbon(parent, &"loop_exit", exit_frames, LOOP_WIDTH_M) and ok
	lane(parent, &"twist_runway", &"asphalt", 155, 10, 12, -30)
	var twist: Array[Transform3D] = []
	for i: int in range(121):
		var t: float = float(i) / 120.0
		var p := Vector3(155, 8 * sin(PI * t) * sin(PI * t), TWIST_START_Z - TWIST_LENGTH_M * t)
		var tangent := Vector3(0, 8 * PI * sin(TAU * t), -TWIST_LENGTH_M)
		var normal: Vector3 = Vector3.UP.rotated(tangent.normalized(), 0.40 * sin(TAU * t))
		twist.append(frame(p, tangent, normal))
	ok = ribbon(parent, &"twisted_hill", twist, 10) and ok
	lane(parent, &"hill_exit", &"asphalt", 155, 10, TWIST_END_Z, -190)
	for i: int in range(NAMES.size()):
		var label := Label3D.new()
		label.text = NAMES[i]
		label.font_size = 64
		label.pixel_size = 0.012
		label.position = spawn_pose(i).origin + Vector3(0, 3, -7)
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		parent.add_child(label)
	return ok
