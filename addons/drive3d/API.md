# DRIVE-3D public vehicle API v1 (D3-02)

Godot 4.7.2, typed GDScript, Compatibility, 60 Hz. All public class names
start with Drive3D; no required autoloads, input actions, demo or track
dependencies. Underscore-prefixed fields/methods are implementation details;
GDScript does not enforce private members. The host and injected adapters
are trusted code. Do not modify internals or invoke backend hooks directly.

## Units and frames

Right-handed, +X right, +Y up, -Z forward in vehicle local space. World
pose is a finite proper rigid Transform3D (no scale, shear or reflection).
Distance/size/contact positions in metres; mass kg; velocities m/s and
rad/s in world axes; angles rad; torque N m; spring N/m; damper N s/m;
collision impulse N s; engine RPM is the explicit conventional exception.
Positive steering requests turn right, negative left. Wheel angular
velocity is positive for forward rolling. Longitudinal slip is a signed
dimensionless ratio (positive traction, negative braking); lateral slip
is signed radians (positive for velocity toward wheel-local right).
Suspension compression is displacement from full extension, in
[0, travel]. Contact normal is unit world vector; unknown/no contact
uses empty surface ID, ungrounded contact point/normal are zero. Grounded
means any wheel in contact, not proximity to a track.

## Public types and fields

Paths below relative to addons/drive3d. Resources are editor-authored
definitions; runtime classes are RefCounted. IDs are nonempty StringName values without leading or trailing whitespace
(rejected, not silently trimmed) (empty reserved for unknown/none). Stable IDs are assigned
by the caller, not node names or resource paths.

| Class / path | Public fields / methods |
| --- | --- |
| Drive3DContract, core/contract.gd | API_VERSION=1, TICKS_PER_SECOND=60, DELTA_SECONDS=1/60; static valid_id(StringName), finite_positive(float), valid_pose(Transform3D) -> bool |
| Drive3DWheelDefinition, vehicle/wheel_definition.gd | wheel_id, mount_position_m: Vector3 (chassis local), radius_m, width_m, suspension_travel_m, spring_rate_n_per_m, damper_rate_ns_per_m: float; steerable, driven, braked: bool; validation_errors() -> PackedStringArray |
| Drive3DHandlingProfile, vehicle/handling_profile.gd | profile_id, max_steering_rad, tire_grip (positive multiplier), steering_assist, stability_assist, traction_assist, brake_assist (0..1); validation_errors() |
| Drive3DVehicleDefinition, vehicle/vehicle_definition.gd | definition_id, mass_kg, center_of_mass_m: Vector3 (chassis local), chassis_size_m: Vector3, max_drive_torque_nm, max_brake_torque_nm, wheels: Array[Drive3DWheelDefinition] (ordered), handling: Drive3DHandlingProfile, optional model_scene/collision_scene: PackedScene; validation_errors(), snapshot() -> Drive3DVehicleDefinition |
| Drive3DDrivingCommand, core/driving_command.gd | throttle, brake, handbrake [0,1], steering [-1,1]; gear_request: GearRequest {NONE, REVERSE, NEUTRAL, DRIVE, SHIFT_UP, SHIFT_DOWN}; assisted_request: AssistedRequest {NONE, LEFT, RIGHT, STRAIGHT, U_TURN}; is_valid() -> bool, normalized() -> Drive3DDrivingCommand |
| Drive3DDriverController, core/driver_controller.gd | sample(state: Drive3DVehicleState, tick: int) -> Drive3DDrivingCommand; release_inputs() -> void |
| Drive3DBackendCapabilities, core/backend_capabilities.gd | kind: Kind {MOCK, PHYSICAL, ASSISTED}; features: int bitmask; supports(feature: Feature) -> bool, is_valid() -> bool, snapshot() |
| Drive3DWheelState, vehicle/wheel_state.gd | wheel_id, grounded: bool, contact_position_m/contact_normal: Vector3, surface_id, angular_speed_rad_s, steering_angle_rad, longitudinal_slip, lateral_slip_rad, suspension_compression_m: float; is_valid() -> bool, snapshot() |
| Drive3DVehicleState, vehicle/vehicle_state.gd | actor_id, tick/generation: int, pose: Transform3D, linear_velocity_m_s/angular_velocity_rad_s: Vector3, gear: int (-1 reverse, 0 neutral, positive forward), engine_rpm: float, grounded: bool, path_id, path_distance_m: float, wheels: Array[Drive3DWheelState]; speed_m_s(), signed_forward_speed_m_s() -> float; is_valid_for(definition, caps) -> bool, snapshot() |
| Drive3DVehicleEvent, core/vehicle_event.gd | kind: Kind, actor_id, subject_id, tick/sequence/generation: int, position_m: Vector3, impulse_ns: float, previous_surface_id, surface_id; event_id() -> String |

