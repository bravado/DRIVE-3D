# D3-14 assisted backend — initial implementation (draft)

Foundation: f6a6456a584d1d5fbf66ddbec9e34de08b9a25f1. Additive ordered
command/input contract; physical backend and track API unchanged.

## Composition

Configure one Drive3DAssistedDynamics per actor with a validated immutable
Drive3DTrackGraph, rigid track_pose, explicit start_path and start_distance_m.
Use backend.spawn_pose() as the pose passed to clock.spawn/reset. Reset to
a different pose is intentionally rejected: the public reset API cannot
disambiguate stacked or coincident lanes. Do not alter configuration while
leased. The backend supplies only GRAPH_POSITION, with zero unsupported
wheel, engine and physical event values. Motion follows full sampled 3D
frames, carrying overshoot across directed seams. Airborne paths excluded.
One existing clock advances all actors. No RigidBody3D or input polling.

Default automatic cruise starts from rest (the core requires zero velocity
at reset). Throttle interpolates cruise to maximum. Brake/handbrake has
priority; release resumes acceleration toward cruise. One-shot assisted turn
requests persist until a legal seam, pause or reset. A missing requested
turn stops at the seam until another valid request is supplied. Without a
request prefer straight or the sole legal exit. Authored enter_roundabout
and continue_roundabout map to straight, exit_roundabout maps to right;
this is label support only, not a validated circulating-priority model. A follow_route NPC uses
the existing graph's route method; player routing is advisory. Route and
prompt are recalculated from the committed actual lane, including wrong
turns. Destination is a path ID, not an arrival transaction.

Optional Drive3DLogicalTraffic is shared by actors using the same graph.
Before each clock.advance, the trusted host calls prepare(clock.tick()+1,
actors) with ALL active assisted participants, including paused actors.
The authority uses detached committed snapshots and per-tick claims; it
does not advance the clock. Missing preparation fails closed for movement.
Room uses a conservative center gap against prior committed positions.
Entry checks red gates and exclusive authored path zones. Same-tick claims
prevent two actors entering a target or zone in one tick; priority follows
existing clock actor order. Configure gap >= longest car length plus desired
clearance. Do not spawn/reset into occupied space. This is a limited logical
fixture, not a production safety or deadlock guarantee. No rear-clearance
reservation, downstream queue spillback, approach ranking, full-stop timer,
separate lane adjacency, continuous lateral occupancy or braking anticipation
yet. Hard clamps may stop a vehicle abruptly; no physical collision event
is implied. Cyclic saturated networks may deadlock.

## Good Driver compatibility review

Reference: bravado/good-driver commit
[311123dc078c9e869ae2a4c914f32796288f65a4](https://github.com/bravado/good-driver/tree/311123dc078c9e869ae2a4c914f32796288f65a4).
Its LICENSE is MIT, copyright 2026 ACTION-5 contributors. Reviewed contracts
and concepts; no copied source or assets, no dependency or new license grant.
Good Driver repository remains untouched.

| Upstream reference (at pinned commit) | Mapping and remaining blocker |
| --- | --- |
| core/vehicle/driving_model.gd | Cruise 10, max 18, accel 3, brake 10, coast 2; ramp integration. Legacy starts at cruise, core reset requires zero; analog pedals differ from booleans. |
| core/vehicle/driving_input.gd, core/vehicle/driving_intent.gd, core/vehicle/maneuver_controller.gd, docs/driving-intents.md | Existing command has one assisted turn slot. Ordered turn/lane/indicator/cancel commands cannot be encoded losslessly. Pending turn is only a subset. |
| core/roads/lane_graph.gd, core/roads/road_pose.gd, docs/road-graph.md | Directed IDs, sampled distance, sorted BFS map to D3-07; same-direction adjacency and stop lines need explicit metadata; front-bumper versus actor-origin offsets need conversion. |
| core/simulation/city_session.gd, docs/city-driving.md | Current lane and offset map to committed state; route recomputed after seam; roundabout exit labels and lane-change interpolation/arrival semantics not yet equivalent. |
| core/traffic/npc_traffic.gd, docs/npc-traffic.md, docs/city-traffic.md | Start-of-tick occupancy and explicit exclusive zones are concepts shared by this draft; rear clearance, seeded admission, priority, stop-line dwell, pedestrian safety and ordered event evidence are blockers. |
| core/simulation/traffic_event.gd | Typed intra-tick events include offset, stable subject, indicator start tick, avoidability and priority. VehicleEvent only accepts collision reports from backends; do not fake a collision/checkpoint to encode these events. |
| core/persistence/recorded_run.gd, core/persistence/replay_validator.gd, core/persistence/save_store.gd, docs/persistence.md | Schema 1, straight-road-v2, city-road-v1, city-traffic-v2, ordered changes and digest/full snapshot checks. Not importable into this draft. Existing save/replay must keep its original engine/ruleset; migration requires versioned adapter, differential fixtures and full traffic/maneuver state. |
| docs/city-traffic.md | Good Driver scoring, mission, challenge, fuel, scenario and economy policies remain game-owned; no framework ledger. |

Proposed shared API work (requires D3-02 / D3-03 / replay owner review):
an additive ordered list of typed assisted intents with independent indicator
toggle and cancel, validated and deep-copied in normalized(), consumed once
per sample, stripped from non-assisted backends. Keep original enum values
and semantics. Define detached typed logical maneuver observations with
start/completion, stable lane/subject, tick and intra-tick offset, indicator
snapshot and generation/sequence. Publish only after successful commit.
Do not introduce another clock, graph or human input controller. The ordered command and input portion is now implemented; the logical event
and full maneuver lifecycle portions remain to be completed. Legacy ordered replay equivalence
must be demonstrated before migrating Good Driver.

## Validation

Run make toolchain, make test SUITE=tests/assisted/test_traversal.gd,
make test SUITE=tests/assisted/test_occupancy.gd,
make test SUITE=tests/assisted/test_navigation.gd, make check,
make smoke-native and make smoke-web. Test coverage is initial only:
brake priority, stop/hold/recovery, overshoot, repeat after reset and
conservative same-path gap, explicit roundabout label selection, rerouting
and rotated root frames. The independent finite City Drive demo and native/Web
instructions are in [city-drive-acceptance.md](city-drive-acceptance.md).
No Godot executable was available in the
authoring environment; tests are authored, not claimed passing.

## Replay coordination (issue #11)

Proposed wire extension: optional assisted_intents array of stable integer
IDs 1–9, maximum 64, ordered including duplicates. Missing or empty uses
legacy assisted_request (0–4); nonempty wins, never execute the mirror twice.
Preserve legacy records and reject unknown IDs, null entries and oversized
arrays before dispatch. New writers must not silently discard nonempty arrays;
older readers that cannot interpret them must reject the newer schema/ruleset.
No direct Good Driver save import: migration needs upstream ruleset/engine,
front-bumper offset conversion, seed, ordered commands, signal/maneuver state,
traffic reservations and validated differential replay. No native migration
or compatibility guarantee is made by the command representation alone.
