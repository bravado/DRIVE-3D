# DRIVE-3D

**One vehicle engine. Many ways to drive.**

A reusable, extensible 3D driving-game framework for Godot, inspired by 1990s arcade racers and track builders. Build original games in the spirit of Daytona USA, Stunts (4D Sports Driving), OutRun, Micro Machines and city-driving games without rewriting vehicle, track or control infrastructure.

Status: D3-01 bootstrap foundation; no gameplay implementation yet. Development issues use stable D3 identifiers.

## Product and first release

- A standalone addon under `addons/drive3d/`, usable by an independent Godot project without demo files, global input-map assumptions, or ACTION-5 dependencies.
- Physical free-driving vehicles, configurable arcade and stunt handling, plus an assisted lane-following backend compatible with Good Driver's concepts.
- Modular and spline-authored 3D tracks, imported GLB scenes, surfaces, elevation, banking, ramps, loops and vertically separated crossings.
- Keyboard, analog gamepad and multi-touch input; chase, cockpit, hood, top-down, isometric and trackside cameras.
- Reusable race, checkpoint, time-trial, ghost and stunt modules, AI drivers, audio, visual effects and telemetry.
- Track authoring tools with a small runtime grid editor and validated data-only track interchange.
- Three original configurable cars; four reference scenes: Driving Lab, Arcade GP (eight cars, three laps), Stunt Builder (jumps, loop, track editor and ghost) and City Drive (assisted navigation/traffic).
- Linux and non-threaded Web playable exports; Android validation and optional additional desktop exports. No mandatory external runtime.
- Explicitly deferred: online multiplayer, rollback networking, full mechanical simulation, licensed cars/tracks, large-world streaming, complete economy/garage and console ports. Traffic missions, fuel and economy remain game-level extensions, not dependencies of racing.

## Existing Bravado work

