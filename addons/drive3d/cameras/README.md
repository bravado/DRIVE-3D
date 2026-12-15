# D3-06 camera and telemetry API

Standalone presentation module. No changes to D3-02, no required autoloads,
input actions, physics backend or simulation clock ownership. Add a
Drive3DVehicleCamera (Camera3D) to a presentation scene, make it current,
and call present_actor(actor, render_delta, session_paused) after the
host publishes committed state. Alternatively present(state, caps, delta,
paused) accepts detached replay snapshots. Clear target when changing
replay streams; actor changes, generation changes, rewind and reacquisition
snap instead of interpolating across discontinuities. A paused target
holds the camera (including pending profile transitions), except reset
or new target snaps; target loss retains the last camera pose and clears
identity. The host decides whether to make it current on loss.

Drive3DCameraProfile.preset(mode) provides CHASE, COCKPIT, HOOD, TOP_DOWN,
ISOMETRIC and TRACKSIDE. Mount/aim offsets use local SI metres; trackside
uses an explicitly authored world position. Top-down and isometric follow
vehicle orientation. Trackside also accepts replay snapshots; no replay
recording, playback clock or track selection is implemented here.
Configure a Resource and call set_profile(profile); invalid/nonfinite
values are rejected, and accepted resources are copied. get_profile()
returns a copy. Camera pose and perspective FOV use finite-time profile
transitions and exponential follow damping, velocity look-ahead, and
speed-dependent FOV. Airborne horizon stabilization applies only with
AIRBORNE capability (not a false default grounded flag). No orthographic
projection changes; top-down and isometric are perspective views.

For collision avoidance, invoke present or present_actor from a safe
physics-query phase with the world's PhysicsDirectSpaceState3D and a typed
Array[RID] excluding the followed vehicle's colliders. Mask is profile
configuration; ray from chassis origin to smoothed camera is shortened
immediately by a margin. Without space, avoidance is disabled. This
is a center-ray solution, not a near-plane volume sweep; corner clipping
and collision-aware rotation are not guaranteed. Cockpit/hood/trackside
default to avoidance disabled. Mounts and view/model visibility are
game-specific; cockpit is not a complete interior model.

Drive3DTelemetryPanel (Label) accepts present_actor or present(state,caps).
Unsupported gear/RPM, contacts, compression and slip are N/A; airborne
wheel slip is also N/A. Speed and world velocity are always available
from the core state. Drive3DVehicleDebug (MeshInstance3D) accepts
present(state,caps,definition,forces) and clear_target(). Cyan: velocity
scaled by seconds; yellow: authored center-of-mass cross; green: actual
world contact normal; orange: compression displacement indicator along
chassis-local suspension axis (not actual travel geometry); magenta:
externally supplied actual forces. No synthetic forces from compression.

Optional force input is a presentation adapter, not a change to API v1.
Each dictionary contains actor_id (StringName), tick and generation (int),
origin_m (world Vector3) and force_n (world Vector3). Only exact snapshot
identity and physical backend kind are accepted, finite nonzero segments
are rendered. The host is responsible for obtaining measured forces and
providing them only when available. D3-04 coordination on issue #4;
no concrete physical provider is included yet. No measurement availability
is implied by an empty force list. Debug scale parameters are metres per
newton, seconds, and metres respectively.

## Local validation

    make test SUITE=tests/cameras/test_camera.gd
    make test SUITE=tests/cameras/test_telemetry.gd
    make test SUITE=tests/cameras/test_camera_lab.gd
    make check
    make smoke-native
    make smoke-web
    make run RUN_ARGS=res://demos/camera_lab/main.tscn

The Camera Lab is an independent mock demo; 1–6 or on-screen buttons
select profiles, Space pauses, R resets, D toggles debug, T loses/reacquires
target. The moving mock vehicle loops by resetting at the end of the road.
Inspect transitions, stationary pause, reset without fly-through, missing
physical metrics, velocity/COM, and chase clipping as the vehicle passes
the wall. Native/Web exports retain the bootstrap default entry scene;
for manual browser camera-lab acceptance use a disposable local project
copy with camera_lab/main.tscn as run/main_scene, then export with make web
and serve-web. Do not commit the changed main scene.

All code and procedural demo geometry are original for this repository.
