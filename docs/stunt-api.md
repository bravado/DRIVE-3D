# D3-08 — Surface, collision and stunt candidate

Foundation: abf3fda07834ee1affb9e52e4cbf70f6d3181211 (production drivetrain and City Drive).
This is a candidate, not a certified speed envelope. No new dynamics owner,
project main scene, runtime editor, track-following force or adhesion mode.

## Material API (additive)
Drive3DSurfaceDefinition.grip_multiplier remains longitudinal grip and
the isotropic default. lateral_grip_multiplier = -1 inherits that value;
a finite nonnegative explicit value sets independent lateral grip.
lateral_grip() resolves the inherited value. rolling_resistance and
effects_tags remain compatible. Drive3DSurfaceCatalog.standard() produces
independent copies of six candidate materials:

| ID | Longitudinal | Lateral | Rolling | Effects tags |
|---|---:|---:|---:|---|
| asphalt | 1 | 1 | .015 | asphalt, tire_marks |
| gravel | .65 | .55 | .04 | gravel, dust |
| dirt | .75 | .65 | .045 | dirt, dust |
| grass | .43 | .35 | .055 | grass |
| sand | .40 | .30 | .13 | sand, dust |
| low_grip | .16 | .12 | .01 | low_grip |

These are authoring values, **not measured material coefficients**.
replace(Array[Drive3DSurfaceDefinition]) validates the entire set and
rejects duplicates atomically; contains(id) and resolve(id) support the
existing PhysicalDynamics callbacks. resolve returns detached copies.
Treat the catalog as immutable during an active session. Configure:

    var catalog := Drive3DSurfaceCatalog.standard()
    backend.surface_exists = catalog.contains
    backend.surface_properties = catalog.resolve

Track owners may instead resolve against their authored track definition.
Only the actual ray-hit collider metadata drive3d_surface_id is read.
Unknown/malformed/unresolved IDs remain empty with neutral material tuning.
Four wheels can use four materials without merging their grip values.
Combined demand is bounded by a per-wheel friction ellipse; isotropic
inputs follow the original solver path exactly. Material and effective
grip are bounded as before (4; rolling resistance .3). Diagnostics in
force_samples() add longitudinal_grip, lateral_grip, rolling_resistance;
legacy grip_limit_n remains an upper bound on vector magnitude. These
refer to the pre-integration contact, while WheelState refers to the
committed pose. Existing actor SURFACE_CHANGED events identify the wheel
and old/new IDs, including contact acquisition and loss. Effects use the
catalog and committed wheel telemetry, not mesh names or track hints.

## Collision observations
Existing event schema is unchanged: COLLISION, actor_id, subject_id,
tick, sequence, generation, position_m (world metres), impulse_ns (N s).
PhysicalDynamics now advertises COLLISION_EVENTS. Chassis bodies publish
their stable actor ID as drive3d_collision_id. Give every custom world
collider a unique authored StringName or String using this metadata.
TrackBuilder automatically names strip contacts using track/piece IDs
(length-prefixed) and strip index; imported bodies use the corresponding
trusted scene hierarchy ordinal. Keep the authored topology fixed for
replay. IDs must be unique across world colliders and actor IDs in the
session. Unidentified contacts remain physically solid but emit no event;
there is no unstable RID, instance ID or node-name fallback.

The normal engine integrator reports contact collider position and impulse
vector; the observer selects the strongest positive finite contact per
subject (magnitude, not sum), sorted by subject, per integration. It does
not change the body state. The actor stamps and independently coalesces
observations per committed tick. Persistent impacts can produce events in
successive ticks; effects should apply their own threshold/cooldown.
Two colliding vehicles may emit separate actor-relative events.
Unknown/unreported/truncated engine contacts cannot be fabricated.
max_reported_contacts (1..128, default 32) bounds the engine report.
continuous_collision (default true) configures RigidBody3D.continuous_cd.
Defaults: ground layer 1, chassis layer 2/mask 3, wheel mask 1; lab barriers
layer 4 and chassis mask 7. Wheel support is still static ray contact only.
CCD is mitigation, not a no-tunneling guarantee; angular motion, thin
geometry, concave seams and high speeds require measurement on each engine.