Definition validation reports all detected errors: IDs, uniqueness of wheel
IDs, nonempty wheel set, required handling, finite positive dimensions/mass,
finite nonnegative torque/travel/spring/damping, valid normalized assist
strengths and steering angle 0..PI/2. No chassis geometry or drivetrain
behavior is implied by these parameters. Future physics/tire models can
extend definitions through coordinated API changes.

Treat definitions and authored scene assets as immutable during a session.
Actor and backend each receive independent numeric definition copies,
including wheel resources and handling; PackedScene assets are shared
immutable references. Create per-actor visual/physical nodes from assets.
The actor never instantiates scenes. All state getters and controller/backend
state arguments are detached deep snapshots (including nested wheels).
Backend output is copied again before publication. Consumers may mutate
their copies but cannot write authoritative motion.

## Clock and actor

One Drive3DSimulationClock per simulation/session, explicit injection.
The clock is the only public mutation entry point:

~~~gdscript
spawn(id: StringName, definition: Drive3DVehicleDefinition,
      backend: Drive3DVehicleDynamics, controller: Drive3DDriverController = null,
      pose: Transform3D = Transform3D.IDENTITY) -> Drive3DVehicleActor
get_actor(id: StringName) -> Drive3DVehicleActor
reset(id: StringName, pose: Transform3D = Transform3D.IDENTITY) -> bool
pause_actor(id: StringName, value: bool) -> bool
transfer_controller(id: StringName, controller: Drive3DDriverController) -> bool
despawn(id: StringName) -> bool
set_paused(value: bool) -> bool
is_paused() -> bool
tick() -> int
is_tick_pending() -> bool
begin_tick() -> bool
finish_tick() -> bool
advance() -> bool
publish_checkpoint(id: StringName, checkpoint_id: StringName, observed_tick: int) -> bool
shutdown() -> bool
~~~

Spawn returns null on invalid resource, rigid pose, backend/capability
configuration, duplicate ID or ownership conflict; failed spawn does not
reserve the ID. IDs of successfully spawned actors are never reused in one
clock lifetime. Backend and controller instances are each leased to at most
one actor. Null controller means neutral. Transfer claims the new controller
before releasing the old; rejection retains ownership. Transfer to same
controller is a no-op; transfer to null releases it. Controller release
hooks run on acquisition/release, pause/resume, reset, fault and global
pause transitions; input adapters must clear held and queued actions.
Sample once per active tick; no previous command is reused. A null sample
is neutral. Finite overflow is clamped; any nonfinite analog or invalid
discrete request neutralizes the entire command. Controllers consume
one-shot requests when sampling; held analog requests may repeat.
Assisted requests are stripped for non-assisted backends.

Actor read-side:
~~~gdscript
actor_id() -> StringName
is_active() -> bool
is_paused() -> bool
is_faulted() -> bool
get_definition() -> Drive3DVehicleDefinition
get_capabilities() -> Drive3DBackendCapabilities
get_state() -> Drive3DVehicleState
drain_events() -> Array[Drive3DVehicleEvent]
~~~

Tick 0 is pre-motion. Spawn publishes a zero-velocity initial snapshot at
current tick, generation 0. Reset sets requested pose, zero velocities and
fresh backend state; generation increments, tick and event sequence never
rewind. Backend must clear its own integration, pending contacts and event
buffers on reset/despawn; reset preserves actor pause. Despawn releases
both leases, removes actor from clock, retains final snapshot/events in
the external handle. Explicit shutdown despawns all actors before dropping
clock/handles. Per-actor pause leaves last committed state/tick unchanged
while other actors progress. Global pause stops ticks and freezes all
backends while preserving per-actor pause. Individual resume during global
pause is rejected. Global pause itself has no per-actor event. Host must
also respect pause in its engine physics scheduling.

## Backend hooks

Subclass Drive3DVehicleDynamics (vehicle/vehicle_dynamics.gd):

~~~gdscript
capabilities() -> Drive3DBackendCapabilities
configure(definition: Drive3DVehicleDefinition, actor_id: StringName) -> bool
reset_state(pose: Transform3D) -> Drive3DVehicleState
begin_step(command: Drive3DDrivingCommand, previous: Drive3DVehicleState,
           tick: int, delta_seconds: float) -> bool
