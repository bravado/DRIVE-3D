# D3-05 drivetrain and tire model (candidate)

Foundation: integrated master 71109c36. Existing host, rigid body, spring and
ray contacts retain ownership. No external physics dependency.

Set backend.drivetrain_profile before spawn. The resource is validated and
copied per lease. Default layout AUTHORED honors WheelDefinition.driven;
FRONT/REAR classify by local mount Z (<0 front), ALL drives every wheel.
Equal torque distribution across driven wheels; not a differential simulation.
VehicleDefinition.max_drive_torque_nm is now peak engine torque, not
per-wheel torque. max_brake_torque_nm is total service brake torque,
split by front_brake_fraction and eligible braked wheels. Rear handbrake
torque is per eligible rear wheel. Existing profiles continue to validate.

Profile torque curve uses normalized RPM and torque multiplier, linearly
interpolated. Positive descending gear ratios, final drive and separate reverse.
Starts in gear 1 at idle; manual shift up/down, neutral, reverse/drive
direction guards at 0.8 m/s. Automatic shifts use driven-wheel shaft RPM:
up above 6000 RPM, down below 2200 RPM, 18-tick (0.3 s) cooldown and
projected next-ratio RPM must remain on the safe side of the opposite
threshold. Manual holds gear indefinitely unless a valid request arrives.
A valid shift immediately recalculates coupled engine RPM from shaft speed;
between shifts engine RPM follows at 12000 RPM/s. The limiter tapers torque
over the final 300 RPM (or half the upshift-to-redline margin if smaller),
cutting at redline. No clutch, engine inertia, differential or shift torque
interruption. Explicit shift requests also accepted in automatic mode.
Wheel inertia is independent per wheel; airborne wheels spin but never
generate tire force. Steering limit decreases with speed.

Contact forward is projected from chassis local -Z and rotated about actual
contact normal; right = forward cross normal. Slip ratio = (radius*omega-vx) /
max(1 m/s, |vx|, |radius*omega|); positive in local forward direction
(reverse traction negative). Lateral slip = atan2(vy,max(1,|vx|)). Implicit
linearized longitudinal reaction reduces explicit wheel stiffness instability;
lateral force opposes local lateral velocity. Combined vector capped by
normal load times surface and handling grip (maximum multiplier 4).
Rolling resistance shares that cap; aerodynamic drag opposes world velocity,
including airborne motion, without acting as ground traction. Traction and
brake assists modulate torque from previous slip; stability increases
lateral restoring demand; drift assist reduces rear lateral demand under
handbrake. All are bounded by contact grip, no yaw injection or adhesion.
These are game-oriented approximations, not Pacejka or full tire thermodynamics.

Surface resolver: retain surface_exists(id) and optionally set
surface_properties(id) to return the actual Drive3DSurfaceDefinition from
track.surface(id). Known matching valid material yields grip_multiplier and
rolling_resistance; otherwise neutral grip and profile rolling resistance.
D3-08 owns material catalog and collision/recovery work; no track import.
Pre-step force_samples include grip_limit_n for grounded wheels. Post-step
state publishes actual integrated wheel rotation and contact-local slip
(zero airborne), gear and modeled RPM through capability flags.

## Driving Lab

    make toolchain
    make check
    make test SUITE=tests/physics/handling/test_model.gd
    make test SUITE=tests/physics/handling/test_handling.gd
    make run RUN_ARGS=res://demos/driving_lab/chassis.tscn

Select keyboard/gamepad/touch. WASD/arrows, Space handbrake, 1/2/3 reverse/
neutral/drive, Q/E shift down/up. P pause, V debug, C cycle six camera modes.
F1/R flat, F2 slope, F3 bumps, F4 straight, F5 slalom, F6 drift. Location
dropdown and Reset also available. The dashboard shows mode, gear, speed,
RPM/redline, limiter, throttle/brake, signed ratio × final drive, engine
torque and signed delivered wheel torque. Setup exposes transmission mode,
Arcade/Stunt handling, FWD/RWD/AWD and four independently enabled assists.
Settings apply by respawning the actor at the selected spawn, not mid-step;
grip and torque sliders apply via Apply. The Straight button selects the
3 km transmission runway. R/N/D/−/+ buttons use the controller's one-shot
gear request accumulator; keyboard/gamepad and multi-touch remain supported.
Enable Record acceleration in Setup to overwrite user://transmission.csv
with committed speed/RPM/torque/gear/acceleration/limiter samples. Disable to
close the file. Start recording after reset and settling for comparable runs.
The physical backend's detached drivetrain_diagnostic() gives the applied
engine torque and signed sum of driven wheel torques after TC, before tire
reaction. RPM is the committed post-integration value; torque is the input
to that integration, not a measured ground force or dynamometer output.
Check acceleration, brake markers, reverse at rest, high-speed steering,
slalom, rear handbrake drift and release, airborne wheel spin and reset.
Watch actual wheel slip/RPM/gear in capability-aware telemetry. Test source
switch, focus loss, independent touch steering and throttle, camera cycling.

