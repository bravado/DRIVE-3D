# D3-12 vehicle presentation (candidate)

Base f6a6456a584d1d5fbf66ddbec9e34de08b9a25f1. No core contract, Driving Lab,
project settings, global input map, test discovery or CI changes.

## Usage

- `Drive3DVehicleModels.preset(Model.CITY / STOCK / COUPE)` returns a new
  `Drive3DPresentationDefinition` Resource: original faceted chassis/cabin/
  roof meshes, paint/trim/glass, wheel geometry via its vehicle definition,
  lamp centers, cockpit/hood sockets, dashboard/rim and engine/exhaust sockets.
  Set optional custom axle-X wheel mesh and authored collision_scene on the
  vehicle definition. Default physics geometry is the existing chassis box,
  not the visual mesh. Configure before adding the view to the tree.
- Spawn the physical actor using the preset's vehicle and drivetrain, or use
  a compatible assisted actor with the same wheel IDs/order. The view does
  not spawn, advance, reset or despawn actors. The host owns actor lifecycle.
- Set surface_tags from actual surface catalog IDs/effects_tags. Unknown
  surfaces get no rolling material sound or dust/skid effects.
- Create one Drive3DVehiclePresentation per actor; configure(preset), add_child,
  set_paint(color) and set_cockpit_view(enabled). Mesh assets are read-only;
  colors and lamp materials are private to each view. Camera profiles are
  independent resources; use preset.camera_profile(mode).
- At the authoritative commit boundary, dispatch a detached state/caps and the
  actor's already-drained typed events to view.present(state,caps,detail,events,paused).
  The view does not drain the event queue itself. For the pinned physical backend,
  use Drive3DPresentationSample.from_diagnostic(state,backend.drivetrain_diagnostic(),
  definition.max_drive_torque_nm) only at a successful commit boundary. The
  backend diagnostic is not independently tagged; the host must associate it
  with the exact state. Load is normalized modeled propulsion torque demand,
  not measured ground force. Effective brake, limiter and engine braking are
  taken from the diagnostic rather than inferred from deceleration.
- Render with view.render(Engine.get_physics_interpolation_fraction()) and the
  same camera interpolation interval. For hood/cockpit use the displayed
  car's exact pose times the authored camera-local transform, without lag.
  Hide opaque cabin and show low dashboard/rim in cockpit; no opaque windshield.
- Paused views hold their current committed pose, stop audio and stop emitting.
  New generation/actor or rewind clears pools, sounds and wheel phase.
  Skipped ticks snap without extrapolation. Call clear_target() on stream
  replacement (including a replay with reused actor ID); free the view on despawn.
- Replay: supply recorded snapshots and capability flags, optional matching
  sidecars/events. Sequential playback can produce local presentation effects;
  seeking/rewinding clears them. No gameplay events, forces, rewards or commands
  are produced. Audio/particle phase is not a replay determinism guarantee.

## Capability coordination

Issue #8: WHEEL_CONTACT, TIRE_SLIP, AIRBORNE, COLLISION_EVENTS gate the actual
wheel/contact/event data. Collision effects require a typed COLLISION with
finite world point and positive measured impulse_ns. The pinned backend does
not advertise collision events; no impacts inferred from acceleration, noise,
or overlaps. LANDED uses committed grounded contact locations, no invented
landing impulse. Surface effects are ID/catalog based, not color/material guesses.

Issue #14: logical indicators are accepted via an identity-checked
Drive3DPresentationSample (has_indicator + OFF/LEFT/RIGHT/HAZARD). The host
must translate committed logical indicator state/events; no steering-based
guessing. Brake is independently optional. Missing drivetrain means no engine
or reverse lamp and no invented wheel telemetry. Assisted integration with
the final ordered intent/event contract remains to be verified after merge.

Issue #11: the above snapshot/sidecar/event interface is intentionally detached
from recorder internals. Record these extra fields only if the replay schema
supports them; otherwise leave sidecar null. Replay stream reset is explicit.

## Assets and performance

