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
direction guards at 0.8 m/s. Automatic shifts use shaft RPM with an 18-tick
cooldown; explicit shift requests also accepted. Engine RPM is a rate-limited
shaft-speed approximation with idle floor, neutral free rev and torque cutoff
at redline; no clutch, engine inertia, differential or shift torque interruption.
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
dropdown and Reset also available. Arcade uses automatic, higher grip and
assists; Stunt uses manual and unassisted handling. Grip and engine torque
controls apply via validated fresh actor lease at the last selected spawn
(not mid-step mutation); select a profile then Apply for iterative tuning.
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