Web-specific manual smoke (disposable checkout, never commit main scene):
    sed -i 's|res://demos/bootstrap/main.tscn|res://demos/driving_lab/chassis.tscn|' project.godot
    make serve-web

Open printed loopback address in Chromium; click canvas, drive/reset,
switch profile/source/camera, inspect telemetry and console; test two-finger
touch on an actual device over authorized HTTPS. Stock make smoke-web and
make smoke-native remain unchanged and boot bootstrap.

## Validation status

No Godot binary or direct repository network available in authoring runtime.
Tests are candidate assertions, not observed measurements. The engine suite
prints D3-05 MEASURE with 3-second acceleration and integrated stopping
distance; inspect hosted CI output before accepting. Numerical unit test
covers grip, steering, auto shift, layouts and slip recovery, not measured
vehicle dynamics. Full regression, exports, graphical and Web lab smoke
are required. No claimed top speed, cross-platform determinism, handling
quality or measured tolerances until execution. Single-ray contact,
simplified axle classification, no moving-ground reaction, and no
full mechanical simulation remain limitations.

## Engine braking and over-rev protection

Closed throttle now generates passive engine drag in the coupled drivetrain.
The validated engine_braking_curve uses normalized shaft RPM from idle to
redline, multiplied by engine_braking_strength (Arcade 0.30; Stunt 0.45),
peak engine torque, and 1 - throttle. At or below idle and in neutral drag
is zero. Each driven wheel receives the drag magnitude times the absolute
gear ratio and final drive, divided equally across driven wheels. It enters
the existing passive brake reaction solver, shares the bounded contact grip,
and does not command opposite-direction propulsion or inject body velocity.
Service brakes and handbrake remain separate. The rev limiter only cuts
propulsion; it does not cancel passive drag.

Lower-gear engagement is rejected if predicted shaft RPM exceeds redline,
using the greater of driven wheel shaft speed and road-speed-derived wheel
speed (conservative under wheel lock or spin). DRIVE from neutral selects
the lowest safe forward gear; if none is safe the request is rejected.
The dashboard shows the projected RPM for a blocked shift. A valid downshift
raises RPM immediately, not speed; tire forces decelerate the car gradually.
At full throttle no engine drag is commanded, so safe downshifting may
increase acceleration rather than reduce speed. This is not a clutch,
rev-matching, mechanical damage or engine inertia simulation.

Diagnostics and CSV now distinguish propulsion, engine drag magnitude, signed
net crank torque and signed wheel demand before tire reaction; wheel demand
excludes service/handbrake torque. The physical suite prints D3-05 COAST
for six repeatable coast runs from approximately 15 m/s, with two seconds
of zero throttle and zero service brake, plus safe and rejected downshifts,
reverse drag and neutral isolation. Compare first versus fifth versus neutral
and confirm that speed does not jump on gear selection. Run with make test
SUITE=tests/physics/handling/test_transmission.gd. For graphical acceptance,
select manual and Straight, accelerate to 50–55 km/h, release W and compare
coast in second versus first (Q), then repeat in neutral (2). At ~97 km/h in
second request first and observe SHIFT BLOCKED. Compare Arcade and Stunt
without changing the transmission setting.

## Arcade downshift and speed governor

Downshift policy is independent of handling and transmission mode. Generic
profiles default to PROTECTED, Arcade preset to ARCADE, Stunt to PROTECTED.
Driving Lab defaults to Arcade downshift for both handling profiles, with
Protected downshift available in Setup. A forward manual SHIFT_DOWN in ARCADE
accepts even above redline; direction changes and neutral engagement retain
existing guards. Automatic shift thresholds remain unchanged. The rolling
road limit derives from redline, gear ratio, final drive and harmonic mean
driven wheel radius. In ARCADE, propulsion tapers over the final 2.5% of this
range and cuts above it; the shaft limiter also still applies. Overspeed
passive braking ramps over 8% overspeed up to 75% peak engine torque even at
full throttle. Tire contact/grip and gradients govern actual deceleration;
no velocity clamp, mechanical damage or airborne braking force is applied.
Actual attainable speed may be lower than the nominal gear limit.

