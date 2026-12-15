class_name Drive3DVehicleDebug
extends MeshInstance3D
## World-space velocity, COM and measured contact normals. No collision objects.
## Optional actual forces are supplied by the host, never inferred from suspension.

@export var velocity_seconds: float = 0.3
@export var normal_length_m: float = 0.6
@export var force_m_per_n: float = 0.001
var _lines := ImmediateMesh.new()
var _material := StandardMaterial3D.new()

func _ready() -> void:
	mesh = _lines
	_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_material.vertex_color_use_as_albedo = true
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func clear_target() -> void:
	_lines.clear_surfaces()

## forces: dictionaries {actor_id, tick, generation, origin_m: Vector3, force_n: Vector3}.
## Host must provide actual measured values stamped with the published snapshot identity.
func present(state: Drive3DVehicleState, caps: Drive3DBackendCapabilities,
		definition: Drive3DVehicleDefinition, forces: Array[Dictionary] = []) -> void:
	clear_target()
	if state == null or caps == null or definition == null or not caps.is_valid():
		return
	var segments: Array[Dictionary] = build_segments(state, caps, definition, forces)
	if segments.is_empty():
		return
	_lines.surface_begin(Mesh.PRIMITIVE_LINES, _material)
	for segment: Dictionary in segments:
		var color: Color = segment["color"]
		var start: Vector3 = segment["start"]
		var end: Vector3 = segment["end"]
		_lines.surface_set_color(color)
		_lines.surface_add_vertex(to_local(start))
		_lines.surface_set_color(color)
		_lines.surface_add_vertex(to_local(end))
	_lines.surface_end()

func build_segments(state: Drive3DVehicleState, caps: Drive3DBackendCapabilities,
		definition: Drive3DVehicleDefinition, forces: Array[Dictionary] = []) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if state == null or caps == null or definition == null or not state.is_valid_for(definition, caps):
		return result
	var center: Vector3 = state.pose * definition.center_of_mass_m
	_add(result, center, center + state.linear_velocity_m_s * velocity_seconds, Color.CYAN)
	for axis: Vector3 in [state.pose.basis.x, state.pose.basis.y, state.pose.basis.z]:
		_add(result, center - axis * 0.18, center + axis * 0.18, Color.YELLOW)
	if caps.supports(Drive3DBackendCapabilities.Feature.WHEEL_CONTACT):
		for i: int in range(state.wheels.size()):
			var wheel: Drive3DWheelState = state.wheels[i]
			if not wheel.grounded:
				continue
			_add(result, wheel.contact_position_m,
				wheel.contact_position_m + wheel.contact_normal * normal_length_m, Color.GREEN)
			if caps.supports(Drive3DBackendCapabilities.Feature.SUSPENSION):
				var mount: Vector3 = state.pose * definition.wheels[i].mount_position_m
				_add(result, mount, mount - state.pose.basis.y * wheel.suspension_compression_m, Color.ORANGE)
	if caps.kind == Drive3DBackendCapabilities.Kind.PHYSICAL:
		for force: Dictionary in forces:
			if force.get("actor_id") != state.actor_id or force.get("tick") != state.tick or force.get("generation") != state.generation:
				continue
			if not force.get("origin_m") is Vector3 or not force.get("force_n") is Vector3:
				continue
			var origin: Vector3 = force["origin_m"]
			var vector: Vector3 = force["force_n"]
			_add(result, origin, origin + vector * force_m_per_n, Color.MAGENTA)
	return result

static func _add(result: Array[Dictionary], start: Vector3, end: Vector3, color: Color) -> void:
	if start.is_finite() and end.is_finite() and start.distance_squared_to(end) > 0.00000001:
		result.append({"start": start, "end": end, "color": color})
