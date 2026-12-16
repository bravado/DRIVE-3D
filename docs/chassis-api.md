# D3-04 physical chassis and Driving Lab (candidate)

Foundation: integrated master 454e88a70899340a250a1a0a001c9bd8c4e98ebc,
D3-02 PR #19 and D3-07 PR #18. The v1 core API, bootstrap scene,
project settings, test runner and CI workflows are unchanged.

## Backend and engine host

Add one Drive3DPhysicsHost (Node3D) to an active 3D world. Its clock is
the session's Drive3DSimulationClock. Instantiate a separate
Drive3DPhysicalDynamics per actor, set its host and optional contact
configuration, then spawn via the existing clock. Example:

    var host := Drive3DPhysicsHost.new()
    add_child(host)
    var backend := Drive3DPhysicalDynamics.new()
    backend.host = host
    backend.surface_exists = func(id: StringName) -> bool: return track.surface(id) != null
    var actor: Drive3DVehicleActor = host.clock.spawn(
        &"car", definition, backend, controller, spawn_pose)

The example's track, definition, controller and spawn_pose are supplied by
the game. A null controller is neutral. Configure host before spawning.
An identity or rigid stationary host is recommended. Bodies are top-level
and independent of host transforms. The physical backend uses only
core/vehicle and its own physics classes, not tracks or demos.

The host owns physics processing at 60 Hz, time_scale 1.0, normal Godot
SceneTree execution (do not manually step PhysicsServer, drive this clock,
disable the host or pause the entire tree while a tick is pending).
One fixed-step latency is intentional:

1. At physics callback N, the host finishes any pending tick from N-1,
   after the engine has synchronized the previous physics step.
2. Emit tick_boundary(committed_tick, previous_step_ok). At this
   synchronous boundary, read all committed actors, drain events, publish
   checkpoints and apply queued lifecycle changes. The initial boundary
   has tick 0 and no previous motion. A globally paused clock still emits
   boundaries. A false diagnostic consumes the faulting tick.
3. Invoke begin_tick once. Each active physical backend validates forces,
   applies them to its single rigid body and records its integration
   callback counter. tick_prepared(next_tick) is observation-only.
4. The engine performs its real physics step after _physics_process.
   At the next synchronized callback the host requires the immediately
   following Engine.get_physics_frames() value; the physical backend
   requires exactly one new _integrate_forces callback. Neither the host
   nor the body script manually integrates position or velocity.
5. finish_step reads synchronized motion and re-queries contacts at that
   pose. Only the clock publishes state. No actor is advanced twice.
   Wrong-phase prepare/finish returns failure, faults the actor and
   preserves its last valid committed snapshot.

Do not invoke clock.advance() with physical actors. Outside-host begin
is rejected by this backend; misuse can consume a fault tick under the
existing D3-02 rules. Do not invoke finish_tick or mutate the clock from
tick_prepared. Lifecycle changes after begin are already rejected by
the core. Queue UI requests and apply them at tick_boundary. Initial spawn
before the host's first tick is also supported. Call host.shutdown()
at a boundary before teardown; it releases leases and stops processing.
Tree-exit fallback releases leases and discards any unprovable pending
motion. No arbitrary external transforms or forces may be applied to
the chassis. Paused actors are frozen and preserve committed velocities
for resumption. Reset clears velocities, wheel/force samples and pending
work, retains actor pause, increments generation via the clock.
Failed preparation immediately freezes the body. Failed completion
restores the last valid pose; reset then explicit resume is required.
There is no rollback of interactions already integrated by Godot.
Despawn immediately disables collision layers/masks and queues body deletion.