finish_step() -> Drive3DVehicleState
take_events() -> Array[Drive3DVehicleEvent]
set_paused(paused: bool) -> void
on_despawn() -> void
# static helper:
initial_state(definition: Drive3DVehicleDefinition, pose: Transform3D) -> Drive3DVehicleState
~~~

Capabilities are validated/frozen before configure. configure receives a
detached definition and prepares the backend; false rejects spawn.
reset_state returns validated state with requested pose and zero velocities.
initial_state constructs zero state with ordered wheel IDs.
begin_step prepares motion or applies forces; finish_step returns final
authoritative state. The backend owns motion exclusively; it must not poll
raw input, advance the clock, publish scores or change another actor.
Actor stamps identity/tick/generation irrespective of backend-provided
values. Invalid or missing finish state or rejected begin faults and pauses
only that actor, retaining last good state; other actors finish and the
clock consumes the tick. Reset then explicit resume recovers. False from
finish_tick/advance is a failure diagnostic, not permission to replay
the consumed tick.

Feature flags (bit values):
- WHEEL_CONTACT=1 (grounded/contact position/normal/surface)
- TIRE_SLIP=2 (requires contact)
- SUSPENSION=4 (requires contact)
- DRIVETRAIN=8 (gear/RPM)
- GRAPH_POSITION=16 (path_id and path_distance_m along directed path)
- COLLISION_EVENTS=32
- AIRBORNE=64 (requires contact)
- WHEEL_KINEMATICS=128 (angular speed/steering angle)

Physical backends cannot declare GRAPH_POSITION; assisted backends cannot
claim wheel contact, suspension, tire slip, collision or airborne physics.
A logical assisted backend may expose graph position without dependencies
on track classes. Unknown features rejected. Unsupported values are zero/
empty/false; consumers must check flags rather than infer telemetry from
defaults. No cross-platform determinism claim for physical simulation.

## Tick and event order

1. Host invokes begin_tick once at the designated pre-integration boundary;
   actors visited in sorted stable ID order. Controllers get previous
   published snapshot and next tick, commands normalized, backends prepared.
2. Host performs engine integration (physical) or synchronous backend work.
   Until finish, public committed snapshots remain unchanged. Lifecycle,
   checkpoint and nested ticks rejected during a pending tick or callbacks.
3. Host invokes finish_tick exactly once after motion; validates and
   commits snapshots, derives events and drains backend observations.
4. After finish returns, track/gameplay adapters may publish validated
   checkpoint observations for this tick. Consumers dispatch events and
   read snapshots for race rules, replay, camera, audio, visual interpolation.
   Do not consume partially committed actors from backend callbacks.

advance() is begin+finish for synchronous mock/assisted implementations;
physical hosts must integrate actual Godot physics between phases, not
assume advance integrates a RigidBody3D. D3-04 owns the concrete integration
and freeze implementation. Each clock uses a fixed delta, never render dt.

VehicleEvent.Kind enum (in declaration order): SPAWNED, RESET, PAUSED,
RESUMED, CONTROLLER_CHANGED, DESPAWNED, FAULTED, COLLISION, AIRBORNE,
LANDED, SURFACE_CHANGED, CHECKPOINT. Lifecycle events use current clock
tick; step events use committed or faulting tick. Surface changes ordered
by definition wheel order, then grounded transition, then collisions in
backend report order, then external checkpoint observations. Backend may
submit only COLLISION with stable subject_id, finite position_m and
nonnegative finite impulse_ns; malformed reports ignored. First collision
per subject per tick wins; duplicate checkpoint per actor/subject/tick
rejected, as are stale/future ticks, reset/paused/faulted actors and actors
without completed motion at that tick. No lap or crossing validation here:
trusted D3-07/09 adapter must verify actual crossing. SURFACE_CHANGED
subject is wheel ID; previous_surface_id/surface_id carry the change.
Other payload fields default zero/empty.

Actor allocates monotonically increasing sequence starting at 1. event_id()
is actor_id + ':' + sequence, unique within session, including resets.
Replay storage must namespace by its own session ID. Drain once after each
tick/lifecycle batch; dispatch to multiple observers externally. Queue is
not bounded/persisted by the contract; session owner must drain regularly.
For cross-actor deterministic processing sort by (tick, actor_id, sequence);
no global causal ordering between distinct actors at the same tick.

## D3-07 surface and track seam