Manual acceptance: select Manual and Arcade downshift, use the straight,
hold W, shift to second and accelerate past 100 km/h. Press Q without
releasing W. First engages and GEAR LIMIT — SLOWING appears, with negative
wheel torque until speed settles near the lower gear limit. Upshift to
restore the higher speed range. Protected policy retains SHIFT BLOCKED.
The physical test measures the 2->1 full-throttle overspeed transition,
settling, retention and upshift recovery. CSV includes governor diagnostics.

## Reverse gear and optional directional pedals

Explicit SHIFT_DOWN from first selects reverse, and SHIFT_UP from reverse
selects first, only below 0.8 m/s absolute signed forward speed. Neutral is
still selected explicitly via N; no implicit neutral step. Direction changes
at speed remain blocked regardless of Arcade/Protected downshift policy.
Automatic shifting never selects reverse on its own unless the independent
brake_to_reverse option is enabled. It defaults off for all profiles and
Driving Lab, preserving conventional W throttle / S brake in every gear.

Enable Brake-to-reverse in Setup to use directional pedals: W requests
forward motion, S requests reverse. In a forward gear S is service brake
until near standstill, then engages R and becomes throttle. In reverse W
brakes until near standstill, then engages first and becomes throttle.
Simultaneous W/S always brakes without selecting a direction; handbrake
prevents pedal-triggered direction changes. Neutral stays neutral until an
explicit gear request. Explicit gear requests take precedence for that tick;
with directional pedals enabled a subsequent held pedal can request a safe
direction change. This is an intentional opt-in exception to manual gear
retention at low speed. Raw controller commands remain unchanged; the backend
resolves effective throttle/brake after gear selection, before torque and tire
forces. Dashboard T/B and CSV effective fields report applied pedal demand.

Manual acceptance: with option off stop in first, Q selects R, W reverses,
S brakes, E selects first after stopping. With option on hold S while moving
forward, observe braking then reverse propulsion; hold W while reversing to
stop and drive forward. Test both pedals and explicit neutral. The physical
suite verifies both policies, direction guards and signed committed torque.

## Driving Lab camera and assistance acceptance

C cycles Chase, Cockpit, Hood, Top-down, Isometric and Trackside; the dashboard
names the active camera. The lab cockpit has a fixed driver-eye mount inside
the procedural cabin (no world-space damping or transition through the car).
Only the opaque exterior cabin and debug lines are hidden in cockpit; the
hood and a simple interior dashboard remain. Other modes restore the cabin.
The reusable camera presets and their transition semantics are unchanged.

Open Assists directly from the dashboard or select the Assists tab in Setup.
All four assistance switches and tire grip are there; changing a switch or
grip resets the vehicle at its selected test area. The dashboard reports
configured ON/OFF status, not measured intervention. Live per-wheel slip
ratio and slip angle in degrees are displayed in Assists; AIR means no contact.
For TC use RWD, grip ~0.6, F6 and full-throttle cornering; compare excessive
longitudinal slip with TC on/off. For ABS use F4 and hard braking from the same
speed, compare magnitude of longitudinal slip (locked wheel near -1 in forward
motion) and steering while braking. For stability use F5, repeat the same
steering maneuver and compare lateral slip/yaw recovery; current assistance
raises lateral tire response, not a full real-world ESC simulation. For drift
use F6, hold handbrake while turning then release and compare rear lateral
slip. Reset each run, keep other settings identical, and compare behavior
rather than expecting universal shorter braking distances or higher speed.

### Stable lab camera views

The lab uses direct cuts between all six camera modes, without fly-through,
world-space tracking lag or speed-dependent zoom. External Chase, Isometric
and Top-down follow vehicle translation and horizontal heading rather than
suspension pitch/roll. Cockpit and Hood remain rigidly attached to the
vehicle-local mount. The driver eye (y=0.46 m) sits below the roof underside
(y=0.60 m); a low dashboard and steering rim provide interior reference.
The lab uses paired committed snapshots to interpolate car and camera together
at render time. Reset, pause, respawn and camera changes snap the presentation
history. Neither physics state nor simulation timing is altered. Collision
avoidance is disabled in the open lab camera profiles to prevent pull-in
jumps; reusable camera defaults, transitions and collision avoidance remain
available to other games. The regression checks camera attachment, level
external view frames and zero transition lag. Graphical captures cover all
reported camera modes and shutdown occurs at a physics boundary.