## Stunts and recovery
Stunt Lab uses actual static collider boxes and the shared TrackBuilder
for curved ramp, bank, loop and twisted hill. The gap has no collider.
Gravity, suspension and tire forces act exactly through the current
PhysicalDynamics. There is no snap, injected traction, or airborne
adhesion in any profile. Wheel contacts use local down and actual
triangle normals; suspension is compression-only. Reset is explicit:
can_recover_at(pose) is an optional tick-boundary preflight that checks
proper pose, all actual convex chassis shapes for overlap under the
chassis mask, and all wheel rays for static support. It has no mutation
or reserved occupancy guarantee; call clock.reset immediately at the
same boundary if true. Caller selects authored recovery checkpoints.
Normal clock.reset remains compatible (including test air/inverted
poses); never use reset to make a stunt succeed. The preflight does not
guarantee escape from moving traffic after reset or future support.

Reference loop radius 10 m (YZ projection), 240 sampled segments, 7 m road width,
80 m default approach, and 8 m lateral pitch per revolution. The entry and
exit are tangent-matched and spatially separated. The lab selects an explicit
loop coupe with 130 kN/m springs and 9 kN s/m damping per wheel; the standard
coupe remains unchanged for other tests. This is an experimental high-load
setup, not a proven fix. No contact or motion solver is changed. Ideal point mass requires v_top >= sqrt(gR) = 9.90 m/s
(35.7 km/h) and an energy-only entry v_bottom >= sqrt(5gR) = 22.15 m/s
(79.7 km/h). This ignores suspension/contact offsets, drivetrain work,
drag, geometry transition and body collisions. **These are analytic
lower-bound estimates, not a measured successful speed.** The previous planar fixture overlapped both bottom branches and its stock
spring-only load capacity was below the estimated bottom normal load. The
new geometry removes that overlap; curvature discontinuity at the tangent
junction, chassis pitch and single-ray contact loss still need measurement. The actual minimum
successful speed and repeatability are not established. The regression
requires ascent, inverted contact, descent and upright return; it fails
if completion is not observed. The low-speed test releases a stationary
inverted car at the real ceiling; it is not a failed low-speed full
approach or a measured impact-induced rollover.

## Tests and measured results
    make toolchain
    make test SUITE=tests/physics/stunts/test_surfaces.gd
    make test SUITE=tests/physics/stunts/test_impacts.gd
    make test SUITE=tests/physics/stunts/test_stunt_motion.gd
    make test SUITE=tests/physics/stunts/test_stunt_lab.gd
    make check
    make smoke-native
    make smoke-web

Logs print D3-08 SURFACE (3-second speed, matched 6 m/s braking distance),
BARRIER (peak speed, impulse, minimum center Z), VEHICLES (both impulse
reports and target motion), JUMP (launch speed, airborne ticks, apex and
landing), BANK (contact tilt and displacement), LOOP (entry/top speed and
completion stage), DETACH (fall distance). No existing assertions have
been removed. Added candidate gates: four approach lengths, two repeated full approaches,
actual driven low-speed detachment, all six material measurements and an
excluded-barrier traversal. These assertions are not yet verified. Added candidate gates for actual impact-induced rollover from an upright
approach, full banked corner traversal and twisted-hill traversal with
opposing normal directions. The corner and twist driver uses ordinary
steering/throttle/brake only; the loop uses throttle alone. All new
measurements, repeatability and the actual successful speed envelope
remain unverified until hosted execution.
The candidate test suite has not run in the authoring environment: no
Godot executable or direct GitHub DNS. No measured result, native/Web
pass, screenshot or owner acceptance is claimed. Hosted CI is required
and any failing candidate gate must be fixed before ready-for-review.

## Native and Web playtest
    make run RUN_ARGS="res://demos/stunt_lab/main.tscn"

W/S throttle/brake, A/D steer, Q/E shift, Space handbrake, 1/2/3 reverse/
neutral/drive; R recover, P pause, C camera. Select one of 12 locations.
Independent automatic checkbox and stunt/arcade tire settings respawn
at the selected checkpoint. The arcade profile does not add adhesion.
Compare left/right materials on Split grip, accelerate and brake from
equal speeds on each lane. Drive toward the orange barrier, observe
impulse and contact point. Choose Jump, accelerate straight, inspect
ramp, airborne and landing. Choose Banked bend, steer right and inspect
normal/support arrows. Choose Loop, full throttle along the approach
with straight steering; record entry speed, top speed and completion.
Repeat from progressively shorter approaches using a separate test
fixture; no resets during traversal. Choose Twist/hill, drive through
local bank changes. Recover after leaving the road or overturning.
Green rays/contact, yellow normals, cyan support, magenta tire force,
orange no contact. Verify pause and reset; camera modes are presentation
only. Keyboard demo; touch controls and mobile layout not validated.