D3-07 confirmed this seam in issue #7 (comment 7736188972).
Surface IDs are StringName, unknown/no contact empty. The D3-07 builder
publishes drive3d_surface_id collider metadata; D3-08 resolves it via
TrackDefinition.surface(id) to Drive3DSurfaceDefinition. SurfaceDefinition
(grip, rolling resistance, effects tags), collision metadata and graph
records belong to D3-07/08 under world/ and tracks/. WheelState carries only
the surface ID and world-space contact. Track socket frames must have full
orientation, +Y up/-Z forward in their local frame, and not assume global
up. Track graph, checkpoint/spawn IDs, geometry and collision layers/masks
are owned by D3-07/08. Assisted path_id is opaque directed path ID and
path_distance_m is nonnegative distance along that path. The core actor
does not resolve track resources or require a graph. Track/game adapter
publishes checkpoint observations after motion; core does not score them.

Track validation uses the same `Drive3DContract.valid_id` and `valid_pose` helpers. See [combined integration API](../../docs/integration-api.md) for required/optional identifiers, collider metadata, world-frame conversion and acceptance gates.

## Consumer and validation

Drive3DMockDynamics (vehicle/mock_dynamics.gd) has MOCK kind, zero feature
flags and speed_scale_m_s (default 6). It directly translates along local
forward by max(0, throttle - max(brake,handbrake)) * scale * fixed delta;
no actual forces, gravity, steering, tire contact or collision. This is a
contract test fixture only.

Copy addons/drive3d into a blank Godot 4.7.2 project, then copy
demos/contracts/consumer.gd and run.gd at the same paths. Import and run:

    godot --headless --path . --import
    godot --headless --path . --script res://demos/contracts/run.gd

Expected: tick 60, position approximately (0,0,-3), speed 3 m/s,
DRIVE3D_TEST_OK. The bootstrap graphical scene stays unchanged.
Repository checks: make test SUITE=tests/contracts/test_lifecycle.gd
(or test_validation.gd, test_backends.gd, test_events.gd, test_consumer.gd),
then make check, make smoke-native, make smoke-web. Blank-addon gate imports
the addon alone first, then runs the consumer in that otherwise empty
project. No central test registry modified.

No real physics, tire/suspension forces, race rules, track geometry, device
input, persistence or rendering adapters are implemented in D3-02. Numeric
profiles are initial public vocabulary; any additions/semantic changes
require coordinated API documentation and regression coverage.

## D3-05 physical drivetrain extension

PhysicalDynamics adds a per-lease copied Drive3DDrivetrainProfile resource and optional
surface_properties resolver, without changing clock or state types. DRIVETRAIN and
TIRE_SLIP are now supported. Reset starts in first gear at idle with zero wheel
rotation. Airborne wheels may rotate but have zero slip/contact force. See
[handling API](../../docs/handling-api.md) for units, limits, gearing and surface seam.

## D3-14 ordered logical command extension (additive API v1)

`Drive3DAssistedIntent` (core/assisted_intent.gd) contains one typed Kind,
with fixed integer IDs 1–9: TURN_LEFT, TURN_RIGHT, TURN_STRAIGHT, TURN_U_TURN,
LANE_LEFT, LANE_RIGHT, INDICATOR_LEFT, INDICATOR_RIGHT, CANCEL. Command field
`assisted_intents: Array[Drive3DAssistedIntent]` defaults to empty, max 64.
Null or invalid entries invalidate the entire command; normalized() preserves
order and deep-copies entries. effective_assisted_intents() returns detached
entries; a nonempty list wins over assisted_request, otherwise the legacy
non-NONE turn is mapped to one intent. Existing enum IDs are unchanged.
Non-assisted actors strip both fields before backend dispatch. Gear requests
and held analog commands are independent. The input adapter consumes its
queue once per sample; no default keyboard/gamepad mappings changed.
Replay writers should encode the list as ordered integer IDs, never objects;
see docs/assisted-api.md for compatibility and outstanding behavioral work.

### Committed logical observations (D3-14)

VehicleEvent.Kind appends 12 LOGICAL_MANEUVER_STARTED, 13
LOGICAL_MANEUVER_COMPLETED, 14 LOGICAL_PATH_CHANGED, 15
LOGICAL_INDICATOR_CHANGED. No existing IDs change. Assisted GRAPH_POSITION
backends may submit these through take_events(); other backends cannot.
Actor validates each observation after committing its candidate, copies
payload and stamps actor/tick/generation/sequence. Fields: offset_s within
[0,1/60], from_path_id, to_path_id, maneuver, indicator (empty/left/right),
indicator_since_tick (-1 when empty). Backend order and nondecreasing offsets
are required. Logical events have no physical impulse/contact fields.
See docs/assisted-api.md for labels and transition boundaries.
