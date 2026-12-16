# D3-14 assisted graph dynamics and City Drive

Foundation: f6a6456a584d1d5fbf66ddbec9e34de08b9a25f1, including merged D3-05.
No changes to production drivetrain, handling profiles, gear mappings or
physical wheel telemetry. Assisted backends expose GRAPH_POSITION only.

## Composition and authoritative tick

Configure Drive3DAssistedDynamics with a validated immutable Drive3DTrackGraph,
rigid track_pose, explicit start_path and start_distance_m. Pass spawn_pose()
to clock.spawn/reset. Reset to an ambiguous different pose is rejected.
The backend starts from rest, integrates cruise (10 m/s), maximum (18 m/s),
acceleration (3), brake (10) and coast (2), using the fixed 60 Hz clock.
Any brake/handbrake has priority; release resumes cruise. Physical data is
unsupported, zero or N/A. Graph motion follows full rigid 3D samples,
preserving seam overshoot; airborne paths are excluded.

Use one shared Drive3DLogicalTraffic per graph. Configure metadata before
spawning; only the trusted host changes red_gates at tick boundaries.
Call traffic.prepare(clock.tick()+1, all_active_assisted_actors) once, then
clock.advance() once, then drain and dispatch committed events. Include
paused actors; a failed preparation/advance must halt or fault the session,
never retry a consumed tick. No independent timers or clock. Actor state
and event payloads are detached. The host owns safe spawn/reset placement.

## Commands and maneuver lifecycle

Command v1 retains assisted_request (0 NONE, 1 LEFT, 2 RIGHT, 3 STRAIGHT,
4 U_TURN). New assisted_intents is an ordered typed list (max 64) of
Drive3DAssistedIntent.Kind IDs: 1 TURN_LEFT, 2 TURN_RIGHT, 3 TURN_STRAIGHT,
4 TURN_U_TURN, 5 LANE_LEFT, 6 LANE_RIGHT, 7 INDICATOR_LEFT, 8 INDICATOR_RIGHT,
9 CANCEL. A nonempty list wins; missing/empty uses the legacy slot. Invalid
or oversized lists neutralize the whole command. Normalization and effective
intent extraction deep-copy entries. Input sampling drains the ordered queue
once, independently of gear and held pedals. Default mappings unchanged;
physical and mock dispatch strip both assisted fields.

Ordered turn/lane requests replace pending selection until commitment.
Unavailable explicit turns stop at the seam; straight or sole successor
is the default. Signal toggles are independent (same side toggles off);
cancel clears pending selection and signal, not an already committed
maneuver. While a maneuver is active new turn/lane selections are ignored.
Pause clears pending selections; active transitions and their signals
remain. Input adapter focus loss clears held/queued input; the City Drive
host additionally pauses so latched pending requests clear. Reset clears
all state. A matching, unchanged start signal auto-cancels on completion;
wrong/newly armed signals remain. Blink is 30 ticks on / 30 ticks off.

Adjacency is explicitly authored as lane_adjacency[[path, side]] = target
with equal-length paired stations, aligned frames, adequate lane separation
and lane widths. lane_change_distance_m defaults to 12. Source path and
offset remain authoritative during smooth lateral pose interpolation; at
completion commit target path and same longitudinal station. Occupancy
reserves both source and target: target must be empty and unreserved, and
both lanes remain constrained while the transition is active. No lane
change inside conflict zones. This conservative approach intentionally
rejects some safe moving gaps. General arbitrary curved adjacency, swept
body geometry and passing are not claimed.

Non-straight turn labels start on entry to the authored connector and
complete at its end. Explicit straight requests also emit start/completion.
Roundabout entry has a separate connector; circulating/exit links use
continue_roundabout/exit_roundabout. An ordinary straight seam emits only
path change. The committed typed VehicleEvent kinds append 12–15:
LOGICAL_MANEUVER_STARTED, LOGICAL_MANEUVER_COMPLETED, LOGICAL_PATH_CHANGED,
LOGICAL_INDICATOR_CHANGED. Payload: from_path_id, to_path_id, maneuver
(straight,left,right,u_turn,enter_roundabout,continue_roundabout,exit_roundabout,
lane_left,lane_right,indicator), indicator, indicator_since_tick, offset_s.
Maneuver start/completion preserve the start signal snapshot. The actor
validates and copies events only after state commit, stamps normal identity
and preserves backend order. Offsets use fixed-tick ramp distance inversion.
No collision or checkpoint impersonation. City presentation reads committed
indicator events, not speculative backend state.

## Logical traffic

minimum_center_gap_m is a configured center-to-center gap (default 6);
following_headway_s optionally adds a prior-speed-dependent margin.
Same-path and immediate successor room are constrained from committed
snapshots; same-tick target claims prevent duplicate admissions. Hard
safety holds are a conservative logical fallback, not real braking physics.
Choose gap >= longest body length plus clearance and rear_clearance_m >=
maximum rear extent (default 3); lane/path geometry and zones must cover all
actual intersections. Unsafe same-path/zone spawn occupancy fails closed.
Path IDs/links and gate maps must resolve against the shared graph.