For actual native/Web exported lab, use a disposable checkout and
temporarily set project.godot run/main_scene to
res://demos/stunt_lab/main.tscn; do not commit this change. Run make linux
then build/linux/drive3d.x86_64, or make serve-web and open the printed
loopback URL (default http://127.0.0.1:8765/). Inspect real rendered
geometry, controls, console, wheel data and recovery; restore project
settings afterward. The ordinary smoke targets boot the bootstrap,
not Stunt Lab. Desktop graphical script:

    mkdir -p build/evidence
    xvfb-run -a .toolchain/bin/godot --audio-driver Dummy --path . --script res://tools/capture_stunt_lab.gd

The independent Stunt Lab graphics workflow runs this with nonblank
framebuffer checks, keyboard driving, GUI transmission/camera/pause
interaction and capture artifacts. Automated rendering does not certify
manual driving feel or Web-specific gameplay.

## Integration handoff
D3-11: no event kind or numeric enum changes, no new serialized event
fields. Persist the actor-stamped existing collision fields and unchanged
surface transitions, do not reconstruct impulses or dedupe across actors.
D3-12: surface tags, wheel slip, actual contact normals and force samples
drive visual/audio effects; strongest reported collision impulse is a
per-tick event, not cumulative damage. Use independent impact thresholds
and pooling; no physics changes from presentation.

## Hosted diagnostic baseline (head cfc5cb5a)

Main workflow 49695043202 failed the repeatability and low-speed gates;
independent graphics 49695042950 passed. The 5 m wide helical loop and
high-load coupe produced these observed stage-4 results (upright descent,
not yet a verified exit):

| Approach m | Entry m/s | Inverted m/s | Stage | Peak impulse N s |
|---:|---:|---:|---:|---:|
| 20 | 15.510 | 12.869 | 2 | 0 |
| 45 | 21.783 | 18.099 | 4 | 20126.1 |
| 80 | 27.137 | 22.511 | 4 | 0 |
| 130 | 31.779 | 27.744 | 2 | 66103.5 |
| 130 repeat | 31.756 | 27.123 | 4 | 0 |

In the failed 130 m attempt the front-right ray lost contact near the
outer edge at 30.456 m/s on descent, followed by an impact at stage 2.
Widening to 7 m preserves a 1 m nominal separation between bottom branches;
80 m is the candidate nominal start, and the 130 m tests remain as
high-speed characterization. The new test additionally requires inverted
near-apex contact, actual grounded exit, zero collision impulse, measured
trajectory bounds and two nominal runs. Low-energy trials release throttle
at entry and require upper-half contact loss before any collision.
No final envelope has been certified; rerun full CI after these changes.

All six measured surfaces passed at cfc5cb5a: 3 s acceleration speeds
(m/s) and matched 6 m/s braking distances (m): asphalt 17.955/1.989,
gravel 9.802/3.129, dirt 11.705/2.803, grass 5.221/5.137,
sand 2.803/5.573, low_grip 2.094/13.699. Excluded-barrier traversal
passed with zero barrier events, final z=-94.309 m, speed 29.109 m/s.

Head 89d116bf (CI 49695238050) measured the complete banked corner:
323 grounded ticks, 0.551 m maximum radial error, exit reached. The 0.85 rad
(49 degree) alternating hill bank was not traversable with the stock coupe
at the tested speed; it slid off and overturned before the second bank.
The normal hill now has 0.48 rad (27.5 degree) alternating banking with the
same 8 m height, length and required trajectory/contact acceptance. A separate
steep-bank stress fixture retains 0.85 rad and introduces a physical low
chassis curb to investigate actual impact followed by rollover and recovery.
The previous one-sided ramp only produced min up=0.983, roll rate 2.124 rad/s
and 332.176 N s impulse, not a rollover. New stress fixture is unverified.

Head bd937987 (main 49695654264, graphics 49695654244) reconfirmed both
nominal stage-5 loop exits and all three upper-half coast detachments.
The separate steep-bank stress vehicle actually rolled (min up=-0.519,
2.159 rad/s), but had no observed preceding impact, so that gate correctly
failed. The 0.48 rad / 45 m twist also failed (peak 4.562 m, offset 6.377 m).
The next candidate uses a level T-bone collision with an explicitly authored
950 kg high-COM narrow van to test an actual prior impact and subsequent roll.
The normal hill retains 8 m height and significant opposing banks (0.40 rad),
with its length increased to 90 m to reduce the combined uphill/bank demand.
The existing full traversal, contact-normal and 4 m lateral bound are unchanged.