Godot references: [physics processing](https://docs.godotengine.org/en/stable/tutorials/physics/physics_introduction.html),
[RigidBody3D](https://docs.godotengine.org/en/stable/classes/class_rigidbody3d.html)
(positioned forces use a world-axis offset from body origin, not COM),
and Godot main loop source (sync/flush, scene physics callback, server step).
These references explain the design; executable ordering proof is the
new integration regression, not documentation alone.

## Contact and force model

Each wheel casts from its authored local mount along chassis-local -Y
through radius + suspension travel, with explicit self RID exclusion.
Compression = clamp(radius + travel - hit distance, 0, travel).
Reject back-facing/nearly perpendicular normals (dot local up < 0.2),
nonfinite/invalid hit data, dynamic-body contacts and non-body areas.
A valid contact uses the true world-space unit normal, including slope
and inverted orientation. No world-Y grounding or transform snapping.

Compression speed estimates the local ray-plane intersection rate:
minus mount point velocity dotted with hit normal, divided by dot of
normal and local up. This is a stationary-plane approximation.
Load = clamp(spring rate * compression + damping * compression speed,
0, 4 * mass * 9.81) N per wheel. Force is along the real contact normal,
applied at the world hit point (offset from chassis origin).
Point velocities include angular velocity about configured COM.
All wheel forces are calculated and checked before any are applied.
Airborne wheels generate zero suspension and tangent force.

The provisional tangent policy is isolated in provisional_traction.gd.
Projected local forward is rotated by negative steering about the
contact normal, so positive steering points right. Drive torque/radius
on driven wheels, braking, low-speed lateral/rolling damping and a
load-limited tangent-force cap provide lab control. This is not a
production tire/drivetrain model. D3-05 can replace this policy while
retaining the host, chassis, surface seam and contact acquisition.
Gear requests, RPM, combined-slip state, assists and collision events
are not implemented. Angular speed is a contact-point rolling estimate;
airborne angular speed is zero, not free-spinning tire inertia.
Capabilities are PHYSICAL, WHEEL_CONTACT, SUSPENSION, AIRBORNE and
WHEEL_KINEMATICS only; unsupported fields remain zero.

Default collision is an authored-size box. Optional collision_scene is
a trusted Node3D tree of rigid-frame, enabled CollisionShape3D nodes
(box/sphere/capsule/cylinder/convex polygon); flattened into direct
shape children of the one body. Nested CollisionObject3D, nonrigid
transforms, disabled/missing/concave shapes are rejected. Engine computes
inertia from shape and mass; center_of_mass_m overrides COM. model_scene
is presentation-owned and not instantiated by this backend. Numeric
prototype envelope: mass 1..100000 kg, size vector length 0.01..100 m,
COM/mount length <=100 m, <=32 wheels, radii 0.01..10 m, width/travel
<=10 m, spring <=1e7 N/m, damper <=1e6 Ns/m, drive/brake torque <=1e6 Nm.
Core validation also applies. These are guardrails, not recommended tuning.

## Surface and debug seam

Backend configuration before spawn: chassis_layer=2, chassis_mask=3,
wheel_mask=1 (caller may override). D3-07 static track layer 1 works
without a core dependency. Ray hits on other chassis are not accepted.
The collider metadata drive3d_surface_id must be StringName or String
and pass Drive3DContract.valid_id. Supply surface_exists Callable
(StringName -> bool) to resolve against the actual track definition.
No resolver, unknown, missing or malformed ID means empty; a real
contact can still be grounded. Surface friction is D3-08's work.
No navigation hints are interpreted as ground contact.

Read actor.get_state() for committed wheel telemetry. Backend
force_samples() returns deep-detached dictionaries in definition wheel
order with wheel_id, mount, grounded, point, normal, compression,
suspension_force_n and tangent_force_n (and surface_id on contact).
These are **pre-integration applied forces**, not the post-step contacts.
completed_integrations() reports successful per-lease engine integrations;
reset does not reset the counter, despawn does. No direct body handle
or mutable force/transform interface is exposed.

## Playtest

    make toolchain
    make check
    make test SUITE=tests/physics/chassis/test_physical_lifecycle.gd
    make test SUITE=tests/physics/chassis/test_contact_frames.gd
    make test SUITE=tests/physics/chassis/test_driving_lab.gd
    make run RUN_ARGS="res://demos/driving_lab/chassis.tscn"

Or open demos/driving_lab/chassis.tscn in the editor and press F6.
Original procedural four-wheel orange coupe, flat pad, slope lane,
progressive bumps and split-wheel blocks; no imported art or dependencies.

- Wait for all four contacts and stable resting load; HUD displays tick,
  speed, individual compression in mm, load N, surface and fault status.
- W/S or up/down = throttle/brake, A/D or left/right = steering,
  Space = provisional brake/handbrake, P = pause/resume, V = debug.
- R or 1 = reset flat pad, 2 = slope lane, 3 = bump/split-wheel lane.
  Drive forward to the obstacles and compare left/right wheel telemetry.
- Green contact rays, yellow normals, blue support forces, cyan velocity
  and magenta COM. Orange ray = no contact. Capture rest, slope, split
  wheel compression and airborne/relanding with HUD visible.
- Verify pause holds position/tick, resume moves, reset clears motion,
  and no fault appears. Escape the ground and recover with R if needed.

Existing export gates: make smoke-native and make smoke-web with pinned
Playwright from docs/development.md. Both export all resources but boot
the unchanged bootstrap. To exercise the lab in Web, use a disposable
local checkout, set project.godot run/main_scene to
res://demos/driving_lab/chassis.tscn, make serve-web and visit the printed
loopback URL. Restore project.godot afterward; do not commit that change.
Check console, visuals, contact HUD and controls in the browser.
This manual lab-specific Web smoke is not yet executed.

## Measurement and acceptance

The lab mass is 1050 kg, four 32000 N/m springs, 3500 Ns/m dampers,
0.33 m radius, 0.26 m travel, mount Y -0.20 m. At nominal 9.8 m/s²,
ideal symmetric equilibrium predicts 80.39 mm compression, 0.70961 m
chassis origin height and 10290 N total support. **These are analytical
predictions, not measured results.**

The actual engine regression drops two cars, asserts one controller sample
and one synchronized integration per active tick, checks gravity motion
between phases, and measures rest after 180 ticks: height ±55 mm,
compression ±35 mm, speed <0.12 m/s, total support within 18% of weight.
It emits D3-04 REST with observed height, velocity and total load.
The contact regression observes actual inclined and inverted normals,
natural ceiling contact loss, surface resolution and finite bounded forces.
It emits D3-04 SLOPE with measured speed, normal, load and contact count.
The lab scene test verifies camera, visual mesh, debug mesh, HUD and
committed physics state headlessly.

Local runtime has neither Godot nor direct GitHub DNS; no import,
regressions, exports, graphics capture or measured settling values were
available when this candidate was authored. Hosted CI and manual playtest
are required before declaring D3-04 validated. Record actual printed
measurements and capture in the PR after successful validation.

## Limitations and backend decision

Custom RigidBody3D preferred to VehicleBody3D because contact acquisition,
force policy and telemetry are explicit, with no independent vehicle
integration owner. No comparative performance benchmark yet. Single ray
per wheel does not model tire volume, sidewall/curb contacts, contact
patch averaging or sharp edge continuity. No moving-platform reaction
forces, physical wheel bodies, driven wheel inertia, anti-roll bar,
bump stops, reverse/gearbox, engine model, ABS, advanced grip,
continuous wheel sweep, replay determinism or loop adhesion guarantees.
Slope may drift with provisional damping. Chassis collision is coarse
and handled by the engine; collision event reporting is deferred.
Numerical tolerances are candidate gates; tune after evidence, not
by weakening assertions to hide a phase or stability problem.

## D3-05 supersession

The provisional tangent policy described above is historical. D3-05 replaces it;
see [handling API](handling-api.md) for current drivetrain, tire telemetry, lab
controls and test commands. Chassis geometry, contact and engine-phase ownership
remain unchanged. Linear damping is replaced by explicit aerodynamic drag.
