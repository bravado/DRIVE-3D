# D3-03 human input adapters

These controllers implement the unchanged D3-02 Drive3DDriverController
contract. All are RefCounted, event-driven and independent of scene nodes,
InputMap, dynamics, tracks and gameplay. The optional Drive3DInputRouter is
a host-owned Node. No global input actions are registered.

## Composition

Create one controller per actor, configure it, and pass it to
clock.spawn or clock.transfer_controller. Add a Drive3DInputRouter to the
host scene and call router.bind(controller) after a successful clock
operation. Bind null on despawn or when input is unavailable. Only the
selected source receives events; switching sources clears both ends. The
host assigns distinct keyboard mappings, gamepad device IDs or touch regions
when multiple local actors exist; do not bind the same adapter to multiple
routers. For multiple local players, dispatch events explicitly to their
owners (rather than installing competing auto-consuming routers).

The router forwards _input and consumes accepted events. Direct hosts can
instead call controller.handle_event(event, viewport_size) and
release_inputs() on focus loss, pause, reset, device removal and ownership
changes. The clock also invokes release_inputs on all lifecycle transitions.
The router ignores events while application focus is lost or suspended.
No held controls are reconstructed by polling after release; a new event
is required. Keyboard echo is ignored, while fresh analog motion is accepted.
Disconnect clears only the selected matching gamepad.

## Public configuration

- Drive3DKeyboardController.bindings: Dictionary physical keycode -> action
  (logical keycode fallback for synthetic events). WASD/arrows; Space handbrake;
  1/2/3 reverse/neutral/drive; Q/E shift down/up; J/L/K/U left/right/straight/U-turn.
- Drive3DGamepadController: set_device(id), device_id (initial 0),
  steering_axis, throttle_axis, brake_axis, invert_steering, signed_triggers,
  steering_deadzone (0.15), pedal_deadzone (0.05), buttons (button index -> action).
  Default left stick X, right/left triggers; A handbrake, X/Y/B reverse/neutral/drive,
  left/right shoulder shift down/up, D-pad left/right/up/down assisted requests.
  Axis mappings should be distinct. Triggers normally report [0,1]; signed
  mode explicitly maps [-1,1]. Deadzones rescale continuously to full range.
  Invalid analog samples clear that axis; sensitivity and deadzone are bounded.
- Drive3DTouchController.regions: Dictionary StringName -> Rect2 in viewport
  fractions. Each (device, finger index) independently owns the initial region
  until release/cancel, including release outside the region; drag retains
  ownership. Overlaps resolve to the first declared region; prefer disjoint
  regions. No mouse emulation or finger count assumptions.
- All adapters: steering_sensitivity (multiplier, default 1), steering_rate
  (normalized units/second, default 8 for keyboard/touch, 0 for gamepad;
  zero = immediate). Smoothing happens on the 60 Hz sample, never render dt.
  active_inputs() returns sorted detached diagnostic tokens; last_sample()
  returns a detached copy of the last command before backend capability filtering.
  Call release_inputs before changing mappings or axis configuration;
  use set_device to change gamepad ownership.

Actions: left, right, throttle, brake, handbrake, reverse, neutral, drive,
shift_up, shift_down, maneuver_left, maneuver_right, straight, u_turn.
Within an adapter multiple controls mapped to the same action use maximum
strength; opposing steering subtracts right minus left, equal cancels.
Throttle/brake/handbrake are independent even when simultaneously held.
Discrete gear and assisted requests are rising edges, at most one of each
per sample (last rising edge wins per category), and are consumed on sample.
A press/release between ticks still delivers its edge; cancel/release removes
held touch state. Clock lifecycle or focus loss clears all pending edges,
held controls, smoothing and diagnostic sample immediately. MOCK and PHYSICAL
backends do not receive assisted requests; the lab displays the raw sample.
The backend decides gear engagement, actual steering and motion.

## Input lab and manual validation

Run from repository root after installing the pinned toolchain:

    make test SUITE=tests/input/test_keyboard.gd
    make test SUITE=tests/input/test_gamepad.gd
    make test SUITE=tests/input/test_touch.gd
    make test SUITE=tests/input/test_lifecycle.gd
    make test SUITE=tests/input/test_demo.gd
    make check
    make run RUN_ARGS=res://demos/input_lab/main.tscn

Select Keyboard, Gamepad or Touch at the top. Test left/right signs,
simultaneous throttle/brake, one-shot gear and assisted requests, source
switch, pause/resume, reset and alt-tab while holding a control. Release and
press again after focus restoration. Gamepad default device 0; select a
different ID in the demo script if necessary. Unplug while holding throttle;
verify neutral. The mock only translates forward as throttle minus brake;
steering and gear bars are commands, not motion claims.

For native/Web lab exports without altering the shared bootstrap or CI,
use a disposable checkout of this PR branch. In that checkout only, replace
the main scene in project.godot:

    sed -i 's|res://demos/bootstrap/main.tscn|res://demos/input_lab/main.tscn|' project.godot
    make linux
    ./build/linux/drive3d.x86_64
    make serve-web

Open http://127.0.0.1:8765/ in Chromium, click the canvas, repeat keyboard
and gamepad tests. Browser gamepad access may require a button press first.
For an actual Android/iOS phone use the lab Web export with a trusted,
explicitly authorized LAN HTTPS static server (the Makefile binds loopback
only). Select Touch; hold right and throttle with two fingers, add brake
or handbrake, release fingers independently including outside regions,
rotate and background/foreground the browser. Verify focus loss clears
commands and no stuck inputs; test landscape first and inspect portrait.
Browser emulation is not proof of real simultaneous touch support.
Restore/discard the temporary checkout; never commit the main scene change.
Standard make smoke-native and make smoke-web continue to test bootstrap.

No engine or physical-device test is claimed by the implementation alone.
No physics, vehicle transforms, input polling or global InputMap changes.

## Ordered assisted intents (D3-14)

The last-turn enum remains available for older consumers. New assisted consumers
use effective_assisted_intents(), which preserves rising-edge order and avoids
replaying the legacy mirror. The optional action names lane_left, lane_right,
indicator_left, indicator_right and cancel_maneuver can be mapped by a host;
request_assisted_intent(kind) is the equivalent host UI method. Queue capacity
is 64 per sample; further requests are rejected. Gear handling (including
request_gear) and all default mappings are unchanged. release_inputs() clears
the entire ordered queue. Both assisted representations are removed for
non-assisted backend dispatch. Backend support for each action is separate.

City Drive configures its own W/S pedals, J/L/K turn, Z/C lane changes,
Q/E indicator toggles and Backspace cancellation. These are instance-local
bindings only; Driving Lab gear controls retain their existing mappings.