path_zones map paths to exclusive conflict zones. red_gates map [from,to]
to bool. stop_gates map [from,to] to complete stopped ticks at the authored
seam; dwell is measured from consecutive committed stopped states. yield_gates
map [from,to] to priority path IDs (e.g. circulating roundabout segments).
No movement into a red, incomplete dwell or occupied priority path. A zone
entry requires downstream exits with room for the rear to clear, and reserves
those exits against other entrants. Zone claims persist through committed
rear clearance; reset/despawn releases by generation/ownership. Admission
is deterministic stable actor order. These checks prevent common junction
spillback; arbitrary saturated or cyclic reservation networks may still
deadlock, and starvation/fairness and geometric swept collision are not proven.
Authored conflict zones are mandatory for geometrically overlapping paths.
No pedestrians, fines, missions, fuel, XP or economy.

## Navigation and NPCs

route_from(state) uses stable minimum-transition graph routing, recomputed
from the actual committed path after a wrong turn. The player route is
advisory. follow_route NPCs use the graph route; optional patrol_goals
(a repeating list of >=2 mutually reachable path goals) advances goal on
entry to its path, using no random timers. City Drive has a closed main
loop, parallel approach lane, crossing NPC, loop NPC, roundabout patrol,
signal-controlled junction, stop dwell and yielding, a curved roundabout
with actual sampled frames, and three selectable advisory destinations.
The wrong-turn branch reconnects to the main loop. The side NPC is finite;
the two patrols continue.

## Good Driver provenance and migration

Reviewed bravado/good-driver master at the reference tree/commit
[311123dc078c9e869ae2a4c914f32796288f65a4](https://github.com/bravado/good-driver/tree/311123dc078c9e869ae2a4c914f32796288f65a4),
MIT copyright 2026 ACTION-5 contributors. Reviewed docs/driving-intents.md,
core/vehicle/driving_intent.gd, driving_input.gd, maneuver_controller.gd,
tests/driving_intents.gd, docs/city-traffic.md, core/simulation/traffic_event.gd,
docs/persistence.md, road graph and recorded run contracts. Concepts and
representative fixture expectations are reimplemented; no upstream source
or assets copied into runtime, no Good Driver repository changes.

| Reference | Mapping / remaining gap |
| --- | --- |
| Driving model | Same cruise/max/accel/brake/coast defaults; legacy initial cruise vs zero-velocity reset, boolean vs analog pedals differ. |
| Ordered input and maneuvers | Typed list, cancel, independent signal, start snapshot, completion. Reference-derived regression cases for blocked lane, matching signal cancellation, ordered cancel and deterministic repeat. Not a live execution of upstream engine. |
| Road pose | Directed IDs and path distance; legacy front-bumper vs actor center offset requires conversion. |
| NPC and city traffic | Exclusive logical zones, stop/yield, conservative rear and downstream claims, patrols. No equivalent seeded admission/pedestrian/avoidability/scoring. |
| Legacy traffic events | Maneuver/path/signal payload mapping; no equivalent rule-specific gap/priority/avoidability event stream. |
| Save/replay | Legacy schema 1 rulesets straight-road-v2, city-road-v1, city-traffic-v2. Not directly loadable. |

Reference-derived fixtures preserve representative assertions from upstream
tests/driving_intents.gd and docs/city-traffic.md; pinned engine differential
execution of entire legacy runs is a separate migration gate. Migration must
retain the original engine/ruleset/seed, map graph and stable IDs, convert
front-bumper offsets, translate ordered input and event vocabulary, reconstruct
traffic/control/reservation state and compare canonical snapshots/events before
accepting. Keep original saves immutable; never silently downgrade or import.

## D3-11 replay coordination

See issue #11 coordination comment. Wire extension: optional ordered
assisted_intents integer array (1–9, max 64, duplicates allowed). Missing/empty
uses legacy assisted_request; nonempty takes precedence. Reject null/unknown/
oversized input. Event IDs 0–11 unchanged; 12–15 include logical payload
specified above. New writers must not drop nonempty arrays/logical fields.
Version or ruleset gate must reject them in readers that cannot preserve them.
Full logical resimulation requires identical graph, traffic config, input order,
seed and tick authority; serialized committed snapshots alone do not restore
pending/active maneuvers, patrol cursor, dwell or reservations. Coordinate
replay adapter implementation under #11; no native old-save migration claimed.

## Validation

make check discovers independent traversal, navigation, occupancy, intent,
maneuver, traffic-control and City Drive suites. City tests traverse the real
wrong-turn route and require reachable destination within a bounded session.
Run make smoke-native and make smoke-web; CI adds independent Xvfb City Drive
keyboard/touch screenshots and a disposable City Web export boot/restart/
responsive viewport gate, preserving all D3-05 gates. See city-drive-acceptance.md.
Only CI and actual owner tests may establish passing results.
