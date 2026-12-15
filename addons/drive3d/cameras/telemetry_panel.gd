class_name Drive3DTelemetryPanel
extends Label
## Unsupported fields are explicitly N/A, never interpreted as measurements.

func present_actor(actor: Drive3DVehicleActor) -> void:
	if actor == null or not actor.is_active():
		present(null, null)
	else:
		present(actor.get_state(), actor.get_capabilities())

func present(state: Drive3DVehicleState, caps: Drive3DBackendCapabilities) -> void:
	text = format_snapshot(state, caps)

static func format_snapshot(state: Drive3DVehicleState, caps: Drive3DBackendCapabilities) -> String:
	if state == null or caps == null or not caps.is_valid():
		return "No vehicle target"
	var lines := PackedStringArray()
	lines.append("%s | tick %d / generation %d" % [state.actor_id, state.tick, state.generation])
	lines.append("Speed %.1f km/h | %.2f m/s" % [state.speed_m_s() * 3.6, state.speed_m_s()])
	lines.append("Velocity (world m/s): %.2f, %.2f, %.2f" % [
		state.linear_velocity_m_s.x, state.linear_velocity_m_s.y, state.linear_velocity_m_s.z])
	if caps.supports(Drive3DBackendCapabilities.Feature.DRIVETRAIN):
		lines.append("Gear %d | RPM %.0f" % [state.gear, state.engine_rpm])
	else:
		lines.append("Gear N/A | RPM N/A")
	for wheel: Drive3DWheelState in state.wheels:
		if wheel == null:
			continue
		var contact: String = "N/A"
		var suspension: String = "N/A"
		var slip: String = "N/A"
		if caps.supports(Drive3DBackendCapabilities.Feature.WHEEL_CONTACT):
			contact = "contact (%s)" % wheel.surface_id if wheel.grounded else "no contact"
		if caps.supports(Drive3DBackendCapabilities.Feature.SUSPENSION):
			suspension = "%.3f m" % wheel.suspension_compression_m
		if caps.supports(Drive3DBackendCapabilities.Feature.TIRE_SLIP) and wheel.grounded:
			slip = "%.3f ratio / %.3f rad" % [wheel.longitudinal_slip, wheel.lateral_slip_rad]
		lines.append("%s: %s | compression %s | slip %s" % [wheel.wheel_id, contact, suspension, slip])
	return "\n".join(lines)