All geometry and PCM are newly authored in this branch, using broad retro
visual language only. City compact has a taller cabin and shorter wheelbase;
stock car has a broad body, center stripe and spoiler; coupe has a lower,
more tapered body. No original game mesh, texture, logo, livery, sound,
external asset or Good Driver source file is copied. The models are
procedurally generated inside the addon; see assets/vehicles/vehicle_models.gd.
Engine, squeal, rolling, shift and impact PCM are original harmonic synthesis
at 22.05 kHz, mono 16-bit, no external asset. No third-party redistribution
requirements introduced; project license remains subject to owner approval
per docs/provenance.md. Authoring: modify the numeric hull sections and sockets
or provide custom Mesh resources; ensure proper -Z forward, +Y up, X axle,
wheel radius, cockpit clearance and authored collision compatibility.

Per view: max 512 skid meshes, 128 puff meshes, 16 emissions per committed
tick, defaults 96/32/4. Old skid segments are recycled; puffs expire in 24
simulation ticks; distant vehicles stop emitting (default 45 m), no collision
measurements fabricated. Pool sizes allocated on ready, tune before entering
tree; enable/disable clears existing effects on next boundary. No global
vehicle limit: host must budget aggregate pools. Five audio players per view,
four loops + shared bounded one-shot; optional spatial/flat mode configured
before ready. Procedural PCM allocated per view; no DSP mixer or physical
engine simulation. Smoke/dust/gravel are stylized low-poly puffs, not GPU
particle simulations. Impact audio is located at the vehicle engine socket
rather than exact contact point. No measured desktop/mobile FPS claim.
Profile aggregate memory, draw calls and audio cost before large grids.

## Showcase and acceptance

    make check
    make test SUITE=tests/presentation/test_presentation.gd
    make test SUITE=tests/presentation/test_vehicle_showcase.gd
    make run RUN_ARGS=res://demos/vehicle_showcase/main.tscn

Three simultaneously spawned physical cars, select any to transfer the
controller. Others remain in the world with their own simulation/view.
WASD/arrows, Space handbrake, Q/E shift, 1/2/3 R/N/D, C camera, R reset, P pause.
Setup: paint, handling Arcade/Stunt, independent Auto toggle, Mute (initially
on for browser autoplay), FX, volume and Touch. Tuning respawns only selected
car at its start. Drive on marked asphalt and into gravel/dirt, brake at white
lines, use cones for slalom, hold handbrake during turns to create slip.

Manual graphical gate (not yet executed): desktop 1280x720, mobile portrait
390x844, landscape 844x390; repeat native and Web. Inspect distinct silhouettes,
paint isolation, wheel spin/steering/travel, all camera cuts and cockpit
forward visibility, reverse and brake lights, RPM/load sound and gear shifts,
mute/volume, handbrake squeal/skid/smoke, surface sounds/dust, pause/reset and
three live views. On real touch device enable Touch, hold steer/throttle
together, release independently, background/restore and rotate. Indicators
and collision effects show N/A at pinned backend; verify typed fixtures
and repeat live once #8/#14 land. Observe no stuck audio after leaving scene.
Use a disposable checkout with showcase main scene substituted in project.godot
for Web export; do not commit that change. Browser autoplay may require
interaction/unmute. Headless viewport test checks camera mount and layout only,
not actual pixels, audibility or touch hardware.

Authoring environment has GitHub write access but no Godot binary or direct
repository network; local headless, full regression, native/Web and visual
tests were not executed here. Hosted CI and owner graphical acceptance required.

### Integration follow-up

Showcase shutdown is requested from the UI/host and committed at the next physics boundary; never call shutdown after an arbitrary render frame. Independent assertions report actor state, camera attachment, viewport bounds, input transfer and audio lifecycle. The Xvfb gate captures setup and chase/cockpit at desktop and both mobile orientations and each vehicle model. Dummy audio verifies lifecycle only, not audibility or sound quality. Logical indicator events (kind 15) are accepted only for matching assisted actor/generation/tick, validated against the merged event contract, and retain the committed start tick for the 30/30 blink cadence. A discontinuous replay seek needs an explicit matching indicator sidecar or matching committed event; no inferred indicator state. Collision/rolling effects remain capability-gated and use measured contact/event data from the simulation owner. #27 and #28 must be integrated and tested together before claiming end-to-end collision or replay presentation.
