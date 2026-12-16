class_name Drive3DPresentationSample
extends RefCounted
## Optional committed sidecar, not a simulation command or event producer.
## The host/replay adapter must bind sidecar values to the same snapshot.
enum Indicator { OFF, LEFT, RIGHT, HAZARD }
var actor_id: StringName = &""
var tick: int = -1
var generation: int = -1
var has_drivetrain_detail: bool = false
var load_fraction: float = 0.0
var brake_fraction: float = 0.0
var limiter: bool = false
var engine_braking: bool = false
var has_indicator: bool = false
var indicator: Indicator = Indicator.OFF
## -1 retains the legacy global blink phase for explicit sidecars.
var indicator_since_tick: int = -1
var has_brake: bool = false

static func for_state(state: Drive3DVehicleState) -> Drive3DPresentationSample:
	var s := Drive3DPresentationSample.new()
	s.actor_id = state.actor_id
	s.tick = state.tick
	s.generation = state.generation
	return s

## Call only at a successful physical host commit boundary. Torque is modeled
## propulsion demand, not a measured external force. The diagnostic has no ID.
static func from_diagnostic(state: Drive3DVehicleState, data: Dictionary, peak_torque: float) -> Drive3DPresentationSample:
	var s := for_state(state)
	if not (data.get("rpm") is float or data.get("rpm") is int):
		return s
	if data.get("gear") != state.gear or not is_equal_approx(float(data["rpm"]), state.engine_rpm):
		return s
	if not is_finite(peak_torque) or peak_torque <= 0.0:
		return s
	for key: String in ["propulsion_engine_nm", "effective_brake", "engine_braking_nm"]:
		if not data.has(key) or not (data[key] is float or data[key] is int) or not is_finite(float(data[key])):
			return s
	if not data.get("limiter_active") is bool:
		return s
	s.has_drivetrain_detail = true
	s.has_brake = true
	s.load_fraction = clampf(absf(float(data["propulsion_engine_nm"])) / peak_torque, 0.0, 1.0)
	s.brake_fraction = clampf(float(data["effective_brake"]), 0.0, 1.0)
	s.limiter = bool(data["limiter_active"])
	s.engine_braking = float(data["engine_braking_nm"]) > 1.0
	return s

func matches(state: Drive3DVehicleState) -> bool:
	return actor_id == state.actor_id and tick == state.tick and generation == state.generation \
		and is_finite(load_fraction) and load_fraction >= 0.0 and load_fraction <= 1.0 \
		and is_finite(brake_fraction) and brake_fraction >= 0.0 and brake_fraction <= 1.0 \
		and indicator >= Indicator.OFF and indicator <= Indicator.HAZARD \
		and indicator_since_tick >= -1 and indicator_since_tick <= state.tick
