class_name Drive3DVehicleCamera
extends Camera3D
## Presentation only. Host calls after committed simulation work.
## Pass space only from a safe physics-query phase. Never queries vehicle internals.

var _profile: Drive3DCameraProfile = Drive3DCameraProfile.preset(Drive3DCameraProfile.Mode.CHASE)
var _has_target: bool = false
var _actor_id: StringName = &""
var _generation: int = -1
var _tick: int = -1
var _transition_left: float = 0.0
var _target_actor: Drive3DVehicleActor

func set_profile(value: Drive3DCameraProfile) -> bool:
	if value == null or not value.is_valid():
		return false
	_profile = value.duplicate() as Drive3DCameraProfile
	_transition_left = _profile.transition_seconds
	return true

func get_profile() -> Drive3DCameraProfile:
	return _profile.duplicate() as Drive3DCameraProfile

func has_target() -> bool:
	return _has_target

func clear_target() -> void:
	_has_target = false
	_actor_id = &""
	_generation = -1
	_tick = -1
	_transition_left = 0.0
	_target_actor = null

func present_actor(actor: Drive3DVehicleActor, delta: float, session_paused: bool = false,
		space: PhysicsDirectSpaceState3D = null, exclude: Array[RID] = []) -> bool:
	if actor == null or not actor.is_active():
		clear_target()
		return false
	if _target_actor != actor:
		clear_target()
		_target_actor = actor
	return present(actor.get_state(), actor.get_capabilities(), delta,
		session_paused or actor.is_paused() or actor.is_faulted(), space, exclude)

## Also accepts playback snapshots. Call clear_target when changing replay streams.
func present(state: Drive3DVehicleState, caps: Drive3DBackendCapabilities, delta: float,
		paused: bool = false, space: PhysicsDirectSpaceState3D = null,
		exclude: Array[RID] = []) -> bool:
	if state == null or caps == null or not caps.is_valid() or not Drive3DContract.valid_pose(state.pose):
		clear_target()
		return false
	if not state.linear_velocity_m_s.is_finite() or not is_finite(state.speed_m_s()) or not is_finite(delta) or delta < 0.0:
		return false
	var snap: bool = (not _has_target or _actor_id != state.actor_id
		or _generation != state.generation or state.tick < _tick)
	if paused and not snap:
		return true
	var anchor: Vector3 = state.pose.origin
	var up: Vector3 = state.pose.basis.y
	var ahead: Vector3 = -state.pose.basis.z
	var position_m: Vector3 = state.pose * _profile.mount_m
	var aim: Vector3 = state.pose * _profile.aim_m + state.linear_velocity_m_s * _profile.look_ahead_seconds
	match _profile.mode:
		Drive3DCameraProfile.Mode.TOP_DOWN:
			up = ahead
		Drive3DCameraProfile.Mode.TRACKSIDE:
			position_m = _profile.trackside_position_m
			up = Vector3.UP
		_:
			if caps.supports(Drive3DBackendCapabilities.Feature.AIRBORNE) and not state.grounded:
				var blended: Vector3 = up.lerp(Vector3.UP, _profile.airborne_horizon)
				if blended.length_squared() > 0.000001:
					up = blended.normalized()
	if not position_m.is_finite() or not aim.is_finite():
		return false
	var direction: Vector3 = aim - position_m
	if direction.length_squared() < 0.000001:
		direction = ahead
	var forward: Vector3 = direction.normalized()
	if absf(forward.dot(up)) > 0.995:
		up = Vector3.RIGHT if absf(forward.dot(Vector3.RIGHT)) < 0.9 else Vector3.UP
	var desired := Transform3D(Basis.looking_at(forward, up), position_m)
	var desired_fov: float = minf(_profile.max_fov_deg,
		_profile.base_fov_deg + state.speed_m_s() * _profile.speed_fov_deg_per_m_s)
	var weight: float = 1.0
	if not snap:
		if _transition_left > 0.0:
			weight = clampf(delta / _transition_left, 0.0, 1.0)
			_transition_left = maxf(0.0, _transition_left - delta)
		elif _profile.damping_seconds > 0.0:
			weight = 1.0 - exp(-delta / _profile.damping_seconds)
	else:
		_transition_left = 0.0
	var next_pose: Transform3D = desired if snap else global_transform.interpolate_with(desired, weight)
	# Pull in immediately after smoothing: smoothing must not tunnel the camera through a wall.
	if _profile.avoid_collision and space != null and _profile.collision_mask != 0:
		next_pose.origin = avoid_occlusion(space, anchor, next_pose.origin,
			_profile.collision_mask, _profile.collision_margin_m, exclude)
	global_transform = next_pose
	fov = desired_fov if snap else lerpf(fov, desired_fov, weight)
	_has_target = true
	_actor_id = state.actor_id
	_generation = state.generation
	_tick = state.tick
	return true

static func avoid_occlusion(space: PhysicsDirectSpaceState3D, anchor: Vector3,
		desired: Vector3, mask: int, margin: float, exclude: Array[RID]) -> Vector3:
	var offset: Vector3 = desired - anchor
	if offset.length_squared() < 0.000001:
		return desired
	var query := PhysicsRayQueryParameters3D.create(anchor, desired, mask, exclude)
	query.hit_from_inside = true
	var hit: Dictionary = space.intersect_ray(query)
	if hit.is_empty():
		return desired
	var point: Vector3 = hit["position"]
	var distance: float = clampf((point - anchor).dot(offset.normalized()) - margin, 0.0, offset.length())
	return anchor + offset.normalized() * distance