- [Good Driver](https://github.com/bravado/good-driver): inspect `scenes/main.gd`, `core/vehicle/driving_input.gd`, `core/simulation/city_session.gd`, `core/persistence/recorded_run.gd`, road graph, NPC traffic and tests. Its car is a procedural Node3D presentation of authoritative logical lane/speed state, not rigid-body physics. Extract original visual assets and portable ideas, preserve command semantics, stable events, fixed-tick logical replay, focus-loss input cleanup and road connectivity. Do not modify Good Driver or force physical movement into its existing rules. A later adapter must preserve saves and replay or provide explicitly versioned migration.
- [ACTION-5](https://github.com/bravado/ACTION-5): use its standalone addon pattern, camera profiles, typed interfaces, development tooling and CI approach as references. Track provenance/license for reused files. Do not import the action runtime.
- Original assets only or assets with verified redistribution terms. Record upstream commit/path/license in docs/provenance.md. Proposed MIT code license, subject to owner approval before adding a license or public release; do not assume rights to third-party game content.

## Technical baseline

Match existing Bravado projects: Godot 4.7.2 standard (verify exact executable and export templates in D3-01), typed GDScript, Compatibility renderer, WebGL2/non-threaded WebAssembly, 60 Hz fixed simulation, SI units, right-handed Godot coordinates (+Y up, -Z vehicle forward). GDScript first; native extensions only after profiling and platform review. No backend required.

Prefer a custom RigidBody3D chassis with per-wheel ray/shape contacts and calculated tire/suspension forces. VehicleBody3D may be evaluated as a comparison, not a mandatory dependency. D3-04 must document measured behavior and contact limitations before freezing the physical backend. One physical model with tunable handling profiles rather than independent arcade/stunt forks. Assisted dynamics use graph-relative state and are separate. No assumption of cross-platform rigid-body determinism.

## Architecture and ownership

```
addons/drive3d/
  core/          # public types, clock and typed event contracts (D3-02)
  vehicle/       # definitions, actor lifecycle, visual bindings (D3-02/12)
  physics/       # chassis, wheels, drivetrain, handling (D3-04/05/08)
  input/         # human control sources (D3-03)
  cameras/       # profiles and view control (D3-06)
  world/         # surface metadata, collision conventions (D3-07/08)
  tracks/        # pieces, graph, geometry, authoring data (D3-07)
  racing/        # race lifecycle and checkpoint/time trials (D3-09)
  ai/            # AI command sources (D3-10)
  replay/        # recordings, ghosts and playback (D3-11)
  audio/ effects/ # telemetry-driven presentation (D3-12)
  editor/        # editor and runtime builder (D3-13)
  traffic/       # optional assisted navigation (D3-14)
demos/           # driving_lab, arcade_gp, stunt_builder, city_drive
tests/           # independent fixtures per subsystem
tools/ docs/ assets/
```

Human input, AI and replay produce a common driving command. The vehicle owns identity and lifecycle; exactly one dynamics backend owns motion. Physics/assisted simulation publishes read-only state snapshots and typed events. Gameplay, camera, audio, HUD and visual meshes observe state and never write transforms or award points based on animations. Controllers do not own race rules. Track geometry, navigation and gameplay metadata are independent; a physical car need not follow any path. Game-specific composition lives outside the addon.

### Public contract to freeze in D3-02

Use namespaced class names (Drive3D prefix) and explicit dependency injection; no obligatory autoloads. Resources are definitions, per-instance mutable state is separate. Names below are conceptual until D3-02 documents exact signatures and tests.

| Contract | Responsibility |
|---|---|
| VehicleDefinition / WheelDefinition / HandlingProfile | Model, mounts, collision, SI parameters, drivetrain, tires, assists, camera/audio profiles |
| DrivingCommand | Clamped finite throttle/brake/handbrake [0,1], steering [-1,1], explicit gear request, optional discrete assisted commands; neutral/release semantics |
| DriverController | Command for vehicle and tick; replaceable human/AI/replay sources |
| VehicleActor / VehicleDynamics | Spawn/reset/despawn, control ownership, single writer of physical or assisted state, no raw input |
| VehicleState / WheelState | Stable ID, tick, pose, velocities, speed, gear/RPM, contact, surface, slip, suspension, grounded status |
| VehicleEvent | Tick, sequence, actor/subject ID, typed payload; collision, checkpoint, airborne, landed, reset, surface changes; no duplicates |
| SurfaceDefinition | Grip, rolling resistance, effects tags |
| TrackPiece / TrackDefinition / TrackGraph | Stable IDs, socket transforms, local frames, geometry/collision, optional directed path, checkpoints/spawns |
| CameraProfile | Read-only actor following and transitions |
| GameMode | Start/pause/resume/finish/reset, independent objectives and scoring |
| ReplayRecorder | Versioned bounded input and state recording, playback/ghost interface |

Clock ownership: one authoritative simulation tick; adapters sample controls once per tick, physics forces applied in the engine's physics lifecycle; events derived from authoritative observations after motion, then gameplay, presentation interpolation. Define tick ordering, pause, resets, collision layers/masks, explicit units, finite value checks, invalid resource diagnostics and stable IDs before dependent implementation. Backend capability flags distinguish assisted vs physical features; do not silently fabricate physics telemetry.

### Track and replay contracts

Track pieces expose full 3D sockets (position and orientation), width, surface, collision and optional sampled centerline/racing line; allow reverse or branching paths, jump gaps and overpasses without false connectivity. Do not assume global up for loop/corkscrew frames. Support editor GridMap-like placement and spline meshes plus imported static scenes. Data-only versioned JSON references an allowlisted piece catalog and bounded transforms/counts; reject unknown IDs, invalid links, nonfinite values, arbitrary resource paths/scripts and unsupported versions. Editor and runtime share validator and builder.

Record fixed-tick inputs, seed, engine/backend and definition/track signatures, event IDs and periodic authoritative snapshots. Assisted replay can be deterministic within verified engine/ruleset; physical replay uses recorded state/trajectory playback and optional same-build resimulation diagnostics, never promises bit-identical results. Ghosts are non-colliding and cannot award race or mission events. Bound storage and validate imported records.

## Development roadmap

| ID | Work | Prerequisites |
|---|---|---|
| D3-01 | Project bootstrap, CI, tooling and provenance | none |
| D3-02 | Public contracts, actor, definitions and lifecycle | 01 |
| D3-03 | Input adapters | 02 |
| D3-04 | Chassis, wheel contact and suspension | 02 |
| D3-05 | Tire forces, drivetrain and handling | 04 |
| D3-06 | Camera profiles, telemetry HUD and debugging | 02 |
| D3-07 | Track pieces, graph and geometry | 01; coordinate 02 |
| D3-08 | Surfaces, collision, jumps, loops and recovery | 05,07 |
| D3-09 | Race lifecycle and checkpoint/time-trial rules | 02,07 |
| D3-10 | Racing AI | 05,07,09 |
| D3-11 | Replay, ghosts and persistence | 02,05,07 |
| D3-12 | Visual vehicles, audio and effects | 02,05 |
| D3-13 | Track editor and serialization | 07,08 |
| D3-14 | Assisted driving and Good Driver compatibility | 02,07 |
| D3-15 | Integrated reference demos and gameplay acceptance | 03–14 |
| D3-16 | Performance, packaging, docs and release gates | 15 |

Wave A: D3-01, then D3-02 and D3-07 in coordination. Wave B: D3-03/04/06, then D3-05; independent race rules and assisted work once D3-07 lands. Wave C: D3-08/10/11/12/13 with their prerequisites. Wave D: D3-15 and D3-16. One integration owner for shared public contracts and demo composition; each agent owns a module plus its own tests/fixtures. Branch from reviewed master or explicitly stack on prerequisite PRs; no parallel edits to central demo scene, project settings or test runner. Any public API change needs migration notes and coordination. No automatic merges of failing or unreviewed work.

## Verification and release gates

Every implementation PR: headless import, targeted deterministic tests, full regression suite, pinned engine version, native/Web smoke when relevant, and reproducible manual instructions; record actual results rather than claim unrun tests. Tooling should provide make run/editor/test/check/web/linux/serve-web, Android export instructions and clean build directories. CI should pin toolchain and verify downloaded artifacts, run import before tests, and test browser readiness, steering/pedals, focus loss and restart. No public deployment or signing credentials by default.

Physics: acceleration/braking curves with tolerances, stable resting suspension, finite forces, low/high-speed steering, combined tire grip, surfaces, banked turns, airborne force absence, loop success at sufficient speed and detachment when slow, high-speed collision/tunneling and reset. Track tests: socket continuity, full orientation, overpass separation, invalid import rejection, editor round trip. Gameplay tests: ordered directional checkpoints with swept crossing, laps and ties, no shortcut/duplicate scoring, AI completion, ghost isolation, pause and reset. Input tests: multiple sources, analog deadzone, simultaneous touch, focus loss. Cameras must not reset simulation. Replay tests: corruption, version mismatch, bounded storage, snapshot fidelity.

Initial targets (not measured): eight full-physics cars in Arcade GP; 60 FPS desktop, at least 30 FPS on agreed reference mobile/Web devices; profile physics, rendering and memory after warm-up. Forty-car grids are an optimization/stretch goal, not a release requirement. Define hardware/browser, scene, resolution, durations, percentiles and budgets in D3-01/16. Owner playtest driving feel, drift, jumps, loop, editor and actual phone touch before release. CI passing is necessary but not sufficient. Package addon independent of demos and verify a fresh external project can install it.

## First playable milestone

Driving Lab: original low-poly vehicle on a flat test pad with acceleration/braking lane, slalom, drift area, multiple surfaces, banked bend, ramp, loop and collision obstacles as the relevant work lands. Start with a minimal flat-ground vehicle and instrument it before building game rules. Live tune mass, spring/damping, engine, grip, steering and assists; display speed/RPM, wheel contact, force vectors, slip and center of mass. Build Arcade GP and Stunt Builder on this validated foundation. Keep Good Driver intact until an explicit compatibility review.

## Development status

The project now has a minimal bootstrap scene and standalone addon boundary. See [development and validation](docs/development.md) for setup, test discovery, local commands and platform gates, and [provenance](docs/provenance.md) for references. No vehicle physics, track geometry or gameplay is implemented yet. See the [issue backlog](https://github.com/bravado/DRIVE-3D/issues) for implementation scopes and acceptance criteria.
